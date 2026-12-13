class ShellDropData {
    ; IDataObject / FORMATETC / STGMEDIUM layouts for Windows x64.
    static Format(name) => DllCall("User32\RegisterClipboardFormatW","Str",name,"UInt")
    static Guid(text) {
        result := Buffer(16,0)
        if DllCall("Ole32\CLSIDFromString","WStr",text,"Ptr",result,"Int")<0
            throw Error("Invalid COM identifier.")
        return result
    }
    static FormatEtc(format, index := -1, medium := 1) {
        f := Buffer(32,0)
        NumPut("UShort",format,f,0), NumPut("UInt",1,f,16)
        NumPut("Int",index,f,20), NumPut("UInt",medium,f,24)
        return f
    }
    static Supports(data, format, index := -1, medium := 1) {
        return format && ComCall(5,data,"Ptr",this.FormatEtc(format,index,medium),"Int")=0
    }
    static Accepted(data) {
        return this.Supports(data,15) || this.Supports(data,this.Format("Shell IDList Array"))
            || this.Supports(data,this.Format("FileGroupDescriptorW"))
            || this.Supports(data,this.Format("FileGroupDescriptor"))
    }
    static Medium(data, format, index := -1, types := 1) {
        m := Buffer(24,0)
        return ComCall(3,data,"Ptr",this.FormatEtc(format,index,types),"Ptr",m,"Int")>=0 ? m : 0
    }
    static ReleaseMedium(m) => DllCall("Ole32\ReleaseStgMedium","Ptr",m)
    static Extract(data) {
        payload := {paths:[], tempDir:"", failures:[]}
        try {
            this.Physical(data,payload)
            if !payload.paths.Length {
                try this.ShellItems(data,payload)
                catch as err
                    payload.failures.Push(err.Message)
            }
            if !payload.paths.Length {
                ; Some Start menu providers offer a promised .lnk instead of a PIDL.
                ; Do not materialize arbitrary virtual files.
                previousFailures := payload.failures
                payload.failures := []
                try this.PromisedLinks(data,payload)
                catch as err
                    payload.failures.Push(err.Message)
                if !payload.paths.Length
                    for failure in previousFailures
                        payload.failures.Push(failure)
            }
            if !payload.paths.Length && !payload.failures.Length
                payload.failures.Push("The source did not provide a usable file or Shell shortcut.")
            return payload
        } catch as err {
            this.Cleanup(payload)
            throw err
        }
    }
    static Physical(data,payload) {
        m := this.Medium(data,15)
        if !m
            return
        try {
            if NumGet(m,0,"UInt")!=1
                return
            handle := NumGet(m,8,"Ptr")
            count := DllCall("Shell32\DragQueryFileW","Ptr",handle,"UInt",0xFFFFFFFF,"Ptr",0,"UInt",0,"UInt")
            Loop count {
                i := A_Index-1
                n := DllCall("Shell32\DragQueryFileW","Ptr",handle,"UInt",i,"Ptr",0,"UInt",0,"UInt")
                if !n
                    continue
                buf := Buffer((n+1)*2,0)
                if DllCall("Shell32\DragQueryFileW","Ptr",handle,"UInt",i,"Ptr",buf,"UInt",n+1,"UInt") {
                    path := StrGet(buf,"UTF-16")
                    if FileExist(path)
                        payload.paths.Push(path)
                    else
                        payload.failures.Push("File not found: " path)
                }
            }
        } finally this.ReleaseMedium(m)
    }
    static ItemName(item, kind) {
        result := 0
        hr := ComCall(5,item,"UInt",kind,"Ptr*",&result,"Int")
        try return hr>=0 && result ? StrGet(result,"UTF-16") : ""
        finally {
            if result
                DllCall("Ole32\CoTaskMemFree","Ptr",result)
        }
    }
    static ShellItems(data,payload) {
        iid := this.Guid("{B63EA76D-1F85-456F-A19C-48159EFA858B}") ; IShellItemArray
        arrayPtr := 0
        if DllCall("Shell32\SHCreateShellItemArrayFromDataObject","Ptr",data,"Ptr",iid,"Ptr*",&arrayPtr,"Int")<0 || !arrayPtr
            return
        try {
            count := 0
            ComCall(7,arrayPtr,"UInt*",&count)
            Loop count {
                item := 0
                try {
                    ComCall(8,arrayPtr,"UInt",A_Index-1,"Ptr*",&item)
                    path := this.ItemName(item,0x80058000) ; SIGDN_FILESYSPATH
                    if path!="" && FileExist(path) {
                        payload.paths.Push(path)
                        continue
                    }
                    label := this.ItemName(item,0) ; SIGDN_NORMALDISPLAY
                    pidl := 0
                    if DllCall("Shell32\SHGetIDListFromObject","Ptr",item,"Ptr*",&pidl,"Int")<0 || !pidl
                        throw Error("Cannot resolve a Shell identifier: " label)
                    try payload.paths.Push(this.SaveShellLink(payload,pidl,label))
                    finally DllCall("Ole32\CoTaskMemFree","Ptr",pidl)
                } catch as err {
                    payload.failures.Push(err.Message)
                } finally {
                    if item
                        ComCall(2,item,"UInt")
                }
            }
        } finally ComCall(2,arrayPtr,"UInt")
    }
    static SaveShellLink(payload,pidl,label) {
        ; Preserve a virtual target as an absolute PIDL, not an invented executable path.
        dest := this.TempLink(payload,label,".lnk")
        link := ComObject("{00021401-0000-0000-C000-000000000046}","{000214F9-0000-0000-C000-000000000046}")
        ComCall(5,link,"Ptr",pidl) ; IShellLinkW::SetIDList
        persist := ComObjQuery(link,"{0000010B-0000-0000-C000-000000000046}")
        ComCall(6,persist,"WStr",dest,"Int",true) ; IPersistFile::Save
        if !FileExist(dest)
            throw Error("Windows did not create the requested shortcut.")
        return dest
    }
    static SafeStem(label) {
        label := Trim(RegExReplace(label,'[<>:"/\\|?*\x00-\x1F]',"_")," .")
        label := RTrim(SubStr(label,1,100)," .")
        if label="" || RegExMatch(label,"i)^(CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])(?:\.|$)")
            label := "Shortcut " label
        return RTrim(label," .")
    }
    static TempLink(payload,label,suffix) {
        if !payload.tempDir {
            guid := Buffer(16,0), str := Buffer(78,0)
            if DllCall("Ole32\CoCreateGuid","Ptr",guid,"Int")<0
                throw Error("Cannot allocate a drop staging folder.")
            DllCall("Ole32\StringFromGUID2","Ptr",guid,"Ptr",str,"Int",39,"Int")
            folder := A_Temp "\DesktopPortals-drop-" Trim(StrGet(str,"UTF-16"),"{}")
            if FileExist(folder)
                throw Error("Drop staging folder already exists.")
            DirCreate(folder)
            payload.tempDir := folder
        }
        stem := this.SafeStem(label), dest := payload.tempDir "\" stem suffix, n := 2
        while FileExist(dest) {
            dest := payload.tempDir "\" stem " (" n ")" suffix
            n++
        }
        return dest
    }
    static PromisedLinks(data,payload) {
        wide := true, m := this.Medium(data,this.Format("FileGroupDescriptorW"))
        if !m {
            wide := false
            m := this.Medium(data,this.Format("FileGroupDescriptor"))
        }
        if !m
            return
        descriptors := []
        try {
            if NumGet(m,0,"UInt")!=1
                return
            h := NumGet(m,8,"Ptr"), bytes := DllCall("Kernel32\GlobalSize","Ptr",h,"UPtr")
            p := DllCall("Kernel32\GlobalLock","Ptr",h,"Ptr")
            if !p
                return
            try {
                stride := wide?592:332
                if bytes<4
                    throw Error("Invalid Shell file descriptor.")
                count := NumGet(p,0,"UInt")
                if count>128 || count>(bytes-4)//stride
                    throw Error("Invalid or oversized Shell file descriptor.")
                Loop count {
                    i := A_Index-1, pos := p+4+i*stride+72
                    ; The filename field is fixed at MAX_PATH characters.
                    len := 0, unit := wide?2:1, typ := wide?"UShort":"UChar"
                    while len<260 && NumGet(pos,len*unit,typ)
                        len++
                    if !len || len=260
                        continue
                    name := StrGet(pos,len,wide?"UTF-16":"CP0")
                    if RegExMatch(name,"i)\.(lnk|url)$") && !RegExMatch(name,'[<>:"/\\|?*\x00-\x1F]')
                        descriptors.Push({index:i,name:name})
                }
            } finally DllCall("Kernel32\GlobalUnlock","Ptr",h)
        } finally this.ReleaseMedium(m)
        for entry in descriptors {
            try {
                SplitPath(entry.name,,, &ext,&stem)
                dest := this.TempLink(payload,stem,"." ext)
                this.SaveContents(data,entry.index,dest,ext)
                payload.paths.Push(dest)
            } catch as err {
                payload.failures.Push(entry.name ": " err.Message)
            }
        }
    }
    static SaveContents(data,index,dest,ext) {
        m := this.Medium(data,this.Format("FileContents"),index,5) ; HGLOBAL | IStream
        if !m
            throw Error("The source did not supply shortcut contents.")
        limit := 4*1024*1024, output := 0
        try {
            kind := NumGet(m,0,"UInt"), ptr := NumGet(m,8,"Ptr")
            output := FileOpen(dest,"w","UTF-8-RAW")
            if kind=1 {
                n := DllCall("Kernel32\GlobalSize","Ptr",ptr,"UPtr")
                if !n || n>limit
                    throw Error("Shortcut exceeds the size limit or is empty.")
                p := DllCall("Kernel32\GlobalLock","Ptr",ptr,"Ptr")
                if !p
                    throw Error("Cannot read shortcut data.")
                try {
                    if output.RawWrite(p,n)!=n
                        throw Error("Could not write shortcut.")
                } finally DllCall("Kernel32\GlobalUnlock","Ptr",ptr)
            } else if kind=4 {
                ; ISequentialStream::Read. A promised shortcut is deliberately bounded.
                buf := Buffer(65536), total := 0
                loop {
                    got := 0
                    hr := ComCall(3,ptr,"Ptr",buf,"UInt",buf.Size,"UInt*",&got,"Int")
                    if hr<0 || got>buf.Size || total+got>limit
                        throw Error("Cannot read shortcut stream or size limit exceeded.")
                    if !got
                        break
                    if output.RawWrite(buf,got)!=got
                        throw Error("Could not write shortcut stream.")
                    total += got
                    if hr=1
                        break
                }
                if !total
                    throw Error("Empty shortcut stream.")
            } else
                throw Error("Unsupported shortcut data format.")
            output.Close(), output := 0
            if ext="lnk" {
                check := FileOpen(dest,"r")
                try {
                    header := Buffer(20,0)
                    if check.RawRead(header,20)!=20 || NumGet(header,0,"UInt")!=0x4C
                        throw Error("Invalid Shell link header.")
                    iid := this.Guid("{00021401-0000-0000-C000-000000000046}")
                    if DllCall("msvcrt\memcmp","Ptr",header.Ptr+4,"Ptr",iid,"UPtr",16,"CDecl Int")
                        throw Error("Invalid Shell link identifier.")
                } finally check.Close()
            }
        } catch as err {
            if output
                output.Close()
            if FileExist(dest)
                try FileDelete(dest)
            throw err
        } finally this.ReleaseMedium(m)
    }
    static Cleanup(payload) {
        if payload.tempDir && DirExist(payload.tempDir)
            try DirDelete(payload.tempDir,true)
    }
}
