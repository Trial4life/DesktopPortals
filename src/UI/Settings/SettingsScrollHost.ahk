; A single clipped viewport; native controls keep their original positions
; relative to each full-height page. No moving overlapping group boxes, no
; copying old pixels, and no WM_SETREDRAW visibility side effects.
class SettingsScrollHost {
    __New(parent) {
        this.parent := parent
        this.scale := A_ScreenDPI/96
        ; Use the system dialog background (COLOR_BTNFACE), like native buttons.
        ; Do not force white on a themed dialog: button corners use that brush.
        this.gui := Gui("+Parent" parent.Hwnd " -Caption -Border +E0x10000 +0x200000 +0x02000000 +0x04000000")
        this.pages := [], this.active := 0, this.lastFocus := 0, this.wheelRemainder := 0
        this.presenting := false, this.limit := 0, this.viewportHeight := 1
        this.disposed := false, this.bar := 0, this.wheelRegistered := false, this.focusRegistered := false
        this.wheelFn := ObjBindMethod(this,"OnWheel")
        this.focusFn := ObjBindMethod(this,"TrackFocus")
        try {
            this.gui.Show("Hide x0 y0 w100 h100")
            this.bar := SettingsNativeScrollbar(this.gui,this.scale,ObjBindMethod(this,"ScrollTo"))
            OnMessage(0x20A,this.wheelFn)
            this.wheelRegistered := true
            SetTimer(this.focusFn,80)
            this.focusRegistered := true
        } catch as err {
            this.Dispose()
            throw err
        }
    }
    AddPage(height,builder) {
        page := Gui("+Parent" this.gui.Hwnd " -Caption -Border +E0x10000 +0x02000000 +0x04000000")
        p := {gui:page,height:height,pos:0,width:SettingsDialogLayout.ContentWidth,appliedPos:-1}
        this.pages.Push(p)
        page.SetFont("s9","Segoe UI")
        page.Show("Hide x0 y0 w" SettingsDialogLayout.ContentWidth " h" height)
        builder.Call(page)
        return page
    }
    Select(index) {
        if index<1 || index>this.pages.Length
            return
        if this.active && this.active!=index
            this.pages[this.active].gui.Hide()
        this.active := index, this.lastFocus := 0, this.wheelRemainder := 0
        this.Layout()
    }
    Resize(x,y,w,h) {
        s := this.scale
        SettingsDialogLayout.Place(this.gui.Hwnd,Round(x*s),Round(y*s),Max(1,Round(w*s)),Max(1,Round(h*s)),true)
        DllCall("User32\ShowWindow","Ptr",this.gui.Hwnd,"Int",4)
        this.Layout()
        ; Newly exposed portions of a page must also be painted on resize.
        DllCall("User32\RedrawWindow","Ptr",this.gui.Hwnd,"Ptr",0,"Ptr",0,"UInt",0x185,"Int")
    }
    Layout() {
        if !this.active
            return
        p := this.pages[this.active], s := this.scale
        size := SettingsDialogLayout.Client(this.gui.Hwnd)
        fullH := Round(p.height*s)
        this.limit := Max(0,fullH-size.h), this.viewportHeight := size.h
        p.pos := Max(0,Min(this.limit,p.pos))
        this.bar.Update(size.h,fullH,p.pos)
        this.PresentPage(p)
    }
    ScrollTo(pos) {
        if !this.active || this.presenting
            return
        p := this.pages[this.active]
        pos := Max(0,Min(this.limit,Round(pos)))
        if pos=p.pos
            return
        p.pos := pos
        this.PresentPage(p)
        size := SettingsDialogLayout.Client(this.gui.Hwnd)
        this.bar.Update(size.h,Round(p.height*this.scale),p.pos)
    }
    PresentPage(p) {
        if this.presenting
            return
        hwnd := p.gui.Hwnd, s := this.scale
        visible := (DllCall("User32\GetWindowLongW","Ptr",hwnd,"Int",-16,"UInt")&0x10000000)!=0
        if visible && p.appliedPos=p.pos
            return
        ; Conceal the old page before moving it. Windows cannot reuse visible
        ; pixels from its old position, and no controls are individually moved.
        ; The real controls and their values are never recreated.
        previousCritical := A_IsCritical
        Critical("On")
        this.presenting := true
        focus := DllCall("User32\GetFocus","Ptr")
        restore := focus && DllCall("User32\IsChild","Ptr",hwnd,"Ptr",focus,"Int")
        try {
            if visible
                DllCall("User32\ShowWindow","Ptr",hwnd,"Int",0)
            SettingsDialogLayout.Place(hwnd,0,-p.pos,Round(p.width*s),Round(p.height*s),true)
            p.appliedPos := p.pos
            ; Erase the exposed viewport before exposing the new position.
            DllCall("User32\InvalidateRect","Ptr",this.gui.Hwnd,"Ptr",0,"Int",1)
            DllCall("User32\UpdateWindow","Ptr",this.gui.Hwnd)
            DllCall("User32\ShowWindow","Ptr",hwnd,"Int",4)
            DllCall("User32\RedrawWindow","Ptr",hwnd,"Ptr",0,"Ptr",0,"UInt",0x185,"Int")
            if restore {
                r := Buffer(16,0), v := Buffer(16,0)
                if DllCall("User32\GetWindowRect","Ptr",focus,"Ptr",r,"Int") && DllCall("User32\GetWindowRect","Ptr",this.gui.Hwnd,"Ptr",v,"Int")
                    if NumGet(r,4,"Int")>=NumGet(v,4,"Int") && NumGet(r,12,"Int")<=NumGet(v,12,"Int")
                        DllCall("User32\SetFocus","Ptr",focus,"Ptr")
            }
            this.lastFocus := DllCall("User32\GetFocus","Ptr")
        } finally {
            this.presenting := false
            Critical(previousCritical)
        }
    }
    OnWheel(wParam,lParam,msg,hwnd) {
        if this.disposed || !this.active || !DllCall("User32\IsWindowVisible","Ptr",this.gui.Hwnd,"Int")
            return
        if hwnd!=this.gui.Hwnd && hwnd!=this.parent.Hwnd && !DllCall("User32\IsChild","Ptr",this.gui.Hwnd,"Ptr",hwnd,"Int")
            return
        pt := Buffer(8,0)
        DllCall("User32\GetCursorPos","Ptr",pt)
        under := DllCall("User32\WindowFromPoint","Int64",NumGet(pt,0,"Int64"),"Ptr")
        if under!=this.gui.Hwnd && !DllCall("User32\IsChild","Ptr",this.gui.Hwnd,"Ptr",under,"Int")
            return
        ; Native listboxes retain wheel navigation; an open combo list also
        ; retains it. Other controls scroll the page without changing values.
        cls := Buffer(128,0)
        DllCall("User32\GetClassNameW","Ptr",under,"Ptr",cls,"Int",64,"Int")
        if StrGet(cls,"UTF-16")="ListBox"
            return
        delta := (wParam>>16)&0xFFFF
        if delta>=32768
            delta-=65536
        this.wheelRemainder += delta
        ticks := this.wheelRemainder>=0 ? Floor(this.wheelRemainder/120) : Ceil(this.wheelRemainder/120)
        this.wheelRemainder -= ticks*120
        if ticks
            this.ScrollTo(this.pages[this.active].pos-ticks*Round(96*this.scale))
        return 0
    }
    TrackFocus() {
        if this.disposed || this.presenting || !this.active || DllCall("User32\GetForegroundWindow","Ptr")!=this.parent.Hwnd
            return
        focus := DllCall("User32\GetFocus","Ptr")
        if focus=this.lastFocus
            return
        this.lastFocus := focus
        p := this.pages[this.active]
        if !focus || !DllCall("User32\IsChild","Ptr",p.gui.Hwnd,"Ptr",focus,"Int")
            return
        ; Scroll keyboard-focused controls into view, without fighting manual
        ; scrolling while the same control remains focused.
        r := Buffer(16,0), v := Buffer(16,0)
        if !DllCall("User32\GetWindowRect","Ptr",focus,"Ptr",r,"Int") || !DllCall("User32\GetWindowRect","Ptr",this.gui.Hwnd,"Ptr",v,"Int")
            return
        top := NumGet(r,4,"Int")-NumGet(v,4,"Int"), bottom := NumGet(r,12,"Int")-NumGet(v,4,"Int")
        if top<0
            this.ScrollTo(p.pos+top-8)
        else if bottom>this.viewportHeight
            this.ScrollTo(p.pos+bottom-this.viewportHeight+8)
    }
    Dispose() {
        if this.disposed
            return
        this.disposed := true
        if this.focusRegistered
            SetTimer(this.focusFn,0)
        if this.wheelRegistered
            OnMessage(0x20A,this.wheelFn,0)
        if this.bar
            this.bar.Dispose()
        for p in this.pages
            p.gui.Destroy()
        this.pages := []
        this.gui.Destroy()
    }
}

