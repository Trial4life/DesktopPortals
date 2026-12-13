class DesktopLayer {
    ; Backdrop helper windows are not desktop anchors.
    static backdrops := Map()
    static Place(windows, overlay := false) {
        if overlay {
            for hwnd in windows
                this.SetZ(hwnd, -1) ; HWND_TOPMOST
            return
        }
        ; Show Desktop may raise the shell's desktop into the topmost band.
        ; Follow that band only in shell context; never activate the launcher.
        fg := DllCall("User32\GetForegroundWindow","Ptr")
        shellContext := this.DesktopContext(fg)
        target := this.FindAnchor(windows,shellContext)
        this.ApplyAnchor(windows,target)
        ; Explorer can expose a different WorkerW/Progman from the icon host.
        ; Repair only when that actual desktop window is above our toolbar.
        if shellContext {
            covered := this.CoveringDesktop(windows[1])
            if covered {
                repair := this.AnchorFor(windows,covered,true)
                if repair.found {
                    this.ApplyAnchor(windows,repair)
                    target := repair
                }
            }
        }
        this.Trace(windows[1],fg,target)
    }
    static ApplyAnchor(windows,target) {
        for hwnd in windows {
            top := this.Topmost(hwnd)
            if target.topmost && !top
                this.SetZ(hwnd,-1) ; enter the raised desktop's band
            else if !target.topmost && top
                this.SetZ(hwnd,-2) ; HWND_NOTOPMOST
        }
        for hwnd in windows
            this.SetZ(hwnd,target.after)
    }
    static Topmost(hwnd) {
        return (DllCall("User32\GetWindowLongPtrW","Ptr",hwnd,"Int",-20,"Ptr")&8)!=0
    }
    static SetZ(hwnd, after) {
        ; NOSIZE | NOMOVE | NOACTIVATE | NOOWNERZORDER
        return DllCall("User32\SetWindowPos", "Ptr", hwnd, "Ptr", after,
            "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x213, "Int")
    }
    static ClassName(hwnd) {
        name := Buffer(512,0)
        return hwnd && DllCall("User32\GetClassNameW","Ptr",hwnd,"Ptr",name,"Int",256,"Int") ? StrGet(name,"UTF-16") : ""
    }
    static IsExcluded(hwnd,ours) {
        if this.backdrops.Has(hwnd)
            return true
        for h in ours
            if h=hwnd
                return true
        return false
    }
    static ChooseAnchor(previousNormal,previousTop,desktopTop,allowTop) {
        ; A non-topmost insertion cannot cross a topmost desktop. Only when
        ; the shell is foreground, use its own band, preserving higher windows.
        if desktopTop {
            if allowTop
                return {after:previousTop ? previousTop : -1,topmost:true,found:true}
            ; A raised desktop above all normal windows is not a valid
            ; non-topmost anchor. Keep below applications until shell demotes.
            return {after:1,topmost:false,found:true}
        }
        return {after:previousNormal,topmost:false,found:true}
    }
    static FindAnchor(ours,allowTop := false) {
        return this.ScanAnchor(ours,0,allowTop)
    }
    static AnchorFor(ours,desktop,allowTop) {
        return this.ScanAnchor(ours,desktop,allowTop)
    }
    static ScanAnchor(ours,desktop,allowTop) {
        previousNormal := 0, previousTop := 0
        hwnd := DllCall("User32\GetTopWindow", "Ptr", 0, "Ptr")
        Loop 2048 {
            if !hwnd
                break
            if !this.IsExcluded(hwnd,ours) && DllCall("User32\IsWindowVisible", "Ptr", hwnd, "Int") {
                top := this.Topmost(hwnd)
                cls := this.ClassName(hwnd)
                if (desktop ? hwnd=desktop : ((cls="Progman" || cls="WorkerW") && DllCall("User32\FindWindowExW","Ptr",hwnd,"Ptr",0,"Str","SHELLDLL_DefView","Ptr",0,"Ptr")))
                    return this.ChooseAnchor(previousNormal,previousTop,top,allowTop)
                if top
                    previousTop := hwnd
                else
                    previousNormal := hwnd
            }
            hwnd := DllCall("User32\GetWindow", "Ptr", hwnd, "UInt", 2, "Ptr")
        }
        return {after:1,topmost:false,found:false}
    }
    static CoveringDesktop(hwnd) {
        if !DllCall("User32\IsWindowVisible","Ptr",hwnd,"Int") || DllCall("User32\IsIconic","Ptr",hwnd,"Int")
            return 0
        rect := Buffer(16,0), point := Buffer(8,0)
        if !DllCall("User32\GetWindowRect","Ptr",hwnd,"Ptr",rect,"Int")
            return 0
        x := (NumGet(rect,0,"Int")+NumGet(rect,8,"Int"))//2
        y := (NumGet(rect,4,"Int")+NumGet(rect,12,"Int"))//2
        NumPut("Int",x,"Int",y,point)
        hit := DllCall("User32\WindowFromPoint","Int64",NumGet(point,0,"Int64"),"Ptr")
        if !this.IsDesktopWindow(hit)
            return 0
        root := DllCall("User32\GetAncestor","Ptr",hit,"UInt",2,"Ptr")
        ; Distinguish real occlusion from transparent pixels in our renderer.
        ; A desktop behind our window is not a reason to raise it.
        next := root
        Loop 2048 {
            if !next
                break
            if next=hwnd
                return root
            next := DllCall("User32\GetWindow","Ptr",next,"UInt",2,"Ptr")
        }
        return 0
    }
    static DesktopContext(fg) {
        return !fg || this.IsDesktopWindow(fg) || RegExMatch(this.ClassName(fg),"^(Shell_TrayWnd|Shell_SecondaryTrayWnd)$")!=0
    }
    static Trace(hwnd,fg,target) {
        ; Opt-in, local and no window titles or user data. Log only changes.
        static enabled := false, checked := false, last := ""
        if !checked {
            checked := true
            for arg in A_Args
                if arg="--desktop-layer-trace"
                    enabled := true
        }
        if !enabled
            return
        cloak := Buffer(4,0)
        hr := DllCall("Dwmapi\DwmGetWindowAttribute","Ptr",hwnd,"UInt",14,"Ptr",cloak,"UInt",4,"Int")
        state := "fg=" this.ClassName(fg) " target=" target.after " found=" target.found " requestedTop=" target.topmost
            . " actualTop=" this.Topmost(hwnd) " iconic=" DllCall("User32\IsIconic","Ptr",hwnd,"Int")
            . " visible=" DllCall("User32\IsWindowVisible","Ptr",hwnd,"Int") " cloak=" (hr=0?NumGet(cloak,0,"UInt"):-1)
            . " desktopCover=" this.CoveringDesktop(hwnd)
        if state!=last {
            last := state
            try FileAppend(FormatTime(,"yyyy-MM-dd HH:mm:ss") " " state "`n", A_Temp "\DesktopPortals-0.2.70-desktop.log","UTF-8")
        }
    }
    static Round(hwnd) {
        pref := Buffer(4, 0)
        NumPut("Int", 2, pref)
        try DllCall("Dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 33, "Ptr", pref, "UInt", 4, "Int")
    }
    static DesktopForeground() {
        hwnd := DllCall("User32\GetForegroundWindow", "Ptr")
        if !hwnd
            return true
        return this.IsDesktopWindow(hwnd)
    }
    static IsDesktopWindow(hwnd) {
        if !hwnd
            return false
        root := DllCall("User32\GetAncestor","Ptr",hwnd,"UInt",2,"Ptr")
        return RegExMatch(this.ClassName(root?root:hwnd), "^(Progman|WorkerW)$") != 0
    }
}
