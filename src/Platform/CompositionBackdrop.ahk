; Experimental shadow-free Composition backend. One material HWND per toolbar;
; cached portals borrow it, while their existing layered foregrounds own input.
; WinRT ABI calls are taken from the Windows-tested CompositionLab PoC1b/Final.
AcrylicLegacyRequested(args := 0) {
    if !IsObject(args)
        args := A_Args
    for arg in args
        if arg="--acrylic-dwm" || arg="--acrylic-accent" || arg="--acrylic-no-join" || arg="--acrylic-overlap" || arg="--acrylic-legacy-init"
            return true
    return false
}
class CompositionRuntime {
    ; A dispatcher queue belongs to the thread, not to an individual toolbar.
    ; Keep it and the compositor for the process lifetime, as in the lab.
    static instance := 0
    static unavailable := ""
    static Get() {
        if this.unavailable!=""
            throw Error(this.unavailable)
        if !this.instance {
            try this.instance := CompositionRuntime()
            catch as err {
                this.unavailable := err.Message
                throw err
            }
        }
        return this.instance
    }
    __New() {
        this.refs := [], this.initialized := false
        try {
            this.Check(DllCall("Combase\RoInitialize","UInt",0,"Int"))
            this.initialized := true
            options := Buffer(12,0), NumPut("UInt",12,"Int",2,"Int",0,options)
            queue := 0
            this.Check(DllCall("CoreMessaging\CreateDispatcherQueueController","Ptr",options,"Ptr*",&queue,"Int"))
            this.Keep(queue)
            hstr := 0, raw := 0, cls := "Windows.UI.Composition.Compositor"
            this.Check(DllCall("Combase\WindowsCreateString","WStr",cls,"UInt",StrLen(cls),"Ptr*",&hstr,"Int"))
            try this.Check(DllCall("Combase\RoActivateInstance","Ptr",hstr,"Ptr*",&raw,"Int"))
            finally DllCall("Combase\WindowsDeleteString","Ptr",hstr,"Int")
            raw := this.Keep(raw)
            this.comp := this.Keep(this.QI(raw,"{B403CA50-7F8C-4E83-985F-CC45060036D8}"))
            this.comp3 := this.Keep(this.QI(raw,"{C9DD8EF0-6EB1-4E3C-A658-675D9C64D4AB}"))
            this.interop := this.Keep(this.QI(raw,"{29E691FA-4567-4DCA-B319-D0F207EB6807}"))
            ; Queue is retained until process exit, even across Settings rebuilds.
        } catch as err {
            while this.refs.Length
                try ObjRelease(this.refs.Pop())
            if this.initialized
                DllCall("Combase\RoUninitialize")
            throw err
        }
    }
    Keep(p) {
        if !p
            throw Error("Composition returned a null interface")
        this.refs.Push(p)
        return p
    }
    Check(hr) {
        if hr<0
            throw Error("Composition HRESULT " Format("0x{:08X}",hr&0xFFFFFFFF))
    }
    QI(p,iid) {
        b := Buffer(16,0), q := 0
        this.Check(DllCall("Ole32\CLSIDFromString","WStr",iid,"Ptr",b,"Int"))
        ComCall(0,p,"Ptr",b,"Ptr*",&q)
        if !q
            throw Error("Null Composition interface " iid)
        return q
    }
    static V2(x,y) {
        b := Buffer(8,0), NumPut("Float",x,"Float",y,b)
        return NumGet(b,0,"Int64")
    }
    static V3(x,y,z) {
        b := Buffer(12,0), NumPut("Float",x,"Float",y,"Float",z,b)
        return b
    }
}
class CompositionBackdrop {
    static Create(settings,front,toolbarBackdrop := 0,isPanel := false) {
        if AcrylicLegacyRequested()
            return AcrylicBackdrop.Create(settings,front)
        if isPanel
            return (toolbarBackdrop is CompositionBackdrop) ? CompositionPanelBackdrop(toolbarBackdrop,front) : 0
        ; Reuse the legacy factory's preference/accessibility checks. Its
        ; constructor does not allocate any HWND or apply any material.
        if !AcrylicBackdrop.Create(settings,front)
            return 0
        return CompositionBackdrop(settings,front)
    }
    static UsesSharedTint(backdrop) {
        return IsObject(backdrop) && (backdrop is CompositionBackdrop || backdrop is CompositionPanelBackdrop) && !backdrop.failed
    }
    __New(settings,front) {
        this.settings := settings, this.foreground := front
        this.failed := false, this.disposed := false, this.gui := 0, this.hwnd := 0
        this.target := 0, this.refs := [], this.bar := 0, this.panel := 0
        this.regionKey := "", this.visible := false
        this.lastError := "", this.backend := "Composition"
        this.traceEnabled := false
        for arg in A_Args
            if arg="--composition-trace"
                this.traceEnabled := true
        ; Fixed physical monitor envelope: no resize or reposition when a
        ; portal is switched or closed. Actual HWND region is only the union.
        monitor := settings.ActiveMonitor()
        MonitorGet(monitor,&l,&t,&r,&b)
        this.envelope := {x:l,y:t,w:r-l,h:b-t}
    }
    Keep(p) {
        if !p
            throw Error("Null Composition interface")
        this.refs.Push(p)
        return p
    }
    QI(p,iid) => this.Keep(this.runtime.QI(p,iid))
    Out(p,slot,args*) {
        out := 0, args.Push("Ptr*",&out)
        ComCall(slot,p,args*)
        return this.Keep(out)
    }
    Init() {
        this.runtime := CompositionRuntime.Get(), e := this.envelope
        ; Enabled, no activation, no redirection bitmap. Do NOT disable this
        ; window or rely on WS_EX_TRANSPARENT/HTTRANSPARENT for other processes.
        this.gui := Gui("-Caption -Border +ToolWindow +E0x08200000 -DPIScale","DesktopPortals — Composition backdrop")
        this.gui.Show(Format("Hide x{} y{} w{} h{}",e.x,e.y,e.w,e.h))
        this.hwnd := this.gui.Hwnd
        ; Explicit outer geometry, independent of AHK's client-area sizing.
        if !DllCall("User32\SetWindowPos","Ptr",this.hwnd,"Ptr",0,"Int",e.x,"Int",e.y,"Int",e.w,"Int",e.h,"UInt",0x214,"Int")
            throw OSError()
        bounds := AcrylicBackdrop.WindowBounds(this.hwnd)
        if !bounds || bounds.x!=e.x || bounds.y!=e.y || bounds.w!=e.w || bounds.h!=e.h
            throw Error("Composition HWND bounds do not match monitor envelope")
        DesktopLayer.backdrops[this.hwnd] := true
        this.runtime.Check(AcrylicBackdrop.Attribute(this.hwnd,17,1))
        this.runtime.Check(AcrylicBackdrop.Attribute(this.hwnd,2,1)) ; no NC rendering/shadow
        this.runtime.Check(AcrylicBackdrop.Attribute(this.hwnd,33,1)) ; no DWM corners
        this.runtime.Check(AcrylicBackdrop.Attribute(this.hwnd,34,0xFFFFFFFE)) ; no DWM border
        AcrylicBackdrop.Attribute(this.hwnd,3,1)
        rawTarget := this.Out(this.runtime.interop,3,"Ptr",this.hwnd,"Int",1)
        this.target := this.QI(rawTarget,"{A1BEA8BA-D726-4663-8129-6B5E7927FFA6}")
        root := this.Out(this.runtime.comp,9)
        rootVisual := this.QI(root,"{117E202D-A859-4C89-873B-C2AA566788E3}")
        ComCall(36,rootVisual,"Int64",CompositionRuntime.V2(e.w,e.h))
        ComCall(7,this.target,"Ptr",rootVisual)
        container := this.QI(root,"{02F6BC74-ED20-4773-AFE6-D49B4A93DB32}")
        this.children := this.Out(container,6)
        host := this.Out(this.runtime.comp3,6)
        this.brush := this.QI(host,"{AB0D7608-30C0-40E9-B568-B60A6BD1FB46}")
        ; One host sprite and one continuous tint sprite, both clipped by the
        ; exact same union HRGN. The two foregrounds supply input/text/icons,
        ; not the visible material tint. This matches the lab's separation.
        this.AddMaterialSprite(this.brush)
        rgb := Integer("0x" this.settings.Palette().bg)
        ; Windows.UI.Color ABI: A,R,G,B in memory (lab-validated slot 8).
        color := 255 | (((rgb>>16)&255)<<8) | (((rgb>>8)&255)<<16) | ((rgb&255)<<24)
        rawTint := this.Out(this.runtime.comp,8,"UInt",color)
        tintBrush := this.QI(rawTint,"{AB0D7608-30C0-40E9-B568-B60A6BD1FB46}")
        tintVisual := this.AddMaterialSprite(tintBrush)
        effective := ContrastPolicy.MaterialOpacity(this.settings.theme,this.settings.opacity,ContrastPolicy.TintProfile(),this.settings.acrylicTint)
        ComCall(23,tintVisual,"Float",effective/100.0)
        this.Trace("initialized " e.w "x" e.h " shadow=off requested=" this.settings.opacity " effectiveTint=" Round(effective,2) " rgb=" Format("{:06X}",rgb))
    }
    AddMaterialSprite(brush) {
        e := this.envelope
        sprite := this.Out(this.runtime.comp,22)
        visual := this.QI(sprite,"{117E202D-A859-4C89-873B-C2AA566788E3}")
        brushSlot := this.QI(sprite,"{08E05581-1AD1-4F97-9757-402D76E4233B}")
        ComCall(7,brushSlot,"Ptr",brush)
        ComCall(36,visual,"Int64",CompositionRuntime.V2(e.w,e.h))
        ComCall(9,this.children,"Ptr",visual)
        return visual
    }
    static IsShown(hwnd) {
        return hwnd && DllCall("User32\IsWindowVisible","Ptr",hwnd,"Int") && !DllCall("User32\IsIconic","Ptr",hwnd,"Int")
    }
    static Piece(front,x,y,w,h,n,sourceY,settings,snapped,join) {
        n := Max(1,Min(h,n)), sourceY := Max(0,Min(h-n,sourceY))
        c := AcrylicBackdrop.Corners(settings,w,h,snapped,join)
        return {front:front,x:x,y:y,w:w,h:h,n:n,sourceY:sourceY,c:c}
    }
    static PieceKey(p) {
        if !p
            return "-"
        c := p.c
        return p.x ":" p.y ":" p.w ":" p.h ":" p.n ":" p.sourceY ":" c.tl ":" c.tr ":" c.bl ":" c.br
    }
    static CornerInset(y,h,top,bottom) {
        r := y<top ? top : y>=h-bottom ? bottom : 0
        if !r
            return 0
        dy := y<top ? r-y-.5 : y-(h-r)+.5
        return Max(0,Ceil(r-Sqrt(Max(0,r*r-dy*dy))-.5))
    }
    static RowInsets(p,row) {
        y := row+p.sourceY, c := p.c
        return [this.CornerInset(y,p.h,c.tl,c.bl),this.CornerInset(y,p.h,c.tr,c.br)]
    }
    static ShapeRegion(p) {
        ; Exact pixel-center geometry from the validated lab. Consecutive
        ; identical scanlines are batched into one rectangle; no bitmap work.
        region := DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",0,"Int",0,"Ptr")
        if !region
            throw OSError()
        try {
            row := 0
            while row<p.n {
                inset := this.RowInsets(p,row), end := row+1
                ; Jump across the long flat middle in one step.
                middleStart := Max(p.c.tl,p.c.tr)-p.sourceY
                middleEnd := p.h-Max(p.c.bl,p.c.br)-p.sourceY
                if row>=middleStart && row<middleEnd
                    end := Min(p.n,middleEnd)
                else {
                    while end<p.n {
                        next := this.RowInsets(p,end)
                        if next[1]!=inset[1] || next[2]!=inset[2]
                            break
                        if end>=middleStart && end<middleEnd
                            end := Min(p.n,middleEnd)
                        else
                            end++
                    }
                }
                if p.w>inset[1]+inset[2] {
                    band := DllCall("Gdi32\CreateRectRgn","Int",inset[1],"Int",row,"Int",p.w-inset[2],"Int",end,"Ptr")
                    if !band
                        throw OSError()
                    try {
                        if !DllCall("Gdi32\CombineRgn","Ptr",region,"Ptr",region,"Ptr",band,"Int",2,"Int")
                            throw OSError()
                    } finally DllCall("Gdi32\DeleteObject","Ptr",band)
                }
                row := end
            }
            result := region, region := 0
            return result
        } finally {
            if region
                DllCall("Gdi32\DeleteObject","Ptr",region)
        }
    }
    static UnionRegion(envelope,pieces) {
        region := DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",0,"Int",0,"Ptr")
        if !region
            throw OSError()
        try {
            for p in pieces {
                if !p
                    continue
                if p.x<envelope.x || p.y<envelope.y || p.x+p.w>envelope.x+envelope.w || p.y+p.n>envelope.y+envelope.h
                    throw Error("Foreground extends outside Composition monitor envelope")
                piece := CompositionBackdrop.ShapeRegion(p)
                try {
                    if !DllCall("Gdi32\OffsetRgn","Ptr",piece,"Int",p.x-envelope.x,"Int",p.y-envelope.y,"Int")
                        throw OSError()
                    if !DllCall("Gdi32\CombineRgn","Ptr",region,"Ptr",region,"Ptr",piece,"Int",2,"Int")
                        throw OSError()
                } finally DllCall("Gdi32\DeleteObject","Ptr",piece)
            }
            result := region, region := 0
            return result
        } finally {
            if region
                DllCall("Gdi32\DeleteObject","Ptr",region)
        }
    }
    Sync(x,y,w,h,n,sourceY,snapped,join,joinedTo := 0) {
        if this.failed || this.disposed
            return
        if !CompositionBackdrop.IsShown(this.foreground) {
            this.Hide()
            return
        }
        this.bar := CompositionBackdrop.Piece(this.foreground,x,y,w,h,n,sourceY,this.settings,snapped,join)
        this.Update()
    }
    SyncPanel(front,x,y,w,h,n,sourceY,snapped,join) {
        if this.failed || this.disposed
            return
        if !CompositionBackdrop.IsShown(front) {
            this.HidePanel(front)
            return
        }
        this.panel := CompositionBackdrop.Piece(front,x,y,w,h,n,sourceY,this.settings,snapped,join)
        this.Update()
    }
    HidePanel(front) {
        if this.panel && this.panel.front=front {
            this.panel := 0
            this.Update()
        }
    }
    Update() {
        if this.failed || this.disposed
            return
        previous := A_IsCritical
        Critical("On")
        try {
            if !this.bar || !CompositionBackdrop.IsShown(this.foreground) {
                this.Hide()
                return
            }
            p := this.panel
            if p && !CompositionBackdrop.IsShown(p.front) {
                this.panel := 0
                p := 0
            }
            frontTop := DesktopLayer.Topmost(this.foreground)
            ; DesktopLayer.Place sets the foreground band first. Never put
            ; the shared backdrop over an unrelated app or over a foreground.
            if p && DesktopLayer.Topmost(p.front)!=frontTop
                p := 0
            if !this.hwnd
                this.Init()
            key := CompositionBackdrop.PieceKey(this.bar) "|" CompositionBackdrop.PieceKey(p)
            if key!=this.regionKey {
                regionStart := A_TickCount
                region := CompositionBackdrop.UnionRegion(this.envelope,[this.bar,p])
                if !DllCall("User32\SetWindowRgn","Ptr",this.hwnd,"Ptr",region,"Int",1,"Int") {
                    DllCall("Gdi32\DeleteObject","Ptr",region)
                    throw OSError()
                }
                this.regionKey := key
                if this.traceEnabled
                    this.Trace("region " key " ms=" (A_TickCount-regionStart))
            }
            hwnd := this.hwnd, anchor := this.foreground
            if p
                anchor := AcrylicBackdrop.LowerAnchor(anchor,p.front)
            if DesktopLayer.Topmost(hwnd)!=frontTop && !DesktopLayer.SetZ(hwnd,frontTop?-1:-2)
                throw OSError()
            if !CompositionBackdrop.IsShown(hwnd) || DllCall("User32\GetWindow","Ptr",hwnd,"UInt",3,"Ptr")!=anchor {
                ; NOSIZE | NOMOVE | NOACTIVATE | SHOWWINDOW | NOOWNERZORDER
                if !DllCall("User32\SetWindowPos","Ptr",hwnd,"Ptr",anchor,"Int",0,"Int",0,"Int",0,"Int",0,"UInt",0x253,"Int")
                    throw OSError()
            }
            this.visible := true
        } catch as err {
            this.failed := true, this.lastError := err.Message
            this.Trace("fallback to translucent foreground: " err.Message " (line " err.Line ")")
            this.ReleaseSurface()
            ; Never automatically revive a shadow-bearing legacy helper.
            try TrayTip("Composition unavailable. Using ordinary transparency. See README for Legacy recovery.","DesktopPortals")
        } finally Critical(previous)
    }
    Hide() {
        if this.hwnd
            DllCall("User32\ShowWindow","Ptr",this.hwnd,"Int",0)
        this.visible := false, this.bar := 0
    }
    CheckVisibility() {
        if !CompositionBackdrop.IsShown(this.foreground)
            this.Hide()
        else if this.panel && !CompositionBackdrop.IsShown(this.panel.front)
            this.HidePanel(this.panel.front)
    }
    Trace(msg) {
        try OutputDebug("DesktopPortals Composition: " msg)
        if this.traceEnabled
            try FileAppend(FormatTime(,"yyyy-MM-dd HH:mm:ss") " " msg "`n", A_Temp "\DesktopPortals-0.2.73-composition.log","UTF-8")
    }
    ReleaseSurface() {
        if this.target
            try ComCall(7,this.target,"Ptr",0)
        if this.hwnd && DesktopLayer.backdrops.Has(this.hwnd)
            DesktopLayer.backdrops.Delete(this.hwnd)
        if this.gui
            try this.gui.Destroy()
        while this.refs.Length
            try ObjRelease(this.refs.Pop())
        this.target := 0, this.gui := 0, this.hwnd := 0
        this.regionKey := "", this.visible := false
    }
    Dispose() {
        if this.disposed
            return
        this.disposed := true
        this.bar := 0, this.panel := 0
        this.ReleaseSurface()
    }
}
class CompositionPanelBackdrop {
    __New(owner,front) {
        this.owner := owner, this.foreground := front
    }
    failed {
        get => this.owner.failed || this.owner.disposed
    }
    Sync(x,y,w,h,n,sourceY,snapped,join,joinedTo := 0) {
        this.owner.SyncPanel(this.foreground,x,y,w,h,n,sourceY,snapped,join)
    }
    Hide() => this.owner.HidePanel(this.foreground)
    CheckVisibility() {
        if !CompositionBackdrop.IsShown(this.foreground)
            this.Hide()
    }
    Dispose() => this.Hide()
}
