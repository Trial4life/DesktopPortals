class SettingsDialogLayout {
    static SidebarWidth := 200
    static ContentWidth := 512
    static FooterHeight := 56
    static HeaderTop := 16
    static HeaderHeight := 54
    static MinHeight := 400
    static HeightFraction := 880/1080
    static ViewportTop := 82
    static VerticalChrome := 138
    static At(column,x,y,w,h,options := "") {
        return Format("x{} y{} w{}",16+x,y,w) (h?" h" h:"") (options!=""?" " options:"")
    }
    ; Native group boxes occupy the entire group rectangle, even though
    ; their controls are siblings. With WS_CLIPCHILDREN this can prevent
    ; background erasure in a scrolling viewport. Draw only the perimeter
    ; and a separate caption, never a full overlapping child window.
    static Section(gui,x,y,w,h,title) {
        captionW := Min(w-24,Max(45,Ceil(StrLen(title)*7)+8))
        x += 16
        color := "BackgroundD2D2D2"
        gui.AddText(Format("x{} y{} w6 h1 {}",x+1,y+8,color),"")
        gui.AddText(Format("x{} y{} w{} h1 {}",x+8+captionW,y+8,w-9-captionW,color),"")
        gui.AddText(Format("x{} y{} w1 h{} {}",x,y+8,h-9,color),"")
        gui.AddText(Format("x{} y{} w1 h{} {}",x+w-1,y+8,h-9,color),"")
        gui.AddText(Format("x{} y{} w{} h1 {}",x,y+h-1,w,color),"")
        return gui.AddText(Format("x{} y{} w{} h18",x+8,y,captionW),title)
    }
    static PrimaryArea() {
        return this.MonitorArea(MonitorGetPrimary())
    }
    static MonitorArea(index) {
        MonitorGet(index,&left,&top,&right,&bottom)
        MonitorGetWorkArea(index,&wl,&wt,&wr,&wb)
        return {left:wl,top:wt,right:wr,bottom:wb,screenHeight:bottom-top}
    }
    static TrayArea() {
        ; The notification area belongs to the main Explorer taskbar.
        ; Resolve its actual monitor rather than assuming it is primary.
        taskbar := DllCall("User32\FindWindowW","Str","Shell_TrayWnd","Ptr",0,"Ptr")
        if taskbar {
            tray := DllCall("User32\FindWindowExW","Ptr",taskbar,"Ptr",0,"Str","TrayNotifyWnd","Ptr",0,"Ptr")
            area := this.WindowArea(tray ? tray : taskbar)
            if area
                return area
        }
        return this.PrimaryArea()
    }
    static WindowArea(hwnd) {
        monitor := DllCall("User32\MonitorFromWindow","Ptr",hwnd,"UInt",2,"Ptr")
        info := Buffer(40,0)
        NumPut("UInt",40,info,0)
        if !monitor || !DllCall("User32\GetMonitorInfoW","Ptr",monitor,"Ptr",info,"Int")
            return 0
        return {left:NumGet(info,20,"Int"),top:NumGet(info,24,"Int"),right:NumGet(info,28,"Int"),bottom:NumGet(info,32,"Int"),screenHeight:NumGet(info,16,"Int")-NumGet(info,8,"Int")}
    }
    static ScrollbarWidth(scale := 1) {
        ; Reserve the native vertical bar even on pages that do not need it.
        ; The additional logical pixel covers fractional DPI rounding.
        pixels := DllCall("User32\GetSystemMetrics","Int",2,"Int")
        return Max(16,Ceil(pixels/scale)+1)
    }
    static ViewportWidth(scale := 1) {
        return this.ContentWidth+this.ScrollbarWidth(scale)
    }
    static ClientWidth(scale := 1) {
        return this.SidebarWidth+this.ViewportWidth(scale)
    }
    static MaxOuterHeight(area,scale,frameH := 0,maxPageHeight := 696) {
        ah := area.bottom-area.top
        screenH := area.HasOwnProp("screenHeight") ? area.screenHeight : ah
        contentCap := Round((maxPageHeight+this.VerticalChrome)*scale)+frameH
        return Min(ah,contentCap,Max(Round(this.MinHeight*scale)+frameH,Round(screenH*this.HeightFraction)))
    }
    static InitialRect(area,scale,outerW := 0,frameH := 0,maxPageHeight := 696) {
        aw := area.right-area.left, ah := area.bottom-area.top
        w := outerW ? outerW : Round(this.ClientWidth(scale)*scale)+Round(16*scale)
        ; The percentage is of the full physical screen, not the work area.
        ; Clamp to the work area so an unusually large taskbar cannot clip it.
        h := this.MaxOuterHeight(area,scale,frameH,maxPageHeight)
        return {x:area.left+Max(0,(aw-w)//2),y:area.top+Max(0,(ah-h)//2),w:w,h:h}
    }
    static Outer(hwnd) {
        rect := Buffer(16,0)
        if !DllCall("User32\GetWindowRect","Ptr",hwnd,"Ptr",rect,"Int")
            throw OSError()
        return {w:NumGet(rect,8,"Int")-NumGet(rect,0,"Int"),h:NumGet(rect,12,"Int")-NumGet(rect,4,"Int")}
    }
    static Client(hwnd) {
        rect := Buffer(16,0)
        DllCall("User32\GetClientRect","Ptr",hwnd,"Ptr",rect)
        return {w:NumGet(rect,8,"Int"),h:NumGet(rect,12,"Int")}
    }
    static Place(hwnd,x,y,w,h,noCopy := false) {
        if !DllCall("User32\SetWindowPos","Ptr",hwnd,"Ptr",0,"Int",x,"Int",y,"Int",w,"Int",h,"UInt",noCopy?0x314:0x214,"Int")
            throw OSError()
    }
}
