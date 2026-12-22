class Application {
    __New(root) {
        this.root := root
        this.monitorTopology := "", this.pendingMonitorTopology := ""
        this.monitorTraceEnabled := false
        for arg in A_Args
            if arg="--monitor-trace"
                this.monitorTraceEnabled := true
        this.settings := SettingsStore(root)
        this.repo := PortalRepository(root)
        ; Migrate legacy INI order once. Metadata in Portals is authoritative.
        if !FileExist(this.repo.root "\" PortalRepository.OrderFile) && this.settings.order.Length
            this.repo.SaveCategoryOrder(this.repo.Ordered(this.settings.order))
        this.settings.order := this.repo.CategoryOrder(this.settings.order)
        this.names := []
        this.toolbar := 0, this.panel := 0, this.settingsView := 0, this.outgoing := 0
        this.cache := Map(), this.signatures := Map()
        this.mode := "Desktop", this.openIndex := 0, this.candidate := 0
        this.entered := 0, this.leftAt := 0, this.drag := 0, this.wasDown := false
        this.menuOpen := false, this.busy := false, this.pinned := false
        this.hiddenPinName := ""
        this.visibilityMotion := 0, this.lastInteraction := A_TickCount
        this.revealGesture := RevealGesture(), this.revealPaused := false
        this.desktopReveal := DesktopRevealSession()
        this.heldRevealGesture := HeldRevealGesture(), this.holdRevealKeyCached := "", this.holdRevealVK := 0
        this.pressed := 0, this.moveDrag := 0, this.itemPreview := 0
        this.downFn := ObjBindMethod(this,"OnPointerDown")
        this.upFn := ObjBindMethod(this,"OnPointerUp")
        this.lastLayer := 0, this.lastFg := 0
        this.overlayFg := 0, this.overlayPrevious := 0, this.overlayButtons := 0
        this.tickFn := ObjBindMethod(this, "Tick")
        this.watchFn := ObjBindMethod(this, "Watch")
        this.contextFn := ObjBindMethod(this, "Context")
        this.launchFn := ObjBindMethod(this, "LaunchItem")
        this.cursorFn := ObjBindMethod(this,"OnCursor")
        this.wheelFn := ObjBindMethod(this,"OnWheel")
    }
    Start() {
        Persistent()
        CoordMode("Mouse", "Screen")
        ; Old INIs contain only an ordinal. Do not silently bind it to a
        ; different physical display if the original was unplugged at upgrade.
        ; Settings > Layout > Save explicitly captures the current choice.
        this.Build()
        this.PreloadStartup()
        ; Startup preparation must not count as user idle time.
        this.lastInteraction := A_TickCount
        this.hotkeys := HotkeyManager(A_ScriptHwnd, ObjBindMethod(this,"OnHotkey"))
        for id, key in Map(1,this.settings.overlayKey,2,this.settings.settingsKey,3,this.settings.visibilityKey) {
            try this.hotkeys.Register(id,key)
            catch as err
                TrayTip(err.Message " — use the tray menu instead.", "DesktopPortals")
        }
        tray := A_TrayMenu
        tray.Delete()
        tray.Add("Toggle overlay", (*) => this.ToggleOverlay())
        tray.Add("Show / hide desktop bar", (*) => this.ToggleHidden())
        tray.Add("Open portals folder", (*) => this.Launch(this.repo.root, false))
        tray.Add("Create portal", (*) => this.CreatePortal())
        tray.Add("Settings", (*) => this.OpenSettings(true))
        tray.Add("Refresh", (*) => this.Refresh())
        tray.Add()
        tray.Add("Exit", (*) => ExitApp())
        tray.Default := "Toggle overlay"
        trayIcon := A_ScriptDir "\assets\tray\desktopportals-tray.ico"
        if FileExist(trayIcon)
            TraySetIcon(trayIcon)
        A_IconTip := "DesktopPortals v" AppInfo.Version
        OnExit(ObjBindMethod(this,"Shutdown"))
        OnMessage(0x20,this.cursorFn) ; WM_SETCURSOR
        OnMessage(0x20A,this.wheelFn) ; WM_MOUSEWHEEL
        OnMessage(0x201,this.downFn) ; WM_LBUTTONDOWN
        OnMessage(0x202,this.upFn) ; WM_LBUTTONUP
        SetTimer(this.tickFn, 15)
        SetTimer(this.watchFn, 2000)
    }
    Build(snapshot := 0) {
        this.desktopReveal.Reset()
        if !snapshot
            try snapshot := MonitorIdentity.Capture()
        this.ClearItemPreview()
        this.FinishVisibilityMotion()
        this.lastInteraction := A_TickCount
        if this.mode="AutoHidden" && (!this.settings.snap || !this.settings.autoHideToolbar)
            this.mode := "Desktop"
        pinnedName := this.pinned && this.panel ? this.panel.name : ""
        this.ClosePanel()
        for name, view in this.cache
            view.Destroy()
        this.cache.Clear(), this.signatures.Clear()
        if this.toolbar {
            this.toolbar.Destroy()
            this.toolbar := 0
        }
        this.settings.order := this.repo.CategoryOrder(this.settings.order)
        this.names := this.repo.Ordered(this.settings.order)
        this.settings.activeMonitorIndex := snapshot ? MonitorIdentity.Resolve(snapshot,this.settings.monitorIndex,this.settings.monitorId,this.settings.monitorByNumber) : 0
        this.toolbar := ToolbarView(this.settings,this.names,this.contextFn,ObjBindMethod(this,"DropOnToolbar"),!this.IsHidden())
        ; A new monitor/toolbar geometry cannot inherit a previous held gesture.
        this.heldRevealGesture.Reset()
        this.candidate := 0, this.drag := 0, this.leftAt := 0
        this.pressed := 0, this.moveDrag := 0
        if this.IsHidden() {
            this.toolbar.Hide()
            this.ResetRevealGesture()
        } else {
            this.Place()
            if pinnedName!="" {
                for i,name in this.names {
                    if name=pinnedName {
                        this.OpenPanel(i,false)
                        this.pinned := true
                        this.Place()
                        break
                    }
                }
            }
            this.RestoreHiddenPin(false)
        }
        if snapshot {
            this.monitorTopology := snapshot.signature, this.pendingMonitorTopology := ""
            if this.monitorTraceEnabled {
                preferred := this.settings.monitorByNumber ? "number" : this.settings.monitorId!="" ? this.settings.monitorId : "legacy-index-only"
                active := this.settings.activeMonitorIndex
                this.MonitorTrace("preferred=" preferred " savedIndex=" this.settings.monitorIndex " activeIndex=" active " activeId=" snapshot.rows[active].id " topology=" snapshot.signature)
            }
        }
    }
    MonitorTrace(message) {
        if this.monitorTraceEnabled
            try FileAppend(FormatTime(,"yyyy-MM-dd HH:mm:ss") " " message "`n", A_Temp "\DesktopPortals-0.2.73-monitor.log","UTF-8")
    }
    IsHidden() {
        return this.mode="Hidden" || this.mode="AutoHidden"
    }
    Place() {
        if this.IsHidden() || !this.toolbar
            return
        windows := [this.toolbar.gui.Hwnd]
        ; Pin controls whether the panel stays open, never its Z-order.
        ; Both surfaces must enter and leave the overlay together.
        if this.outgoing
            windows.Push(this.outgoing.gui.Hwnd)
        if this.panel
            windows.Push(this.panel.gui.Hwnd)
        ; Never re-raise on a later Place call after another app gained focus.
        if this.desktopReveal.ForegroundChanged(DesktopLayer.RevealForeground()) {
            DesktopLayer.TraceLine("session","foreground changed during placement")
            this.desktopReveal.Reset()
        }
        DesktopLayer.Place(windows,this.mode = "Overlay",this.mode="Desktop" && this.desktopReveal.active)
        this.toolbar.SyncBackdrop()
        if this.outgoing
            this.outgoing.SyncBackdrop()
        if this.panel
            this.panel.SyncBackdrop()
        this.lastLayer := A_TickCount
        this.lastFg := DllCall("User32\GetForegroundWindow", "Ptr")
    }
    BeginDesktopReveal() {
        if this.mode!="Desktop" || !this.settings.snap || this.desktopReveal.active
            return false
        fg := DesktopLayer.RevealForeground()
        this.desktopReveal.Begin(fg ? fg : -1,A_TickCount,this.MouseButtons())
        DesktopLayer.TraceLine("session","begin")
        return true
    }
    ReleaseDesktopReveal() {
        if !this.desktopReveal.active
            return false
        this.desktopReveal.Reset()
        DesktopLayer.TraceLine("session","release")
        this.Place()
        return true
    }
    UpdateDesktopReveal() {
        if !this.desktopReveal.active
            return
        MouseGetPos(&x,&y,&hwnd)
        overSurface := hwnd=this.toolbar.gui.Hwnd || (this.panel && hwnd=this.panel.gui.Hwnd)
        ; Keep the session while crossing from a corner/edge reveal zone to
        ; the bar, through its animation, or during an established drag.
        engaged := this.drag || this.moveDrag || ShellDropTarget.Dragging()
        now := A_TickCount
        fg := DesktopLayer.RevealForeground()
        ; Visibility motion keeps the inactivity clock fresh, but an outside
        ; click or application switch can still release the promotion.
        if this.visibilityMotion
            this.desktopReveal.lastEngaged := now
        inZone := !overSurface && !engaged && !this.visibilityMotion && this.AtDesktopRevealZone(x,y,hwnd)
        grace := Max(750,this.settings.closeMs)
        ; Keep the existing temporary band until a hover-close finishes, even
        ; when Close delay is longer than the usual promotion grace period.
        ; A real outside click or foreground change still releases immediately.
        if this.outgoing || (this.panel && !this.pinned && this.settings.animatePortalClosing && this.settings.animationMs && (this.leftAt || this.panel.closing))
            grace := Max(grace,now-this.desktopReveal.lastEngaged+1)
        if this.desktopReveal.ShouldRelease(fg,now,overSurface,inZone,this.MouseButtons(),engaged,grace)
            this.ReleaseDesktopReveal()
    }
    ToggleOverlay() {
        this.FinishVisibilityMotion()
        if this.mode="AutoHidden"
            this.RevealAuto(false)
        this.lastInteraction := A_TickCount
        if this.mode = "Overlay" {
            this.ToDesktop()
            return
        }
        ; Explicitly hidden stays hidden; an idle-hidden toolbar can be recalled.
        if this.mode = "Hidden"
            return
        this.EnterOverlay()
    }
    EnterOverlay() {
        this.desktopReveal.Reset()
        if !this.pinned
            this.ClosePanel()
        this.lastInteraction := A_TickCount
        this.mode := "Overlay"
        this.overlayPrevious := DllCall("User32\GetForegroundWindow","Ptr")
        this.overlayButtons := this.MouseButtons()
        this.toolbar.Show()
        this.RestoreHiddenPin(false)
        this.Place()
        ; An explicit hotkey may activate the toolbar, unlike desktop hover.
        ; Do not steal focus in the middle of an Explorer drag.
        if !this.overlayButtons
            DllCall("User32\SetForegroundWindow","Ptr",this.toolbar.gui.Hwnd,"Int")
        this.overlayFg := DllCall("User32\GetForegroundWindow","Ptr")
    }
    ToDesktop() {
        this.desktopReveal.Reset()
        this.ClearItemPreview()
        restore := this.mode="Overlay" && DllCall("User32\GetForegroundWindow","Ptr")=this.toolbar.gui.Hwnd
        this.drag := 0, this.pressed := 0, this.moveDrag := 0
        this.toolbar.Insertion(0)
        if this.panel
            this.panel.SetDropMarker(0)
        if !this.pinned
            this.ClosePanel()
        this.mode := "Desktop"
        this.toolbar.Show()
        this.RestoreHiddenPin(false)
        this.lastInteraction := A_TickCount
        this.Place()
        if restore && this.overlayPrevious && DllCall("User32\IsWindow","Ptr",this.overlayPrevious,"Int")
            DllCall("User32\SetForegroundWindow","Ptr",this.overlayPrevious,"Int")
        this.overlayPrevious := 0
    }
    RestoreHiddenPin(animate := false) {
        if this.hiddenPinName="" || this.IsHidden()
            return
        nameToRestore := this.hiddenPinName
        this.hiddenPinName := ""
        for i,name in this.names {
            if name=nameToRestore {
                this.OpenPanel(i,animate)
                this.pinned := true
                this.Place()
                break
            }
        }
    }
    ToggleHidden() {
        this.FinishVisibilityMotion()
        if this.IsHidden() {
            ; Explicit show has the same foreground semantics as overlay recall.
            this.EnterOverlay()
            return
        }
        ; Explicit hide uses the selected reveal gesture as well.
        this.BeginVisibilityHide("Hidden",false)
    }
    BeginVisibilityHide(target, animate := true) {
        if this.IsHidden() || !this.toolbar || (target="AutoHidden" && !this.settings.snap)
            return
        this.FinishOutgoing()
        this.hiddenPinName := this.pinned && this.panel ? this.panel.name : ""
        this.ClearItemPreview()
        this.drag := 0, this.pressed := 0, this.moveDrag := 0
        this.candidate := 0, this.toolbar.Insertion(0)
        if this.panel
            this.panel.SetDropMarker(0)
        restoreFg := 0
        if this.mode="Overlay" {
            ; Keep the surfaces above other windows until the reverse animation
            ; finishes; otherwise a foreground app covers them instantly and the
            ; exit motion becomes invisible.
            if DllCall("User32\GetForegroundWindow","Ptr")=this.toolbar.gui.Hwnd
                restoreFg := this.overlayPrevious
        }
        duration := animate ? this.settings.animationMs : 0
        if !duration {
            this.HideNow(target, restoreFg)
            return
        }
        ; Retract the panel first, then the toolbar, avoiding a disconnected gap.
        if this.panel {
            this.panel.SetRevealHeight(this.panel.visibleHeight)
            this.visibilityMotion := {phase:"PanelOut",target:target,start:A_TickCount,from:this.panel.visibleHeight,duration:duration,restoreFg:restoreFg}
        } else
            this.visibilityMotion := {phase:"BarOut",target:target,start:A_TickCount,from:this.toolbar.visibleHeight,duration:duration,restoreFg:restoreFg}
    }
    HideNow(target, restoreFg := 0) {
        this.desktopReveal.Reset()
        this.visibilityMotion := 0
        this.mode := target
        this.toolbar.Hide()
        this.toolbar.SetRevealHeight(this.toolbar.height)
        this.ClosePanel()
        this.lastInteraction := A_TickCount
        if restoreFg && DllCall("User32\IsWindow","Ptr",restoreFg,"Int")
            DllCall("User32\SetForegroundWindow","Ptr",restoreFg,"Int")
        this.overlayPrevious := 0
        this.ResetRevealGesture()
    }
    RevealAuto(animate := true, mouseReveal := false) {
        ; Only PollReveal supplies mouseReveal after a valid desktop gesture.
        ; Programmatic restores and explicit hotkeys retain their own policy.
        if !this.IsHidden()
            return
        this.mode := "Desktop"
        this.lastInteraction := A_TickCount
        this.desktopReveal.Reset()
        if mouseReveal
            this.BeginDesktopReveal()
        ; SWP_SHOWWINDOW alone cannot reliably restore an iconic HWND.
        ; Restore without activation before applying the existing crop.
        if DllCall("User32\IsIconic","Ptr",this.toolbar.gui.Hwnd,"Int")
            DllCall("User32\ShowWindow","Ptr",this.toolbar.gui.Hwnd,"Int",4)
        duration := animate ? this.settings.animationMs : 0
        if !duration {
            this.toolbar.SetRevealHeight(this.toolbar.height)
            this.toolbar.ShowFrame()
            this.Place()
            this.RestoreHiddenPin(false)
            return
        }
        this.toolbar.SetRevealHeight(1)
        this.toolbar.ShowFrame()
        this.Place()
        this.visibilityMotion := {phase:"BarIn",target:"Desktop",start:A_TickCount,from:1,duration:duration}
    }
    FinishVisibilityMotion() {
        if !this.visibilityMotion
            return
        motion := this.visibilityMotion
        this.visibilityMotion := 0
        if motion.phase="BarIn" {
            this.toolbar.SetRevealHeight(this.toolbar.height)
            this.lastInteraction := A_TickCount
            this.RestoreHiddenPin(false)
        } else
            this.HideNow(motion.target,motion.restoreFg)
    }
    AdvanceVisibility(now) {
        m := this.visibilityMotion
        if !m
            return
        elapsed := now-m.start
        progress := PortalLayout.EaseProgress(elapsed,m.duration)
        if m.phase="BarIn" {
            this.toolbar.SetRevealHeight(Round(m.from+(this.toolbar.height-m.from)*progress))
            if elapsed>=m.duration {
                this.visibilityMotion := 0
                this.lastInteraction := now
                this.Place()
                this.RestoreHiddenPin(true)
            }
            return
        }
        n := Max(1,Round(m.from-(m.from-1)*progress))
        if m.phase="PanelOut" && this.panel {
            this.panel.SetRevealHeight(n)
            if elapsed>=m.duration {
                this.ClosePanel()
                this.visibilityMotion := {phase:"BarOut",target:m.target,start:now,from:this.toolbar.visibleHeight,duration:m.duration,restoreFg:m.restoreFg}
            }
        } else {
            this.toolbar.SetRevealHeight(n)
            if elapsed>=m.duration
                this.HideNow(m.target,m.restoreFg)
        }
    }
    ; The held-key gesture uses the configured geometry even when another
    ; application's window covers the desktop. Shortcut-only has no click
    ; geometry, so it uses the saved reveal scope as a hover zone.
    AtHeldRevealZone(x,y) {
        if !this.toolbar || !this.settings.snap
            return false
        monitor := this.settings.ActiveMonitor()
        MonitorGet(monitor,&l,&t,&r,&b)
        method := this.settings.revealMethod="Shortcut" ? "Hover" : this.settings.revealMethod
        return PortalLayout.RevealZone(x,y,this.toolbar.x,this.toolbar.width,this.toolbar.height,l,t,r,Round(8*this.toolbar.scale),this.settings.revealScope,method)
    }
    HoldRevealPressed() {
        if this.settings.holdRevealKey!=this.holdRevealKeyCached {
            this.holdRevealKeyCached := this.settings.holdRevealKey
            this.holdRevealVK := SettingsStore.HoldKeyVK(this.holdRevealKeyCached)
            this.heldRevealGesture.Reset()
        }
        return this.settings.snap && this.holdRevealVK && (DllCall("User32\GetAsyncKeyState","Int",this.holdRevealVK,"Short")&0x8000)!=0
    }
    PollHeldReveal() {
        if !this.toolbar || !this.HoldRevealPressed() {
            this.heldRevealGesture.Reset()
            return false
        }
        MouseGetPos(&x,&y)
        inside := this.AtHeldRevealZone(x,y)
        ; Do not steal focus or interrupt a drag or an active mouse click.
        blocked := this.drag || this.moveDrag || this.MouseButtons() || ShellDropTarget.Dragging()
        threshold := Max(1,Round(3*this.toolbar.scale))
        if !this.heldRevealGesture.Sample(true,inside,x,y,threshold,blocked)
            return false
        this.lastInteraction := A_TickCount
        if this.mode="Overlay" && !this.visibilityMotion
            return false
        this.FinishVisibilityMotion()
        this.EnterOverlay()
        return true
    }
    AtDesktopRevealZone(x,y,hwnd) {
        if !this.toolbar || !this.settings.snap
            return false
        monitor := this.settings.ActiveMonitor()
        MonitorGet(monitor,&l,&t,&r,&b)
        return PortalLayout.RevealZone(x,y,this.toolbar.x,this.toolbar.width,this.toolbar.height,l,t,r,Round(8*this.toolbar.scale),this.settings.revealScope,this.settings.revealMethod) && DesktopLayer.IsDesktopWindow(hwnd)
    }
    ResetRevealGesture() {
        MouseGetPos(&x,&y,&hwnd)
        this.revealGesture.Reset(this.AtDesktopRevealZone(x,y,hwnd),(this.MouseButtons()&1)!=0)
        this.revealPaused := false
    }
    PollReveal() {
        if !this.settings.snap || this.settings.revealMethod="Shortcut"
            return
        if this.revealPaused {
            this.ResetRevealGesture()
            return
        }
        MouseGetPos(&x,&y,&hwnd)
        inside := this.AtDesktopRevealZone(x,y,hwnd)
        if DesktopLayer.TraceEnabled() && this.AtHeldRevealZone(x,y)
            DesktopLayer.TraceLine("poll","mode=" this.mode " method=" this.settings.revealMethod " inside=" inside " hit=" DesktopLayer.ClassName(hwnd) " fg=" DesktopLayer.ClassName(DllCall("User32\GetForegroundWindow","Ptr")))
        if this.revealGesture.Sample(this.settings.revealMethod,inside,(this.MouseButtons()&1)!=0,x,y,Max(1,Round(6*this.toolbar.scale)))
            this.RevealAuto(true,true)
    }
    UpdateIdleState(now, engaged) {
        if !this.settings.snap || !this.settings.autoHideToolbar || this.IsHidden() || this.visibilityMotion
            return false
        if engaged {
            this.lastInteraction := now
            return false
        }
        if now-this.lastInteraction < this.settings.autoHideMs
            return false
        this.BeginVisibilityHide("AutoHidden")
        return true
    }
    CancelIdleHide() {
        if !this.visibilityMotion || this.visibilityMotion.target!="AutoHidden"
            return false
        this.visibilityMotion := 0
        this.toolbar.SetRevealHeight(this.toolbar.height)
        this.lastInteraction := A_TickCount
        if this.panel {
            this.panel.SetRevealHeight(this.panel.height)
            this.hiddenPinName := ""
        } else
            this.RestoreHiddenPin(true)
        return true
    }
    AdvanceVisibilityTick() {
        ; Returning to the toolbar while it retracts cancels inactivity hide.
        ; Manual/launch hides are never undone by incidental mouse movement.
        if this.visibilityMotion.target="AutoHidden" {
            MouseGetPos(&x,&y,&hwnd)
            if hwnd=this.toolbar.gui.Hwnd || (this.panel && hwnd=this.panel.gui.Hwnd) || (this.settings.revealMethod="Hover" && this.AtDesktopRevealZone(x,y,hwnd)) {
                this.CancelIdleHide()
                return
            }
        }
        this.AdvanceVisibility(A_TickCount)
    }
    OnHotkey(id) {
        if id = 1
            this.ToggleOverlay()
        else if id = 2
            this.OpenSettings()
        else if id = 3
            this.ToggleHidden()
    }
    Tick() {
        if this.busy || this.menuOpen || this.settingsView || ShellDropTarget.pending {
            ; Do not inherit cursor movement across a suspended input session.
            ; A reentrant timer tick alone must not disturb the outer sample.
            if !this.busy {
                this.heldRevealGesture.Reset()
                if this.desktopReveal.active
                    this.desktopReveal.lastEngaged := A_TickCount
            }
            ; Even while Settings/menus suspend normal hover polling, release
            ; a shell-band promotion when a non-shell window becomes foreground.
            if !this.busy && this.mode="Desktop" && this.toolbar && DesktopLayer.Topmost(this.toolbar.gui.Hwnd)
                && (this.desktopReveal.ForegroundChanged(DesktopLayer.RevealForeground())
                    || (!this.desktopReveal.active && !DesktopLayer.DesktopContext(DllCall("User32\GetForegroundWindow","Ptr")))) {
                this.busy := true
                try this.Place()
                finally this.busy := false
            }
            this.lastInteraction := A_TickCount
            if this.IsHidden()
                this.revealPaused := true
            return
        }
        this.busy := true
        try {
            if this.PollHeldReveal()
                return
            this.UpdateDesktopReveal()
            if this.IsHidden() && !this.visibilityMotion && (!this.settings.snap || this.settings.revealMethod="Shortcut")
                return
            if this.visibilityMotion {
                ; A desktop-band repair must not survive an application switch
                ; during a reveal animation. Re-evaluate without activation.
                if this.mode="Desktop" && DllCall("User32\GetForegroundWindow","Ptr")!=this.lastFg
                    this.Place()
                this.AdvanceVisibilityTick()
            } else if this.IsHidden()
                this.PollReveal()
            else
                this.TickCore()
        } finally this.busy := false
    }
    MouseButtons() {
        return (DllCall("User32\GetAsyncKeyState","Int",1,"Short")&0x8000?1:0) | (DllCall("User32\GetAsyncKeyState","Int",2,"Short")&0x8000?2:0)
    }
    RecoverDesktopReveal(x,y,hwnd) {
        ; Show Desktop can obscure a logically visible toolbar without changing
        ; our application mode. Recover only on a real desktop hover gesture.
        if this.mode!="Desktop" || this.desktopReveal.active || this.settings.revealMethod!="Hover"
            return false
        inside := this.AtDesktopRevealZone(x,y,hwnd)
        front := this.toolbar.gui.Hwnd
        if DesktopLayer.TraceEnabled() && this.AtHeldRevealZone(x,y)
            DesktopLayer.TraceLine("visible-poll","inside=" inside " hit=" DesktopLayer.ClassName(hwnd) " fg=" DesktopLayer.ClassName(DllCall("User32\GetForegroundWindow","Ptr")) " cloak=" DesktopLayer.Cloaked(front))
        if !inside || this.MouseButtons() || ShellDropTarget.Dragging()
            return false
        visible := DllCall("User32\IsWindowVisible","Ptr",front,"Int")
        iconic := DllCall("User32\IsIconic","Ptr",front,"Int")
        covered := DesktopLayer.CoveringDesktop(front)
        if DesktopLayer.TraceEnabled()
            DesktopLayer.TraceLine("visible-hover","hit=" DesktopLayer.ClassName(hwnd) " visible=" visible " iconic=" iconic " covered=" (covered!=0) " cloak=" DesktopLayer.Cloaked(front))
        ; The snapped toolbar's top edge is square. A real desktop hit well
        ; inside that strip is also evidence of occlusion, even when the
        ; centre-point Z-order probe cannot see a shell-cloaked window.
        hitExpectedSurface := x>=this.toolbar.x+2 && x<this.toolbar.x+this.toolbar.width-2
            && y>=this.toolbar.y && y<this.toolbar.y+Min(this.toolbar.visibleHeight,Round(8*this.toolbar.scale))
        if !DesktopLayer.NeedsDesktopRecovery(visible,iconic,covered,hitExpectedSurface)
            return false
        DesktopLayer.TraceLine("recover","visible=" visible " iconic=" iconic " covered=" (covered!=0))
        this.BeginDesktopReveal()
        if iconic || !visible {
            if iconic
                DllCall("User32\ShowWindow","Ptr",front,"Int",4)
            this.toolbar.ShowFrame()
            if this.pinned && this.panel
                this.panel.Show(false)
        }
        this.Place()
        return true
    }
    TickCore() {
        if this.drag && this.drag.kind="item" && GetKeyState("Escape","P") {
            drag := this.drag, this.drag := 0
            this.ClearItemPreview()
            if this.panel
                this.panel.SetDropMarker(0)
            this.RestoreItemDragPin(drag)
            this.lastInteraction := A_TickCount
            return
        }
        if this.mode = "Overlay" && GetKeyState("Escape", "P") {
            this.ToDesktop()
            return
        }
        fg := DllCall("User32\GetForegroundWindow", "Ptr")
        if this.mode = "Desktop" {
            if !this.desktopReveal.active && this.settings.snap && this.settings.revealMethod="Hover" {
                MouseGetPos(&rx,&ry,&rh)
                if this.RecoverDesktopReveal(rx,ry,rh)
                    return
            }
            if DesktopLayer.DesktopContext(fg) && (DllCall("User32\IsIconic","Ptr",this.toolbar.gui.Hwnd,"Int") || !DllCall("User32\IsWindowVisible","Ptr",this.toolbar.gui.Hwnd,"Int")) {
                if !this.pinned
                    this.ClosePanel()
                DllCall("User32\ShowWindow", "Ptr",this.toolbar.gui.Hwnd,"Int",4)
                if this.pinned && this.panel
                    this.panel.Show(false)
                this.Place()
            } else if fg != this.lastFg || A_TickCount-this.lastLayer > 1200
                this.Place()
        }
        if this.toolbar.backdrop
            this.toolbar.backdrop.CheckVisibility()
        if this.panel {
            if this.panel.backdrop
                this.panel.backdrop.CheckVisibility()
            if this.panel.closing {
                ; Sample before shrinking: returning to the visible crop or
                ; its own tab reverses the slide without a hide/show flash.
                MouseGetPos(&cx,&cy,&chwnd)
                if chwnd=this.panel.gui.Hwnd || (chwnd=this.toolbar.gui.Hwnd && this.toolbar.TabAt(cx,cy)=this.openIndex) {
                    this.panel.ResumeOpening(A_TickCount)
                    this.leftAt := 0
                }
            }
            this.AdvancePanelMotion(A_TickCount)
        }
        MouseGetPos(&x,&y,&hwnd,&child,2)
        ; Demote when the explicit overlay loses foreground. If Windows denied
        ; activation, a new outside click also dismisses the nonactivating overlay.
        buttons := this.MouseButtons()
        if this.mode="Overlay" {
            outside := hwnd!=this.toolbar.gui.Hwnd && !(this.panel && hwnd=this.panel.gui.Hwnd)
            if !ShellDropTarget.Dragging() && ((fg && fg!=this.overlayFg && fg!=this.toolbar.gui.Hwnd && !(this.panel && fg=this.panel.gui.Hwnd)) || (outside && (buttons & ~this.overlayButtons) && !this.drag && !this.moveDrag)) {
                this.ToDesktop()
                return
            }
            this.overlayButtons := buttons
        }
        ; A covered tab is never treated as hovered.
        isToolbar := hwnd = this.toolbar.gui.Hwnd
        isPanel := this.panel && hwnd = this.panel.gui.Hwnd
        index := isToolbar ? this.toolbar.TabAt(x,y) : 0
        action := isToolbar ? this.toolbar.ActionAt(x,y) : ""
        if this.panel
            this.panel.SetHover(isPanel ? this.panel.Hit(x,y) : 0)
        this.toolbar.SetActionHover(action)
        down := (buttons&1)!=0
        if this.moveDrag {
            if down {
                this.toolbar.MoveTo(this.moveDrag.barX+x-this.moveDrag.x,this.moveDrag.barY+y-this.moveDrag.y)
                this.wasDown := true
                return
            }
            this.moveDrag := 0, this.wasDown := false, this.pressed := 0
            this.SavePosition()
            return
        }
        this.wasDown := down
        if this.drag {
            if this.drag.kind="item" {
                drag := this.drag
                source := this.ItemDragSource(drag)
                if !source {
                    this.drag := 0
                    this.ClearItemPreview()
                    if this.panel
                        this.panel.SetDropMarker(0)
                    this.RestoreItemDragPin(drag)
                    return
                }
                if down {
                    if Abs(x-drag.x)>drag.threshold || Abs(y-drag.y)>drag.threshold
                        drag.moved := true
                    if drag.moved {
                        this.UpdateItemDrag(drag,index,x,y,isPanel)
                        if this.drag && this.drag=drag
                            this.UpdateItemPreview(drag,source,x,y)
                    }
                } else
                    this.FinishDrag(x,y,hwnd)
                return
            }
            if down {
                if Abs(x-this.drag.x)>5 || Abs(y-this.drag.y)>5 {
                    if !this.drag.moved {
                        this.drag.moved := true
                        if !this.pinned
                            this.ClosePanel()
                    }
                    this.UpdateInsertion(index,x)
                }
                return
            }
            this.FinishDrag(x,y,hwnd)
            return
        }
        now := A_TickCount
        if this.settings.autoHideToolbar && this.UpdateIdleState(now,isToolbar || isPanel || buttons || this.heldRevealGesture.latched || (this.settings.revealMethod="Hover" && this.AtDesktopRevealZone(x,y,hwnd)))
            return
        ; A pinned panel is intentionally exclusive: other tabs do not replace
        ; it on hover. Explicit Pin on another tab transfers the pin.
        if this.pinned {
            this.leftAt := 0, this.candidate := 0
            return
        }
        if index {
            this.leftAt := 0
            if index != this.candidate {
                this.candidate := index
                this.entered := now
            }
            if index != this.openIndex && now-this.entered >= this.settings.hoverMs {
                if this.mode="Desktop" && !buttons && !ShellDropTarget.Dragging()
                    this.BeginDesktopReveal()
                this.OpenPanel(index)
            }
        } else {
            this.candidate := 0
            if isPanel
                this.leftAt := 0
            else if this.panel && !this.pinned {
                if this.panel.animating {
                    this.leftAt := 0
                    return
                }
                if !this.leftAt
                    this.leftAt := now
                else if now-this.leftAt >= this.settings.closeMs
                    this.BeginPanelClose(now)
            }
        }
    }
    UpdateInsertion(index,x) {
        if index {
            tab := this.toolbar.tabs[index]
            this.toolbar.Insertion(index,x>=this.toolbar.x+(tab.leftEdge+tab.rightEdge)//2)
        } else
            this.toolbar.Insertion(0)
    }
    FinishDrag(x,y,hwnd,expected := 0) {
        if !this.drag || (expected && this.drag!=expected)
            return
        drag := this.drag, this.drag := 0
        if drag.kind="item" {
            this.ClearItemPreview()
            previous := this.busy
            this.busy := true
            try this.FinishItemDrag(drag,x,y,hwnd)
            finally this.busy := previous
            return
        }
        this.toolbar.Insertion(0)
        this.candidate := 0, this.entered := A_TickCount
        if hwnd!=this.toolbar.gui.Hwnd
            return
        index := this.toolbar.TabAt(x,y)
        if !index || index=drag.index || (!drag.moved && Abs(x-drag.x)<=5 && Abs(y-drag.y)<=5)
            return
        tab := this.toolbar.tabs[index]
        this.Reorder(drag.index,index,x>=this.toolbar.x+(tab.leftEdge+tab.rightEdge)//2)
    }
    ItemDragSource(drag) {
        source := this.cache.Get(drag.sourceName,0)
        if !source || source.disposed || source.revision!=drag.revision || source.gui.Hwnd!=drag.hwnd
            return 0
        if drag.index<1 || drag.index>source.items.Length || StrCompare(source.items[drag.index].path,drag.path,true)!=0
            return 0
        return source
    }
    ClearItemPreview() {
        previous := A_IsCritical
        Critical("On")
        try {
            preview := this.itemPreview, this.itemPreview := 0
            if preview
                try preview.Dispose()
        } finally Critical(previous)
    }
    UpdateItemPreview(drag,source,x,y) {
        previous := A_IsCritical
        Critical("On")
        try {
            if !this.drag || this.drag!=drag || source.disposed || drag.HasOwnProp("previewFailed")
                return
            if !this.itemPreview {
                ; The source page may no longer be selected after wheel paging.
                ; Copy from the original cached tile, not the current page.
                tiles := source.pages.Get(drag.page,[])
                if drag.action<1 || drag.action>tiles.Length
                    return
                tile := tiles[drag.action]
                if StrCompare(tile.path,drag.path,true)!=0
                    return
                this.itemPreview := ItemDragPreview(tile,Min(source.iconPx,source.cellW),source.scale,x,y)
            } else
                this.itemPreview.Move(x,y)
        } catch {
            ; A purely visual failure must never cancel or corrupt the real drag.
            drag.previewFailed := true
            this.ClearItemPreview()
        } finally Critical(previous)
    }
    UpdateItemDrag(drag,index,x,y,isPanel) {
        if index && index!=this.openIndex {
            if index!=drag.hoverIndex {
                drag.hoverIndex := index, drag.hoverAt := A_TickCount
            } else if A_TickCount-drag.hoverAt>=Max(150,this.settings.hoverMs) {
                ; Keep the source identity across a temporary panel switch.
                previous := A_IsCritical
                Critical("On")
                try this.OpenPanel(index,false,true)
                catch as err {
                    this.drag := 0
                    this.ClearItemPreview()
                    this.RestoreItemDragPin(drag)
                    TrayTip(err.Message,"DesktopPortals — could not open destination")
                } finally Critical(previous)
                drag.hoverIndex := 0
            }
            if this.panel
                this.panel.SetDropMarker(0)
            return
        }
        drag.hoverIndex := 0
        if this.panel
            this.panel.SetDropMarker(isPanel ? this.panel.DropInsertion(x,y) : 0)
    }
    RestoreItemDragPin(drag) {
        if !drag.wasPinned || this.IsHidden() || this.visibilityMotion
            return
        if this.panel && this.panel.name=drag.sourceName && this.pinned
            return
        for i,name in this.names {
            if name=drag.sourceName {
                if !DirExist(this.repo.root "\" name)
                    return
                try {
                    if !this.panel || this.panel.name!=name
                        this.OpenPanel(i,false)
                    this.pinned := true
                    this.Place()
                } catch as err
                    TrayTip(err.Message,"DesktopPortals — could not restore pin")
                return
            }
        }
    }
    FinishItemDrag(drag,x,y,hwnd) {
        view := this.ItemDragSource(drag)
        if this.panel
            this.panel.SetDropMarker(0)
        this.lastInteraction := A_TickCount, this.leftAt := 0
        this.candidate := 0
        moved := drag.moved || Abs(x-drag.x)>drag.threshold || Abs(y-drag.y)>drag.threshold
        if !view {
            this.RestoreItemDragPin(drag)
            return
        }
        if !moved {
            if this.panel=view && hwnd=drag.hwnd && view.page=drag.page && view.Hit(x,y)=drag.action
                this.ActivatePanel(drag.hwnd,drag.action,drag.page)
            return
        }
        try {
            destIndex := hwnd=this.toolbar.gui.Hwnd ? this.toolbar.TabAt(x,y) : 0
            destView := this.panel && hwnd=this.panel.gui.Hwnd ? this.panel : 0
            if destView {
                marker := destView.DropInsertion(x,y)
                if !marker
                    return
                destIndex := this.openIndex
            }
            if !destIndex
                return
            destName := this.names[destIndex]
            if destName=drag.sourceName {
                if !destView
                    return ; releasing on the source header is not a reorder
                target := PortalRepository.InsertionDestination(view.items.Length,drag.index,marker.boundary)
                if target=drag.index
                    return
                names := this.ViewItemNames(view)
                actual := this.repo.ItemOrder(view.name)
                if actual.Length!=names.Length
                    throw Error("Portal contents changed; try again.")
                for i,current in actual
                    if StrCompare(current,names[i],true)!=0
                        throw Error("Portal order changed; try again.")
                order := PortalRepository.MoveItem(names,drag.index,target)
                this.repo.SaveItemOrder(view.name,order)
                this.ReloadOrderedView(view.name)
                return
            }
            ; Header release appends; releasing on a panel uses its insertion marker.
            result := this.repo.TransferItem(drag.sourceName,drag.path,destName,destView?marker.boundary:0,destView?this.ViewItemNames(destView):0)
            this.ReloadOrderedView(drag.sourceName)
            this.ReloadOrderedView(destName)
            if !drag.wasPinned {
                if this.openIndex!=destIndex
                    this.OpenPanel(destIndex,false)
                if this.panel && this.panel.name=destName
                    this.panel.RenderPage(Ceil(result.position/this.panel.perPage))
            }
        } catch as err {
            TrayTip(err.Message,"DesktopPortals — could not move item")
        } finally this.RestoreItemDragPin(drag)
    }
    ViewItemNames(view) {
        names := []
        for item in view.items {
            SplitPath(item.path,&filename)
            names.Push(filename)
        }
        return names
    }
    ResetItemOrder(name) {
        try {
            this.repo.SaveItemOrder(name,[])
            this.ReloadOrderedView(name)
        } catch as err
            MsgBox(err.Message,"DesktopPortals — Item order","Icon!")
    }
    ReloadOrderedView(name) {
        if this.outgoing && this.outgoing.name=name
            this.FinishOutgoing()
        if !this.cache.Has(name)
            return
        view := this.cache[name], items := this.repo.Items(name)
        if view.items.Length=items.Length {
            view.ReorderItems(items)
            this.signatures[name] := this.repo.Signature(name)
            return
        }
        ; An external Explorer edit may have changed the count mid-drag.
        reopen := this.panel && this.panel.name=name ? this.openIndex : 0
        keepPin := reopen && this.pinned
        if reopen
            this.ClosePanel()
        view.Destroy()
        this.cache.Delete(name), this.signatures.Delete(name)
        if reopen {
            this.OpenPanel(reopen,false)
            this.pinned := keepPin
            this.Place()
        }
    }
    ; Startup and on-demand opening share the existing view cache.
    EnsurePanel(index) {
        name := this.names[index]
        if !this.cache.Has(name) {
            view := PortalView(this.settings,this.toolbar.tabs[index],this.toolbar,this.repo.Items(name),this.launchFn,this.contextFn,ObjBindMethod(this,"DropOnPanel",name))
            try signature := this.repo.Signature(name)
            catch as err {
                view.Destroy()
                throw err
            }
            this.cache[name] := view, this.signatures[name] := signature
        }
        return this.cache[name]
    }
    PreloadStartup() {
        ; Prepare hidden first-page views once, before interaction timers.
        for index,name in this.names {
            ; A failed preload must not abort startup or prevent other views
            ; from being prepared. The failed portal can still open on demand.
            try this.EnsurePanel(index)
            catch
                continue
        }
    }
    OpenPanel(index, animate := true, preserveDrag := false) {
        if index < 1 || index > this.names.Length
            return
        next := this.EnsurePanel(index), previous := this.panel
        now := A_TickCount
        ; One departing panel at most. A rapid third choice never queues.
        ; Re-selecting the departing panel reverses its current crop.
        returning := this.outgoing && next=this.outgoing
        parallel := animate && !preserveDrag && !this.drag && !this.pinned && !this.visibilityMotion
            && !ShellDropTarget.Dragging() && this.settings.animatePortalClosing && this.settings.animationMs>0 && Application.CanParallelPanels(previous,next)
        if parallel && returning && previous.visibleHeight<=1 {
            ; The newly opened panel has not grown yet: discard just that
            ; frame and resume the departing view without a restart.
            previous.Hide()
            this.outgoing := 0, this.panel := next
            this.openIndex := index, this.leftAt := 0
            this.toolbar.Highlight(index,next)
            next.ResumeOpening(now)
            this.Place()
            return
        }
        if parallel && previous.BeginClose(now) {
            if returning
                this.outgoing := 0
            else
                this.FinishOutgoing(false)
            this.outgoing := previous, this.panel := next
            this.openIndex := index, this.leftAt := 0
            this.toolbar.Highlight(index,next,previous)
            if returning
                next.ResumeOpening(now)
            else
                next.Show(true)
            this.Place()
            return
        }
        this.ClosePanel(preserveDrag)
        this.panel := next
        this.openIndex := index, this.leftAt := 0
        this.toolbar.Highlight(index,this.panel)
        this.panel.Show(animate)
        this.Place()
    }
    static CanParallelPanels(a,b) {
        if !a || !b || a=b || a.upward!=b.upward
            return false
        ; Legacy helpers cannot share the material. Full bounds (not only the
        ; current crop) must be disjoint to prevent foreground bleed/double tint.
        if (a.backdrop && !(a.backdrop is CompositionPanelBackdrop)) || (b.backdrop && !(b.backdrop is CompositionPanelBackdrop))
            return false
        return !(a.x<b.x+b.width && b.x<a.x+a.width && a.y<b.y+b.height && b.y<a.y+a.height)
    }
    FinishOutgoing(refresh := true) {
        if !this.outgoing
            return
        old := this.outgoing, this.outgoing := 0
        old.Hide()
        if refresh && this.toolbar
            this.toolbar.Highlight(this.openIndex,this.panel)
    }
    BeginPanelClose(now) {
        if !this.panel || this.pinned || this.visibilityMotion
            return
        if !this.panel.BeginClose(now)
            this.ClosePanel()
    }
    AdvancePanelMotion(now) {
        if this.outgoing && this.outgoing.Advance(now)
            this.FinishOutgoing()
        if this.panel && this.panel.Advance(now)
            this.ClosePanel()
    }
    ClosePanel(preserveDrag := false) {
        this.FinishOutgoing(false)
        if !preserveDrag {
            this.ClearItemPreview()
            if this.drag && this.drag.kind="item"
                this.drag := 0
        }
        if this.panel
            this.panel.Hide()
        this.panel := 0, this.openIndex := 0, this.pinned := false, this.leftAt := 0
        if this.toolbar
            this.toolbar.Highlight(0)
    }
    Reorder(from, target, after) {
        order := this.names.Clone()
        insert := target + (after ? 1 : 0)
        name := order.RemoveAt(from)
        if from < insert
            insert--
        order.InsertAt(Max(1,Min(order.Length+1,insert)),name)
        old := this.settings.order
        this.settings.order := order
        try this.repo.SaveCategoryOrder(order)
        catch as err {
            this.settings.order := old
            TrayTip(err.Message,"DesktopPortals — could not save order")
            return
        }
        try this.settings.Save() ; legacy settings mirror
        this.Build()
    }
    Watch() {
        if this.busy || this.menuOpen || this.drag || this.moveDrag || (this.pressed && this.MouseButtons()) || this.settingsView || this.visibilityMotion || ShellDropTarget.Busy()
            return
        this.busy := true
        try {
            snapshot := 0
            try snapshot := MonitorIdentity.Capture()
            if snapshot && snapshot.signature!=this.monitorTopology {
                ; Windows may expose intermediate configurations while a cable,
                ; dock or driver settles. Require two identical 2-second samples.
                if snapshot.signature!=this.pendingMonitorTopology {
                    this.pendingMonitorTopology := snapshot.signature
                    return
                }
                ; Rebuild cached panel geometry and the fixed Composition envelope.
                ; Never overwrite the stored preference with the temporary fallback.
                this.Build(snapshot)
                return
            }
            this.pendingMonitorTopology := ""
            this.settings.order := this.repo.CategoryOrder(this.settings.order)
            names := this.repo.Ordered(this.settings.order)
            changed := names.Length != this.names.Length
            if !changed {
                for i, name in names {
                    if StrCompare(name,this.names[i],true) != 0 {
                        changed := true
                        break
                    }
                }
            }
            if changed {
                this.Build()
                return
            }
            stale := []
            for name, view in this.cache {
                if this.repo.Signature(name) != this.signatures[name]
                    stale.Push(name)
            }
            for name in stale {
                if this.outgoing && this.outgoing.name=name
                    this.FinishOutgoing()
                pinnedIndex := this.pinned && this.panel && this.panel.name=name ? this.openIndex : 0
                if this.panel && this.panel.name=name
                    this.ClosePanel()
                this.cache[name].Destroy()
                this.cache.Delete(name), this.signatures.Delete(name)
                if pinnedIndex {
                    this.OpenPanel(pinnedIndex,false)
                    this.pinned := true
                    this.Place()
                }
            }
        } finally this.busy := false
    }
    Refresh() {
        if this.busy
            return
        this.busy := true
        try this.Build()
        finally this.busy := false
    }
    LaunchItem(path) {
        ; Only item activation uses this preference, never navigation or tray commands.
        this.Launch(path,true,this.settings.snap && this.settings.hideAfterLaunch)
    }
    Launch(path, close := true, hideAfter := false) {
        if close && !hideAfter {
            if this.mode = "Overlay"
                this.ToDesktop()
            else if !this.pinned
                this.ClosePanel()
        }
        previous := this.menuOpen
        this.menuOpen := true
        try {
            ; Hold the interaction timer until the hide transition owns the panel.
            ; ShellExecute can transfer foreground before returning.
            this.repo.Launch(path)
            if hideAfter && !this.IsHidden()
                this.BeginVisibilityHide("Hidden")
            else
                this.ReleaseDesktopReveal()
            return true
        } catch as err {
            MsgBox(err.Message,"DesktopPortals","Icon!")
            return false
        } finally this.menuOpen := previous
    }
    ToggleAutoHideToolbar() {
        if !this.settings.snap
            return
        previous := this.settings.autoHideToolbar
        this.settings.autoHideToolbar := !previous
        try this.settings.Save()
        catch as err {
            this.settings.autoHideToolbar := previous
            MsgBox(err.Message,"DesktopPortals — Settings","Icon!")
            return
        }
        this.lastInteraction := A_TickCount
        if !this.settings.autoHideToolbar {
            this.CancelIdleHide()
            if this.mode="AutoHidden"
                this.RevealAuto()
        }
        if this.settingsView {
            this.settingsView.autoHideToolbar.Value := this.settings.autoHideToolbar
            this.settingsView.UpdateAutoHideFields()
        }
    }
    Context(gui, ctrl, item, rightClick, x, y) {
        if this.outgoing && gui.Hwnd=this.outgoing.gui.Hwnd
            return
        if this.visibilityMotion || (this.drag && this.drag.kind="item")
            return
        this.FinishOutgoing()
        MouseGetPos(&sx,&sy)
        index := gui.Hwnd = this.toolbar.gui.Hwnd ? this.toolbar.TabAt(sx,sy) : this.openIndex
        contextMenu := Menu()
        if this.panel && gui.Hwnd=this.panel.gui.Hwnd {
            action := this.panel.Hit(sx,sy)
            if action>0 && (tile := this.panel.ItemAt(action)) {
                portalName := this.panel.name, itemPath := tile.path
                contextMenu.Add("Rename item…", (*) => this.EditItem(portalName,itemPath,false))
                contextMenu.Add("Delete item…", (*) => this.EditItem(portalName,itemPath,true))
                contextMenu.Add("Change icon…", (*) => this.EditCustomIcon(portalName,itemPath,false))
                if PortalRepository.FindIcon(itemPath)!=""
                    contextMenu.Add("Reset custom icon", (*) => this.EditCustomIcon(portalName,itemPath,true))
                contextMenu.Add()
            }
        }
        if index {
            name := this.names[index]
            contextMenu.Add("Open source folder", (*) => this.Launch(this.repo.root "\" name))
            contextMenu.Add("Delete portal…", (*) => this.DeletePortal(name))
            contextMenu.Add("Pin portal", (*) => this.Pin(index))
            if this.pinned && this.openIndex=index
                contextMenu.Check("Pin portal")
            contextMenu.Add("Reset item order", (*) => this.ResetItemOrder(name))
            contextMenu.Add()
        }
        contextMenu.Add("Create portal", (*) => this.CreatePortal())
        contextMenu.Add("Refresh portals", (*) => this.Refresh())
        contextMenu.Add("Settings", (*) => this.OpenSettings())
        contextMenu.Add()
        contextMenu.Add("Auto-hide toolbar", (*) => this.ToggleAutoHideToolbar())
        if this.settings.autoHideToolbar
            contextMenu.Check("Auto-hide toolbar")
        if !this.settings.snap
            contextMenu.Disable("Auto-hide toolbar")
        contextMenu.Add("Hide toolbar", (*) => this.ToggleHidden())
        contextMenu.Add()
        contextMenu.Add("Exit", (*) => ExitApp())
        this.menuOpen := true
        try contextMenu.Show()
        finally this.menuOpen := false
    }
    EditCustomIcon(name,path,reset) {
        previous := this.menuOpen, this.menuOpen := true
        try {
            if reset {
                if MsgBox("Restore the original Windows icon? The managed copy will be recycled.","DesktopPortals — Reset icon","YesNo Icon! Default2")!="Yes"
                    return
                this.repo.ResetCustomIcon(name,path)
            } else {
                owner := this.panel ? this.panel.gui.Hwnd : this.toolbar.gui.Hwnd
                selection := IconLibrary.Pick(owner)
                if !selection
                    return
                IconLibrary.Apply(this.repo,name,path,selection)
            }
            this.ReloadOrderedView(name)
        } catch as err {
            MsgBox(err.Message,"DesktopPortals — Custom icon","Icon!")
        } finally this.menuOpen := previous
    }
    EditItem(name,path,remove) {
        this.FinishOutgoing()
        previous := this.menuOpen, this.menuOpen := true
        try {
            path := this.repo.ItemPath(name,path)
            SplitPath(path,&file,,&ext,&base)
            if remove {
                if MsgBox("Recycle this portal item?`n`n" file "`n`nShortcut targets are not deleted. Actual files/folders inside Portals will be removed. Windows may permanently delete items if the Recycle Bin is unavailable.","DesktopPortals — Delete item","YesNo Icon! Default2")!="Yes"
                    return
                this.repo.DeleteItem(name,path)
            } else {
                label := DirExist(path) || ext="" ? file : base
                result := InputBox("Enter a new name (file extension is preserved).","DesktopPortals — Rename item","w440 h145",label)
                if result.Result!="OK"
                    return
                this.repo.RenameItem(name,path,result.Value)
            }
            ; Invalidate only the affected portal, keep its pin and reopen it.
            reopen := this.panel && this.panel.name=name ? this.openIndex : 0
            keepPin := reopen && this.pinned
            if reopen
                this.ClosePanel()
            if this.cache.Has(name) {
                this.cache[name].Destroy()
                this.cache.Delete(name), this.signatures.Delete(name)
            }
            if reopen {
                this.OpenPanel(reopen,false)
                this.pinned := keepPin
                this.Place()
            }
        } catch as err {
            MsgBox(err.Message,"DesktopPortals — Portal item","Icon!")
        } finally this.menuOpen := previous
    }
    RenamePortal(oldName) {
        previous := this.menuOpen, this.menuOpen := true
        try {
            result := InputBox("Enter the new category name. The folder will be renamed immediately.","DesktopPortals — Rename portal","w460 h145",oldName)
            if result.Result!="OK"
                return ""
            newName := this.repo.RenamePortal(oldName,result.Value)
            if StrCompare(oldName,newName,true)=0
                return newName
            for i,name in this.settings.order
                if name=oldName
                    this.settings.order[i] := newName
            if this.settings.order.Length
                this.settings.order := this.repo.Ordered(this.settings.order)
            if this.hiddenPinName=oldName
                this.hiddenPinName := newName
            ; Reopen a renamed pinned portal after rebuilding the views.
            if this.pinned && this.panel && this.panel.name=oldName {
                this.hiddenPinName := newName
                this.ClosePanel()
            }
            try {
                this.repo.SaveCategoryOrder(this.settings.order)
                this.settings.Save()
            } catch as err
                TrayTip("Portal renamed; could not save order: " err.Message,"DesktopPortals")
            this.Build()
            return newName
        } catch as err {
            MsgBox(err.Message,"DesktopPortals — Rename portal","Icon!")
            return ""
        } finally this.menuOpen := previous
    }
    DeletePortal(name) {
        previous := this.menuOpen, this.menuOpen := true
        try {
            path := this.repo.DeletePath(name)
            content := this.repo.HasContents(name)
            warning := "Remove the entire portal folder?`n`n" path
            if content
                warning .= "`n`nThis folder contains items. All its contents will be removed. Shortcut targets outside this folder are not touched."
            warning .= "`n`nWindows will attempt to recycle the folder. On drives without a Recycle Bin, Windows may delete it permanently."
            if MsgBox(warning,"DesktopPortals — Delete portal","YesNo Icon! Default2")!="Yes"
                return false
            if this.panel && this.panel.name=name
                this.ClosePanel()
            this.repo.Delete(name)
            for i,current in this.settings.order {
                if current=name {
                    this.settings.order.RemoveAt(i)
                    break
                }
            }
            try {
                this.repo.SaveCategoryOrder(this.settings.order)
                this.settings.Save()
            } catch as err
                TrayTip("Portal deleted; could not save order: " err.Message,"DesktopPortals")
            this.Build()
            return true
        } catch as err {
            MsgBox(err.Message,"DesktopPortals — Delete portal","Icon!")
            return false
        } finally this.menuOpen := previous
    }
    CreatePortal(paths := unset) {
        previous := this.menuOpen
        this.menuOpen := true
        try {
            if !this.pinned
                this.ClosePanel()
            result := InputBox("Name the new portal. A folder will be created inside Portals.","DesktopPortals — New portal","w420 h145")
            if result.Result != "OK"
                return
            name := this.repo.Create(result.Value)
            if IsSet(paths)
                this.ReportDrops(this.repo.AddFiles(name,paths))
            this.Build()
        } catch as err {
            MsgBox(err.Message,"DesktopPortals","Icon!")
        } finally this.menuOpen := previous
    }
    DropOnToolbar(gui, ctrl, paths, x, y) {
        if this.visibilityMotion {
            if this.visibilityMotion.target="Hidden"
                return
            if !this.CancelIdleHide()
                this.FinishVisibilityMotion()
        }
        this.lastInteraction := A_TickCount
        if !this.names.Length {
            this.CreatePortal(paths)
            return
        }
        ; DropFiles coordinates are client pixels (-DPIScale).
        index := this.toolbar.TabAt(this.toolbar.x+x,this.toolbar.y+y)
        if index
            this.Import(this.names[index],paths)
        else
            TrayTip("Drop onto a category or its open panel.","DesktopPortals")
    }
    DropOnPanel(name, gui, ctrl, paths, x, y) {
        if this.outgoing && name=this.outgoing.name
            return
        if this.visibilityMotion {
            if this.visibilityMotion.target="Hidden"
                return
            if !this.CancelIdleHide()
                this.FinishVisibilityMotion()
        }
        this.lastInteraction := A_TickCount
        this.Import(name,paths)
    }
    Import(name,paths) {
        this.FinishOutgoing()
        previous := this.menuOpen
        this.menuOpen := true
        try {
            this.ReportDrops(this.repo.AddFiles(name,paths))
            keepPin := this.pinned && this.panel && this.panel.name=name
            if this.cache.Has(name) {
                if this.panel && this.names[this.openIndex] = name
                    this.ClosePanel()
                this.cache[name].Destroy()
                this.cache.Delete(name), this.signatures.Delete(name)
            }
            if !this.pinned {
                for i,current in this.names {
                    if current = name {
                        this.OpenPanel(i,!keepPin)
                        if keepPin {
                            this.pinned := true
                            this.Place()
                        }
                        break
                    }
                }
            }
        } catch as err {
            MsgBox(err.Message,"DesktopPortals","Icon!")
        } finally this.menuOpen := previous
    }
    ReportDrops(failures) {
        if !failures.Length
            return
        msg := "Some items could not be added:`n"
        for failure in failures
            msg .= "`n" failure
        MsgBox(msg,"DesktopPortals","Icon!")
    }
    PointerAction(hwnd,x,y) {
        if this.panel && hwnd=this.panel.gui.Hwnd
            return this.panel.Hit(x,y)
        if this.toolbar && hwnd=this.toolbar.gui.Hwnd
            return this.toolbar.ActionAt(x,y)
        return ""
    }
    OnPointerDown(wParam,lParam,msg,hwnd) {
        if this.settingsView || this.menuOpen || !this.toolbar || this.visibilityMotion || (this.panel && (this.panel.updating || this.panel.rendering))
            return
        MouseGetPos(&x,&y,&under)
        if under!=hwnd
            return
        if this.outgoing && hwnd=this.outgoing.gui.Hwnd
            return 0
        this.FinishOutgoing()
        action := this.PointerAction(hwnd,x,y)
        if this.drag && this.drag.kind="item" {
            this.drag := 0
            this.ClearItemPreview()
            if this.panel
                this.panel.SetDropMarker(0)
        }
        this.pressed := 0
        ; Start category drag from the actual mouse-down message. The timer
        ; only tracks movement/release, so a quick press cannot be missed.
        if hwnd=this.toolbar.gui.Hwnd && !this.settings.locked {
            index := this.toolbar.TabAt(x,y)
            if index {
                this.drag := {kind:"category",index:index,x:x,y:y,moved:false}
                return 0
            }
        }
        if this.panel && hwnd=this.panel.gui.Hwnd && IsInteger(action) && action>0 {
            tile := this.panel.ItemAt(action)
            if !tile
                return
            this.drag := {kind:"item",hwnd:hwnd,index:(this.panel.page-1)*this.panel.perPage+action,action:action,page:this.panel.page,revision:this.panel.revision,x:x,y:y,moved:false,
                sourceName:this.panel.name,path:tile.path,wasPinned:this.pinned,threshold:Max(1,Round(5*this.panel.scale)),hoverIndex:0,hoverAt:0}
            return 0
        }
        if action="move" && !this.settings.snap {
            this.ClosePanel()
            for name, view in this.cache
                view.Destroy()
            this.cache.Clear(), this.signatures.Clear()
            this.moveDrag := {x:x,y:y,barX:this.toolbar.x,barY:this.toolbar.y}
            this.candidate := 0
            return 0
        }
        if action!="" && action!=0 {
            this.pressed := {hwnd:hwnd,action:action,page:this.panel && hwnd=this.panel.gui.Hwnd ? this.panel.page : 0}
            return 0
        }
    }
    OnPointerUp(wParam,lParam,msg,hwnd) {
        if this.visibilityMotion || !this.toolbar
            return
        if this.drag && (hwnd=this.toolbar.gui.Hwnd || (this.drag.kind="item" && (hwnd=this.drag.hwnd || (this.panel && hwnd=this.panel.gui.Hwnd)))) {
            MouseGetPos(&x,&y,&under)
            ; Finish after the window message returns, because Reorder rebuilds the GUI.
            SetTimer(ObjBindMethod(this,"FinishDrag",x,y,under,this.drag),-1)
            return 0
        }
        if !this.pressed
            return
        pressed := this.pressed, this.pressed := 0
        MouseGetPos(&x,&y,&under)
        if under!=hwnd || pressed.hwnd!=hwnd || this.PointerAction(hwnd,x,y)!=pressed.action
            return
        if pressed.page && this.panel && this.panel.page=pressed.page {
            ; Let the message complete before opening a file or destroying a view.
            SetTimer(ObjBindMethod(this,"ActivatePanel",hwnd,pressed.action,pressed.page),-1)
        } else if pressed.action="create"
            SetTimer(ObjBindMethod(this,"CreatePortal"),-1)
        return 0
    }
    ActivatePanel(hwnd,action,page) {
        if this.visibilityMotion || this.IsHidden()
            return
        if this.panel && this.panel.gui.Hwnd=hwnd && this.panel.page=page
            this.panel.Activate(action)
    }
    SavePosition() {
        MonitorGetWorkArea(this.settings.ActiveMonitor(),&l,&t,&r,&b)
        scale := A_ScreenDPI/96
        oldX := this.settings.offsetX, oldY := this.settings.offsetY
        this.settings.offsetX := Round((this.toolbar.x-ToolbarView.AnchorX(this.settings.alignment,l,r,this.toolbar.width))/scale)
        this.settings.offsetY := Round((this.toolbar.y-t)/scale)
        try this.settings.Save()
        catch as err {
            this.settings.offsetX := oldX, this.settings.offsetY := oldY
            TrayTip(err.Message,"DesktopPortals — could not save position")
        }
    }
    OnCursor(wParam,lParam,msg,hwnd) {
        if this.settingsView || this.menuOpen
            return
        MouseGetPos(&x,&y,&under)
        if under!=hwnd
            return
        if this.drag && this.drag.kind="item" && this.drag.moved && this.toolbar && (hwnd=this.toolbar.gui.Hwnd || (this.panel && hwnd=this.panel.gui.Hwnd)) {
            DllCall("User32\SetCursor","Ptr",DllCall("User32\LoadCursorW","Ptr",0,"Ptr",32512,"Ptr"),"Ptr")
            return 1
        }
        action := this.PointerAction(hwnd,x,y)
        ; Headers use the ordinary arrow even when reordering is enabled.
        ; The dedicated floating-bar grip is the only four-way cursor target.
        if action!="" && action!=0 {
            listItem := this.panel && hwnd=this.panel.gui.Hwnd && this.panel.listMode
            cursor := DllCall("User32\LoadCursorW","Ptr",0,"Ptr",action="move"?32646:(listItem?32512:32649),"Ptr")
            DllCall("User32\SetCursor","Ptr",cursor,"Ptr")
            return 1
        }
        if this.toolbar && hwnd=this.toolbar.gui.Hwnd && this.toolbar.TabAt(x,y) {
            DllCall("User32\SetCursor","Ptr",DllCall("User32\LoadCursorW","Ptr",0,"Ptr",32512,"Ptr"),"Ptr")
            return 1
        }
    }
    OnWheel(wParam,lParam,msg,hwnd) {
        if !this.panel || this.menuOpen || this.panel.animating || this.panel.updating || this.panel.rendering || this.visibilityMotion
            return
        MouseGetPos(&x,&y,&under)
        if under != this.panel.gui.Hwnd
            return
        delta := (wParam>>16)&0xFFFF
        if delta & 0x8000
            delta -= 0x10000
        if delta {
            if this.drag && this.drag.kind="item" {
                this.drag.moved := true
                this.panel.SetDropMarker(0)
            }
            this.panel.ChangePage(delta>0 ? -1 : 1)
        }
        return 0
    }
    Pin(index) {
        this.FinishOutgoing()
        if this.pinned && this.openIndex = index {
            this.pinned := false, this.leftAt := 0
            ; Unpin immediately restores the ordinary desktop/overlay Z-order.
            this.Place()
            return
        }
        if this.openIndex != index
            this.OpenPanel(index,false)
        if this.panel {
            this.panel.FinishAnimation()
            this.pinned := true, this.leftAt := 0
            this.Place()
        }
    }
    OpenSettings(fromTray := false) {
        this.ReleaseDesktopReveal()
        if this.drag && this.drag.kind="item" {
            drag := this.drag, this.drag := 0
            this.ClearItemPreview()
            if this.panel
                this.panel.SetDropMarker(0)
            this.RestoreItemDragPin(drag)
        }
        this.FinishVisibilityMotion()
        if this.settingsView {
            this.settingsView.gui.Show()
            return
        }
        if this.mode = "Overlay"
            this.ToDesktop()
        else if !this.pinned
            this.ClosePanel()
        area := fromTray ? SettingsDialogLayout.TrayArea() : SettingsDialogLayout.MonitorArea(this.settings.ActiveMonitor())
        this.settingsView := SettingsView(this,area)
    }
    ApplySettings(cfg) {
        s := this.settings
        old := {}
        for key, value in cfg.OwnProps()
            old.%key% := s.%key%
        orderWritten := false
        hotkeysChanged := cfg.overlayKey != s.overlayKey || cfg.settingsKey != s.settingsKey || cfg.visibilityKey != s.visibilityKey
        if hotkeysChanged
            this.hotkeys.Clear()
        try {
            if hotkeysChanged {
                this.hotkeys.Register(1,cfg.overlayKey)
                this.hotkeys.Register(2,cfg.settingsKey)
                this.hotkeys.Register(3,cfg.visibilityKey)
            }
            for key, value in cfg.OwnProps()
                s.%key% := value
            this.repo.SaveCategoryOrder(s.order)
            orderWritten := true
            s.Save()
        } catch as err {
            if orderWritten
                try this.repo.SaveCategoryOrder(old.order)
            if hotkeysChanged
                this.hotkeys.Clear()
            for key, value in old.OwnProps()
                s.%key% := value
            if hotkeysChanged {
                try this.hotkeys.Register(1,old.overlayKey)
                try this.hotkeys.Register(2,old.settingsKey)
                try this.hotkeys.Register(3,old.visibilityKey)
            }
            throw err
        }
        this.Refresh()
    }
    Shutdown(*) {
        SetTimer(this.tickFn,0), SetTimer(this.watchFn,0)
        this.FinishOutgoing(false)
        this.ClearItemPreview()
        OnMessage(0x20,this.cursorFn,0)
        OnMessage(0x20A,this.wheelFn,0)
        OnMessage(0x201,this.downFn,0)
        OnMessage(0x202,this.upFn,0)
        if this.HasOwnProp("hotkeys")
            this.hotkeys.Dispose()
        for name, view in this.cache
            view.Destroy()
        if this.toolbar
            this.toolbar.Destroy()
        ShellDropTarget.Stop()
        LayeredCanvas.Stop()
    }
}
