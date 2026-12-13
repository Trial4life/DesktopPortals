class CategoriesPage {
    static Build(view,s,gui) {
        L := SettingsDialogLayout
        L.Section(gui,0,16,480,228,"Category order")
        ; LBS_NOINTEGRALHEIGHT prevents Windows rounding the list to a whole
        ; number of rows. Its bottom edge matches the final action button.
        view.list := gui.AddListBox(L.At(1,14,38,300,110,"+0x100"),view.order)
        view.list.OnEvent("DoubleClick",(*)=>view.RenameSelected())
        gui.AddButton(L.At(1,326,38,138,26), "Move up").OnEvent("Click",(*)=>view.Move(-1))
        gui.AddButton(L.At(1,326,66,138,26), "Move down").OnEvent("Click",(*)=>view.Move(1))
        gui.AddButton(L.At(1,326,94,138,26), "Alphabetical").OnEvent("Click",(*)=>view.ResetOrder())
        view.deletePortalButton := gui.AddButton(L.At(1,326,122,138,26), "Delete portal…")
        view.deletePortalButton.OnEvent("Click",(*)=>view.DeleteSelected())
        gui.AddText(L.At(1,220,160,244,20,"c707070"), "F2 / double-click to rename")
        view.lock := gui.AddCheckbox(L.At(1,14,160,195,20), "Lock toolbar order")
        view.lock.Value := s.locked
        gui.AddButton(L.At(1,14,204,138,28), "Create portal…").OnEvent("Click",(*)=>view.CreateCategory())
        gui.AddButton(L.At(1,166,204,138,28), "Rename portal…").OnEvent("Click",(*)=>view.RenameSelected())

    }
}
