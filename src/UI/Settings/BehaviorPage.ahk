class BehaviorPage {
    static Build(view,s,gui) {
        L := SettingsDialogLayout
        L.Section(gui,0,16,480,158,"Portals animation")
        gui.AddText(L.At(1,14,42,220,20), "Hover delay (ms)")
        view.hover := gui.AddEdit(L.At(1,244,38,100,24,"Number"),s.hoverMs)
        gui.AddText(L.At(1,14,72,220,20), "Close delay (ms)")
        view.closeField := gui.AddEdit(L.At(1,244,68,100,24,"Number"),s.closeMs)
        gui.AddText(L.At(1,14,102,220,20), "Animation duration (0–600 ms)")
        view.animationMs := gui.AddEdit(L.At(1,244,98,100,24,"Number"),s.animationMs)
        gui.AddText(L.At(1,14,125,450,18), "0 = instant; higher values slow down the slide.")

        view.animatePortalClosing := gui.AddCheckbox(L.At(1,14,148,450,20), "Animate portal closing")
        view.animatePortalClosing.Value := s.animatePortalClosing

        view.hideGroup := L.Section(gui,0,186,480,132,"Hide toolbar")
        view.hideAfterLaunch := gui.AddCheckbox(L.At(1,14,208,450,20), "Hide toolbar after launching an item")
        view.hideAfterLaunch.Value := s.hideAfterLaunch
        view.autoHideToolbar := gui.AddCheckbox(L.At(1,14,234,450,20), "Automatically hide toolbar when idle")
        view.autoHideToolbar.Value := s.autoHideToolbar
        view.autoHideLabel := gui.AddText(L.At(1,34,266,200,20), "Hide after (ms, 100–300000)")
        view.autoHideMs := gui.AddEdit(L.At(1,244,262,100,24,"Number"),s.autoHideMs)

        L.Section(gui,0,328,480,100,"Reveal hidden toolbar")
        view.revealMethodLabel := gui.AddText(L.At(1,14,354,130,20), "Reveal method")
        view.revealMethods := ["Shortcut","Hover","ClickLeft","ClickRight","ClickArea"]
        view.revealMethodField := gui.AddDropDownList(L.At(1,152,350,312,0),["Hotkey only","Hover","Left click — top-left corner","Left click — top-right corner","Left click — reveal area"])
        for i, method in view.revealMethods
            if method=s.revealMethod
                view.revealMethodField.Choose(i)
        view.revealScopeLabel := gui.AddText(L.At(1,14,392,130,20), "Reveal area")
        view.revealScopeField := gui.AddDropDownList(L.At(1,152,388,312,0),["Full top edge of screen","Toolbar width only"])
        view.revealScopeField.Choose(s.revealScope="ToolbarWidth"?2:1)
        view.floatingHint := gui.AddText(L.At(1,14,460,450,36,"c707070"), "Floating toolbar: automatic hiding and mouse reveal are paused. Use the show / hide hotkey.")
        view.autoHideToolbar.OnEvent("Click",(*)=>view.UpdateAutoHideFields())
        view.revealMethodField.OnEvent("Change",(*)=>view.UpdateRevealFields())

    }
}