; Native vertical scrollbar, separate from the page presentation logic.
; Windows handles hover animation, arrows and thumb capture. No disabled
; scrollbar is drawn when the page fits (the reserved gutter stays fixed).
class SettingsNativeScrollbar {
    __New(gui,scale,callback) {
        ; AHK member names are case-insensitive: do not shadow OnScroll.
        this.gui := gui, this.scale := scale, this.scrollCallback := callback
        this.limit := 0, this.pos := 0, this.viewport := 1, this.shown := true, this.disposed := false, this.registered := false
        this.scrollFn := ObjBindMethod(this,"OnScroll")
        try {
            this.SetVisible(false)
            OnMessage(0x115,this.scrollFn)
            this.registered := true
        } catch as err {
            this.Dispose()
            throw err
        }
    }
    SetVisible(show) {
        hwnd := this.gui.Hwnd
        visible := !!(DllCall("User32\GetWindowLongW","Ptr",hwnd,"Int",-16,"UInt")&0x200000)
        if visible!=show
            DllCall("User32\ShowScrollBar","Ptr",hwnd,"Int",1,"Int",show)
        this.shown := !!(DllCall("User32\GetWindowLongW","Ptr",hwnd,"Int",-16,"UInt")&0x200000)
    }
    Update(hostH,fullH,pos) {
        this.viewport := Max(1,hostH)
        this.limit := Max(0,fullH-hostH)
        this.pos := Max(0,Min(this.limit,pos))
        if !this.limit {
            this.SetVisible(false)
            return
        }
        ; SIF_RANGE | SIF_PAGE | SIF_POS, without SIF_DISABLENOSCROLL.
        ; The latter would leave disabled arrows visible on a fitting page.
        si := Buffer(28,0)
        NumPut("UInt",28,"UInt",7,"Int",0,"Int",Max(0,fullH-1),"UInt",this.viewport,"Int",this.pos,si)
        DllCall("User32\SetScrollInfo","Ptr",this.gui.Hwnd,"Int",1,"Ptr",si,"Int",1,"Int")
        this.SetVisible(true)
    }
    OnScroll(wParam,lParam,msg,hwnd) {
        if this.disposed || hwnd!=this.gui.Hwnd || lParam || !this.limit
            return
        code := wParam&0xFFFF, step := Max(1,Round(36*this.scale))
        switch code {
            case 0: this.scrollCallback.Call(this.pos-step)
            case 1: this.scrollCallback.Call(this.pos+step)
            case 2: this.scrollCallback.Call(this.pos-Max(1,this.viewport-step))
            case 3: this.scrollCallback.Call(this.pos+Max(1,this.viewport-step))
            case 4: this.scrollCallback.Call((wParam>>16)&0xFFFF)
            case 5:
                si := Buffer(28,0), NumPut("UInt",28,"UInt",0x10,si)
                if DllCall("User32\GetScrollInfo","Ptr",hwnd,"Int",1,"Ptr",si,"Int")
                    this.scrollCallback.Call(NumGet(si,24,"Int"))
            case 6: this.scrollCallback.Call(0)
            case 7: this.scrollCallback.Call(this.limit)
        }
        return 0
    }
    Dispose() {
        if this.disposed
            return
        this.disposed := true
        if this.registered
            OnMessage(0x115,this.scrollFn,0)
    }
}
