; Shell of the settings dialog. SettingsView owns all validation and persistence.
class SettingsWindow {
    __New(view,area := 0) {
        this.view := view, this.gui := view.gui, this.active := 0, this.fixedWindowWidth := 0, this.frameHeight := 0, this.maxWindowHeight := 0, this.ready := false
        this.area := area ? area : SettingsDialogLayout.PrimaryArea()
        ; Use the same native dialog background as the validated content pages.
        this.disposed := false, this.sidebar := 0, this.scroll := 0
        try {
            this.sidebar := SettingsSidebar(this.gui,ObjBindMethod(this,"Select"))
            this.gui.SetFont("s18 w600","Segoe UI")
            this.title := this.gui.AddText("x216 y15 w490 h36","Appearance")
            this.gui.SetFont("s9 w400","Segoe UI")
            this.subtitle := this.gui.AddText("x216 y53 w490 h24 c606770","")
            this.descriptions := ["Customize colors, icons, borders and materials.","Organize your portal categories and their order.","Choose where the toolbar appears and how portals expand.","Control animations, automatic hiding and reveal behavior.","Configure keyboard shortcuts and hold-to-reveal.","Manage backups, defaults and Windows startup."]
            view.versionLabel := this.gui.AddText("x18 y350 w320 h28 +0x200 c707070","DesktopPortals v" AppInfo.Version)
            view.saveButton := this.gui.AddButton("x470 y350 w108 h30 Default","Save")
            view.saveButton.OnEvent("Click",ObjBindMethod(view,"Save"))
            view.cancelButton := this.gui.AddButton("x590 y350 w108 h30","Cancel")
            view.cancelButton.OnEvent("Click",(*)=>view.Close())
            this.scroll := SettingsScrollHost(this.gui)
            s := view.app.settings
            this.scroll.AddPage(696,(g)=>AppearancePage.Build(view,s,g))
            this.scroll.AddPage(256,(g)=>CategoriesPage.Build(view,s,g))
            this.scroll.AddPage(490,(g)=>LayoutPage.Build(view,s,g))
            this.scroll.AddPage(486,(g)=>BehaviorPage.Build(view,s,g))
            this.scroll.AddPage(240,(g)=>HotkeysPage.Build(view,s,g))
            this.scroll.AddPage(686,(g)=>ConfigurationPage.Build(view,g))
            for p in this.scroll.pages
                p.gui.OnEvent("Escape",(*)=>view.Close())
            view.UpdateAutoHideFields(), view.UpdateRevealFields()
            this.sizeFn := ObjBindMethod(this,"OnSize")
            this.minMaxFn := ObjBindMethod(this,"OnGetMinMaxInfo")
            this.gui.OnEvent("Size",this.sizeFn)
            OnMessage(0x24,this.minMaxFn)
            this.Select(1)
        } catch as err {
            this.Dispose()
            throw err
        }
    }
    Select(index) {
        if index<1 || index>this.sidebar.names.Length
            return
        this.active := index
        this.sidebar.Select(index)
        this.title.Text := this.sidebar.names[index]
        this.subtitle.Text := this.descriptions[index]
        this.scroll.Select(index)
    }
    Show() {
        L := SettingsDialogLayout, s := A_ScreenDPI/96
        ; Measure a real native client, not an estimated outer width. The
        ; page has 16 DIP margins on both sides, plus a scrollbar gutter.
        this.gui.Show("Hide w" L.ClientWidth(s) " h" L.MinHeight)
        outer := L.Outer(this.gui.Hwnd), client := L.Client(this.gui.Hwnd)
        this.fixedWindowWidth := outer.w, this.frameHeight := outer.h-client.h
        maxPageHeight := 0
        for p in this.scroll.pages
            maxPageHeight := Max(maxPageHeight,p.height)
        rect := L.InitialRect(this.area,s,outer.w,this.frameHeight,maxPageHeight)
        this.maxWindowHeight := rect.h
        L.Place(this.gui.Hwnd,rect.x,rect.y,rect.w,rect.h,true)
        size := L.Client(this.gui.Hwnd)
        this.ready := true
        this.Relayout(Round(size.w/s),Round(size.h/s))
        this.gui.Show()
        DllCall("User32\InvalidateRect","Ptr",this.gui.Hwnd,"Ptr",0,"Int",1)
    }
    OnGetMinMaxInfo(wParam,lParam,msg,hwnd) {
        if this.disposed || hwnd!=this.gui.Hwnd || !this.fixedWindowWidth || !this.maxWindowHeight || !lParam
            return
        NumPut("Int",this.fixedWindowWidth,lParam,24)
        NumPut("Int",Min(this.maxWindowHeight,Round(SettingsDialogLayout.MinHeight*A_ScreenDPI/96)+this.frameHeight),lParam,28)
        NumPut("Int",this.fixedWindowWidth,lParam,32)
        NumPut("Int",this.maxWindowHeight,lParam,36)
    }
    OnSize(gui,minMax,w,h) {
        if !this.disposed && this.ready && minMax!=-1
            this.Relayout(w,h)
    }
    Relayout(w,h) {
        L := SettingsDialogLayout, left := L.SidebarWidth
        this.title.Move(left+16,15,L.ContentWidth-32)
        this.subtitle.Move(left+16,53,L.ContentWidth-32)
        this.view.versionLabel.Move(18,h-42)
        this.view.saveButton.Move(w-244,h-44)
        this.view.cancelButton.Move(w-124,h-44)
        this.scroll.Resize(left,L.ViewportTop,L.ViewportWidth(A_ScreenDPI/96),Max(1,h-L.VerticalChrome))
        DllCall("User32\InvalidateRect","Ptr",this.gui.Hwnd,"Ptr",0,"Int",1)
    }
    Dispose() {
        if this.disposed
            return
        this.disposed := true, this.ready := false
        if this.HasOwnProp("sizeFn")
            this.gui.OnEvent("Size",this.sizeFn,0)
        if this.HasOwnProp("minMaxFn")
            OnMessage(0x24,this.minMaxFn,0)
        if this.sidebar
            this.sidebar.Dispose()
        if this.scroll
            this.scroll.Dispose()
    }
}
