; Small, dependency-free ZIP profile for DesktopPortals backups.
; UTF-8 paths, STORE (no compression), CRC32, explicit directory entries.
; The reader intentionally accepts only this profile, not arbitrary ZIP files.
class PortalArchive {
    static MaxBytes := 64*1024*1024
    static MaxEntries := 10000
    static Attrs(path) {
        a := DllCall("Kernel32\GetFileAttributesW","Str",path,"UInt")
        if a=0xFFFFFFFF {
            if A_LastError=2 || A_LastError=3
                return -1
            throw OSError()
        }
        if a&0x400
            throw Error("Reparse points are not supported in portal backups: " path)
        return a
    }
    static RequireDirectory(path) {
        a := this.Attrs(path)
        if a=-1 || !(a&16)
            throw Error("Missing portal directory: " path)
    }
    static NameBytes(name) {
        b := Buffer(StrPut(name,"UTF-8"),0)
        StrPut(name,b,"UTF-8")
        return b
    }
    static CRC(ptr,size) {
        return size ? DllCall("ntdll\RtlComputeCrc32","UInt",0,"Ptr",ptr,"UInt",size,"UInt") : 0
    }
    static WriteBytes(f,b,n := unset) {
        count := IsSet(n) ? n : b.Size
        if count && f.RawWrite(b,count)!=count
            throw Error("Could not write the entire ZIP entry.")
    }
    static IsImageAsset(name) {
        return !!RegExMatch(name,"i)\.(ico|png|bmp|jpe?g|gif|webp|svg)$")
    }
    static Gather(folder,prefix,entries,report,depth := 0,privateFolder := false) {
        if depth>64
            throw Error("Portal folder nesting is too deep.")
        this.RequireDirectory(folder)
        entries.Push({name:prefix,path:"",dir:true})
        if depth
            report.folders++
        if entries.Length>this.MaxEntries
            throw Error("Too many backup entries.")
        Loop Files folder "\*", "FD" {
            path := A_LoopFileFullPath, name := A_LoopFileName
            a := this.Attrs(path)
            if a=-1
                throw Error("An item disappeared during export: " path)
            if PortalRepository.IsOrderFile(name) {
                if depth>1 || (a&16)
                    throw Error("Unexpected portal order metadata path: " path)
                PortalRepository.ReadOrder(folder)
                report.bytes += FileGetSize(path)
                if report.bytes>this.MaxBytes || entries.Length>=this.MaxEntries
                    throw Error("Backup exceeds its limits.")
                entries.Push({name:prefix PortalRepository.OrderFile,path:path,dir:false})
                continue
            }
            if StrCompare(PortalRepository.ValidateName(name),name,true)!=0
                throw Error("Unsupported file name: " name)
            if a&16
                this.Gather(path,prefix name "/",entries,report,depth+1,privateFolder || SubStr(name,1,1)=".")
            else if depth>0 && (RegExMatch(name,"i)\.(lnk|url)$") || (privateFolder && this.IsImageAsset(name))) {
                report.bytes += FileGetSize(path)
                if report.bytes>this.MaxBytes
                    throw Error("Backup exceeds the 64 MB limit.")
                entries.Push({name:prefix name,path:path,dir:false})
                if privateFolder && this.IsImageAsset(name)
                    report.assets++
                else
                    report.files++
                if entries.Length>this.MaxEntries
                    throw Error("Too many backup entries.")
            } else
                report.skipped++
        }
    }
    static FullPath(path) {
        b := Buffer(65536,0)
        n := DllCall("Kernel32\GetFullPathNameW","Str",path,"UInt",b.Size//2,"Ptr",b,"Ptr",0,"UInt")
        if !n || n>=b.Size//2
            throw OSError()
        return StrGet(b,"UTF-16")
    }
    static Export(root,path) {
        root := RTrim(this.FullPath(root),"\"), path := this.FullPath(path)
        if InStr(path,root "\",false)=1 || StrCompare(root,path,false)=0
            throw Error("Choose a backup destination outside the Portals folder.")
        if !RegExMatch(path,"i)\.zip$")
            throw Error("Choose a ZIP file.")
        entries := [], report := {files:0,assets:0,folders:0,skipped:0,bytes:0}
        this.Gather(root,"Portals/",entries,report)
        SplitPath(path,,&parent)
        ; A unique temp file on the same volume; the selected ZIP is replaced only
        ; after the complete archive has been written and validated.
        buf := Buffer(520,0)
        if !DllCall("Kernel32\GetTempFileNameW","Str",parent,"Str","dpa","UInt",0,"Ptr",buf,"UInt")
            throw OSError()
        tmp := StrGet(buf,"UTF-16")
        try {
            f := FileOpen(tmp,"w","UTF-8-RAW")
            try {
                central := []
                for e in entries {
                    offset := f.Pos, nb := this.NameBytes(e.name), n := nb.Size-1
                    if n<1 || n>65535
                        throw Error("ZIP entry name is too long.")
                    if e.dir
                        data := Buffer(0)
                    else {
                        if FileGetSize(e.path)>this.MaxBytes || this.Attrs(e.path)=-1
                            throw Error("A shortcut changed during export.")
                        data := FileRead(e.path,"RAW")
                    }
                    size := data.Size, crc := this.CRC(data.Ptr,size)
                    if offset+30+n+size>this.MaxBytes
                        throw Error("Backup exceeds the 64 MB limit.")
                    h := Buffer(30,0)
                    NumPut("UInt",0x04034B50,"UShort",20,"UShort",0x800,"UShort",0,"UShort",0,"UShort",0x21,"UInt",crc,"UInt",size,"UInt",size,"UShort",n,"UShort",0,h)
                    this.WriteBytes(f,h), this.WriteBytes(f,nb,n), this.WriteBytes(f,data)
                    c := Buffer(46,0)
                    NumPut("UInt",0x02014B50,"UShort",20,"UShort",20,"UShort",0x800,"UShort",0,"UShort",0,"UShort",0x21,"UInt",crc,"UInt",size,"UInt",size,"UShort",n,c)
                    NumPut("UInt",e.dir?16:32,"UInt",offset,c,38)
                    central.Push({header:c,name:nb,n:n})
                }
                start := f.Pos
                for c in central
                    this.WriteBytes(f,c.header), this.WriteBytes(f,c.name,c.n)
                length := f.Pos-start
                if f.Pos+22>this.MaxBytes
                    throw Error("Backup exceeds the 64 MB limit.")
                end := Buffer(22,0)
                NumPut("UInt",0x06054B50,"UShort",0,"UShort",0,"UShort",entries.Length,"UShort",entries.Length,"UInt",length,"UInt",start,"UShort",0,end)
                this.WriteBytes(f,end)
            } finally f.Close()
            this.Read(tmp)
            if !DllCall("Kernel32\MoveFileExW","Str",tmp,"Str",path,"UInt",0x9,"Int")
                throw OSError()
        } finally {
            if FileExist(tmp)
                try FileDelete(tmp)
        }
        return report
    }
    static Invalid() {
        throw Error("Invalid or unsupported portal ZIP. Select an archive exported by DesktopPortals (uncompressed, UTF-8, no extra entries).")
    }
    static DecodeName(data,offset,n) {
        ; Reject embedded NULs and invalid UTF-8 rather than normalizing names.
        if n<1
            this.Invalid()
        Loop n
            if NumGet(data,offset+A_Index-1,"UChar")=0
                this.Invalid()
        if !DllCall("Kernel32\MultiByteToWideChar","UInt",65001,"UInt",8,"Ptr",data.Ptr+offset,"Int",n,"Ptr",0,"Int",0,"Int")
            this.Invalid()
        return StrGet(data.Ptr+offset,n,"UTF-8")
    }
    static ValidateEntry(name,dir,seen) {
        if SubStr(name,1,8)!="Portals/" || (SubStr(name,-1)="/")!=dir
            this.Invalid()
        if name="Portals/" {
            if seen.Count || !dir
                this.Invalid()
            seen["Portals"] := true
            return ""
        }
        rel := SubStr(name,9)
        if dir
            rel := SubStr(rel,1,StrLen(rel)-1)
        parts := StrSplit(rel,"/")
        metadata := !dir && parts.Length<=2 && PortalRepository.IsOrderFile(parts[parts.Length])
        if parts.Length>65 || (!dir && parts.Length<2 && !metadata)
            this.Invalid()
        current := "Portals", privateFolder := false
        for i,part in parts {
            if i<parts.Length && SubStr(part,1,1)="."
                privateFolder := true
            if !(metadata && i=parts.Length) && StrCompare(PortalRepository.ValidateName(part),part,true)!=0
                this.Invalid()
            if !seen.Has(current) || !seen[current]
                this.Invalid()
            current .= "/" part
        }
        if seen.Has(current) || (!dir && !metadata && !RegExMatch(rel,"i)\.(lnk|url)$") && !(privateFolder && this.IsImageAsset(rel)))
            this.Invalid()
        seen[current] := dir
        return StrReplace(rel,"/","\")
    }
    static Read(path) {
        if !FileExist(path) || DirExist(path) || FileGetSize(path)>this.MaxBytes
            throw Error("Select a portal ZIP of at most 64 MB.")
        b := FileRead(path,"RAW"), last := b.Size-22
        if last<0 || b.Size>this.MaxBytes || NumGet(b,last,"UInt")!=0x06054B50
            this.Invalid()
        count := NumGet(b,last+10,"UShort"), start := NumGet(b,last+16,"UInt")
        if NumGet(b,last+4,"UInt") || NumGet(b,last+8,"UShort")!=count || NumGet(b,last+20,"UShort") || count<1 || count>this.MaxEntries || start+NumGet(b,last+12,"UInt")!=last
            this.Invalid()
        pos := start, localPos := 0, entries := [], seen := Map()
        seen.CaseSense := "Off"
        Loop count {
            if pos+46>last || NumGet(b,pos,"UInt")!=0x02014B50
                this.Invalid()
            n := NumGet(b,pos+28,"UShort"), size := NumGet(b,pos+24,"UInt"), crc := NumGet(b,pos+16,"UInt")
            if pos+46+n>last || NumGet(b,pos+8,"UShort")!=0x800 || NumGet(b,pos+10,"UShort") || NumGet(b,pos+20,"UInt")!=size || NumGet(b,pos+30,"UInt") || NumGet(b,pos+34,"UShort") || NumGet(b,pos+42,"UInt")!=localPos
                this.Invalid()
            name := this.DecodeName(b,pos+46,n), attr := NumGet(b,pos+38,"UInt"), dir := attr=16
            if (attr!=16 && attr!=32) || (dir && size)
                this.Invalid()
            if localPos+30+n+size>start || NumGet(b,localPos,"UInt")!=0x04034B50 || NumGet(b,localPos+6,"UShort")!=0x800 || NumGet(b,localPos+8,"UShort") || NumGet(b,localPos+14,"UInt")!=crc || NumGet(b,localPos+18,"UInt")!=size || NumGet(b,localPos+22,"UInt")!=size || NumGet(b,localPos+26,"UShort")!=n || NumGet(b,localPos+28,"UShort")
                this.Invalid()
            if StrCompare(name,this.DecodeName(b,localPos+30,n),true)!=0
                this.Invalid()
            rel := this.ValidateEntry(name,dir,seen), offset := localPos+30+n
            if this.CRC(b.Ptr+offset,size)!=crc
                throw Error("ZIP checksum failed for: " name)
            meta := !dir && PortalRepository.IsOrderFile(StrSplit(rel,"\").Pop())
            order := []
            if meta {
                if size<1 || size>1048576
                    this.Invalid()
                order := PortalRepository.ParseOrder(this.DecodeName(b,offset,size))
            }
            entries.Push({rel:rel,dir:dir,size:size,offset:offset,meta:meta,order:order})
            pos += 46+n, localPos := offset+size
        }
        if pos!=last || localPos!=start
            this.Invalid()
        return {data:b,entries:entries}
    }
    static CheckDestination(root,rel) {
        path := root
        this.RequireDirectory(root)
        parts := StrSplit(rel,"\")
        for i,part in parts {
            path .= "\" part
            a := this.Attrs(path)
            if a!=-1 && i<parts.Length && !(a&16)
                throw Error("A file blocks the destination folder: " path)
        }
        return path
    }
    static Merge(root,archive) {
        this.RequireDirectory(root)
        plan := [], metadata := [], report := {files:0,assets:0,folders:0,skipped:0}
        ; Validate all existing paths before writing anything. Directories are
        ; merged, duplicate files are skipped, conflicting types are rejected.
        for e in archive.entries {
            if e.rel=""
                continue
            path := this.CheckDestination(root,e.rel), a := this.Attrs(path)
            if e.meta {
                if a!=-1 && (a&16)
                    throw Error("Conflicting order metadata type: " path)
                SplitPath(path,,&folder)
                prior := a=-1 ? [] : PortalRepository.ReadOrder(folder)
                metadata.Push({folder:folder,path:path,existed:a!=-1,prior:prior,order:PortalRepository.MergeOrder(prior,e.order)})
                continue
            }
            if a!=-1 {
                if !!(a&16)!=e.dir
                    throw Error("Conflicting item type: " path)
                if !e.dir
                    report.skipped++
                continue
            }
            plan.Push({entry:e,path:path})
        }
        created := [], updated := []
        try {
            for task in plan {
                e := task.entry, path := this.CheckDestination(root,e.rel)
                if e.dir {
                    if !DllCall("Kernel32\CreateDirectoryW","Str",path,"Ptr",0,"Int")
                        throw OSError()
                    created.Push({path:path,dir:true}), report.folders++
                } else {
                    ; CREATE_NEW is atomic and refuses to overwrite an existing file.
                    handle := DllCall("Kernel32\CreateFileW","Str",path,"UInt",0x40000000,"UInt",0,"Ptr",0,"UInt",1,"UInt",0x80,"Ptr",0,"Ptr")
                    if handle=-1 || !handle
                        throw OSError()
                    created.Push({path:path,dir:false})
                    try {
                        written := 0
                        if !DllCall("Kernel32\WriteFile","Ptr",handle,"Ptr",archive.data.Ptr+e.offset,"UInt",e.size,"UInt*",&written,"Ptr",0,"Int") || written!=e.size
                            throw Error("Could not write the entire shortcut: " path)
                    } finally DllCall("Kernel32\CloseHandle","Ptr",handle,"Int")
                    if this.IsImageAsset(e.rel)
                        report.assets++
                    else
                        report.files++
                }
            }
            ; Orders are written only after the actual directories and shortcuts.
            for m in metadata {
                this.CheckDestination(root,SubStr(m.path,StrLen(root)+2))
                PortalRepository.WriteOrder(m.folder,m.order)
                updated.Push(m)
            }
        } catch as err {
            failed := 0
            Loop updated.Length {
                m := updated[updated.Length-A_Index+1]
                try {
                    if m.existed
                        PortalRepository.WriteOrder(m.folder,m.prior)
                    else
                        FileDelete(m.path)
                } catch
                    failed++
            }
            Loop created.Length {
                item := created[created.Length-A_Index+1]
                try {
                    if item.dir
                        DirDelete(item.path,0)
                    else
                        FileDelete(item.path)
                } catch
                    failed++
            }
            throw Error(err.Message (failed?"`nSome new entries could not be rolled back: " failed:"`nNew entries were rolled back."))
        }
        return report
    }
}
