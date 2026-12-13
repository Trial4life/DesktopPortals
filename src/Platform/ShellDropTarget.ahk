class ShellDropTarget {
    ; Native IDropTarget (IUnknown + four drag/drop methods), Windows x64 STA.
    ; The shared vtable lives until process exit. Instances live while COM holds a reference.
    static instances := Map()
    static vtable := 0
    static callbacks := []
    static oleReady := false
    static warned := false
    static pending := 0
    static Init() {
        if !this.oleReady {
            hr := DllCall("Ole32\OleInitialize","Ptr",0,"Int")
            if hr<0
                throw Error("OLE initialization failed (" Format("0x{:08X}",hr&0xFFFFFFFF) ").")
            this.oleReady := true
        }
        if !this.vtable {
            this.vtable := Buffer(7*A_PtrSize,0)
            for i, method in ["QueryInterface","AddRef","Release","DragEnter","DragOver","DragLeave","Drop"] {
                argc := [3,1,1,5,4,1,5][i]
                cb := CallbackCreate(ObjBindMethod(this,method),"",argc)
                this.callbacks.Push(cb)
                NumPut("Ptr",cb,this.vtable,(i-1)*A_PtrSize)
            }
        }
    }
    static Attach(gui,onDrop) {
        try return ShellDropTarget(gui,onDrop)
        catch as err {
            ; Preserve the previous file-only path if OLE is unavailable.
            if !this.warned {
                this.warned := true
                TrayTip("Shell drop unavailable; normal file drops remain enabled. " err.Message,"DesktopPortals")
            }
            gui.OnEvent("DropFiles",onDrop)
            return 0
        }
    }
    __New(gui,onDrop) {
        ShellDropTarget.Init()
        this.gui := gui, this.hwnd := gui.Hwnd, this.handler := onDrop
        this.refCount := 1, this.registered := false, this.disposed := false
        this.active := false, this.accepted := false
        this.native := Buffer(A_PtrSize,0)
        NumPut("Ptr",ShellDropTarget.vtable.Ptr,this.native)
        ShellDropTarget.instances[this.native.Ptr] := this
        hr := DllCall("Ole32\RegisterDragDrop","Ptr",this.hwnd,"Ptr",this.native,"Int")
        if hr<0 {
            if ShellDropTarget.instances.Has(this.native.Ptr)
                ShellDropTarget.instances.Delete(this.native.Ptr)
            throw Error("RegisterDragDrop failed (" Format("0x{:08X}",hr&0xFFFFFFFF) ").")
        }
        this.registered := true
    }
    Dispose() {
        if this.disposed
            return
        this.disposed := true, this.active := false
        if this.registered {
            DllCall("Ole32\RevokeDragDrop","Ptr",this.hwnd,"Int")
            this.registered := false
        }
        ShellDropTarget.Release(this.native.Ptr)
    }
    static Stop() {
        ; Only balance our own OleInitialize after all targets are revoked.
        if this.oleReady && !this.instances.Count {
            DllCall("Ole32\OleUninitialize")
            this.oleReady := false
        }
    }
    static Dragging() {
        for ptr,target in this.instances
            if target.active
                return true
        return false
    }
    static Busy() => this.pending>0 || this.Dragging()
    static QueryInterface(ptr,iid,out) {
        Critical "On"
        if !out
            return 0x80004003
        NumPut("Ptr",0,out)
        if !this.instances.Has(ptr) || !iid
            return 0x80004002
        ; IUnknown and IDropTarget are the only interfaces implemented.
        if (NumGet(iid,0,"UInt")=0 || NumGet(iid,0,"UInt")=0x00000122)
            && NumGet(iid,4,"UInt")=0 && NumGet(iid,8,"UInt")=0xC0 && NumGet(iid,12,"UInt")=0x46000000 {
            NumPut("Ptr",ptr,out)
            this.AddRef(ptr)
            return 0
        }
        return 0x80004002
    }
    static AddRef(ptr) {
        Critical "On"
        if !this.instances.Has(ptr)
            return 0
        target := this.instances[ptr]
        target.refCount++
        return target.refCount
    }
    static Release(ptr) {
        Critical "On"
        if !this.instances.Has(ptr)
            return 0
        target := this.instances[ptr]
        target.refCount--
        count := target.refCount
        if count<=0
            this.instances.Delete(ptr)
        return Max(0,count)
    }
    static Effect(allowed,accepted) {
        ; COPY or LINK only. Never return MOVE (source must not delete anything).
        return !accepted ? 0 : (allowed&4 ? 4 : (allowed&1 ? 1 : 0))
    }
    static DragEnter(ptr,data,keys,point,effect) {
        Critical "On"
        allowed := NumGet(effect,0,"UInt")
        NumPut("UInt",0,effect)
        try {
            target := this.instances[ptr]
            target.active := true
            target.accepted := !target.disposed && data && ShellDropData.Accepted(data)
            NumPut("UInt",this.Effect(allowed,target.accepted),effect)
        } catch {
            if this.instances.Has(ptr)
                this.instances[ptr].accepted := false
        }
        return 0
    }
    static DragOver(ptr,keys,point,effect) {
        Critical "On"
        allowed := NumGet(effect,0,"UInt")
        NumPut("UInt",0,effect)
        if this.instances.Has(ptr) {
            target := this.instances[ptr]
            NumPut("UInt",this.Effect(allowed,target.accepted && !target.disposed),effect)
        }
        return 0
    }
    static DragLeave(ptr) {
        Critical "On"
        if this.instances.Has(ptr)
            this.instances[ptr].active := false, this.instances[ptr].accepted := false
        return 0
    }
    static Drop(ptr,data,keys,point,effect) {
        Critical "On"
        allowed := NumGet(effect,0,"UInt")
        NumPut("UInt",0,effect)
        payload := 0
        try {
            target := this.instances[ptr]
            target.active := false, target.accepted := false
            choice := this.Effect(allowed,!target.disposed && data)
            if !choice
                return 0
            ; POINTL is passed by value in one x64 argument (two signed 32-bit coordinates).
            client := Buffer(8,0)
            NumPut("Int64",point,client)
            if !DllCall("User32\ScreenToClient","Ptr",target.hwnd,"Ptr",client,"Int")
                return 0
            x := NumGet(client,0,"Int"), y := NumGet(client,4,"Int")
            payload := ShellDropData.Extract(data)
            ; Never destroy/rebuild a registered HWND inside its native Drop callback.
            this.pending++
            try SetTimer(ObjBindMethod(target,"Deliver",payload,x,y),-1)
            catch as err {
                this.pending--
                throw err
            }
            NumPut("UInt",payload.paths.Length ? choice : 0,effect)
        } catch as err {
            if payload
                ShellDropData.Cleanup(payload)
            ; No exception may cross the COM callback boundary.
            try TrayTip(err.Message,"DesktopPortals — Drop failed")
        }
        return 0
    }
    Deliver(payload,x,y) {
        try {
            if !this.disposed && payload.paths.Length
                this.handler.Call(this.gui,0,payload.paths,x,y)
            if payload.failures.Length {
                msg := "Some dragged items could not be imported:"
                for failure in payload.failures
                    msg .= "`n" failure
                TrayTip(msg,"DesktopPortals")
            }
        } catch as err {
            TrayTip(err.Message,"DesktopPortals — Drop failed")
        } finally {
            ShellDropData.Cleanup(payload)
            ShellDropTarget.pending--
        }
    }
}
