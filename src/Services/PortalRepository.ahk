class PortalRepository {
    static OrderFile := ".desktopportals-order.txt"
    static OrderHeader := "DesktopPortals order v1"
    static IsPrivateDirectory(name,attrs) {
        return SubStr(name,1,1)="." && InStr(attrs,"D")
    }
    ; Sidecar names include the original extension to avoid .lnk/.url collisions.
    static IconSlot(path) {
        SplitPath(path,&file,&parent)
        return StrLen(file)<=251 ? parent "\.icons\" file ".ico" : ""
    }
    static FindIcon(path) {
        slot := this.IconSlot(path)
        if slot=""
            return ""
        SplitPath(slot,,&folder)
        a := DllCall("Kernel32\GetFileAttributesW","Str",folder,"UInt")
        if a=0xFFFFFFFF || !(a&16) || (a&0x400)
            return ""
        a := DllCall("Kernel32\GetFileAttributesW","Str",slot,"UInt")
        return a=0xFFFFFFFF || (a&0x410) ? "" : slot
    }
    static PrepareIconSlot(path) {
        slot := this.IconSlot(path)
        if slot=""
            throw Error("The item name is too long for a custom icon.")
        SplitPath(slot,,&folder)
        a := DllCall("Kernel32\GetFileAttributesW","Str",folder,"UInt")
        if a=0xFFFFFFFF {
            if !DllCall("Kernel32\CreateDirectoryW","Str",folder,"Ptr",0,"Int")
                throw OSError()
            a := DllCall("Kernel32\GetFileAttributesW","Str",folder,"UInt")
        }
        if a=0xFFFFFFFF || !(a&16) || (a&0x400)
            throw Error("The .icons directory is not a regular folder.")
        a := DllCall("Kernel32\GetFileAttributesW","Str",slot,"UInt")
        if a!=0xFFFFFFFF && (a&0x410)
            throw Error("The custom icon path is not a regular file.")
        return slot
    }
    static IconOccupied(path) {
        slot := this.IconSlot(path)
        return slot!="" && FileExist(slot)
    }
    SetCustomIcon(name,path,source) {
        path := this.ItemPath(name,path)
        if !RegExMatch(source,"i)\.ico$") || !FileExist(source) || DirExist(source) || FileGetSize(source)>16*1024*1024
            throw Error("Choose a valid ICO file (maximum 16 MB).")
        ; LoadImage returns an owned HICON. Validate before replacing an asset.
        h := DllCall("User32\LoadImageW","Ptr",0,"Str",source,"UInt",1,"Int",32,"Int",32,"UInt",0x10,"Ptr")
        if !h
            throw Error("Windows could not load this icon.")
        DllCall("User32\DestroyIcon","Ptr",h)
        slot := PortalRepository.PrepareIconSlot(path)
        if StrCompare(source,slot,false)=0
            return slot
        SplitPath(slot,,&folder)
        buf := Buffer(520,0)
        if !DllCall("Kernel32\GetTempFileNameW","Str",folder,"Str","dpi","UInt",0,"Ptr",buf,"UInt")
            throw OSError()
        tmp := StrGet(buf,"UTF-16")
        try {
            FileCopy(source,tmp,1)
            if !DllCall("Kernel32\MoveFileExW","Str",tmp,"Str",slot,"UInt",0x9,"Int")
                throw OSError()
        } finally {
            if FileExist(tmp)
                try FileDelete(tmp)
        }
        return slot
    }
    ResetCustomIcon(name,path) {
        path := this.ItemPath(name,path)
        slot := PortalRepository.FindIcon(path)
        if slot!="" {
            FileRecycle(slot)
            if FileExist(slot)
                throw Error("The custom icon was not removed.")
        }
    }
    static IsOrderFile(name) {
        return StrCompare(name,this.OrderFile,false)=0
    }
    static ParseOrder(text) {
        lines := StrSplit(StrReplace(text,"`r`n","`n"),"`n")
        if lines.Length<1 || StrCompare(lines[1],this.OrderHeader,true)!=0
            throw Error("Invalid DesktopPortals order metadata.")
        result := [], seen := Map()
        seen.CaseSense := "Off"
        for i,name in lines {
            if i=1 || name=""
                continue
            if StrCompare(this.ValidateName(name),name,true)!=0 || this.IsOrderFile(name) || seen.Has(name)
                throw Error("Invalid or duplicate name in portal order metadata.")
            seen[name] := true, result.Push(name)
        }
        return result
    }
    static SerializeOrder(order) {
        text := this.OrderHeader "`n"
        for name in order
            text .= name "`n"
        this.ParseOrder(text)
        return text
    }
    static ReadOrder(folder, fallback := unset) {
        path := folder "\" this.OrderFile
        if !FileExist(path)
            return IsSet(fallback) ? fallback.Clone() : []
        attrs := DllCall("Kernel32\GetFileAttributesW","Str",path,"UInt")
        if attrs=0xFFFFFFFF || (attrs&0x410) || FileGetSize(path)>1048576
            throw Error("Invalid portal order file: " path)
        return this.ParseOrder(FileRead(path,"UTF-8"))
    }
    static WriteOrder(folder,order) {
        attrs := DllCall("Kernel32\GetFileAttributesW","Str",folder,"UInt")
        if attrs=0xFFFFFFFF || !(attrs&16) || (attrs&0x400)
            throw Error("Invalid order metadata folder.")
        path := folder "\" this.OrderFile
        if FileExist(path)
            this.ReadOrder(folder) ; reject reparse points, folders and unrelated files
        text := this.SerializeOrder(order)
        if StrPut(text,"UTF-8")>1048576
            throw Error("Portal order metadata exceeds 1 MB.")
        buf := Buffer(520,0)
        if !DllCall("Kernel32\GetTempFileNameW","Str",folder,"Str","dpo","UInt",0,"Ptr",buf,"UInt")
            throw OSError()
        tmp := StrGet(buf,"UTF-16")
        try {
            f := FileOpen(tmp,"w","UTF-8-RAW")
            try f.Write(text)
            finally f.Close()
            if !DllCall("Kernel32\MoveFileExW","Str",tmp,"Str",path,"UInt",0x9,"Int")
                throw OSError()
        } finally {
            if FileExist(tmp)
                try FileDelete(tmp)
        }
    }
    static MergeOrder(existing,incoming) {
        result := existing.Clone(), seen := Map()
        seen.CaseSense := "Off"
        for name in existing
            seen[name] := true
        for name in incoming {
            if !seen.Has(name) {
                seen[name] := true, result.Push(name)
            }
        }
        return result
    }
    static Arrange(names,saved) {
        result := [], seen := Map(), actual := Map()
        seen.CaseSense := "Off", actual.CaseSense := "Off"
        for name in names
            actual[name] := name
        for name in saved {
            if actual.Has(name) && !seen.Has(name)
                result.Push(actual[name]), seen[name] := true
        }
        for name in names
            if !seen.Has(name)
                result.Push(name)
        return result
    }
    static MoveItem(order,from,target) {
        result := order.Clone()
        if from<1 || from>result.Length || target<1 || target>result.Length
            throw Error("Invalid reorder position.")
        name := result.RemoveAt(from)
        result.InsertAt(target,name)
        return result
    }
    static InsertionDestination(count,from,boundary) {
        if from<1 || from>count || boundary<1 || boundary>count+1
            throw Error("Invalid insertion position.")
        return boundary-(from<boundary?1:0)
    }
    CategoryOrder(fallback := unset) {
        return IsSet(fallback) ? PortalRepository.ReadOrder(this.root,fallback) : PortalRepository.ReadOrder(this.root)
    }
    SaveCategoryOrder(order) {
        PortalRepository.WriteOrder(this.root,order)
    }
    ItemNames(name) {
        names := [], folder := this.root "\" name
        Loop Files folder "\*", "FD" {
            if !PortalRepository.IsOrderFile(A_LoopFileName) && !PortalRepository.IsPrivateDirectory(A_LoopFileName,A_LoopFileAttrib) && !InStr(A_LoopFileAttrib,"H") && !InStr(A_LoopFileAttrib,"S")
                names.Push(A_LoopFileName)
        }
        return PortalRepository.Alphabetical(names)
    }
    ItemOrder(name) {
        return PortalRepository.Arrange(this.ItemNames(name),PortalRepository.ReadOrder(this.root "\" name))
    }
    SaveItemOrder(name,order) {
        PortalRepository.WriteOrder(this.DeletePath(name),order)
    }
    __New(root) {
        this.root := root "\Portals"
        DirCreate(this.root)
    }
    static ValidateName(name) {
        name := Trim(name)
        if PortalRepository.IsOrderFile(name) || !name || RegExMatch(name, '[<>:"/\\|?*\x00-\x1F]|[. ]$') || RegExMatch(name, "i)^(CON|PRN|AUX|NUL|CONIN\$|CONOUT\$|COM[1-9¹²³]|LPT[1-9¹²³]) *(?:\.|$)") || name = "." || name = ".."
            throw Error("Enter a valid Windows name.")
        if StrLen(name)>255
            throw Error("The name is too long.")
        return name
    }
    Create(name) {
        name := PortalRepository.ValidateName(name)
        if SubStr(name,1,1)="."
            throw Error("Names starting with a dot are reserved for private folders.")
        path := this.root "\" name
        if FileExist(path)
            throw Error("A portal with that name already exists.")
        DirCreate(path)
        return name
    }
    DeletePath(name) {
        ; Only a direct child in the repository is eligible; reject reparse points.
        if PortalRepository.IsOrderFile(name) || SubStr(name,1,1)="." || !name || RegExMatch(name,'[<>:"/\\|?*\x00-\x1F]|[. ]$') || name="." || name=".."
            throw Error("Invalid portal name.")
        path := this.root "\" name
        for candidate in [this.root,path] {
            attrs := DllCall("Kernel32\GetFileAttributesW","Str",candidate,"UInt")
            if attrs=0xFFFFFFFF || !(attrs&16) || (attrs&0x400)
                throw Error("Portal folder is missing or is a reparse point; remove it manually in Explorer.")
        }
        return path
    }
    ItemPath(name,path) {
        folder := this.DeletePath(name)
        SplitPath(path,&file,&parent)
        if PortalRepository.IsOrderFile(file) || StrCompare(parent,folder,false)!=0 || PortalRepository.ValidateName(file)!=file
            throw Error("The item is not a direct child of this portal.")
        attrs := DllCall("Kernel32\GetFileAttributesW","Str",path,"UInt")
        if attrs=0xFFFFFFFF || (attrs&0x400) || ((attrs&16) && SubStr(file,1,1)=".")
            throw Error("The item is missing, private or is a reparse point.")
        return path
    }
    ; Move the actual shortcut entry, not its resolved target. No replacement.
    ; Boundary is a one-based insertion slot in the destination (0 = append).
    TransferItem(sourceName,path,destName,boundary := 0,expected := 0) {
        source := this.DeletePath(sourceName), destination := this.DeletePath(destName)
        if StrCompare(source,destination,false)=0
            throw Error("Choose another portal.")
        path := this.ItemPath(sourceName,path)
        SplitPath(path,&filename,,&ext,&stem)
        if DirExist(path) || !RegExMatch(ext,"i)^(lnk|url)$")
            throw Error("Only shortcuts can be moved between portals. Use Explorer for actual files or folders.")
        sourceSaved := PortalRepository.ReadOrder(source)
        destinationOrder := this.ItemOrder(destName)
        if IsObject(expected) {
            if destinationOrder.Length!=expected.Length
                throw Error("Destination contents changed; try again.")
            for i, current in destinationOrder
                if StrCompare(current,expected[i],true)!=0
                    throw Error("Destination order changed; try again.")
        }
        if !boundary
            boundary := destinationOrder.Length+1
        if !IsInteger(boundary) || boundary<1 || boundary>destinationOrder.Length+1
            throw Error("Invalid destination position.")
        newName := filename, n := 2
        while FileExist(destination "\" newName) || PortalRepository.IconOccupied(destination "\" newName) {
            newName := PortalRepository.ValidateName(stem " (" n ")." ext)
            n++
        }
        dest := destination "\" newName
        newSource := []
        for current in sourceSaved
            if StrCompare(current,filename,false)!=0
                newSource.Push(current)
        destinationOrder.InsertAt(boundary,newName)
        ; Validate the complete metadata before moving any file.
        PortalRepository.SerializeOrder(newSource)
        PortalRepository.SerializeOrder(destinationOrder)
        oldIcon := PortalRepository.FindIcon(path), newIcon := "", iconMoved := false
        if oldIcon!=""
            newIcon := PortalRepository.PrepareIconSlot(dest)
        PortalRepository.RenamePath(path,dest)
        sourceWritten := false
        try {
            if oldIcon!="" {
                PortalRepository.RenamePath(oldIcon,newIcon)
                iconMoved := true
            }
            if sourceSaved.Length {
                PortalRepository.WriteOrder(source,newSource)
                sourceWritten := true
            }
            PortalRepository.WriteOrder(destination,destinationOrder)
        } catch as err {
            rollback := ""
            if iconMoved {
                try PortalRepository.RenamePath(newIcon,oldIcon)
                catch as iconError
                    rollback .= "`nIcon rollback failed: " iconError.Message
            }
            try PortalRepository.RenamePath(dest,path)
            catch as moveError
                rollback .= "`nShortcut rollback failed: " moveError.Message "`nCheck: " dest
            if sourceWritten {
                try PortalRepository.WriteOrder(source,sourceSaved)
                catch as orderError
                    rollback .= "`nSource order rollback failed: " orderError.Message
            }
            if rollback!=""
                throw Error(err.Message rollback)
            throw err
        }
        return {path:dest,position:boundary}
    }
    RenamePortal(oldName,newName) {
        path := this.DeletePath(oldName)
        newName := PortalRepository.ValidateName(newName)
        if SubStr(newName,1,1)="."
            throw Error("Names starting with a dot are reserved for private folders.")
        PortalRepository.RenamePath(path,this.root "\" newName)
        return newName
    }
    RenameItem(name,path,newLabel) {
        path := this.ItemPath(name,path)
        SplitPath(path,&file,&parent,&ext)
        ; Preserve file type even though shortcut extensions are hidden in the UI.
        suffix := DirExist(path) || ext="" ? "" : "." ext
        newLabel := Trim(newLabel)
        if suffix!="" && StrLower(SubStr(newLabel,1-StrLen(suffix)))=StrLower(suffix)
            newLabel := SubStr(newLabel,1,StrLen(newLabel)-StrLen(suffix))
        newLabel := PortalRepository.ValidateName(newLabel)
        dest := parent "\" PortalRepository.ValidateName(newLabel suffix)
        if DirExist(path) && SubStr(newLabel,1,1)="."
            throw Error("Names starting with a dot are reserved for private folders.")
        folder := this.root "\" name
        order := PortalRepository.ReadOrder(folder)
        oldIcon := PortalRepository.FindIcon(path), newIcon := "", iconMoved := false
        if StrCompare(path,dest,false)!=0 && PortalRepository.IconOccupied(dest)
            throw Error("A custom icon already exists for that name. Review the .icons folder.")
        if oldIcon!=""
            newIcon := PortalRepository.PrepareIconSlot(dest)
        PortalRepository.RenamePath(path,dest)
        try {
            if oldIcon!="" && StrCompare(oldIcon,newIcon,true)!=0 {
                PortalRepository.RenamePath(oldIcon,newIcon)
                iconMoved := true
            }
            if order.Length {
                SplitPath(dest,&newFile)
                replacement := []
                for current in order {
                    if current=file
                        replacement.Push(newFile)
                    else if current!=newFile
                        replacement.Push(current)
                }
                PortalRepository.WriteOrder(folder,replacement)
            }
        } catch as err {
            rollback := ""
            if iconMoved {
                try PortalRepository.RenamePath(newIcon,oldIcon)
                catch as iconError
                    rollback .= "`nIcon rollback failed: " iconError.Message
            }
            try PortalRepository.RenamePath(dest,path)
            catch as moveError
                rollback .= "`nItem rollback failed: " moveError.Message
            if rollback!=""
                throw Error(err.Message rollback)
            throw err
        }
        return dest
    }
    static RenamePath(source,dest) {
        if StrCompare(source,dest,true)=0
            return
        same := StrCompare(source,dest,false)=0
        if FileExist(dest) && !same
            throw Error("An item with that name already exists.")
        ; MoveFileEx without REPLACE_EXISTING; handles case-only changes on NTFS.
        if !DllCall("Kernel32\MoveFileExW","Str",source,"Str",dest,"UInt",0,"Int")
            throw OSError()
    }
    DeleteItem(name,path) {
        path := this.ItemPath(name,path)
        folder := this.root "\" name
        order := PortalRepository.ReadOrder(folder)
        SplitPath(path,&file)
        customIcon := PortalRepository.FindIcon(path)
        FileRecycle(path)
        if FileExist(path)
            throw Error("The item was not removed.")
        if customIcon!=""
            FileRecycle(customIcon)
        for i,current in order {
            if current=file {
                order.RemoveAt(i)
                PortalRepository.WriteOrder(folder,order)
                break
            }
        }
    }
    HasContents(name) {
        path := this.DeletePath(name)
        Loop Files path "\*", "FD"
            if !PortalRepository.IsOrderFile(A_LoopFileName)
                return true
        return false
    }
    Delete(name) {
        ; Recycle the entire directory, never resolve or follow shortcut targets.
        path := this.DeletePath(name)
        FileRecycle(path)
        if DirExist(path)
            throw Error("The portal folder was not removed.")
    }
    AddFiles(name, paths) {
        folder := this.root "\" name
        if !DirExist(folder)
            throw Error("The portal folder no longer exists.")
        failures := []
        for path in paths {
            try {
                if !FileExist(path)
                    throw Error("Source no longer exists.")
                SplitPath(path, &file, &parent, &ext, &base)
                if StrCompare(RTrim(parent,"\"), RTrim(folder,"\"), false) = 0
                    continue
                copyLink := !DirExist(path) && (ext = "lnk" || ext = "url")
                stem := copyLink ? base : file
                suffix := copyLink ? "." ext : ".lnk"
                dest := folder "\" stem suffix
                n := 2
                while FileExist(dest) || PortalRepository.IconOccupied(dest) {
                    dest := folder "\" stem " (" n ")" suffix
                    n++
                }
                if copyLink
                    FileCopy(path,dest,0)
                else
                    FileCreateShortcut(path,dest,DirExist(path) ? path : parent)
            } catch as err {
                failures.Push(path ": " err.Message)
            }
        }
        return failures
    }
    Names() {
        names := []
        Loop Files this.root "\*", "D" {
            if !PortalRepository.IsOrderFile(A_LoopFileName) && !PortalRepository.IsPrivateDirectory(A_LoopFileName,A_LoopFileAttrib) && !InStr(A_LoopFileAttrib, "H") && !InStr(A_LoopFileAttrib, "S")
                names.Push(A_LoopFileName)
        }
        return PortalRepository.Alphabetical(names)
    }
    static Alphabetical(names) {
        ; Insertion sort avoids delimiter escaping and is sufficient for small collections.
        sorted := []
        for name in names {
            pos := sorted.Length + 1
            while pos > 1 && StrCompare(name, sorted[pos - 1], false) < 0
                pos--
            sorted.InsertAt(pos, name)
        }
        return sorted
    }
    Ordered(saved) {
        return PortalRepository.Arrange(this.Names(),saved)
    }
    Items(name) {
        items := [], folder := this.root "\" name
        for file in this.ItemOrder(name) {
            path := folder "\" file
            label := RegExReplace(file, "i)\.(lnk|url)$")
            if DirExist(path)
                label := file
            items.Push({path:path, label:label, iconPath:PortalRepository.FindIcon(path)})
        }
        return items
    }
    Signature(name) {
        sig := ""
        folder := this.root "\" name
        Loop Files folder "\*", "FD" {
            if !PortalRepository.IsPrivateDirectory(A_LoopFileName,A_LoopFileAttrib)
                sig .= A_LoopFileName "|" A_LoopFileTimeModified "|" A_LoopFileSize "`n"
        }
        ; Watch direct managed icons, not arbitrary private data or junctions.
        a := DllCall("Kernel32\GetFileAttributesW","Str",folder "\.icons","UInt")
        if a!=0xFFFFFFFF && (a&16) && !(a&0x400) {
            Loop Files folder "\.icons\*.ico", "F"
                sig .= ".icons/" A_LoopFileName "|" A_LoopFileTimeModified "|" A_LoopFileSize "`n"
        }
        return sig
    }
    Launch(path) {
        if !FileExist(path)
            throw Error("The item no longer exists.")
        ; ShellExecute opens the actual shortcut, preserving its arguments and working directory.
        ; Do not use cmd.exe, interpolate shell commands or resolve shortcut targets manually.
        ; Let the Shell choose its default verb for .lnk files.
        ; An explicit "open" can invoke StartAllBack's unpin path instead of launching.
        SplitPath(path,,, &ext)
        isLink := !DirExist(path) && ext = "lnk"
        if isLink && A_PtrSize=8 {
            ; Let Windows dispatch the shortcut without holding up the UI
            ; when supported. Keep lpVerb NULL for StartAllBack compatibility.
            ; SHELLEXECUTEINFOW (x64), zeroed except for these four fields.
            info := Buffer(112,0)
            NumPut("UInt",info.Size,"UInt",0x00100000,info,0) ; SEE_MASK_ASYNCOK
            NumPut("Ptr",StrPtr(path),info,24) ; lpFile
            NumPut("Int",1,info,48) ; nShow = SW_SHOWNORMAL
            ; Never retry the same launch automatically.
            if !DllCall("Shell32\ShellExecuteExW","Ptr",info,"Int") {
                code := A_LastError
                throw Error("Windows could not open the shortcut (Win32 " code ").")
            }
            return
        }
        result := DllCall("Shell32\ShellExecuteW", "Ptr", 0,
            isLink ? "Ptr" : "Str", isLink ? 0 : "open", "Str", path,
            "Ptr", 0, "Ptr", 0, "Int", 1, "Ptr")
        if result <= 32
            throw Error("Windows could not open the item (ShellExecute " result ").")
    }
}
