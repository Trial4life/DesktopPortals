#Requires AutoHotkey v2.0
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include ..\..\src\Services\StartupShortcut.ahk
#Include ..\..\src\Services\PortalRepository.ahk
#Include ..\..\src\Services\PortalArchive.ahk
#Include ..\..\src\Core\AppInfo.ahk
#Include ..\..\src\UI\Settings\SettingsDialogLayout.ahk
#Include ..\..\src\UI\Settings\SettingsSidebar.ahk
#Include ..\..\src\UI\Settings\SettingsScrollHost.ahk
#Include ..\..\src\UI\Settings\SettingsWindow.ahk
#Include ..\..\src\UI\Settings\CategoriesPage.ahk
#Include ..\..\src\UI\Settings\HotkeysPage.ahk
#Include ..\..\src\Platform\DesktopLayer.ahk
#Include ..\..\src\Platform\AcrylicBackdrop.ahk
#Include ..\..\src\Platform\CompositionBackdrop.ahk
#Include ..\..\src\UI\Settings\AppearancePage.ahk
#Include ..\..\src\UI\Settings\LayoutPage.ahk
#Include ..\..\src\UI\Settings\BehaviorPage.ahk
#Include ..\..\src\UI\Settings\ConfigurationPage.ahk
#Include ..\..\src\UI\SettingsView.ahk
#Include TestSupport.ahk

SettingsSidebar.assetDirectory := A_ScriptDir "\..\..\assets\settings"

