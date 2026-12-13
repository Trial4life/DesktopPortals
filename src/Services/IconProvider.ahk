class IconProvider {
    ; The returned HICON is owned by the caller. LayeredCanvas consumes it.
    static Get(path, pixels, customPath := "") {
        if customPath!="" {
            h := DllCall("User32\LoadImageW","Ptr",0,"Str",customPath,"UInt",1,"Int",pixels,"Int",pixels,"UInt",0x10,"Ptr")
            if h
                return h
        }
        ; Missing or invalid custom assets fall back to the original Shell icon.
        size := (A_PtrSize + 8 + 680 + A_PtrSize-1) & ~(A_PtrSize-1)
        info := Buffer(size, 0)
        flags := 0x4000 ; SHGFI_SYSICONINDEX
        result := DllCall("Shell32\SHGetFileInfoW", "Str",path,"UInt",0,"Ptr",info,"UInt",size,"UInt",flags,"UPtr")
        if !result
            result := DllCall("Shell32\SHGetFileInfoW", "Str",path,"UInt",DirExist(path)?0x10:0x80,"Ptr",info,"UInt",size,"UInt",flags|0x10,"UPtr")
        if result {
            index := NumGet(info,A_PtrSize,"Int")
            iid := Buffer(16,0), listPtr := 0, iconHandle := 0
            DllCall("Ole32\CLSIDFromString","WStr","{46EB5926-582E-4017-9FDF-E8998DAA0950}","Ptr",iid,"Int")
            ; Prefer 48 logical pixels (or jumbo for very large icons).
            sizeClass := pixels > Round(48*A_ScreenDPI/96) ? 4 : 2
            try {
                hr := DllCall("Shell32\SHGetImageList","Int",sizeClass,"Ptr",iid,"Ptr*",&listPtr,"Int")
                if hr >= 0 && listPtr {
                    ComCall(10,listPtr,"Int",index,"UInt",1,"Ptr*",&iconHandle)
                    if iconHandle
                        return iconHandle
                }
            } catch {
                ; Continue to the standard Shell icon if the larger list is unavailable.
            } finally {
                if listPtr
                    ObjRelease(listPtr)
            }
        }
        ; Fallback is also supplied by Windows, not by an external icon pack.
        info := Buffer(size,0)
        result := DllCall("Shell32\SHGetFileInfoW","Str",path,"UInt",0,"Ptr",info,"UInt",size,"UInt",0x100,"UPtr")
        if !result
            result := DllCall("Shell32\SHGetFileInfoW","Str",path,"UInt",DirExist(path)?0x10:0x80,"Ptr",info,"UInt",size,"UInt",0x110,"UPtr")
        return result ? NumGet(info,0,"Ptr") : 0
    }
}
