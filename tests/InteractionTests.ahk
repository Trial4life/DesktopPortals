#Requires AutoHotkey v2.0
#Include ..\src\Services\ContrastPolicy.ahk
#Include ..\src\Services\MonitorIdentity.ahk
#Include ..\src\Services\SettingsStore.ahk
#Include ..\src\Services\StartupShortcut.ahk
#Include ..\src\Services\PortalRepository.ahk
#Include ..\src\Services\PortalArchive.ahk
#Include ..\src\Services\IconProvider.ahk
#Include ..\src\Services\IconLibrary.ahk
#Include ..\src\Services\HotkeyManager.ahk
#Include ..\src\Platform\DesktopLayer.ahk
#Include ..\src\Platform\RevealGesture.ahk
#Include ..\src\Platform\ShellDropData.ahk
#Include ..\src\Platform\ShellDropTarget.ahk
#Include ..\src\Platform\DirectWriteText.ahk
#Include ..\src\Platform\LayeredCanvas.ahk
#Include ..\src\Platform\AcrylicBackdrop.ahk
#Include ..\src\Platform\CompositionBackdrop.ahk
#Include ..\src\UI\PortalLayout.ahk
#Include ..\src\UI\ToolbarView.ahk
#Include ..\src\UI\PortalView.ahk
#Include ..\src\UI\ItemDragPreview.ahk
#Include ..\src\Core\AppInfo.ahk
#Include ..\src\UI\Settings\SettingsDialogLayout.ahk
#Include ..\src\UI\Settings\SettingsSidebar.ahk
#Include ..\src\UI\Settings\SettingsScrollHost.ahk
#Include ..\src\UI\Settings\SettingsWindow.ahk
#Include ..\src\UI\Settings\CategoriesPage.ahk
#Include ..\src\UI\Settings\HotkeysPage.ahk
#Include ..\src\UI\Settings\AppearancePage.ahk
#Include ..\src\UI\Settings\LayoutPage.ahk
#Include ..\src\UI\Settings\BehaviorPage.ahk
#Include ..\src\UI\Settings\ConfigurationPage.ahk
#Include ..\src\UI\SettingsView.ahk
#Include ..\src\Core\Application.ahk

Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
; Test launcher state without starting external applications.
class RecordingRepository extends PortalRepository {
    Launch(path) {
        this.lastLaunch := path
    }
}
Topmost(hwnd) {
    return (DllCall("User32\GetWindowLongPtrW","Ptr",hwnd,"Int",-20,"Ptr")&8)!=0
}
root := A_Temp "\DesktopPortals-interaction-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test directory already exists.")
DirCreate(root)
app := 0
try {
    app := Application(root)
    app.repo.Create("Alpha"), app.repo.Create("Beta")
    FileAppend("sample",root "\Portals\Alpha\DesktopPortals.txt")
    FileAppend("sample",root "\Portals\Alpha\DesktopPortals (2).txt")
    FileAppend("sample",root "\Portals\Alpha\DesktopPortals (3).txt")
    app.settings.layoutMode := "Vertical", app.settings.verticalColumns := 2
    app.Build()
    app.OpenPanel(1,false)
    panel := app.panel, tab := app.toolbar.tabs[1]
    Assert(panel.width=tab.w && panel.x=app.toolbar.x+tab.leftEdge,"fixed panel matches active tab")
    tiles := panel.pages[1]
    Assert(tiles.Length=3 && tiles[1].w=tiles[2].w,"equal cell widths")
    Assert(tiles[3].x=tiles[1].x && tiles[3].y>tiles[1].y,"incomplete row uses the first grid column")
    Assert(tiles[1].x+tiles[2].x+tiles[2].w=panel.width,"symmetric row")
    app.Pin(1)
    Assert(app.pinned && !Topmost(panel.gui.Hwnd) && !Topmost(app.toolbar.gui.Hwnd),"pin stays in desktop layer")
    app.ToggleOverlay()
    Assert(app.pinned && Topmost(panel.gui.Hwnd) && Topmost(app.toolbar.gui.Hwnd),"overlay raises both surfaces")
    app.ToDesktop()
    Assert(app.pinned && app.panel=panel && !Topmost(panel.gui.Hwnd) && !Topmost(app.toolbar.gui.Hwnd),"pin remains open after both surfaces demote")
    app.OnHotkey(3)
    Assert(app.mode="Hidden" && !app.panel && !DllCall("User32\IsWindowVisible","Ptr",panel.gui.Hwnd,"Int") && !DllCall("User32\IsWindowVisible","Ptr",app.toolbar.gui.Hwnd,"Int"),"visibility command hides both")
    app.ToggleOverlay()
    Assert(app.mode="Hidden","overlay cannot change explicit visibility")
    app.OnHotkey(3)
    Assert(app.mode="Overlay" && app.pinned && app.panel=panel && Topmost(panel.gui.Hwnd) && Topmost(app.toolbar.gui.Hwnd),"visibility command restores pin in foreground")
    app.ToDesktop()
    app.Build()
    Assert(app.pinned && app.panel.name="Alpha" && !Topmost(app.panel.gui.Hwnd),"pin survives rebuild in desktop layer")
    app.Pin(1)
    Assert(!app.pinned && !Topmost(app.panel.gui.Hwnd),"unpin demotes immediately")
    app.ClosePanel()
    app.settings.animationMs := 180
    app.OpenPanel(1,true)
    panel := app.panel
    Assert(panel.animating && panel.visibleHeight=1,"opens from cropped frame")
    panel.Advance(panel.animStart+90)
    WinGetPos(,,&w,&h,"ahk_id " panel.gui.Hwnd)
    Assert(h=panel.visibleHeight && h<panel.height,"native HWND is cropped during slide")
    panel.Advance(panel.animStart+180)
    WinGetPos(,,&w,&h,"ahk_id " panel.gui.Hwnd)
    Assert(!panel.animating && h=panel.height,"slide reaches exact full height")
    app.ClosePanel()
    app.settings.layoutMode := "Horizontal", app.settings.columns := 4
    app.Build(), app.OpenPanel(1,false)
    Assert(app.panel.width>=app.toolbar.tabs[1].w,"horizontal can expand past its header")
    app.ClosePanel()
    app.repo := RecordingRepository(root)
    app.OpenPanel(1,false)
    app.settings.hideAfterLaunch := 0
    app.LaunchItem("test-default")
    Assert(app.mode="Desktop" && !app.panel && app.repo.lastLaunch="test-default","default launch keeps toolbar visible")
    app.settings.hideAfterLaunch := 1
    app.settings.Save()
    Assert(SettingsStore(root).hideAfterLaunch,"launch preference persists")
    app.OpenPanel(1,false), app.Pin(1)
    app.Launch(app.repo.root,false)
    Assert(app.mode="Desktop" && app.pinned,"non-item launch does not auto-hide")
    app.ToggleOverlay()
    app.LaunchItem("test-hide")
    Assert(app.visibilityMotion && app.visibilityMotion.phase="PanelOut" && app.repo.lastLaunch="test-hide","item launch begins reverse slide")
    panel := app.panel
    ; BeginVisibilityHide deliberately keeps Overlay until the reverse slide
    ; ends. Demoting here would let the newly launched app cover the animation.
    Assert(app.mode="Overlay" && Topmost(panel.gui.Hwnd) && Topmost(app.toolbar.gui.Hwnd),"launch hide keeps both overlay surfaces above applications during animation")
    m := app.visibilityMotion
    app.AdvanceVisibility(m.start+m.duration//2)
    WinGetPos(,,&w,&h,"ahk_id " panel.gui.Hwnd)
    Assert(h=panel.visibleHeight && h<panel.height,"panel retracts with native cropping")
    Assert(Topmost(panel.gui.Hwnd) && Topmost(app.toolbar.gui.Hwnd),"overlay band retained during panel retract")
    app.AdvanceVisibility(m.start+m.duration)
    Assert(!app.panel && app.visibilityMotion.phase="BarOut","panel retracts before bar")
    Assert(!DllCall("User32\IsWindowVisible","Ptr",panel.gui.Hwnd,"Int") && Topmost(app.toolbar.gui.Hwnd),"panel hidden while toolbar stays above applications")
    m := app.visibilityMotion
    app.AdvanceVisibility(m.start+m.duration//2)
    WinGetPos(,,&w,&h,"ahk_id " app.toolbar.gui.Hwnd)
    Assert(h=app.toolbar.visibleHeight && h<app.toolbar.height,"toolbar retracts with native cropping")
    app.AdvanceVisibility(m.start+m.duration)
    Assert(app.mode="Hidden" && !app.panel && !app.visibilityMotion,"item launch finishes explicitly hidden")
    Assert(!DllCall("User32\IsWindowVisible","Ptr",app.toolbar.gui.Hwnd,"Int") && !DllCall("User32\IsWindowVisible","Ptr",panel.gui.Hwnd,"Int"),"both surfaces hidden after reverse animation")
    app.ToggleHidden()
    Assert(app.mode="Overlay" && app.pinned && app.panel.name="Alpha" && Topmost(app.toolbar.gui.Hwnd) && Topmost(app.panel.gui.Hwnd),"show after launch hide restores pin in foreground")
    app.ToDesktop()
    app.settings.hideAfterLaunch := 0
    app.settings.Save()
    Assert(!SettingsStore(root).hideAfterLaunch,"launch preference off persists")
    app.ToggleAutoHideToolbar()
    Assert(app.settings.autoHideToolbar && SettingsStore(root).autoHideToolbar,"context idle toggle persists")
    app.ToggleAutoHideToolbar()
    Assert(!app.settings.autoHideToolbar && !SettingsStore(root).autoHideToolbar,"context idle toggle off persists")
    ; Idle hide is separately reversible, and never requires a topmost window.
    app.settings.autoHideToolbar := 1, app.settings.autoHideMs := 1000
    app.lastInteraction := 1000
    Assert(!app.UpdateIdleState(1999,false),"idle timeout not reached")
    Assert(!app.UpdateIdleState(2000,true) && app.lastInteraction=2000,"hover resets idle timeout")
    Assert(!app.UpdateIdleState(2999,false),"new timeout not reached")
    Assert(app.UpdateIdleState(3000,false),"idle timeout starts hide at configured delay")
    Assert(app.visibilityMotion.target="AutoHidden","idle hide transition distinct from manual hide")
    Assert(app.CancelIdleHide() && app.pinned && app.panel.visibleHeight=app.panel.height,"return during idle slide cancels hide")
    app.BeginVisibilityHide("AutoHidden")
    app.FinishVisibilityMotion()
    Assert(app.mode="AutoHidden" && !app.panel && !app.visibilityMotion,"idle-hidden state")
    Assert(!app.AtDesktopRevealZone(app.toolbar.x,app.toolbar.y,app.toolbar.gui.Hwnd),"own application HWND is not a desktop hover target")
    app.RevealAuto()
    Assert(app.mode="Desktop" && app.visibilityMotion.phase="BarIn" && app.toolbar.visibleHeight=1,"idle reveal begins with a cropped toolbar")
    m := app.visibilityMotion
    app.AdvanceVisibility(m.start+m.duration)
    Assert(!app.visibilityMotion && app.toolbar.visibleHeight=app.toolbar.height && app.pinned && app.panel.name="Alpha","idle reveal restores pin")
    app.panel.FinishAnimation()
    app.BeginVisibilityHide("AutoHidden"), app.FinishVisibilityMotion()
    app.ToggleOverlay()
    Assert(app.mode="Overlay" && app.pinned && Topmost(app.toolbar.gui.Hwnd),"overlay recalls idle-hidden toolbar")
    app.ToDesktop()
    app.BeginVisibilityHide("AutoHidden"), app.FinishVisibilityMotion()
    app.OnHotkey(3)
    Assert(app.mode="Overlay" && app.pinned && Topmost(app.toolbar.gui.Hwnd) && Topmost(app.panel.gui.Hwnd),"visibility hotkey recalls idle-hidden toolbar in foreground")
    app.OnHotkey(3)
    Assert(app.mode="Hidden" && !app.panel,"second visibility press hides both surfaces")
    app.OnHotkey(3)
    app.ToDesktop()
    app.ClosePanel()
    app.OnHotkey(3), app.OnHotkey(3)
    Assert(app.mode="Overlay" && !app.panel && Topmost(app.toolbar.gui.Hwnd),"show without pin raises only toolbar")
    app.ToDesktop()
    app.OpenPanel(1,false), app.Pin(1)
    app.settings.animationMs := 0
    app.BeginVisibilityHide("AutoHidden")
    Assert(app.mode="AutoHidden" && !app.visibilityMotion,"zero-duration idle hide is instant")
    app.RevealAuto()
    Assert(app.mode="Desktop" && app.pinned && !app.visibilityMotion,"zero-duration idle reveal is instant")
    app.BeginVisibilityHide("AutoHidden")
    app.settings.autoHideToolbar := 0
    app.Build()
    Assert(app.mode="Desktop" && app.pinned,"disabling idle hide while hidden restores the toolbar")
    app.ClosePanel()
    app.settings.revealMethod := "ClickArea"
    app.ToggleHidden()
    Assert(app.mode="Hidden","explicit hide works with auto-hide disabled")
    app.RevealAuto(false)
    Assert(app.mode="Desktop" && !Topmost(app.toolbar.gui.Hwnd),"mouse reveal can restore explicit hide independently of idle hide")
    ; Floating mode preserves stored choices but suspends all automatic hiding.
    app.settings.autoHideToolbar := 1, app.settings.hideAfterLaunch := 1
    app.settings.snap := 0, app.settings.autoHideMs := 1000
    app.Build()
    app.lastInteraction := 1
    Assert(!app.UpdateIdleState(100000,false) && !app.visibilityMotion,"floating bar ignores idle timeout")
    app.ToggleAutoHideToolbar()
    Assert(app.settings.autoHideToolbar,"floating context toggle does not overwrite preference")
    app.OpenPanel(1,false), app.LaunchItem("floating-launch")
    Assert(app.mode="Desktop" && !app.visibilityMotion && !app.IsHidden(),"floating item launch keeps bar visible")
    app.ToggleHidden()
    Assert(app.mode="Hidden","floating hotkey still hides")
    app.PollReveal()
    Assert(app.mode="Hidden","floating mouse reveal suppressed")
    app.ToggleHidden(), app.ToDesktop()
    app.settings.snap := 1
    app.Build()
    Assert(app.settings.autoHideToolbar && app.settings.hideAfterLaunch && app.settings.revealMethod="ClickArea","reattach preserves automatic preferences")
    app.lastInteraction := 1
    Assert(app.UpdateIdleState(100000,false),"reattach resumes idle hide")
    app.settings.snap := 0
    app.Build()
    Assert(app.mode="Desktop" && !app.IsHidden(),"detaching an idle-hidden toolbar restores it")
} finally {
    if app {
        app.ClosePanel()
        for name, view in app.cache
            view.Destroy()
        if app.toolbar
            app.toolbar.Destroy()
    }
    LayeredCanvas.Stop()
    DirDelete(root,true)
}
MsgBox("PASS: real panel geometry, shared Z-order, pin visibility, and native slide smoke checks.","DesktopPortals tests")
ExitApp()
