#Requires AutoHotkey v2.0
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include ..\..\src\Services\StartupShortcut.ahk
#Include ..\..\src\Services\PortalRepository.ahk
#Include ..\..\src\Services\PortalArchive.ahk
#Include ..\..\src\Services\IconProvider.ahk
#Include ..\..\src\Services\IconLibrary.ahk
#Include ..\..\src\Services\HotkeyManager.ahk
#Include ..\..\src\Platform\DesktopLayer.ahk
#Include ..\..\src\Platform\RevealGesture.ahk
#Include ..\..\src\Platform\ShellDropData.ahk
#Include ..\..\src\Platform\ShellDropTarget.ahk
#Include ..\..\src\Platform\DirectWriteText.ahk
#Include ..\..\src\Platform\LayeredCanvas.ahk
#Include ..\..\src\Platform\AcrylicBackdrop.ahk
#Include ..\..\src\Platform\CompositionBackdrop.ahk
#Include ..\..\src\UI\PortalLayout.ahk
#Include ..\..\src\UI\ToolbarView.ahk
#Include ..\..\src\UI\PortalView.ahk
#Include ..\..\src\UI\ItemDragPreview.ahk
#Include ..\..\src\Core\AppInfo.ahk
#Include ..\..\src\UI\Settings\SettingsDialogLayout.ahk
#Include ..\..\src\UI\Settings\SettingsSidebar.ahk
#Include ..\..\src\UI\Settings\SettingsScrollHost.ahk
#Include ..\..\src\UI\Settings\SettingsWindow.ahk
#Include ..\..\src\UI\Settings\CategoriesPage.ahk
#Include ..\..\src\UI\Settings\HotkeysPage.ahk
#Include ..\..\src\UI\Settings\AppearancePage.ahk
#Include ..\..\src\UI\Settings\LayoutPage.ahk
#Include ..\..\src\UI\Settings\BehaviorPage.ahk
#Include ..\..\src\UI\Settings\ConfigurationPage.ahk
#Include ..\..\src\UI\SettingsView.ahk
#Include ..\..\src\Core\Application.ahk
#Include TestSupport.ahk

