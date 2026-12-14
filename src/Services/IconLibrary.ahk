; Import icon groups without executing the selected DLL/EXE or resampling its images.
; All resulting files use the existing portable ICO sidecar workflow.
class IconLibrary {
    static MaxIcoBytes := 16*1024*1024

    static SourcePath(path) {
        path := Trim(path," `t`r`n" Chr(34))
        expanded := Buffer(65536,0)
        n := DllCall("Kernel32\ExpandEnvironmentStringsW","Str",path,"Ptr",expanded,"UInt",32768,"UInt")
        if !n || n>32768
            throw Error("The icon source path could not be expanded.")
        full := Buffer(65536,0)
        n := DllCall("Kernel32\GetFullPathNameW","Str",StrGet(expanded,"UTF-16"),"UInt",32768,"Ptr",full,"Ptr",0,"UInt")
        if !n || n>=32768
            throw Error("The icon source path is too long or invalid.")
        path := StrGet(full,"UTF-16")
        if !RegExMatch(path,"i)\.(ico|dll|exe|icl|mun)$") || !FileExist(path) || DirExist(path)
            throw Error("Choose an existing ICO, DLL, EXE, ICL or MUN icon source.")
        return path
    }

    static Pick(owner := 0) {
        ; Open the native icon grid immediately, with the Windows system library.
        ; A_WinDir resolves SystemRoot without assuming Windows is on drive C:.
        source := this.SourcePath(A_WinDir "\System32\shell32.dll")
        ; PickIconDlg returns a zero-based ordinal (or a negative resource ID).
        ; The user may change the source in the native dialog, so validate again.
        pathBuf := Buffer(65536,0), index := 0
        StrPut(source,pathBuf,"UTF-16")
        if !DllCall("Shell32\PickIconDlg","Ptr",owner,"Ptr",pathBuf,"UInt",32768,"Int*",&index,"Int")
            return 0
        return {path:this.SourcePath(StrGet(pathBuf,"UTF-16")),index:index}
    }

    static CandidatePaths(path) {
        paths := [path]
        ; On recent Windows the icon resources of system DLLs may reside in
        ; SystemResources\<module>.mun. Never substitute arbitrary user DLLs.
        SplitPath(path,&file,&dir)
        if StrCompare(dir,A_WinDir "\System32",false)=0 && RegExMatch(file,"i)\.(dll|exe)$") {
            mun := A_WinDir "\SystemResources\" file ".mun"
            if FileExist(mun) && !DirExist(mun)
                paths.Push(mun)
        }
        return paths
    }

    static CollectName(names,module,type,name,param) {
        ; IS_INTRESOURCE: the high word is zero for a numeric identifier.
        names.Push(name<=0xFFFF ? name : StrGet(name,"UTF-16"))
        return 1
    }

    static GroupNames(module) {
        names := []
        callback := CallbackCreate(ObjBindMethod(this,"CollectName",names),"F",4)
        try DllCall("Kernel32\EnumResourceNamesW","Ptr",module,"Ptr",14,"Ptr",callback,"Ptr",0,"Int")
        finally CallbackFree(callback)
        return names
    }

    static Resource(module,resourceType,name) {
        nameType := Type(name)="Integer" ? "Ptr" : "Str"
        resource := DllCall("Kernel32\FindResourceW","Ptr",module,nameType,name,"Ptr",resourceType,"Ptr")
        if !resource
            throw Error("An icon resource is missing (type " resourceType ", name " name ").")
        size := DllCall("Kernel32\SizeofResource","Ptr",module,"Ptr",resource,"UInt")
        handle := DllCall("Kernel32\LoadResource","Ptr",module,"Ptr",resource,"Ptr")
        ptr := handle ? DllCall("Kernel32\LockResource","Ptr",handle,"Ptr") : 0
        if !ptr || !size || size>this.MaxIcoBytes
            throw Error("The icon resource is empty, invalid or too large.")
        return {ptr:ptr,size:size}
    }

