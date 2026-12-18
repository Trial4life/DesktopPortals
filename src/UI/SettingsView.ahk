class SettingsView {
    __New(app,area := 0) {
        this.app := app, s := app.settings
        this.order := app.names.Clone(), this.custom := s.order.Length>0
        this.gui := Gui("+Resize -MaximizeBox +0x02000000", "DesktopPortals — Settings")
        this.gui.SetFont("s9", "Segoe UI")
        this.shell := 0
        try {
            this.shell := SettingsWindow(this,area)
            this.renameKeyFn := ObjBindMethod(this,"OnRenameKey")
            this.renameTimerFn := ObjBindMethod(this,"RenameSelected")
            OnMessage(0x100,this.renameKeyFn)
            this.gui.OnEvent("Close",(*)=>this.Close())
            this.gui.OnEvent("Escape",(*)=>this.Close())
            this.shell.Show()
            this.monitorTimerFn := ObjBindMethod(this,"RefreshNumberChoices")
            SetTimer(this.monitorTimerFn,2000)
        } catch as err {
            this.Close()
            throw err
        }
    }
    CreateCategory() {
        this.gui.Opt("+OwnDialogs")
        this.app.CreatePortal()
        for name in this.app.names {
            found := false
            for existing in this.order
                if existing=name {
                    found := true
                    break
                }
            if !found
                this.order.Push(name)
        }
        if !this.custom
            this.order := PortalRepository.Alphabetical(this.order)
        this.UpdateList(0)
    }
    ExportPortals() {
        this.gui.Opt("+OwnDialogs")
        try {
            path := FileSelect("S",A_MyDocuments "\DesktopPortals-portals.zip","Export Portals","ZIP files (*.zip)")
            if path=""
                return
            if !RegExMatch(path,"i)\.zip$")
                path .= ".zip"
            if FileExist(path) && MsgBox("Replace this backup?`n`n" path,"DesktopPortals — Export Portals","YesNo Icon! Default2")!="Yes"
                return
            report := PortalArchive.Export(this.app.repo.root,path)
            MsgBox("Exported " report.files " shortcut(s) and " report.assets " image asset(s) in " report.folders " folder(s).`nSkipped " report.skipped " unsupported file(s).`n`nTargets are not included; shortcuts may not work on another PC.","DesktopPortals — Export Portals","Iconi")
        } catch as err {
            MsgBox(err.Message,"DesktopPortals — Export Portals","Icon!")
        }
    }
    ImportPortals() {
        this.gui.Opt("+OwnDialogs")
        try {
            path := FileSelect(3,A_MyDocuments,"Import Portals","ZIP files (*.zip)")
            if path=""
                return
            archive := PortalArchive.Read(path)
            count := 0
            for entry in archive.entries
                if entry.rel!="" && !entry.meta
                    count++
            if MsgBox("Import " count " folder/file entries?`n`nExisting files will be skipped, never overwritten. Saved local custom order takes priority; imported order is added after it. Only import archives you trust. Shortcuts may not work on another PC.`n`nThis operation takes effect immediately (Cancel will not undo it).","DesktopPortals — Import Portals","YesNo Icon! Default2")!="Yes"
                return
            report := PortalArchive.Merge(this.app.repo.root,archive)
            this.app.Refresh()
            ; Archive metadata is already merged. Reflect it in the draft so
            ; pressing Save cannot restore the obsolete pre-import order.
            this.custom := this.app.settings.order.Length>0
            this.order := this.app.names.Clone()
            this.UpdateList(0)
            MsgBox("Imported " report.files " shortcut(s) and " report.assets " image asset(s), created " report.folders " folder(s), skipped " report.skipped " existing file(s).","DesktopPortals — Import Portals","Iconi")
        } catch as err {
            MsgBox(err.Message,"DesktopPortals — Import Portals","Icon!")
        }
    }
    ResetSettings() {
        this.gui.Opt("+OwnDialogs")
        if MsgBox("Restore all default settings, including turning off Start with Windows?`n`nPortal folders and files will not be changed. Save to apply, or Cancel to discard.","DesktopPortals — Reset settings","YesNo Icon! Default2")!="Yes"
            return
        this.LoadDraft(SettingsStore.Defaults())
        this.startWithWindows.Value := 0
    }
    ExportSettings() {
        this.gui.Opt("+OwnDialogs")
        try {
            cfg := this.CollectDraft()
            draft := SettingsStore.Defaults()
            for key, value in cfg.OwnProps()
                draft.%key% := value
            path := FileSelect("S",A_MyDocuments "\DesktopPortals-settings.ini","Export DesktopPortals settings","INI files (*.ini)")
            if path=""
                return
            if !RegExMatch(path,"i)\.ini$")
                path .= ".ini"
            ; Do not allow this command to bypass Save/Cancel for the active INI.
            if StrCompare(path,this.app.settings.path,false)=0
                throw Error("Choose a backup file other than the active config\settings.ini.")
            if FileExist(path) && MsgBox("Replace this backup file?`n`n" path,"DesktopPortals — Export settings","YesNo Icon! Default2")!="Yes"
                return
            draft.Export(path)
            MsgBox("Settings exported to:`n" path,"DesktopPortals","Iconi")
        } catch as err {
            MsgBox(err.Message,"DesktopPortals — Export settings","Icon!")
        }
    }
    ImportSettings() {
        this.gui.Opt("+OwnDialogs")
        try {
            path := FileSelect(3,A_MyDocuments,"Import DesktopPortals settings","INI files (*.ini)")
            if path=""
                return
            draft := SettingsStore.Import(path)
            if MsgBox("Replace the settings currently shown in this window?`n`nPortal folders and startup registration will not be changed. Save to apply, or Cancel to discard.","DesktopPortals — Import settings","YesNo Icon! Default2")!="Yes"
                return
            this.LoadDraft(draft)
        } catch as err {
            MsgBox(err.Message,"DesktopPortals — Import settings","Icon!")
        }
    }
    LoadMonitorChoices(s) {
        this.SetMonitorMode(s.monitorByNumber)
        this.ShowMonitorChoices(MonitorIdentity.Capture(true),s.monitorIndex,s.monitorId)
    }
    SetMonitorMode(byNumber) {
        if byNumber
            this.monitorByNumber.Value := 1
        else
            this.monitorPhysical.Value := 1
    }
    ShowMonitorChoices(snapshot,index,id) {
        this.monitorSnapshot := snapshot
        model := MonitorIdentity.Choices(snapshot,index,id,this.monitorByNumber.Value)
        this.monitorChoices := model.choices
        this.monitorField.Delete()
        this.monitorField.Add(model.labels)
        ; Widen only the popup, not the fixed-width Settings layout.
        try this.FitMonitorDropdown(model.labels)
        this.monitorField.Choose(model.selected)
        this.monitorField.Enabled := model.choices.Length>1
    }
    ChangeMonitorMode() {
        choice := this.monitorChoices[this.monitorField.Value]
        try {
            snapshot := MonitorIdentity.Capture(true)
            ; Switching to physical mode binds the currently selected ordinal,
            ; not an old physical identity or the temporary primary fallback.
            id := this.monitorByNumber.Value ? "" : MonitorIdentity.BindLegacy(snapshot,choice.index)
            this.ShowMonitorChoices(snapshot,choice.index,id)
        } catch as err {
            this.SetMonitorMode(!this.monitorByNumber.Value)
            MsgBox(err.Message,"DesktopPortals — Settings","Icon!")
        }
    }
    RefreshNumberChoices() {
        if !this.monitorByNumber.Value || !this.monitorField.Value
            return
        ; Do not reset the native popup while the user is choosing an item.
        if DllCall("User32\SendMessageW","Ptr",this.monitorField.Hwnd,"UInt",0x157,"Ptr",0,"Ptr",0,"Ptr")
            return
        try {
            snapshot := MonitorIdentity.Capture()
            if snapshot.signature!=this.monitorSnapshot.signature {
                index := this.monitorChoices[this.monitorField.Value].index
                this.ShowMonitorChoices(MonitorIdentity.Capture(true),index,"")
            }
        }
    }
    FitMonitorDropdown(labels) {
        hwnd := this.monitorField.Hwnd
        dc := DllCall("User32\GetDC","Ptr",hwnd,"Ptr")
        if !dc
            return
        old := 0
        try {
            font := DllCall("User32\SendMessageW","Ptr",hwnd,"UInt",0x31,"Ptr",0,"Ptr",0,"Ptr") ; WM_GETFONT
            if font
                old := DllCall("Gdi32\SelectObject","Ptr",dc,"Ptr",font,"Ptr")
            size := Buffer(8,0), width := 0
            for label in labels {
                if DllCall("Gdi32\GetTextExtentPoint32W","Ptr",dc,"WStr",label,"Int",StrLen(label),"Ptr",size,"Int")
                    width := Max(width,NumGet(size,0,"Int"))
            }
            dpi := DllCall("User32\GetDpiForWindow","Ptr",hwnd,"UInt")
            scale := (dpi ? dpi : 96)/96
            MonitorGetWorkArea(MonitorGetPrimary(),&l,&t,&r,&b)
            ; CB_SETDROPPEDWIDTH: minimum popup width in physical pixels.
            DllCall("User32\SendMessageW","Ptr",hwnd,"UInt",0x160,"Ptr",Min(r-l,Max(SettingsDialogLayout.Outer(hwnd).w,width+Round(36*scale))),"Ptr",0,"Ptr")
        } finally {
            if old && old!=-1
                DllCall("Gdi32\SelectObject","Ptr",dc,"Ptr",old,"Ptr")
            DllCall("User32\ReleaseDC","Ptr",hwnd,"Ptr",dc,"Int")
        }
    }
    CollectMonitorChoice() {
        return MonitorIdentity.Collect(this.monitorChoices[this.monitorField.Value],this.monitorSnapshot,MonitorIdentity.Capture(),this.monitorByNumber.Value)
    }
    LoadDraft(s) {
        ; Update controls only, not the live store or Windows startup shortcut.
        this.theme.Choose(s.theme="Dark"?1:2)
        this.color.Value := s.color
        this.opacity.Value := s.opacity, this.acrylic.Value := s.acrylic, this.acrylicShadow.Value := s.acrylicShadow
        this.SetTintDraft(s.acrylicTint)
        this.blur.Value := s.acrylicBlur
        this.iconSize.Choose(2)
        for i,n in [24,32,48,64]
            if n=s.iconSize
                this.iconSize.Choose(i)
        this.labels.Value := s.showLabels
        this.textColor.Value := s.textColor
        this.backdropHint.Choose(s.backdropHint="Dark"?1:s.backdropHint="Light"?2:3)
        this.border.Value := s.border, this.rounded.Value := s.rounded
        this.radius.Value := s.radius, this.headerHeight.Value := s.headerHeight
        this.separators.Value := s.separators
        ; Use only current portal names. Preserve saved relative order, append
        ; unmatched local categories alphabetically, never create folders.
        names := PortalRepository.Alphabetical(this.app.names)
        actual := Map(), seen := Map()
        actual.CaseSense := "Off", seen.CaseSense := "Off"
        for name in names
            actual[name] := name
        this.order := [], this.custom := s.order.Length>0
        for name in s.order {
            if actual.Has(name) && !seen.Has(name) {
                this.order.Push(actual[name])
                seen[name] := true
            }
        }
        for name in names
            if !seen.Has(name)
                this.order.Push(name)
        this.UpdateList(0)
        this.lock.Value := s.locked, this.snap.Value := s.snap
        this.LoadMonitorChoices(s)
        this.alignment.Choose(s.alignment="Left"?1:s.alignment="Right"?3:2)
        this.offsetX.Value := s.offsetX, this.offsetY.Value := s.offsetY
        this.layoutMode.Choose(s.layoutMode="Vertical"?1:2)
        this.itemViewField.Choose(s.itemView="List"?2:1)
        this.verticalColumns.Value := s.verticalColumns, this.columns.Value := s.columns
        this.verticalRows.Value := s.verticalRows
        this.gridWidthSlider.Value := (s.gridCellWidth-80)//4
        this.listWidthSlider.Value := (s.listWidth-128)//8
        this.listHeightSlider.Value := s.listRows
        this.listRowHeightSlider.Value := SettingsStore.ListIconIndex(s.listIconSize)
        this.hover.Value := s.hoverMs, this.closeField.Value := s.closeMs
        this.animationMs.Value := s.animationMs
        this.animatePortalClosing.Value := s.animatePortalClosing
        this.overlay.Value := s.overlayKey, this.visibilityKeyField.Value := s.visibilityKey
        this.settings.Value := s.settingsKey
        this.holdRevealField.Value := s.holdRevealKey
        this.hideAfterLaunch.Value := s.hideAfterLaunch
        this.autoHideToolbar.Value := s.autoHideToolbar, this.autoHideMs.Value := s.autoHideMs
        this.revealMethodField.Choose(2)
        for i, method in this.revealMethods
            if method=s.revealMethod
                this.revealMethodField.Choose(i)
        this.revealScopeField.Choose(s.revealScope="ToolbarWidth"?2:1)
        this.UpdateSliderLabels(), this.UpdateRoundedFields(), this.UpdatePositionFields()
        this.UpdateLayoutFields(), this.UpdateAutoHideFields(), this.UpdateRevealFields()
    }
    UpdateSliderLabels() {
        this.opacityLabel.Text := "Panel opacity (" this.opacity.Value "%)"
        this.radiusLabel.Text := "Corner radius (" this.radius.Value " px)"
        this.headerHeightLabel.Text := "Header height (" this.headerHeight.Value " px)"
        this.UpdateBackdropFields()
        this.UpdateColorHints()
    }
    UpdateBackdropFields() {
        legacy := AcrylicLegacyRequested(), profile := ContrastPolicy.TintProfile()
        this.acrylicShadow.Enabled := legacy && this.acrylic.Value && this.opacity.Value<100
        enabled := !legacy && !profile && this.acrylic.Value && this.opacity.Value<100
        this.tint.Enabled := enabled, this.tintReset.Enabled := enabled
        this.SetLabelAvailable(this.tintLabel,enabled)
        this.tintLabel.Text := profile ? "Base tint (override)" : "Base tint (" this.tint.Value "%)"
        blurEnabled := CompositionBackdrop.GaussianRequestedByArgs() && this.acrylic.Value && this.opacity.Value<100
        this.blur.Enabled := blurEnabled, this.blurReset.Enabled := blurEnabled
        this.SetLabelAvailable(this.blurLabel,blurEnabled)
        this.blurLabel.Text := "Blur strength (" this.blur.Value " px)"
    }
    ResetBlur() {
        this.blur.Value := 20
        this.UpdateBackdropFields()
    }
    SetTintDraft(value) {
        value := ContrastPolicy.NormalizeBaseTint(value)
        this.tintAutomatic := value=-1
        this.tint.Value := ContrastPolicy.MaterialBaseTint(this.theme.Text,false,value)
    }
    TintDraftValue() => this.tintAutomatic ? -1 : this.tint.Value
    ChangeTint() {
        this.tintAutomatic := false
        this.UpdateBackdropFields(), this.UpdateColorHints()
    }
    ResetTint() {
        this.SetTintDraft(-1)
        this.UpdateBackdropFields(), this.UpdateColorHints()
    }
    UpdateRoundedFields() {
        this.radius.Enabled := this.rounded.Value
    }
    UpdatePositionFields() {
        enabled := !this.snap.Value
        this.offsetY.Enabled := enabled
        this.resetOffsetYButton.Enabled := enabled
        ; Layout is constructed before Behavior. Later snap changes update
        ; both pages without overwriting the checked or selected values.
        if this.HasOwnProp("floatingHint") {
            this.UpdateAutoHideFields()
            this.UpdateRevealFields()
        }
    }
    ResetVerticalOffset() {
        if !this.snap.Value
            this.offsetY.Value := 24 ; Existing default in SettingsStore.
    }
    ; Disabled Win32 static text can use an embossed/aliased rendering path.
    ; Passive labels are not interactive: keep the normal text renderer and
    ; change only its color. The associated input remains genuinely disabled.
    SetLabelAvailable(label,available) {
        label.SetFont(available ? "cDefault" : "c808080")
    }
    UpdateAutoHideFields() {
        attached := this.snap.Value
        this.hideAfterLaunch.Enabled := attached
        this.autoHideToolbar.Enabled := attached
        this.autoHideMs.Enabled := attached && this.autoHideToolbar.Value
        this.SetLabelAvailable(this.autoHideLabel,this.autoHideMs.Enabled)
        this.floatingHint.Text := attached ? "" : "Floating toolbar: automatic hiding and mouse reveal are paused. Use the show / hide hotkey."
    }
    UpdateRevealFields() {
        attached := this.snap.Value, choice := this.revealMethodField.Value
        this.revealMethodField.Enabled := attached
        this.SetLabelAvailable(this.revealMethodLabel,attached)
        this.holdRevealField.Enabled := attached
        this.SetLabelAvailable(this.holdRevealLabel,attached)
        this.revealScopeField.Enabled := attached && (choice=2 || choice=5 || (choice=1 && Trim(this.holdRevealField.Value)!=""))
        this.SetLabelAvailable(this.revealScopeLabel,this.revealScopeField.Enabled)
    }
    UpdateLayoutFields() {
        gridMode := this.itemViewField.Value=1
        this.verticalColumns.Enabled := gridMode && this.layoutMode.Value=1
        this.verticalRows.Enabled := gridMode && this.layoutMode.Value=1
        this.columns.Enabled := gridMode && this.layoutMode.Value=2
        this.iconSize.Enabled := gridMode
        this.labels.Enabled := gridMode
        this.gridWidthSlider.Enabled := gridMode
        this.listWidthSlider.Enabled := !gridMode
        this.SetLabelAvailable(this.gridWidthLabel,gridMode)
        this.SetLabelAvailable(this.listWidthLabel,!gridMode)
        this.listHeightSlider.Enabled := !gridMode
        this.SetLabelAvailable(this.listHeightLabel,!gridMode)
        this.listRowHeightSlider.Enabled := !gridMode
        this.SetLabelAvailable(this.listRowHeightLabel,!gridMode)
        this.UpdateWidthLabels()
    }
    UpdateWidthLabels() {
        cell := 80+4*this.gridWidthSlider.Value
        cols := this.layoutMode.Value=1 && IsInteger(this.verticalColumns.Value) ? Max(1,Min(8,Integer(this.verticalColumns.Value))) : 1
        width := cell*cols+16
        this.gridWidthLabel.Text := "Grid width (" width " px; " cell "/cell)"
        this.listWidthLabel.Text := "List width (" (128+8*this.listWidthSlider.Value) " px)"
        this.listHeightLabel.Text := "List height (" this.listHeightSlider.Value " max. rows)"
        iconSize := SettingsStore.ListIconSizes[this.listRowHeightSlider.Value]
        this.listRowHeightLabel.Text := "List row height (" SettingsStore.ListRowHeight(iconSize) " px; " iconSize " icon)"
    }
    ChangeTheme() {
        ; Inherited colors and automatic base tint follow the theme.
        if this.tintAutomatic
            this.SetTintDraft(-1)
        this.UpdateBackdropFields(), this.UpdateColorHints()
    }
    ; Compute hints from the unsaved Appearance draft, never from the live
    ; configuration. Invalid partial RGB input is still rejected by Save.
    DraftPalette() {
        draft := SettingsStore.Defaults()
        draft.theme := this.theme.Text
        draft.opacity := this.opacity.Value
        draft.acrylic := this.acrylic.Value
        draft.acrylicTint := this.TintDraftValue()
        draft.backdropHint := this.backdropHint.Text
        for key, field in Map("color",this.color,"textColor",this.textColor) {
            value := LTrim(Trim(field.Value),"#")
            draft.%key% := RegExMatch(value,"i)^[0-9a-f]{6}$") ? value : ""
        }
        shared := draft.acrylic && draft.opacity<100 && !AcrylicLegacyRequested() && AcrylicBackdrop.Create(draft,0)
        return draft.Palette(!!shared)
    }
    static ColorCue(field,value) {
        ; EM_SETCUEBANNER: displayed only when the edit is empty; not its value.
        DllCall("User32\SendMessageW","Ptr",field.Hwnd,"UInt",0x1501,"Ptr",1,"Str","#" value,"Ptr")
    }
    UpdateColorHints() {
        p := this.DraftPalette()
        SettingsView.ColorCue(this.color,p.bg)
        SettingsView.ColorCue(this.textColor,p.fg)
    }
    ResetColorField(field) {
        field.Value := ""
        this.UpdateColorHints()
    }
    PickColor(field := 0,foreground := false) {
        if !field
            field := this.color
        value := LTrim(Trim(field.Value),"#")
        palette := this.DraftPalette()
        rgb := RegExMatch(value,"i)^[0-9a-f]{6}$") ? Integer("0x" value) : Integer("0x" (foreground?palette.fg:palette.bg))
        bgr := ((rgb&255)<<16)|(rgb&0xFF00)|((rgb>>16)&255)
        ; CHOOSECOLORW layout for x64 (the entry point enforces x64).
        custom := Buffer(64,0), cc := Buffer(72,0)
        NumPut("UInt",72,cc,0), NumPut("Ptr",this.gui.Hwnd,cc,8)
        NumPut("UInt",bgr,cc,24), NumPut("Ptr",custom.Ptr,cc,32)
        NumPut("UInt",3,cc,40) ; CC_RGBINIT | CC_FULLOPEN
        if DllCall("Comdlg32\ChooseColorW","Ptr",cc,"Int") {
            bgr := NumGet(cc,24,"UInt")
            rgb := ((bgr&255)<<16)|(bgr&0xFF00)|((bgr>>16)&255)
            field.Value := Format("{:06X}",rgb)
            this.UpdateColorHints()
        }
    }
    Move(delta) {
        i := this.list.Value, target := i+delta
        if !i || target<1 || target>this.order.Length
            return
        name := this.order.RemoveAt(i)
        this.order.InsertAt(target,name), this.custom := true
        this.UpdateList(target)
    }
    OnRenameKey(wParam,lParam,msg,hwnd) {
        if (this.HasOwnProp("closing") && this.closing) || wParam!=0x71 || hwnd!=this.list.Hwnd || this.shell.active!=2
            return
        if !(lParam&0x40000000)
            SetTimer(this.renameTimerFn,-1)
        return 0
    }
    RenameSelected(*) {
        if this.app.settingsView!=this || this.shell.active!=2
            return
        i := this.list.Value
        if !i
            return
        newName := this.app.RenamePortal(this.order[i])
        if newName=""
            return
        this.order[i] := newName
        if !this.custom {
            this.order := PortalRepository.Alphabetical(this.order)
            for index,name in this.order
                if name=newName {
                    i := index
                    break
                }
        }
        this.UpdateList(i)
    }
    DeleteSelected() {
        i := this.list.Value
        if !i
            return
        if this.app.DeletePortal(this.order[i]) {
            this.order.RemoveAt(i)
            this.UpdateList(Min(i,this.order.Length))
        }
    }
    ResetOrder() {
        this.order := PortalRepository.Alphabetical(this.order), this.custom := false
        this.UpdateList(0)
    }
    UpdateList(i) {
        this.list.Delete()
        if this.order.Length
            this.list.Add(this.order)
        if i
            this.list.Choose(i)
    }
    CollectDraft() {
        for field in [this.columns,this.verticalColumns,this.verticalRows,this.animationMs,this.autoHideMs,this.hover,this.closeField,this.offsetX,this.offsetY,this.radius,this.headerHeight]
            if !IsInteger(field.Value)
                throw Error("Numeric settings must be integers.")
        color := LTrim(Trim(this.color.Value),"#")
        if color!="" && !RegExMatch(color,"i)^[0-9a-f]{6}$")
            throw Error("Color must be a six-digit RGB value (for example #BECCDE).")
        textColor := LTrim(Trim(this.textColor.Value),"#")
        if textColor!="" && !RegExMatch(textColor,"i)^[0-9a-f]{6}$")
            throw Error("Text color must be a six-digit RGB value or empty for Auto.")
        for key in [Trim(this.overlay.Value),Trim(this.settings.Value),Trim(this.visibilityKeyField.Value)]
            if key!="" && key!="#" && !RegExMatch(key,"^[\^!+#]+[A-Za-z0-9]+$")
                throw Error("Unsupported hotkey: " key)
        holdRevealKey := Trim(this.holdRevealField.Value)
        if holdRevealKey!="" && !SettingsStore.HoldKeyVK(holdRevealKey)
            throw Error("Hold-to-reveal requires one keyboard key (e.g. LAlt, RCtrl, F8), or empty. Escape is reserved.")
        monitor := this.CollectMonitorChoice()
        cfg := {order:this.custom?this.order:[],locked:this.lock.Value,theme:this.theme.Text,
            holdRevealKey:holdRevealKey,
            gridCellWidth:80+4*this.gridWidthSlider.Value,listWidth:128+8*this.listWidthSlider.Value,listRows:this.listHeightSlider.Value,listIconSize:SettingsStore.ListIconSizes[this.listRowHeightSlider.Value],
            itemView:this.itemViewField.Value=2?"List":"Grid",columns:Max(1,Min(8,Integer(this.columns.Value))),layoutMode:this.layoutMode.Value=1?"Vertical":"Horizontal",verticalColumns:Max(1,Min(8,Integer(this.verticalColumns.Value))),verticalRows:Max(1,Min(30,Integer(this.verticalRows.Value))),animationMs:Max(0,Min(600,Integer(this.animationMs.Value))),animatePortalClosing:this.animatePortalClosing.Value,hoverMs:Max(0,Min(1000,Integer(this.hover.Value))),
            closeMs:Max(100,Min(2000,Integer(this.closeField.Value))),overlayKey:Trim(this.overlay.Value),settingsKey:Trim(this.settings.Value),visibilityKey:Trim(this.visibilityKeyField.Value),hideAfterLaunch:this.hideAfterLaunch.Value,autoHideToolbar:this.autoHideToolbar.Value,autoHideMs:Max(100,Min(300000,Integer(this.autoHideMs.Value))),revealMethod:this.revealMethods[this.revealMethodField.Value],revealScope:this.revealScopeField.Value=2?"ToolbarWidth":"ScreenEdge",
            showLabels:this.labels.Value,iconSize:Integer(this.iconSize.Text),opacity:this.opacity.Value,acrylic:this.acrylic.Value,acrylicShadow:this.acrylicShadow.Value,acrylicTint:this.TintDraftValue(),acrylicBlur:SettingsStore.NormalizeBlur(this.blur.Value),textColor:textColor,backdropHint:this.backdropHint.Text,headerHeight:Max(24,Min(64,Integer(this.headerHeight.Value))),
            border:this.border.Value,rounded:this.rounded.Value,radius:Max(0,Min(20,Integer(this.radius.Value))),separators:this.separators.Value,color:color,snap:this.snap.Value,monitorIndex:monitor.index,monitorId:monitor.id,monitorByNumber:this.monitorByNumber.Value,alignment:this.alignment.Text,
            offsetX:Max(-10000,Min(10000,Integer(this.offsetX.Value))),offsetY:Max(0,Min(10000,Integer(this.offsetY.Value)))}
        return cfg
    }
    Save(*) {
        try {
            cfg := this.CollectDraft()
            this.app.ApplySettings(cfg)
            try this.startupShortcut.SetEnabled(this.startWithWindows.Value)
            catch as startupError {
                MsgBox("Other settings were saved, but Windows startup could not be changed:`n`n" startupError.Message,"DesktopPortals — Settings","Icon!")
                return
            }
            this.Close()
        } catch as err {
            MsgBox(err.Message "`n`n" err.What " (line " err.Line ")","DesktopPortals — Settings","Icon!")
        }
    }
    Close() {
        if this.HasOwnProp("closing") && this.closing
            return
        this.closing := true
        if this.HasOwnProp("monitorTimerFn")
            SetTimer(this.monitorTimerFn,0)
        if this.HasOwnProp("renameTimerFn")
            SetTimer(this.renameTimerFn,0)
        if this.HasOwnProp("renameKeyFn")
            OnMessage(0x100,this.renameKeyFn,0)
        if this.shell
            this.shell.Dispose()
        this.gui.Destroy()
        this.app.settingsView := 0
    }
}