Assert(condition, description) {
    if !condition
        throw Error("FAIL: " description)
}
Bounds(control) {
    rect := Buffer(16, 0)
    if !DllCall("User32\GetWindowRect", "Ptr", control.Hwnd, "Ptr", rect, "Int")
        throw OSError()
    return {left:NumGet(rect,0,"Int"),top:NumGet(rect,4,"Int"),right:NumGet(rect,8,"Int"),bottom:NumGet(rect,12,"Int")}
}
class FailingSettingsView extends SettingsView {
    static lastHwnd := 0
    UpdateAutoHideFields() {
        FailingSettingsView.lastHwnd := this.gui.Hwnd
        throw Error("intentional Settings construction failure")
    }
}
root := A_Temp "\DesktopPortals-settings-test-" DllCall("Kernel32\GetCurrentProcessId", "UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test directory already exists.")
DirCreate(root)
view := 0
try {
    app := {settings:SettingsStore(root), names:["Browsers","Work"], settingsView:0}
    ; Construct the real GUI but never Save or modify the actual Startup link.
    view := SettingsView(app)
    app.settingsView := view
    ; Pure geometry: fixed content width, proportional initial height.
    for scale in [1,1.25] {
        area := {left:0,top:0,right:1366,bottom:768-Round(48*scale),screenHeight:768}
        rect := SettingsDialogLayout.InitialRect(area,scale)
        Assert(rect.x>=area.left && rect.y>=area.top && rect.x+rect.w<=area.right && rect.y+rect.h<=area.bottom,"initial window fits work area")
        Assert(rect.w>=Round((SettingsDialogLayout.SidebarWidth+SettingsDialogLayout.ContentWidth)*scale),"minimum readable width")
        larger := SettingsDialogLayout.InitialRect({left:0,top:0,right:1920,bottom:1032,screenHeight:1080},scale)
        Assert(larger.w=rect.w && larger.h>rect.h,"larger display opens taller dialog at same width")
        Assert(rect.h=626 && larger.h=Min(880,Round(834*scale)),"screen fraction bounded by content")
        uhd := SettingsDialogLayout.InitialRect({left:0,top:0,right:3840,bottom:2112,screenHeight:2160},scale,0,40)
        Assert(uhd.h=Round(834*scale)+40,"4K height capped to longest page plus chrome and frame")
    }
    Loop MonitorGetCount() {
        area := SettingsDialogLayout.MonitorArea(A_Index)
        MonitorGetWorkArea(A_Index,&wl,&wt,&wr,&wb)
        Assert(area.left=wl && area.top=wt && area.right=wr && area.bottom=wb,"selected monitor work area")
    }
    trayArea := SettingsDialogLayout.TrayArea()
    Assert(trayArea.right>trayArea.left && trayArea.bottom>trayArea.top,"tray work area valid")
    primary := SettingsDialogLayout.PrimaryArea(), window := Bounds(view.gui)
    Assert(window.left>=primary.left && window.top>=primary.top && window.right<=primary.right && window.bottom<=primary.bottom,"opens on primary work area")
    expected := SettingsDialogLayout.InitialRect(primary,A_ScreenDPI/96,view.shell.fixedWindowWidth,view.shell.frameHeight)
    Assert(window.bottom-window.top=expected.h,"actual outer height matches physical-screen fraction")
    Assert(Abs(window.left-expected.x)<=1 && Abs(window.top-expected.y)<=1,"actual window centered on primary work area")
    if A_ScreenDPI=96 && expected.h=834+view.shell.frameHeight
        Assert(view.shell.scroll.limit=0,"Appearance fits at content cap / 100%")
    limits := Buffer(40,0)
    view.shell.OnGetMinMaxInfo(0,limits.Ptr,0x24,view.gui.Hwnd)
    Assert(NumGet(limits,36,"Int")=expected.h,"vertical resize capped at initial maximum")
    Assert(NumGet(limits,28,"Int")<=NumGet(limits,36,"Int"),"minimum does not exceed maximum")
    actualArea := SettingsDialogLayout.WindowArea(view.gui.Hwnd)
    Assert(actualArea && actualArea.left=primary.left && actualArea.top=primary.top,"window monitor lookup")
    ; Force a small viewport for the scroll regressions even on Full HD.
    view.gui.Show("h" SettingsDialogLayout.MinHeight)
    Sleep(100)
    Assert(view.versionLabel.Text="DesktopPortals v" AppInfo.Version,"version label")
    Assert(Bounds(view.versionLabel).top>Bounds(view.shell.scroll.gui).bottom,"footer outside viewport")
    Assert(Bounds(view.versionLabel).right<Bounds(view.saveButton).left,"version does not overlap Save")
    Assert(Bounds(view.saveButton).right<Bounds(view.cancelButton).left,"footer buttons do not overlap")
    for index in [1,2,3,4,5,6] {
        row := view.shell.sidebar.rows[index]
        cls := Buffer(64,0)
        DllCall("User32\GetClassNameW","Ptr",row.Hwnd,"Ptr",cls,"Int",32,"Int")
        Assert(StrGet(cls,"UTF-16")="Static","borderless native picture row")
        Assert(DllCall("User32\SendMessageW","Ptr",row.Hwnd,"UInt",0x173,"Ptr",0,"Ptr",0,"Ptr"),"navigation bitmap installed")
        ; Deliver STN_CLICKED through the native parent's WM_COMMAND path.
        id := DllCall("User32\GetDlgCtrlID","Ptr",row.Hwnd,"Int")
        DllCall("User32\PostMessageW","Ptr",view.gui.Hwnd,"UInt",0x111,"Ptr",id,"Ptr",row.Hwnd)
        Sleep(80)
        Assert(view.shell.active=index && view.shell.sidebar.active=index,"navigation click selection")
        Assert(view.shell.sidebar.states[index]="selected","selected state actually installed")
        for i,p in view.shell.scroll.pages
            Assert(!!DllCall("User32\IsWindowVisible","Ptr",p.gui.Hwnd,"Int")=(i=index),"only selected page visible")
        for control in [view.versionLabel,view.saveButton,view.cancelButton]
            Assert(DllCall("User32\IsWindowVisible","Ptr",control.Hwnd,"Int"),"fixed footer visible")
    }
    view.shell.Select(1)
    host := view.shell.scroll
    host.ScrollTo(host.limit)
    Assert(host.pages[1].pos=host.limit,"scroll reaches end")
    ; Repeated scrolling moves the page, not individual controls. Native widths and
    ; handles stay fixed. Pixel cleanliness still requires Windows inspection.
    first := view.theme.Hwnd
    Loop 8 {
        host.ScrollTo(0)
        atTop := Bounds(view.theme)
        pageTop := Bounds(host.pages[1].gui)
        host.ScrollTo(host.limit)
        atBottom := Bounds(view.theme)
        Assert(atTop.top-atBottom.top=host.limit,"scroll translates controls by requested pixels")
        Assert(pageTop.top-Bounds(host.pages[1].gui).top=host.limit,"page translates exactly with scroll")
        Assert(atTop.top-pageTop.top=atBottom.top-Bounds(host.pages[1].gui).top,"control position relative to page remains fixed")
        Assert(atTop.right-atTop.left=atBottom.right-atBottom.left && view.theme.Hwnd=first,"control geometry and handle preserved")
    }
    for i,p in host.pages {
        view.shell.Select(i)
        Assert(SettingsDialogLayout.Client(host.gui.Hwnd).w>=Round(SettingsDialogLayout.ContentWidth*host.scale),"viewport includes page plus scrollbar")
        Assert(!!(DllCall("User32\GetWindowLongW","Ptr",host.gui.Hwnd,"Int",-16,"UInt")&0x200000)=(host.limit>0),"native scrollbar including arrows only when needed")
        Assert(host.bar.shown=(host.limit>0),"scrollbar state matches overflow")
        for hwnd,ctrl in p.gui {
            Assert(ctrl.Type!="GroupBox","no overlapping native group box")
            ctrl.GetPos(&x,&y,&w,&h)
            Assert(x>=0 && x+w<=SettingsDialogLayout.ContentWidth,"control fits fixed page width")
        }
    }
    view.shell.Select(1)
    Assert(host.limit>0,"small viewport has overflow")
    DllCall("User32\SendMessageW","Ptr",host.gui.Hwnd,"UInt",0x115,"Ptr",6,"Ptr",0,"Ptr")
    Assert(host.pages[1].pos=0,"native SB_TOP maps to first pixel")
    DllCall("User32\SendMessageW","Ptr",host.gui.Hwnd,"UInt",0x115,"Ptr",7,"Ptr",0,"Ptr")
    Assert(host.pages[1].pos=host.limit,"native SB_BOTTOM maps to last pixel")
    Assert(host.pages[1].pos=host.limit,"scroll retained through all pages")
    view.shell.Select(2), view.shell.Select(1)
    Assert(host.pages[1].pos=host.limit,"page scroll position retained")
    host.ScrollTo(0)
    ; Theme defaults and automatic text are cues, never fixed overrides.
    Assert(view.color.Value="" && view.DraftPalette().bg="BECCDE" && view.CollectDraft().color="","Light starts inherited")
    cue := Buffer(128,0)
    Assert(DllCall("User32\SendMessageW","Ptr",view.color.Hwnd,"UInt",0x1502,"Ptr",cue,"Ptr",64,"Ptr") && StrGet(cue,"UTF-16")="#BECCDE","Light native cue")
    view.theme.Choose(1), view.ChangeTheme()
    Assert(view.color.Value="" && view.DraftPalette().bg="222C39","dark default is an inherited color")
    Assert(view.textColor.Value="" && view.CollectDraft().textColor="","auto text stays automatic")
    cue := Buffer(128,0)
    Assert(DllCall("User32\SendMessageW","Ptr",view.color.Hwnd,"UInt",0x1502,"Ptr",cue,"Ptr",64,"Ptr") && StrGet(cue,"UTF-16")="#222C39","native cue displays inherited RGB")
    view.color.Value := "123456", view.UpdateColorHints()
    Assert(view.DraftPalette().bg="123456" && view.CollectDraft().color="123456","manual background remains explicit")
    view.theme.Choose(2), view.ChangeTheme()
    Assert(view.CollectDraft().color="123456","explicit color survives switch to Light")
    view.theme.Choose(1), view.ChangeTheme()
    Assert(view.CollectDraft().color="123456","explicit color survives switch to Dark")
    view.ResetColorField(view.color)
    Assert(view.CollectDraft().color="" && view.DraftPalette().bg="222C39","Reset inherits Dark")
    view.theme.Choose(2), view.ChangeTheme()
    Assert(view.CollectDraft().color="" && view.DraftPalette().bg="BECCDE","switch to Light retains automatic mode")
    view.textColor.Value := "ABCDEF", view.UpdateColorHints()
    Assert(view.DraftPalette().fg="ABCDEF","manual text remains exact")
    view.ResetColorField(view.textColor)
    Assert(view.textColor.Value="" && view.CollectDraft().textColor="","Auto clears explicit text override")
    view.LoadDraft(SettingsStore.Defaults())
    Assert(!view.acrylic.Value,"Acrylic disabled by default")
    Assert(!view.acrylicShadow.Value && !view.acrylicShadow.Enabled,"shadow off by default and disabled without Acrylic")
    Assert(!view.tint.Enabled && view.tint.Value=36 && view.TintDraftValue()=-1,"automatic Light base tint")
    Assert(!view.blur.Enabled && view.blur.Value=20 && view.blurLabel.Text="Blur strength (20 px)","blur defaults")
    view.acrylic.Value := 1
    view.UpdateBackdropFields()
    Assert(view.acrylicShadow.Enabled=AcrylicLegacyRequested(),"shadow preference only enabled for Legacy")
    Assert(view.CollectDraft().acrylic && !app.settings.acrylic,"Acrylic is a settings draft")
    Assert(view.tint.Enabled=(!AcrylicLegacyRequested() && !ContrastPolicy.TintProfile()),"tint enabled only in Composition without override")
    Assert(DllCall("User32\SendMessageW","Ptr",view.tint.Hwnd,"UInt",0x401,"Ptr",0,"Ptr",0,"Ptr")=0,"base tint native minimum")
    Assert(DllCall("User32\SendMessageW","Ptr",view.tint.Hwnd,"UInt",0x402,"Ptr",0,"Ptr",0,"Ptr")=100,"base tint native maximum")
    for value in [0,100] {
        view.tint.Value := value, view.ChangeTint()
        Assert(view.CollectDraft().acrylicTint=value && !view.tintAutomatic,"explicit tint endpoint survives draft")
    }
    view.tint.Value := 55, view.ChangeTint()
    Assert(view.CollectDraft().acrylicTint=55 && app.settings.acrylicTint=-1,"tint changes draft only")
    view.theme.Choose(1), view.ChangeTheme()
    Assert(view.tint.Value=55,"manual tint survives theme change")
    view.ResetTint()
    Assert(view.tint.Value=38 && view.CollectDraft().acrylicTint=-1,"reset follows Dark default")
    view.theme.Choose(2), view.ChangeTheme()
    Assert(view.tint.Value=36,"automatic tint follows Light default")
    Assert(view.acrylic.Gui.Hwnd=view.shell.scroll.pages[1].gui.Hwnd,"Acrylic belongs to Appearance")
    Assert(view.blur.Enabled=CompositionBackdrop.GaussianRequestedByArgs(),"blur enabled only for new backend")
    Assert(DllCall("User32\SendMessageW","Ptr",view.blur.Hwnd,"UInt",0x401,"Ptr",0,"Ptr",0,"Ptr")=0,"blur slider minimum")
    Assert(DllCall("User32\SendMessageW","Ptr",view.blur.Hwnd,"UInt",0x402,"Ptr",0,"Ptr",0,"Ptr")=50,"blur slider maximum")
    for sigma in [0,20,50] {
        view.blur.Value := sigma, view.UpdateBackdropFields()
        Assert(view.CollectDraft().acrylicBlur=sigma && app.settings.acrylicBlur=20,"blur edits draft only")
    }
    view.ResetBlur()
    Assert(view.blur.Value=20 && view.CollectDraft().acrylicBlur=20,"reset blur")
    chooseRect := Bounds(view.textColorButton)
    backdropRect := Bounds(view.backdropHint)
    Assert(backdropRect.top-chooseRect.bottom>=8, "gap below text color button")
    ; Check initial labels and integer slider bounds using native trackbar messages.
    for spec in [[view.opacity,view.opacityLabel,"Panel opacity (75%)",0,100],
        [view.radius,view.radiusLabel,"Corner radius (7 px)",0,20],
        [view.headerHeight,view.headerHeightLabel,"Header height (30 px)",24,64]] {
        Assert(spec[2].Text=spec[3], "initial slider label")
        Assert(DllCall("User32\SendMessageW","Ptr",spec[1].Hwnd,"UInt",0x401,"Ptr",0,"Ptr",0,"Ptr")=spec[4], "slider minimum")
        Assert(DllCall("User32\SendMessageW","Ptr",spec[1].Hwnd,"UInt",0x402,"Ptr",0,"Ptr",0,"Ptr")=spec[5], "slider maximum")
    }
    view.opacity.Value := 0
    view.UpdateSliderLabels()
    Assert(view.opacityLabel.Text="Panel opacity (0%)" && view.CollectDraft().opacity=0,"zero opacity survives draft")
    view.opacity.Value := 61, view.radius.Value := 19, view.headerHeight.Value := 42
    view.UpdateSliderLabels()
    Assert(view.opacityLabel.Text="Panel opacity (61%)", "updated opacity label")
    Assert(view.radiusLabel.Text="Corner radius (19 px)", "updated radius label")
    Assert(view.headerHeightLabel.Text="Header height (42 px)", "updated header label")
    Assert(Bounds(view.separators).top>Bounds(view.headerHeight).bottom, "separators below header height")
    view.rounded.Value := 0
    view.UpdateRoundedFields()
    Assert(!view.radius.Enabled && view.headerHeight.Enabled, "only radius disabled without rounded corners")
    view.rounded.Value := 1
    view.UpdateRoundedFields()
    Assert(view.radius.Enabled && view.radius.Value=19, "radius preserved")
    view.shell.Select(3)
    resetRight := Bounds(view.resetOffsetYButton).right
    fieldLeft := Bounds(view.offsetY).left
    for field in [view.monitorField,view.alignment,view.itemViewField,view.layoutMode] {
        rect := Bounds(field)
        Assert(Abs(rect.right-resetRight)<=1 && Abs(rect.left-fieldLeft)<=1,"Layout dropdown aligns with offset fields and Reset")
    }
    view.monitorField.GetPos(,&displayY)
    view.itemViewField.GetPos(,&itemY)
    Assert(Abs((itemY-226)-(displayY-16))<=1,"equal first dropdown margins from section origins")
    Assert(view.monitorPhysical.Value && !view.monitorByNumber.Value,"physical monitor mode remains default")
    Assert(Abs(Bounds(view.monitorPhysical).top-Bounds(view.monitorByNumber).top)<=1 && Bounds(view.monitorPhysical).right<=Bounds(view.monitorByNumber).left,"monitor radio buttons horizontally aligned")
    view.SetMonitorMode(1), view.ChangeMonitorMode()
    Assert(!view.monitorPhysical.Value && view.monitorByNumber.Value,"number radio selected exclusively")
    Assert(view.CollectDraft().monitorByNumber=1 && view.CollectDraft().monitorId="","number mode included in draft")
    view.SetMonitorMode(0), view.ChangeMonitorMode()
    Assert(view.monitorPhysical.Value && !view.monitorByNumber.Value,"physical radio selected exclusively")
    Assert(view.CollectDraft().monitorByNumber=0,"physical mode restored")
    Assert(view.verticalRows.Value=5 && view.verticalRows.Enabled,"vertical row setting enabled by default")
    view.layoutMode.Choose(2), view.UpdateLayoutFields()
    Assert(!view.verticalRows.Enabled && view.columns.Enabled,"horizontal mode ignores vertical row limit")
    view.layoutMode.Choose(1), view.UpdateLayoutFields()
    Assert(view.itemViewField.Value=1,"grid remains the default")
    Assert(view.gridWidthSlider.Enabled && !view.listWidthSlider.Enabled,"grid width is the active slider")
    Assert(view.gridWidthLabel.Text="Grid width (248 px; 116/cell)","grid label shows total width and cell width")
    Assert(view.listWidthLabel.Text="List width (248 px)","initial list width label")
    view.gridWidthSlider.Value := 15
    view.UpdateWidthLabels()
    Assert(view.CollectDraft().gridCellWidth=140,"grid slider maps to four-pixel increments")
    Assert(view.gridWidthLabel.Text="Grid width (296 px; 140/cell)","grid total updated")
    view.itemViewField.Choose(2), view.UpdateLayoutFields()
    Assert(!view.verticalColumns.Enabled && !view.columns.Enabled && !view.verticalRows.Enabled,"list uses its independent row limit")
    Assert(!view.iconSize.Enabled && !view.labels.Enabled,"list uses compact icons and always shows labels")
    Assert(view.CollectDraft().itemView="List","list setting included in draft")
    Assert(!view.gridWidthSlider.Enabled && view.listWidthSlider.Enabled,"list width is the active slider")
    view.listWidthSlider.Value := 24
    view.UpdateWidthLabels()
    Assert(view.CollectDraft().listWidth=320 && view.CollectDraft().gridCellWidth=140,"list slider maps to eight-pixel steps and preserves grid preference")
    Assert(view.listWidthLabel.Text="List width (320 px)","list width label updated")
    Assert(view.listHeightSlider.Enabled && view.listHeightSlider.Value=6,"list height active")
    Assert(view.listRowHeightSlider.Enabled && view.listRowHeightLabel.Text="List row height (34 px; 24 icon)","default row height")
    for i, size in SettingsStore.ListIconSizes {
        view.listRowHeightSlider.Value := i
        view.UpdateWidthLabels()
        Assert(view.CollectDraft().listIconSize=size,"discrete list icon step")
        Assert(view.listRowHeightLabel.Text="List row height (" (size+10) " px; " size " icon)","row label follows icon size")
    }
    view.listHeightSlider.Value := 8
    view.UpdateWidthLabels()
    Assert(view.listHeightLabel.Text="List height (8 max. rows)" && view.CollectDraft().listRows=8,"height slider and label")
    view.layoutMode.Choose(2), view.UpdateLayoutFields()
    Assert(view.listHeightSlider.Enabled && !view.verticalRows.Enabled,"list height also applies in horizontal layout")
    view.layoutMode.Choose(1), view.UpdateLayoutFields()
    Assert(view.listHeightSlider.Gui.Hwnd=view.shell.scroll.pages[3].gui.Hwnd,"list height belongs to Layout")
    Assert(Bounds(view.listRowHeightSlider).top>Bounds(view.listHeightSlider).bottom,"row height slider fits below list height")
    view.itemViewField.Choose(1), view.UpdateLayoutFields()
    Assert(!view.listRowHeightSlider.Enabled && view.CollectDraft().listIconSize=64,"grid preserves list row size")
    Assert(view.verticalColumns.Enabled && view.iconSize.Enabled && view.labels.Enabled,"switching back restores grid controls")
    Assert(!view.listHeightSlider.Enabled && view.CollectDraft().listRows=8,"grid preserves list height")
    view.verticalRows.Value := 3
    Assert(view.CollectDraft().verticalRows=3,"row limit included in draft")
    listRect := Bounds(view.list)
    deleteRect := Bounds(view.deletePortalButton)
    Assert(Abs(listRect.bottom-deleteRect.bottom)<=2, "category list aligned to Delete portal button")
    Assert(!view.offsetY.Enabled && !view.resetOffsetYButton.Enabled, "snap disables vertical offset and reset")
    view.snap.Value := 0
    view.UpdatePositionFields()
    Assert(view.offsetY.Enabled && view.resetOffsetYButton.Enabled, "floating toolbar enables vertical offset and reset")
    view.offsetY.Value := 100
    view.ResetVerticalOffset()
    Assert(view.offsetY.Value=24, "reset restores existing vertical offset default")
    view.offsetY.Value := 80
    view.snap.Value := 1
    view.UpdatePositionFields()
    view.ResetVerticalOffset()
    Assert(!view.resetOffsetYButton.Enabled && view.offsetY.Value=80, "snap preserves saved floating offset")
    view.shell.Select(5)
    settingsRect := Bounds(view.settings)
    beforeOverlay := view.overlay.Value, beforeSettings := view.settings.Value, beforeVisibility := view.visibilityKeyField.Value
    view.overlay.Value := "#", view.settings.Value := "^#F8", view.visibilityKeyField.Value := "#e"
    hotkeyDraft := view.CollectDraft()
    Assert(hotkeyDraft.overlayKey="#" && hotkeyDraft.settingsKey="^#F8" && hotkeyDraft.visibilityKey="#e","Win tap and chords accepted in Settings")
    view.overlay.Value := beforeOverlay, view.settings.Value := beforeSettings, view.visibilityKeyField.Value := beforeVisibility
    helpRect := Bounds(view.hotkeyHelp)
    hideRect := Bounds(view.hideGroup)
    Assert(Bounds(view.holdRevealField).top>settingsRect.bottom && helpRect.top>Bounds(view.holdRevealField).bottom,"hold field between ordinary hotkeys and tips")
    Assert(helpRect.top>settingsRect.bottom, "hotkey help below the hotkey fields")
    Assert(view.hotkeyHelp.Gui.Hwnd!=view.hideGroup.Gui.Hwnd,"hotkeys and behavior have independent pages")
    Assert(view.startWithWindows.Gui.Hwnd=view.shell.scroll.pages[6].gui.Hwnd,"startup belongs to Configuration")
    Assert(Bounds(view.saveButton).top>Bounds(view.shell.scroll.gui).bottom, "Save outside tab")
    Assert(Bounds(view.saveButton).bottom<Bounds(view.gui).bottom,"Save inside dialog")
    Assert(view.animatePortalClosing.Gui.Hwnd=view.shell.scroll.pages[4].gui.Hwnd,"closing animation belongs to Behavior")
    Assert(Bounds(view.animatePortalClosing).top>Bounds(view.animationMs).bottom && Bounds(view.animatePortalClosing).bottom<Bounds(view.hideGroup).top,"closing checkbox fits within animation section")
    Assert(view.animatePortalClosing.Value=1 && view.CollectDraft().animatePortalClosing=1,"closing checkbox defaults to on")
    view.animatePortalClosing.Value := 0
    Assert(view.CollectDraft().animatePortalClosing=0 && app.settings.animatePortalClosing=1,"checkbox off collected without changing live settings")
    view.autoHideToolbar.Value := 0
    view.UpdateAutoHideFields()
    view.revealMethodField.Choose(2)
    view.UpdateRevealFields()
    Assert(view.autoHideLabel.Enabled && view.revealScopeLabel.Enabled,"passive labels retain normal text renderer")
    Assert(!view.autoHideMs.Enabled && view.revealScopeField.Enabled, "reveal scope independent of idle hide")
    view.revealMethodField.Choose(1)
    view.UpdateRevealFields()
    Assert(!view.revealScopeField.Enabled, "Hotkey only disables reveal scope")
    view.holdRevealField.Value := "LAlt"
    view.UpdateRevealFields()
    Assert(view.revealScopeField.Enabled && view.CollectDraft().holdRevealKey="LAlt","held key enables reveal scope even in shortcut-only mode")
    view.holdRevealField.Value := ""
    view.shell.Select(6)
    Assert(view.resetSettingsButton.Gui.Hwnd=view.shell.scroll.pages[6].gui.Hwnd,"reset belongs to Configuration")
    Assert(Bounds(view.exportPortalsButton).top>Bounds(view.importSettingsButton).bottom,"portal backup follows settings backup")
    Assert(Bounds(view.importPortalsButton).top>Bounds(view.exportPortalsButton).bottom,"portal import below export")
    Assert(Bounds(view.resetSettingsButton).top>Bounds(view.importPortalsButton).bottom,"defaults below portal backup")
    view.startWithWindows.Value := 1 ; only a GUI draft, no Startup file is changed
    draft := SettingsStore.Defaults()
    draft.opacity := 62, draft.radius := 18, draft.headerHeight := 44, draft.verticalRows := 4
    draft.itemView := "List"
    draft.gridCellWidth := 100, draft.listWidth := 360, draft.listRows := 11, draft.listIconSize := 48
    draft.order := ["work","Missing","Work"], draft.snap := 0
    draft.autoHideToolbar := 1, draft.revealMethod := "ClickRight", draft.holdRevealKey := "F8"
    draft.animatePortalClosing := 0
    view.animatePortalClosing.Value := 1
    view.LoadDraft(draft)
    Assert(view.opacityLabel.Text="Panel opacity (62%)","import refreshes slider labels")
    Assert(view.animatePortalClosing.Value=0 && view.CollectDraft().animatePortalClosing=0,"import restores closing checkbox")
    Assert(view.verticalRows.Value=4,"import restores row limit")
    Assert(view.listHeightSlider.Value=11 && view.CollectDraft().listIconSize=48,"import restores list heights")
    Assert(view.CollectDraft().gridCellWidth=100 && view.CollectDraft().listWidth=360,"import restores width sliders")
    Assert(view.itemViewField.Value=2 && !view.verticalColumns.Enabled,"import refreshes list controls")
    Assert(view.offsetY.Enabled && !view.autoHideMs.Enabled && !view.autoHideToolbar.Enabled && !view.hideAfterLaunch.Enabled && !view.revealMethodField.Enabled && !view.revealScopeField.Enabled,"floating import suspends hide and reveal controls")
    Assert(!view.holdRevealField.Enabled && view.CollectDraft().holdRevealKey="F8","floating bar suspends and preserves held reveal")
    Assert(view.CollectDraft().autoHideToolbar && view.CollectDraft().revealMethod="ClickRight","floating import retains saved preferences")
    view.snap.Value := 1
    view.UpdatePositionFields()
    Assert(view.autoHideToolbar.Enabled && view.autoHideMs.Enabled && view.hideAfterLaunch.Enabled && view.revealMethodField.Enabled && !view.revealScopeField.Enabled,"reattach restores settings without losing values")
    Assert(view.holdRevealField.Enabled && view.CollectDraft().holdRevealKey="F8","reattach restores held reveal")
    Assert(view.CollectDraft().autoHideToolbar && view.CollectDraft().revealMethod="ClickRight","reattach retains previous choices")
    Assert(view.order.Length=2 && view.order[1]="Work" && view.order[2]="Browsers","import filters and deduplicates portal order")
    Assert(view.startWithWindows.Value=1,"import preserves startup draft")
    Assert(view.CollectDraft().opacity=62 && app.settings.opacity=75,"draft does not change live settings")
    view.LoadDraft(SettingsStore.Defaults())
    Assert(view.animatePortalClosing.Value=1 && view.CollectDraft().animatePortalClosing=1,"reset enables closing animation")
    Assert(view.itemViewField.Value=1 && view.iconSize.Enabled,"reset restores Grid")
    Assert(view.CollectDraft().gridCellWidth=116 && view.CollectDraft().listWidth=248,"reset restores widths")
    Assert(view.listHeightSlider.Value=6 && !view.listHeightSlider.Enabled,"reset restores list height")
    Assert(!view.listRowHeightSlider.Enabled && view.CollectDraft().listIconSize=24,"reset restores row size")
    Assert(!view.custom && view.order[1]="Browsers" && view.order[2]="Work","reset alphabetical order")
    Assert(!view.CollectDraft().acrylic && !view.CollectDraft().acrylicShadow,"reset disables Acrylic and shadow")
    Assert(view.CollectDraft().acrylicTint=-1,"reset restores automatic tint")
    Assert(view.CollectDraft().order.Length=0 && view.opacity.Value=75,"reset uses factory defaults")
    Assert(!FileExist(app.settings.path),"draft operations do not write active INI")
    ; Keep old component references and exercise stale callbacks after destruction.
    oldShell := view.shell, oldSidebar := oldShell.sidebar, oldHost := oldShell.scroll, oldBar := oldHost.bar
    oldHwnd := view.gui.Hwnd, oldHostHwnd := oldHost.gui.Hwnd
    view.Close(), view := 0
    Assert(oldShell.disposed && oldSidebar.disposed && oldHost.disposed && oldBar.disposed,"all components disposed")
    Assert(!DllCall("User32\IsWindow","Ptr",oldHwnd,"Int") && !DllCall("User32\IsWindow","Ptr",oldHostHwnd,"Int"),"root and host HWND destroyed")
    oldSidebar.TrackHover(), oldSidebar.OnKey(0,0,0,0)
    oldHost.TrackFocus(), oldHost.OnWheel(0,0,0,0), oldBar.OnScroll(0,0,0,0)
    oldShell.Dispose(), oldSidebar.Dispose(), oldHost.Dispose(), oldBar.Dispose()
    caught := false
    try FailingSettingsView(app)
    catch as err {
        if err.Message!="intentional Settings construction failure"
            throw err
        caught := true
    }
    Assert(caught && FailingSettingsView.lastHwnd && !DllCall("User32\IsWindow","Ptr",FailingSettingsView.lastHwnd,"Int"),"failed construction destroys root HWND")
    Sleep(200) ; allow multiple hover/focus timer periods; no orphan callback may throw
    Loop 3 {
        view := SettingsView(app), app.settingsView := view
        view.shell.Select(6), view.shell.Select(1)
        Sleep(100)
        view.Close(), view := 0
        Sleep(100)
    }
} finally {
    if view
        view.Close()
    DirDelete(root,true)
}
DPTestComplete("PASS: Settings layout and field dependencies.", "DesktopPortals tests")