SettingsSidebar.assetDirectory := A_ScriptDir "\..\..\assets\settings"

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
; Return true when a is above b in the native top-level Z-order.
AboveWindow(a,b) {
    hwnd := DllCall("User32\GetTopWindow","Ptr",0,"Ptr")
    Loop 2048 {
        if !hwnd || hwnd=b
            return false
        if hwnd=a
            return true
        hwnd := DllCall("User32\GetWindow","Ptr",hwnd,"UInt",2,"Ptr")
    }
    return false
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
    ; Startup preloading uses the same hidden cache as on-demand opening.
    Assert(app.cache.Count=0 && app.signatures.Count=0,"fresh build stays lazy")
    app.PreloadStartup()
    Assert(app.cache.Count=2 && app.signatures.Count=2 && app.cache.Has("Alpha") && app.cache.Has("Beta"),"preload prepares all portals")
    warm := app.cache["Alpha"]
    Assert(warm.pages.Has(1) && warm.pages[1].Length=3,"preload prepares first-page tiles")
    Assert(!app.panel && !app.openIndex && !app.toolbar.active && !app.toolbar.join && !app.outgoing && !DllCall("User32\IsWindowVisible","Ptr",warm.gui.Hwnd,"Int"),"preload does not open or highlight a panel")
    Assert(app.signatures["Alpha"]=app.repo.Signature("Alpha"),"preload establishes watcher signature")
    app.OpenPanel(1,false)
    Assert(app.panel=warm,"first open reuses preloaded view")
    betaWarm := app.cache["Beta"]
    app.PreloadStartup()
    Assert(app.cache["Alpha"]=warm && app.cache["Beta"]=betaWarm,"repeated preload reuses cached views")
    app.OpenPanel(2,false)
    Assert(app.cache.Count=2 && app.panel=betaWarm,"second portal reuses preloaded view")
    app.ClosePanel()
    app.Refresh()
    Assert(warm.disposed && app.cache.Count=0 && app.signatures.Count=0,"refresh destroys preloaded views and signatures")
    app.OpenPanel(2,false)
    Assert(app.cache.Count=1 && app.panel=app.cache["Beta"],"unprepared portal opens lazily after refresh")
    app.ClosePanel()
    app.PreloadStartup()
    Assert(app.cache.Count=2 && app.signatures.Count=2 && !app.panel,"preload fills remaining cache")
    for name,view in app.cache
        Assert(view.pages.Has(1) && !DllCall("User32\IsWindowVisible","Ptr",view.gui.Hwnd,"Int"),"preloaded views remain hidden")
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
    ; Hover-leave closes only the panel, through the same native crop path.
    barHeight := app.toolbar.visibleHeight
    app.BeginPanelClose(1000)
    Assert(panel.closing && panel.animating && panel.visibleHeight=panel.height && !app.visibilityMotion,"hover close begins at current height without hiding the toolbar")
    app.AdvancePanelMotion(1090)
    WinGetPos(,,&w,&h,"ahk_id " panel.gui.Hwnd)
    Assert(h=panel.visibleHeight && h>1 && h<panel.height,"standalone close has intermediate native crop")
    Assert(app.openIndex=1 && app.toolbar.visibleHeight=barHeight && app.toolbar.active=1,"joined toolbar remains visible while panel retracts")
    before := panel.visibleHeight
    panel.ResumeOpening(1090)
    Assert(!panel.closing && panel.animating && panel.visibleHeight=before,"return reverses from current crop")
    app.AdvancePanelMotion(1090)
    Assert(panel.visibleHeight=before,"reversal starts without a jump")
    app.AdvancePanelMotion(1270)
    Assert(!panel.animating && panel.visibleHeight=panel.height && app.panel=panel,"reversal restores open panel")
    app.BeginPanelClose(2000), app.AdvancePanelMotion(2180)
    Assert(!app.panel && !app.openIndex && !app.toolbar.active && !app.toolbar.join && !app.visibilityMotion,"completed hover close clears join and active index")
    Assert(!DllCall("User32\IsWindowVisible","Ptr",panel.gui.Hwnd,"Int") && DllCall("User32\IsWindowVisible","Ptr",app.toolbar.gui.Hwnd,"Int") && app.toolbar.visibleHeight=barHeight,"only panel hides at completion")
    app.OpenPanel(1,false)
    panel := app.panel
    app.OpenPanel(2,true)
    second := app.panel
    Assert(app.outgoing=panel && panel.closing && panel.animating && app.openIndex=2 && second.animating && !second.closing,"adjacent switch starts both animations")
    Assert(DllCall("User32\IsWindowVisible","Ptr",panel.gui.Hwnd,"Int") && DllCall("User32\IsWindowVisible","Ptr",second.gui.Hwnd,"Int"),"both foreground HWNDs visible")
    now := Max(panel.animStart,second.animStart)+90
    app.AdvancePanelMotion(now)
    Assert(panel.visibleHeight<panel.height && panel.visibleHeight>1 && second.visibleHeight>1 && second.visibleHeight<second.height,"simultaneous intermediate crops")
    ; Re-select the still-visible outgoing panel from its existing crop.
    oldHeight := panel.visibleHeight, newHeight := second.visibleHeight
    app.OpenPanel(1,true)
    Assert(app.panel=panel && app.outgoing=second && !panel.closing && second.closing,"rapid return reverses both directions")
    Assert(panel.visibleHeight=oldHeight && second.visibleHeight=newHeight,"rapid return preserves both crops")
    app.AdvancePanelMotion(Max(panel.animStart,second.animStart)+180)
    Assert(!app.outgoing && app.panel=panel && !panel.animating && panel.visibleHeight=panel.height,"both motions finish independently")
    Assert(!DllCall("User32\IsWindowVisible","Ptr",second.gui.Hwnd,"Int"),"departing HWND is hidden")
    app.OpenPanel(2,true)
    app.ClosePanel()
    Assert(!app.outgoing && !app.panel && !app.toolbar.join,"explicit close cleans both panels")
    a := {x:0,y:30,width:100,height:100,upward:false,backdrop:0}
    b := {x:90,y:30,width:100,height:100,upward:false,backdrop:0}
    Assert(!Application.CanParallelPanels(a,b),"overlapping panel bounds retain immediate switch")
    b.x := 100
    Assert(Application.CanParallelPanels(a,b),"adjacent panel bounds can animate together")
    b.upward := true
    Assert(!Application.CanParallelPanels(a,b),"opposite edges retain immediate switch")
    app.OpenPanel(1,false), app.BeginPanelClose(4000), app.AdvancePanelMotion(4090)
    app.Pin(1)
    Assert(app.pinned && !app.panel.closing && !app.panel.animating && app.panel.visibleHeight=app.panel.height,"pin during close restores full panel")
    app.BeginPanelClose(5000)
    Assert(app.pinned && !app.panel.closing,"pinned panel ignores hover close")
    app.ClosePanel()
    app.OpenPanel(1,false), app.BeginPanelClose(6000), app.AdvancePanelMotion(6090)
    before := app.panel.visibleHeight
    app.BeginVisibilityHide("AutoHidden")
    Assert(app.visibilityMotion.phase="PanelOut" && app.visibilityMotion.from=before && !app.panel.closing,"whole-toolbar hide takes over the current crop")
    app.FinishVisibilityMotion(), app.RevealAuto(false)
    Assert(!app.panel && app.mode="Desktop" && !app.visibilityMotion,"whole-toolbar transition leaves no stale panel close")
    app.settings.animationMs := 0
    app.OpenPanel(1,false), app.BeginPanelClose(7000)
    Assert(!app.panel && !app.visibilityMotion && app.mode="Desktop","zero-duration hover close remains immediate")
    app.settings.animationMs := 180
    ; Closing preference must not disable incoming or whole-toolbar motion.
    app.settings.animatePortalClosing := 0
    app.OpenPanel(1,true)
    panel := app.panel
    Assert(panel.animating && !panel.closing && panel.visibleHeight=1,"opening still animates with closing disabled")
    panel.Advance(panel.animStart+180)
    app.BeginPanelClose(8000)
    Assert(!app.panel && !app.outgoing && !app.toolbar.active && !app.visibilityMotion,"disabled hover close is immediate")
    app.OpenPanel(1,false)
    panel := app.panel
    app.OpenPanel(2,true)
    second := app.panel
    Assert(!app.outgoing && !DllCall("User32\IsWindowVisible","Ptr",panel.gui.Hwnd,"Int") && second.animating && second.visibleHeight=1,"disabled switch closes old panel immediately but animates new panel")
    second.Advance(second.animStart+180)
    app.BeginVisibilityHide("AutoHidden")
    Assert(app.visibilityMotion.phase="PanelOut" && app.visibilityMotion.duration=180,"closing preference leaves whole-toolbar hide unchanged")
    app.FinishVisibilityMotion(), app.RevealAuto(false)
    app.settings.animatePortalClosing := 1
    app.OpenPanel(1,false), app.BeginPanelClose(9000)
    Assert(app.panel.closing && app.panel.animating,"re-enabled preference restores closing animation")
    app.AdvancePanelMotion(9180)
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
    ; Exercise the accepted mouse reveal path with an ordinary overlapping
    ; non-activating window. Do not rely on the current cursor position.
    cover := Gui("-Caption +ToolWindow +E0x08000000 -DPIScale","DesktopPortals test cover")
    try {
        app.ToggleHidden()
        cover.Show(Format("NA x{} y{} w{} h200",app.toolbar.x,app.toolbar.y,app.toolbar.width))
        DesktopLayer.SetZ(cover.Hwnd,0)
        fgBefore := DllCall("User32\GetForegroundWindow","Ptr")
        app.RevealAuto(false,true)
        Assert(app.mode="Desktop" && app.desktopReveal.active,"accepted mouse reveal creates a temporary desktop session")
        app.OpenPanel(1,false)
        Assert(AboveWindow(app.toolbar.gui.Hwnd,cover.Hwnd) && AboveWindow(app.panel.gui.Hwnd,cover.Hwnd),"bar and panel both above the ordinary cover")
        app.OpenPanel(2,false), app.Place()
        Assert(app.desktopReveal.active && AboveWindow(app.panel.gui.Hwnd,cover.Hwnd),"portal switch and repeated placement retain temporary promotion")
        Assert(DllCall("User32\GetForegroundWindow","Ptr")=fgBefore,"mouse reveal does not activate the launcher")
        Assert(Topmost(app.toolbar.gui.Hwnd) && Topmost(app.panel.gui.Hwnd),"temporary reveal enters topmost band")
        DesktopLayer.SetZ(cover.Hwnd,-1), app.Place()
        ; A raised desktop can precede the cover; ordinarily the cover must
        ; remain above the temporarily promoted launcher.
        if DesktopLayer.RevealAnchor([app.toolbar.gui.Hwnd,app.panel.gui.Hwnd]).after=cover.Hwnd
            Assert(AboveWindow(cover.Hwnd,app.panel.gui.Hwnd),"preceding topmost cover retains priority")
        DesktopLayer.SetZ(cover.Hwnd,-2), app.Place()
        app.ReleaseDesktopReveal()
        Assert(!app.desktopReveal.active && app.mode="Desktop" && app.openIndex=2,"release restores desktop policy without closing the portal")
        ; The real shell can temporarily occupy the topmost band; test the
        ; relative ordinary-band demotion only with an ordinary desktop.
        target := DesktopLayer.FindAnchor([app.toolbar.gui.Hwnd,app.panel.gui.Hwnd],DesktopLayer.DesktopContext(fgBefore))
        if target.found && !target.topmost && target.after!=0
            Assert(AboveWindow(cover.Hwnd,app.toolbar.gui.Hwnd) && AboveWindow(cover.Hwnd,app.panel.gui.Hwnd),"ordinary cover is again above the desktop surfaces")
        app.ClosePanel()
        ; Visible toolbar can start a new session from a real hovered tab.
        Assert(app.BeginDesktopReveal(),"visible desktop toolbar can begin promotion")
        app.OpenPanel(1,false)
        Assert(app.desktopReveal.active && AboveWindow(app.panel.gui.Hwnd,cover.Hwnd),"visible toolbar panel promotion covers ordinary app")
        app.ReleaseDesktopReveal()
        app.ClosePanel()
        app.ToggleHidden(), app.RevealAuto(false,true)
        app.ToggleOverlay()
        Assert(app.mode="Overlay" && !app.desktopReveal.active,"explicit overlay replaces mouse reveal session")
        app.ToDesktop()
        app.ToggleHidden(), app.RevealAuto(false,true)
        app.ToggleHidden()
        Assert(app.IsHidden() && !app.desktopReveal.active,"hide resets temporary promotion")
        app.RevealAuto(false)
        Assert(!app.desktopReveal.active,"programmatic restore never promotes")
    } finally cover.Destroy()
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
DPTestComplete("PASS: startup preload, real panel geometry, shared Z-order, pin visibility, and native slide smoke checks.","DesktopPortals tests")
