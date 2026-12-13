class HotkeyManager {
    __New(hwnd, callback) {
        this.hwnd := hwnd, this.callback := callback, this.registered := Map()
        this.message := ObjBindMethod(this, "OnHotkey")
        OnMessage(0x312, this.message)
    }
    ; Keep the existing chord grammar; # by itself is an explicit Win tap.
    ; The left and right Win keys are handled separately by the AHK hook.
    static Describe(spec) {
        if spec = "#"
            return {spec:spec, key:"", vk:0, modifiers:0x4008, mode:"winTap", hooks:[]}
        if !RegExMatch(spec, "^([\^!+#]+)([A-Za-z0-9]+)$", &m)
            throw Error("Unsupported hotkey: " spec)
        modifiers := 0x4000 ; MOD_NOREPEAT
        prefix := ""
        for pair in [["^",2],["!",1],["+",4],["#",8]] {
            if InStr(m[1], pair[1]) {
                modifiers |= pair[2]
                prefix .= pair[1]
            }
        }
        key := m[2], vk := GetKeyVK(key)
        if !vk
            throw Error("Invalid key: " spec)
        if modifiers & 8 {
            ; A Win chord needs a different keyboard key, not another Win key.
            if vk<=6 || vk=0x5B || vk=0x5C || vk>=255
                throw Error("Win shortcuts require a keyboard key other than Win, or # alone.")
            return {spec:spec, key:key, vk:vk, modifiers:modifiers, mode:"hook", hookName:"$" prefix key, hooks:[]}
        }
        return {spec:spec, key:key, vk:vk, modifiers:modifiers, mode:"native", hooks:[]}
    }
    Register(id, spec) {
        if spec = ""
            return
        if this.registered.Has(id)
            throw Error("Hotkey ID already registered: " id)
        entry := HotkeyManager.Describe(spec)
        for otherId, other in this.registered
            if entry.vk=other.vk && entry.modifiers=other.modifiers
                throw Error("The same shortcut cannot be assigned twice: " spec)
        if entry.mode="native" {
            if !DllCall("User32\RegisterHotKey", "Ptr", this.hwnd, "Int", id, "UInt", entry.modifiers, "UInt", entry.vk, "Int")
                throw Error("Cannot register " spec " (invalid or already reserved).")
        } else {
            ; Only explicitly selected shortcuts use hooks. Roll back a partially
            ; installed Win tap pair if either registration fails.
            try {
                if entry.mode="winTap" {
                    for key in ["LWin","RWin"] {
                        name := "~" key
                        Hotkey(name,ObjBindMethod(this,"OnWinTap",id,entry,key),"On T1 B0")
                        entry.hooks.Push(name)
                    }
                } else {
                    Hotkey(entry.hookName,ObjBindMethod(this,"OnHook",id,entry),"On T1 B0")
                    entry.hooks.Push(entry.hookName)
                }
            } catch as err {
                for name in entry.hooks
                    try Hotkey(name,"Off")
                throw err
            }
        }
        this.registered[id] := entry
    }
    IsCurrent(id,entry) {
        return this.registered.Has(id) && this.registered[id]=entry
    }
    OnHook(id,entry,*) {
        if !this.IsCurrent(id,entry)
            return
        ; Keep the thread alive until the actual suffix key is released (not
        ; always Space), with one thread and no buffered repeats per hotkey.
        try this.callback.Call(id)
        finally KeyWait(entry.key)
    }
    OnWinTap(id,entry,key,*) {
        if !this.IsCurrent(id,entry)
            return
        ; The tilde lets Windows see the physical Win down/up, so other Win
        ; chords still work. AHK documents this blind unassigned mask key as
        ; a way to suppress Start without disabling Win as a modifier.
        if GetKeyState(key,"P")
            Send("{Blind}{vkE8}")
        KeyWait(key)
        ; A_PriorKey ignores script-generated input. A chord or a second
        ; modifier cancels the tap. Reconfiguration invalidates pending taps.
        if !this.IsCurrent(id,entry) || A_PriorKey!=key
            return
        for modifier in ["Ctrl","Alt","Shift","LWin","RWin"]
            if GetKeyState(modifier,"P")
                return
        this.callback.Call(id)
    }
    Clear() {
        ; Invalidate in-flight tap callbacks before disabling the bindings.
        entries := this.registered
        this.registered := Map()
        for id, entry in entries {
            if entry.mode="native"
                DllCall("User32\UnregisterHotKey", "Ptr", this.hwnd, "Int", id)
            else
                for name in entry.hooks
                    Hotkey(name,"Off")
        }
    }
    OnHotkey(wParam, lParam, msg, hwnd) {
        if hwnd = this.hwnd && this.registered.Has(wParam) && this.registered[wParam].mode="native" {
            this.callback.Call(wParam)
            return 0
        }
    }
    Dispose() {
        this.Clear()
        OnMessage(0x312, this.message, 0)
    }
}