    static BuildIco(module,name) {
        group := this.Resource(module,14,name)
        if group.size<6 || NumGet(group.ptr,0,"UShort")!=0 || NumGet(group.ptr,2,"UShort")!=1
            throw Error("Invalid icon group header.")
        count := NumGet(group.ptr,4,"UShort")
        if !count || 6+14*count>group.size
            throw Error("Invalid icon group directory.")
        total := 6+16*count, frames := []
        Loop count {
            entry := group.ptr+6+14*(A_Index-1)
            size := NumGet(entry,8,"UInt"), id := NumGet(entry,12,"UShort")
            image := this.Resource(module,3,id)
            if size!=image.size || total+size>this.MaxIcoBytes
                throw Error("Inconsistent icon image size or ICO exceeds 16 MB.")
            ; Validate that Windows understands each original frame. No rasterized
            ; output is saved: PNG, DIB, masks and alpha bytes are copied verbatim.
            width := NumGet(entry,0,"UChar"), height := NumGet(entry,1,"UChar")
            h := DllCall("User32\CreateIconFromResourceEx","Ptr",image.ptr,"UInt",size,"Int",1,"UInt",0x00030000,
                "Int",width ? width : 256,"Int",height ? height : 256,"UInt",0,"Ptr")
            if !h
                throw Error("Windows could not decode icon frame " A_Index ".")
            DllCall("User32\DestroyIcon","Ptr",h)
            frames.Push({entry:entry,ptr:image.ptr,size:size})
            total += size
        }
        ico := Buffer(total,0)
        NumPut("UShort",0,"UShort",1,"UShort",count,ico,0)
        offset := 6+16*count
        for i,frame in frames {
            dir := 6+16*(i-1)
            ; GRPICONDIRENTRY is 14 bytes; ICONDIRENTRY is 16. The first
            ; 12 bytes match. Replace the resource ID with the file offset.
            DllCall("Ntdll\RtlMoveMemory","Ptr",ico.Ptr+dir,"Ptr",frame.entry,"UPtr",12)
            NumPut("UInt",offset,ico,dir+12)
            DllCall("Ntdll\RtlMoveMemory","Ptr",ico.Ptr+offset,"Ptr",frame.ptr,"UPtr",frame.size)
            offset += frame.size
        }
        return ico
    }

    static Extract(path,index) {
        path := this.SourcePath(path)
        if RegExMatch(path,"i)\.ico$")
            throw Error("ICO files should be copied directly, not extracted.")
        if Type(index)!="Integer" || index < -65535 || index>0x7FFFFFFF
            throw Error("Invalid icon selection index.")
        ; Cross-check ordinal enumeration with the Shell count when available.
        ; For a negative selection, the resource ID is independent of order.
        shellCount := DllCall("Shell32\ExtractIconExW","Str",path,"Int",-1,"Ptr",0,"Ptr",0,"UInt",0,"UInt")
        for candidate in this.CandidatePaths(path) {
            ; LOAD_LIBRARY_AS_DATAFILE | LOAD_LIBRARY_AS_IMAGE_RESOURCE.
            ; No DllMain, imports, or application entry point is invoked.
            module := DllCall("Kernel32\LoadLibraryExW","Str",candidate,"Ptr",0,"UInt",0x22,"Ptr")
            if !module
                continue
            try {
                names := this.GroupNames(module)
                if !names.Length
                    continue
                if index<0 {
                    ; AHK restores for-loop variables after the loop exits.
                    ; Resolve the resource ID while the enumerated name is valid.
                    for resourceName in names {
                        if Type(resourceName)="Integer" && resourceName=-index
                            return this.BuildIco(module,resourceName)
                    }
                    continue
                }
                if index>=names.Length || (shellCount && shellCount!=0xFFFFFFFF && shellCount!=names.Length)
                    continue
                return this.BuildIco(module,names[index+1])
            } finally DllCall("Kernel32\FreeLibrary","Ptr",module)
        }
        throw Error("Could not resolve the selected icon group. Try a different icon source or select its .mun resource file directly. The previous icon was not changed.")
    }

    static Apply(repo,portal,item,selection) {
        source := this.SourcePath(selection.path)
        if RegExMatch(source,"i)\.ico$")
            return repo.SetCustomIcon(portal,item,source)
        ico := this.Extract(source,selection.index)
        ; Stage in a unique directory. The repository validates the ICO and
        ; atomically replaces the sidecar only after the extraction succeeds.
        guid := Buffer(16,0), str := Buffer(78,0)
        if DllCall("Ole32\CoCreateGuid","Ptr",guid,"Int")<0
            throw Error("Could not allocate an icon staging folder.")
        if !DllCall("Ole32\StringFromGUID2","Ptr",guid,"Ptr",str,"Int",39,"Int")
            throw Error("Could not format the icon staging identifier.")
        folder := A_Temp "\DesktopPortals-icon-" Trim(StrGet(str,"UTF-16"),"{}")
        if !DllCall("Kernel32\CreateDirectoryW","Str",folder,"Ptr",0,"Int")
            throw OSError()
        try {
            tmp := folder "\selected.ico"
            f := FileOpen(tmp,"w","CP0")
            try {
                if f.RawWrite(ico)!=ico.Size
                    throw Error("Could not write the complete ICO file.")
            } finally f.Close()
            return repo.SetCustomIcon(portal,item,tmp)
        } finally {
            if DirExist(folder)
                try DirDelete(folder,true)
        }
    }
}
