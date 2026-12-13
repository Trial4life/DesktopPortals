class HotkeysPage {
    static Build(view,s,gui) {
        L := SettingsDialogLayout
        L.Section(gui,0,16,480,208,"Hotkeys")
        gui.AddText(L.At(1,14,42,210,20), "Overlay hotkey")
        view.overlay := gui.AddEdit(L.At(1,238,38,226,24),s.overlayKey)
        gui.AddText(L.At(1,14,72,210,20), "Show / hide toolbar hotkey")
        view.visibilityKeyField := gui.AddEdit(L.At(1,238,68,226,24),s.visibilityKey)
        gui.AddText(L.At(1,14,102,210,20), "Settings hotkey")
        view.settings := gui.AddEdit(L.At(1,238,98,226,24),s.settingsKey)
        view.holdRevealLabel := gui.AddText(L.At(1,14,132,210,20), "Hold-to-reveal key")
        view.holdRevealField := gui.AddEdit(L.At(1,238,128,226,24,"Limit32"),s.holdRevealKey)
        view.holdRevealField.OnEvent("Change",(*)=>view.UpdateRevealFields())
        view.hotkeyHelp := gui.AddText(L.At(1,14,160,450,58), "Empty = disabled.   ^ Ctrl   ! Alt   + Shift   # Win`nWin shortcuts may override Windows. # alone replaces Start.`nHold-to-reveal: single key (e.g. LWin, RCtrl, F8).")

    }
}
