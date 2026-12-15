class AppearancePage {
    static Build(view,s,gui) {
        L := SettingsDialogLayout
        L.Section(gui,0,16,480,158,"Theme and colors")
        gui.AddText(L.At(1,14,46,170,20), "Theme")
        view.theme := gui.AddDropDownList(L.At(1,192,42,150,0),["Dark","Light"])
        view.theme.Choose(s.theme="Dark"?1:2)
        gui.AddText(L.At(1,14,87,170,20), "Custom color (RGB)")
        view.color := gui.AddEdit(L.At(1,192,83,98,24,"Limit7"),s.color)
        view.theme.OnEvent("Change",(*)=>view.ChangeTheme())
        gui.AddButton(L.At(1,300,82,88,26), "Choose…").OnEvent("Click",(*)=>view.PickColor())
        gui.AddButton(L.At(1,398,82,66,26), "Reset").OnEvent("Click",(*)=>view.ResetColorField(view.color))
        view.opacityLabel := gui.AddText(L.At(1,14,128,170,20), "Panel opacity")
        view.opacity := gui.AddSlider(L.At(1,192,124,272,26,"Range0-100 AltSubmit"),s.opacity)

        L.Section(gui,0,186,480,164,"Icons and text")
        gui.AddText(L.At(1,14,212,170,20), "Icon size (grid, px)")
        view.iconSize := gui.AddDropDownList(L.At(1,192,208,105,0),["24","32","48","64"])
        choice := 3
        for i,n in [24,32,48,64]
            if n=s.iconSize
                choice := i
        view.iconSize.Choose(choice)
        view.labels := gui.AddCheckbox(L.At(1,14,242,450,20), "Show shortcut names (grid)")
        view.labels.Value := s.showLabels
        gui.AddText(L.At(1,14,274,170,20), "Text color (RGB / Auto)")
        view.textColor := gui.AddEdit(L.At(1,192,270,98,24,"Limit7"),s.textColor)
        view.textColorButton := gui.AddButton(L.At(1,300,269,88,26), "Choose…")
        view.textColorButton.OnEvent("Click",(*)=>view.PickColor(view.textColor,true))
        gui.AddButton(L.At(1,398,269,66,26), "Auto").OnEvent("Click",(*)=>view.ResetColorField(view.textColor))
        gui.AddText(L.At(1,14,314,170,20), "Auto contrast backdrop")
        view.backdropHint := gui.AddDropDownList(L.At(1,192,310,180,0),["Dark","Light","Conservative"])
        view.backdropHint.Choose(s.backdropHint="Dark"?1:s.backdropHint="Light"?2:3)

        L.Section(gui,0,362,480,158,"Borders and header")
        view.border := gui.AddCheckbox(L.At(1,14,384,190,20), "Show window border")
        view.border.Value := s.border
        view.rounded := gui.AddCheckbox(L.At(1,212,384,200,20), "Rounded corners")
        view.rounded.Value := s.rounded
        view.radiusLabel := gui.AddText(L.At(1,14,418,170,20), "Corner radius")
        view.radius := gui.AddSlider(L.At(1,192,414,272,26,"Range0-20 AltSubmit"),s.radius)
        view.headerHeightLabel := gui.AddText(L.At(1,14,452,170,20), "Header height")
        view.headerHeight := gui.AddSlider(L.At(1,192,448,272,26,"Range24-64 AltSubmit"),s.headerHeight)
        view.separators := gui.AddCheckbox(L.At(1,14,486,450,20), "Show separators between portals")
        view.separators.Value := s.separators
        L.Section(gui,0,532,480,148,"Backdrop material")
        view.acrylic := gui.AddCheckbox(L.At(1,14,568,450,20), "Desktop Acrylic (experimental)")
        view.acrylic.Value := s.acrylic
        view.acrylicShadow := gui.AddCheckbox(L.At(1,14,596,450,20), "Show Acrylic drop shadow (Legacy only)")
        view.acrylicShadow.Value := s.acrylicShadow
        ; Preserve the old saved preference for explicit Legacy recovery only.
        view.acrylicShadow.Visible := AcrylicLegacyRequested()
        view.tintLabel := gui.AddText(L.At(1,14,608,170,20), "Base tint")
        view.tint := gui.AddSlider(L.At(1,192,604,196,26,"Range0-100 AltSubmit"),38)
        view.tintReset := gui.AddButton(L.At(1,398,603,66,26), "Reset")
        view.SetTintDraft(s.acrylicTint)
        for control in [view.tintLabel,view.tint,view.tintReset]
            control.Visible := !AcrylicLegacyRequested()
        view.blurLabel := gui.AddText(L.At(1,14,646,170,20), "Blur strength")
        view.blur := gui.AddSlider(L.At(1,192,642,196,26,"Range0-50 AltSubmit"),s.acrylicBlur)
        view.blurReset := gui.AddButton(L.At(1,398,641,66,26), "Reset")
        for control in [view.blurLabel,view.blur,view.blurReset]
            control.Visible := !AcrylicLegacyRequested()
        view.blur.OnEvent("Change",(*)=>view.UpdateBackdropFields())
        view.blurReset.OnEvent("Click",(*)=>view.ResetBlur())
        view.tint.OnEvent("Change",(*)=>view.ChangeTint())
        view.tintReset.OnEvent("Click",(*)=>view.ResetTint())
        view.acrylic.OnEvent("Click",(*)=>(view.UpdateBackdropFields(),view.UpdateColorHints()))
        view.color.OnEvent("Change",(*)=>view.UpdateColorHints())
        view.textColor.OnEvent("Change",(*)=>view.UpdateColorHints())
        view.backdropHint.OnEvent("Change",(*)=>view.UpdateColorHints())
        view.UpdateSliderLabels()
        for slider in [view.opacity,view.radius,view.headerHeight]
            slider.OnEvent("Change",(*)=>view.UpdateSliderLabels())
        view.UpdateRoundedFields()
        view.rounded.OnEvent("Click",(*)=>view.UpdateRoundedFields())
    }
}
