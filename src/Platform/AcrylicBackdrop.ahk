; Experimental DWM backdrop behind (never on) the existing layered renderer.
; All calls affect our own non-interactive window only. No global hooks, timers,
; capture of other windows, or changes to the text/foreground drawing pipeline.
class AcrylicBackdrop {
    ; Scoped to the helper HWNDs, never the interactive foreground windows.
    static activeWindows := Map()
    static ncHandler := 0
    static KeepActive(wParam,lParam,msg,hwnd) {
        if this.activeWindows.Has(hwnd)
            return DllCall("User32\DefWindowProcW","Ptr",hwnd,"UInt",msg,"Ptr",1,"Ptr",-1,"Ptr")
    }
    static RegisterActive(hwnd) {
        if !this.ncHandler {
            this.ncHandler := ObjBindMethod(this,"KeepActive")
            OnMessage(0x86,this.ncHandler)
        }
        this.activeWindows[hwnd] := true
    }
    static UnregisterActive(hwnd) {
        if this.activeWindows.Has(hwnd)
            this.activeWindows.Delete(hwnd)
        if !this.activeWindows.Count && this.ncHandler {
            OnMessage(0x86,this.ncHandler,0)
            this.ncHandler := 0
        }
    }
    static HoverOverlay(bg) {
        ; Compatibility entry point; material and geometry are unchanged.
        return ContrastPolicy.ListHoverOverlay(bg)
    }
    static NativeCorner(settings) {
        if !settings.rounded || !settings.radius
            return 1 ; DWMWCP_DONOTROUND
        return settings.radius<=4 ? 3 : 2 ; ROUNDSMALL / ROUND
    }
    static Create(settings, foreground) {
        if !settings.HasOwnProp("acrylic") || !settings.acrylic || settings.opacity>=100
            return 0
        for arg in A_Args
            if arg="--no-acrylic"
                return 0
        ; Respect the OS accessibility/transparency preference, if present.
        try {
            if !RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","EnableTransparency",1)
                return 0
            highContrast := Buffer(16,0) ; HIGHCONTRASTW on x64
            NumPut("UInt",highContrast.Size,highContrast)
            if DllCall("User32\SystemParametersInfoW","UInt",0x42,"UInt",highContrast.Size,"Ptr",highContrast,"UInt",0,"Int") && (NumGet(highContrast,4,"UInt")&1)
                return 0
        }
        return AcrylicBackdrop(settings,foreground)
    }
    __New(settings,foreground) {
        this.settings := settings, this.foreground := foreground
        this.gui := 0, this.hwnd := 0, this.failed := false, this.lastError := ""
        this.frameKey := "", this.regionKey := "", this.materialReady := false
        this.lastActive := 0, this.fullMaterial := false
        this.backend := AcrylicBackdrop.SelectBackend(A_Args)
        this.joinEnabled := AcrylicBackdrop.OverlapEnabled(A_Args)
        this.legacyInit := false
        for arg in A_Args
            if arg="--acrylic-legacy-init"
                this.legacyInit := true
    }
    static OverlapEnabled(args) {
        enabled := true ; Preserve the 0.2.52 geometry.
        for arg in args {
            if arg="--acrylic-overlap"
                enabled := true
            else if arg="--acrylic-no-join"
                enabled := false
        }
        return enabled
    }
    static NeedsMaterial(ready,legacy,shown,full,wasFull) {
        return !ready || (legacy && (!shown || (full && !wasFull)))
    }
    static InitialFrame(frame,h,n,join,joinedTo) {
        ; Only the hidden initialization uses the full height. The displayed
        ; frame and insertion anchor remain exactly those of 0.2.52.
        fullY := joinedTo && join && join.edge="bottom" ? frame.y-(h-n) : frame.y
        return {x:frame.x,y:fullY,w:frame.w,h:frame.h+h-n}
    }
    static SelectBackend(args) {
        backend := "DWM"
        for arg in args {
            if arg="--acrylic-accent"
                backend := "Accent"
            else if arg="--acrylic-dwm"
                backend := "DWM"
        }
        return backend
    }
    static Attribute(hwnd,id,value) {
        b := Buffer(4,0)
        NumPut("UInt",value,b)
        return DllCall("Dwmapi\DwmSetWindowAttribute","Ptr",hwnd,"UInt",id,"Ptr",b,"UInt",4,"Int")
    }
    Init(x,y,w,n) {
        ; Create at the actual size, not a 1px window at (0,0). DWM may
        ; classify the initial tiny surface differently from a popup menu.
        this.gui := Gui("-Caption -Border +ToolWindow +Disabled +E0x08000020 -DPIScale","DesktopPortals — Acrylic backdrop")
        this.gui.BackColor := "000000"
        this.hwnd := this.gui.Hwnd
        DesktopLayer.backdrops[this.hwnd] := true
        this.gui.Show(Format("Hide x{} y{} w{} h{}",x,y,w,n))
        hwnd := this.hwnd
        AcrylicBackdrop.Attribute(hwnd,2,(this.settings.HasOwnProp("acrylicShadow") && !this.settings.acrylicShadow)?1:2) ; NC rendering policy / shadow
        AcrylicBackdrop.Attribute(hwnd,3,1) ; disable native transitions
        AcrylicBackdrop.Attribute(hwnd,20,this.settings.theme="Dark"?1:0)
        AcrylicBackdrop.Attribute(hwnd,34,0xFFFFFFFE) ; no system border
        if this.backend="DWM" {
            ; A window region disables DWM's own rounding. Do not combine
            ; SetWindowRgn with the system material. The foreground still
            ; draws its exact custom radius and joined corners.
            AcrylicBackdrop.Attribute(hwnd,33,AcrylicBackdrop.NativeCorner(this.settings))
            AcrylicBackdrop.RegisterActive(hwnd)
        } else
            AcrylicBackdrop.Attribute(hwnd,33,1)
    }
    ApplyMaterial() {
        hwnd := this.hwnd
        margins := Buffer(16,0)
        NumPut("Int",-1,"Int",-1,"Int",-1,"Int",-1,margins)
        if DllCall("Dwmapi\DwmExtendFrameIntoClientArea","Ptr",hwnd,"Ptr",margins,"Int")!=0
            throw Error("DWM rejected the extended client frame.")
        if this.backend="Accent" {
            ; Opt-in experiment: unlike 0.2.41, retain enabled NC rendering
            ; and the full extended client frame. No native rounding and no
            ; accent border flags. Blur, clipping and shadows need visual testing.
            policy := Buffer(16,0), data := Buffer(24,0)
            tint := this.settings.theme="Dark" ? 0x20000000 : 0x20FFFFFF
            NumPut("Int",4,"Int",2,"UInt",tint,"Int",0,policy)
            NumPut("Int",19,data,0), NumPut("Ptr",policy.Ptr,data,8), NumPut("UPtr",policy.Size,data,16)
            if !DllCall("User32\SetWindowCompositionAttribute","Ptr",hwnd,"Ptr",data,"Int")
                throw Error("Windows rejected the experimental accent backdrop.")
        } else {
            AcrylicBackdrop.Attribute(hwnd,33,AcrylicBackdrop.NativeCorner(this.settings))
            if AcrylicBackdrop.Attribute(hwnd,38,3)!=0
                throw Error("Desktop Acrylic requires a supported Windows 11 DWM (22H2 or newer).")
            if this.settings.HasOwnProp("acrylicShadow") && !this.settings.acrylicShadow
                AcrylicBackdrop.Attribute(hwnd,2,1)
        }
        this.materialReady := true
    }
    RefreshActive(force := false) {
        if this.backend!="DWM" || (!force && A_TickCount-this.lastActive<250)
            return
        ; Mark the non-client area active without activating the helper or
        ; moving focus. DefWindowProc avoids the AHK GUI's default handling.
        DllCall("User32\DefWindowProcW","Ptr",this.hwnd,"UInt",0x86,"Ptr",1,"Ptr",-1,"Ptr")
        if force && this.settings.HasOwnProp("acrylicShadow") && !this.settings.acrylicShadow
            AcrylicBackdrop.Attribute(this.hwnd,2,1)
        this.lastActive := A_TickCount
    }
    static Corners(settings,w,h,snapped,join,radiusOverride := -1) {
        radius := settings.rounded ? Round(settings.radius*A_ScreenDPI/96) : 0
        if radiusOverride>=0 && settings.rounded
            radius := radiusOverride
        r := Max(0,Min(radius,Floor((Min(w,h)-1)/2)))
        tl := snapped?0:r, tr := snapped?0:r, bl := r, br := r
        if join {
            if join.edge="top" {
                if join.start<r
                    tl := 0
                if join.end>w-r
                    tr := 0
            } else {
                if join.start<r
                    bl := 0
                if join.end>w-r
                    br := 0
            }
        }
        return {r:r,tl:tl,tr:tr,bl:bl,br:br}
    }
    static BuildRegion(w,h,n,sourceY,c) {
        ; Match the *full* foreground silhouette, then crop the region exactly
        ; like UpdateLayeredWindow. A square join remains square during slides.
        r := c.r
        region := r>0 ? DllCall("Gdi32\CreateRoundRectRgn","Int",0,"Int",0,"Int",w,"Int",h,"Int",2*r,"Int",2*r,"Ptr")
            : DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",w,"Int",h,"Ptr")
        if !region
            throw OSError()
        try {
            for corner in [[c.tl,0,0,r,r],[c.tr,w-r,0,w,r],[c.bl,0,h-r,r,h],[c.br,w-r,h-r,w,h]] {
                if corner[1] || !r
                    continue
                square := DllCall("Gdi32\CreateRectRgn","Int",corner[2],"Int",corner[3],"Int",corner[4],"Int",corner[5],"Ptr")
                if !square
                    throw OSError()
                try {
                    if !DllCall("Gdi32\CombineRgn","Ptr",region,"Ptr",region,"Ptr",square,"Int",2,"Int")
                        throw OSError()
                } finally DllCall("Gdi32\DeleteObject","Ptr",square)
            }
            if !DllCall("Gdi32\OffsetRgn","Ptr",region,"Int",0,"Int",-sourceY,"Int")
                throw OSError()
            crop := DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",w,"Int",n,"Ptr")
            if !crop
                throw OSError()
            try {
                if !DllCall("Gdi32\CombineRgn","Ptr",region,"Ptr",region,"Ptr",crop,"Int",1,"Int")
                    throw OSError()
            } finally DllCall("Gdi32\DeleteObject","Ptr",crop)
            return region
        } catch as err {
            DllCall("Gdi32\DeleteObject","Ptr",region)
            throw err
        }
    }
    ; Extend only the material helper under a fully covered, adjacent toolbar.
    ; Native DWM rounds every corner. Moving the joined edge into the toolbar
    ; puts its rounded corners away from the visible seam without a window
    ; region (which may disable the working native material).
    static JoinedFrame(settings,scale,x,y,w,n,join,bar) {
        f := {x:x,y:y,w:w,h:n,overlap:0}
        if !join || !bar || !settings.rounded || !settings.radius
            return f
        if join.start>0 || join.end<w || x<bar.x || x+w>bar.x+bar.w
            return f
        if join.edge="top" {
            if y!=bar.y+bar.h
                return f
        } else if join.edge="bottom" {
            if y+n!=bar.y
                return f
        } else
            return f
        native := Ceil((settings.radius<=4?4:8)*scale)
        ; Leave the opposite edge of the toolbar untouched. 2 DIP of extra
        ; overlap cover fractional DPI rounding at the seam.
        depth := Min(native+Ceil(2*scale),bar.h-native)
        if depth<native
            return f
        f.overlap := depth, f.h += depth
        if join.edge="top"
            f.y -= depth
        return f
    }
    static WindowBounds(hwnd) {
        rect := Buffer(16,0)
        if !DllCall("User32\GetWindowRect","Ptr",hwnd,"Ptr",rect,"Int")
            return 0
        x := NumGet(rect,0,"Int"), y := NumGet(rect,4,"Int")
        return {x:x,y:y,w:NumGet(rect,8,"Int")-x,h:NumGet(rect,12,"Int")-y}
    }
    static Topmost(hwnd) {
        return (DllCall("User32\GetWindowLongPtrW","Ptr",hwnd,"Int",-20,"Ptr")&8)!=0
    }
    ; Choose the lower of the two owned windows as insertion anchor. Never
    ; place the helper above its interactive foreground or above the bar's
    ; material. Application.Place re-establishes the shared desktop band.
    static LowerAnchor(front,bar) {
        hwnd := front
        Loop 2048 {
            hwnd := DllCall("User32\GetWindow","Ptr",hwnd,"UInt",2,"Ptr")
            if !hwnd
                break
            if hwnd=bar
                return bar
        }
        return front
    }
    Sync(x,y,w,h,n,sourceY,snapped,join,joinedTo := 0,radiusOverride := -1) {
        if this.failed
            return
        previous := A_IsCritical
        Critical("On")
        try {
            front := this.foreground
            if !DllCall("User32\IsWindowVisible","Ptr",front,"Int") || DllCall("User32\IsIconic","Ptr",front,"Int") {
                this.Hide()
                return
            }
            frame := {x:x,y:y,w:w,h:n,overlap:0}, anchor := front
            frontTop := AcrylicBackdrop.Topmost(front)
            if this.backend="DWM" && this.joinEnabled && joinedTo && joinedTo.backend="DWM"
                && !joinedTo.failed && joinedTo.materialReady && joinedTo.hwnd {
                bar := joinedTo.hwnd
                if DllCall("User32\IsWindowVisible","Ptr",bar,"Int") && AcrylicBackdrop.Topmost(bar)=frontTop {
                    dpi := DllCall("User32\GetDpiForWindow","Ptr",front,"UInt")
                    frame := AcrylicBackdrop.JoinedFrame(this.settings,(dpi?dpi:A_ScreenDPI)/96,x,y,w,n,join,AcrylicBackdrop.WindowBounds(bar))
                    if frame.overlap
                        anchor := AcrylicBackdrop.LowerAnchor(front,bar)
                }
            }
            newHelper := !this.hwnd
            if newHelper {
                if this.backend="DWM" && !this.legacyInit {
                    initial := AcrylicBackdrop.InitialFrame(frame,h,n,join,joinedTo)
                    this.Init(initial.x,initial.y,initial.w,initial.h)
                    try {
                        this.ApplyMaterial()
                        this.RefreshActive(true)
                    } catch {
                        ; Retain the proven visible-window path if DWM rejects
                        ; hidden initialization on a particular Windows build.
                        this.materialReady := false, this.legacyInit := true
                    }
                } else
                    this.Init(frame.x,frame.y,frame.w,frame.h)
            }
            hwnd := this.hwnd
            c := AcrylicBackdrop.Corners(this.settings,w,h,snapped,join,radiusOverride)
            regionKey := w ":" h ":" n ":" sourceY ":" c.tl ":" c.tr ":" c.bl ":" c.br
            if this.backend="Accent" && regionKey!=this.regionKey {
                ; Accent experiment only: always use the cropped region.
                region := AcrylicBackdrop.BuildRegion(w,h,n,sourceY,c)
                ; SetWindowRgn owns the HRGN on success, never free it then.
                if !DllCall("User32\SetWindowRgn","Ptr",hwnd,"Ptr",region,"Int",1,"Int") {
                    if region
                        DllCall("Gdi32\DeleteObject","Ptr",region)
                    throw OSError()
                }
                this.regionKey := regionKey
            }
            backTop := AcrylicBackdrop.Topmost(hwnd)
            if frontTop!=backTop && !DesktopLayer.SetZ(hwnd,frontTop?-1:-2)
                throw OSError()
            frameKey := frame.x ":" frame.y ":" frame.w ":" frame.h
            shown := DllCall("User32\IsWindowVisible","Ptr",hwnd,"Int")
            paired := DllCall("User32\GetWindow","Ptr",hwnd,"UInt",3,"Ptr")=anchor ; GW_HWNDPREV
            if !shown || !paired || frameKey!=this.frameKey {
                ; SHOWWINDOW | NOACTIVATE | NOOWNERZORDER. In a joined
                ; frame, keep the extension underneath the toolbar material.
                if !DllCall("User32\SetWindowPos","Ptr",hwnd,"Ptr",anchor,"Int",frame.x,"Int",frame.y,"Int",frame.w,"Int",frame.h,"UInt",(newHelper || !this.materialReady ? 0x270 : 0x250),"Int")
                    throw OSError()
                this.frameKey := frameKey
            }
            ; A prepared DWM helper retains its material across show/hide and
            ; slide completion. Legacy/Accent paths keep the post-show retry.
            full := n=h
            apply := AcrylicBackdrop.NeedsMaterial(this.materialReady,this.legacyInit || this.backend!="DWM",shown,full,this.fullMaterial)
            if apply
                this.ApplyMaterial()
            this.fullMaterial := full
            this.RefreshActive(apply || !paired || frontTop!=backTop)
        } catch as err {
            ; An unavailable/failed backdrop must never stop the launcher.
            this.failed := true, this.lastError := err.Message
            try OutputDebug("DesktopPortals Acrylic fallback: " err.Message)
            this.Dispose()
        } finally Critical(previous)
    }
    Hide() {
        if this.hwnd {
            DllCall("User32\ShowWindow","Ptr",this.hwnd,"Int",0)
            this.frameKey := "", this.fullMaterial := false
        }
    }
    CheckVisibility() {
        if this.hwnd && (!DllCall("User32\IsWindowVisible","Ptr",this.foreground,"Int") || DllCall("User32\IsIconic","Ptr",this.foreground,"Int"))
            this.Hide()
    }
    Dispose() {
        if this.hwnd
            AcrylicBackdrop.UnregisterActive(this.hwnd)
        if this.hwnd && DesktopLayer.backdrops.Has(this.hwnd)
            DesktopLayer.backdrops.Delete(this.hwnd)
        if this.gui
            try this.gui.Destroy()
        this.gui := 0, this.hwnd := 0
        this.frameKey := "", this.regionKey := "", this.materialReady := false
        this.fullMaterial := false, this.lastActive := 0
    }
}
