class ToolbarView {
    __New(settings, names, onContext, onDrop, visible := true) {
        this.settings := settings, this.palette := settings.Palette()
        this.gui := Gui("-Caption +ToolWindow +E0x08080000 -DPIScale", "DesktopPortals — Toolbar")
        this.tabs := [], this.active := 0, this.join := 0, this.hoverAction := "", this.insertionMarker := 0
        this.gui.OnEvent("ContextMenu", onContext)
        this.dropTarget := 0
        this.scale := A_ScreenDPI/96, s := this.scale
        monitor := settings.ActiveMonitor()
        MonitorGet(monitor,&ml,&mt,&mr,&mb)
        MonitorGetWorkArea(monitor,&left,&top,&right,&bottom)
        h := Round(settings.headerHeight*s), gap := Round(4*s)
        gripW := settings.snap ? 0 : Round(26*s)
        maxWidth := Max(100,right-left), room := Max(1,maxWidth-gripW)
        x := gripW, y := 0, used := x
        this.grip := {x:0,y:0,w:gripW,h:h}
        w := PortalLayout.HeaderWidth(settings,s,room)
        for name in names {
            if x+w > maxWidth && x>gripW {
                x := gripW, y += h+gap
            }
            this.tabs.Push({name:name,x:x,y:y,w:w,h:h,leftEdge:x,rightEdge:x+w})
            x += w, used := Max(used,x)
        }
        if !names.Length {
            w := Min(room,Round(248*s))
            this.add := {x:x,y:y,w:w,h:h}
            used := x+w
        }
        this.width := used, this.height := y+h, this.visibleHeight := y+h
        this.x := Max(left,Min(ToolbarView.AnchorX(settings.alignment,left,right,this.width)+Round(settings.offsetX*s),right-this.width))
        this.y := settings.snap ? mt : Max(top,Min(top+Round(settings.offsetY*s),bottom-this.height))
        this.canvas := LayeredCanvas(this.width,this.height)
        this.backdrop := CompositionBackdrop.Create(settings,this.gui.Hwnd)
        this.palette := settings.Palette(CompositionBackdrop.UsesSharedTint(this.backdrop))
        this.gui.Show(Format("Hide x{} y{} w{} h{}",this.x,this.y,this.width,this.height))
        this.Render()
        this.dropTarget := ShellDropTarget.Attach(this.gui,onDrop)
        if visible
            this.Show()
    }
    RefreshMaterialPalette() {
        shared := CompositionBackdrop.UsesSharedTint(this.backdrop)
        if this.palette.sharedTint=shared
            return false
        this.palette := this.settings.Palette(shared)
        return true
    }
    Render() {
        this.RefreshMaterialPalette()
        c := this.canvas, s := this.scale, fg := LayeredCanvas.Color(this.palette.fg)
        ; The active tab uses the same fill as the panel. Do not repaint an
        ; identical tint with SourceCopy, which can disturb the edge alpha.
        c.Surface(this.settings,this.palette,this.settings.snap,this.join,0,CompositionBackdrop.WantsAA(this.backdrop))
        for i,t in this.tabs {
            c.Text(t.name,t.x+Round(4*s),t.y,t.w-Round(8*s),t.h,fg,Round(14*s),0,true,false,false,Round(12*s))
            if this.settings.separators && i<this.tabs.Length && this.tabs[i+1].y=t.y {
                sx := t.rightEdge
                inset := Min(Round(7*s), (t.h-2)//2)
                c.Fill(sx,t.y+inset,Max(1,Round(s)),t.h-2*inset,c.BorderColor(this.settings,this.palette))
            }
        }
        if this.HasOwnProp("add") {
            t := this.add
            c.Text("+ Create your first portal",t.x,t.y,t.w,t.h,fg,Round(14*s),this.hoverAction="create"?4:0,true,false,false,Round(12*s))
        }
        if this.grip.w {
            ; Six small dots make the dedicated move handle distinct from category reordering.
            for i in [0,1,2] {
                for j in [0,1]
                    c.Fill(this.grip.x+Round((9+j*6)*s),this.grip.y+(this.grip.h-Round(14*s))//2+Round(i*6*s),Max(2,Round(2*s)),Max(2,Round(2*s)),fg)
            }
        }
        if this.insertionMarker {
            t := this.tabs[this.insertionMarker.index]
            lineX := this.insertionMarker.after ? t.rightEdge-2 : t.leftEdge
            c.Fill(Max(0,Min(this.width-2,lineX)),t.y+Round(4*s),Max(2,Round(2*s)),t.h-Round(8*s),fg)
        }
        this.PresentFrame()
    }
    PresentFrame() {
        n := Max(1,Min(this.height,this.visibleHeight))
        try this.canvas.Present(this.gui.Hwnd,this.x,this.y,n,this.height-n)
        catch as err {
            if n=this.height
                throw err
            this.visibleHeight := this.height
            this.canvas.Present(this.gui.Hwnd,this.x,this.y)
        }
        this.SyncBackdrop()
    }
    SyncBackdrop() {
        if this.backdrop
            this.backdrop.Sync(this.x,this.y,this.width,this.height,this.visibleHeight,this.height-this.visibleHeight,this.settings.snap,this.join)
        ; A runtime Composition failure removes the material; immediately
        ; repaint with the original tint instead of leaving near-zero alpha.
        if this.RefreshMaterialPalette()
            this.Render()
    }
    Show() {
        this.gui.Show("NA")
        this.SyncBackdrop()
    }
    Hide() {
        if this.backdrop
            this.backdrop.Hide()
        this.gui.Hide()
    }
    SetRevealHeight(n) {
        n := Max(1,Min(this.height,n))
        if n!=this.visibleHeight {
            this.visibleHeight := n
            this.PresentFrame()
        }
    }
    ShowFrame() {
        ; Preserve cropped geometry; Gui.Show can restore the full size.
        if !DllCall("User32\SetWindowPos","Ptr",this.gui.Hwnd,"Ptr",0,"Int",0,"Int",0,"Int",0,"Int",0,"UInt",0x57,"Int")
            throw OSError()
        this.SyncBackdrop()
    }
    static AnchorX(alignment,left,right,width) {
        return alignment="Left" ? left : alignment="Right" ? right-width : left+(right-left-width)//2
    }
    Insertion(index,after := false) {
        if !index && !this.insertionMarker
            return
        if index && this.insertionMarker && this.insertionMarker.index=index && this.insertionMarker.after=after
            return
        this.insertionMarker := index ? {index:index,after:after} : 0
        this.Render()
    }
    static Contains(rect,x,y) {
        return x>=rect.x && x<rect.x+rect.w && y>=rect.y && y<rect.y+rect.h
    }
    TabAt(x,y) {
        localX := x-this.x, localY := y-this.y
        for i,t in this.tabs {
            ; Include the horizontal padding so the divider defines the hitbox too.
            if localX>=t.leftEdge && localX<t.rightEdge && localY>=t.y && localY<t.y+t.h
                return i
        }
        return 0
    }
    ActionAt(x,y) {
        x -= this.x, y -= this.y
        if this.HasOwnProp("add") && ToolbarView.Contains(this.add,x,y)
            return "create"
        if this.grip.w && ToolbarView.Contains(this.grip,x,y)
            return "move"
        return ""
    }
    SetActionHover(action) {
        if action=this.hoverAction
            return
        previous := this.hoverAction, this.hoverAction := action
        if action="create" || previous="create"
            this.Render()
    }
    Highlight(index, panel := 0, outgoing := 0) {
        if index=this.active && !panel && !this.join
            return
        this.active := index, this.join := 0
        if panel {
            start := Max(0,panel.x-this.x), finish := Min(this.width,panel.x+panel.width-this.x)
            if finish>start
                this.join := {edge:panel.upward?"top":"bottom",start:start,end:finish}
        }
        if outgoing && this.join {
            start := Max(0,outgoing.x-this.x), finish := Min(this.width,outgoing.x+outgoing.width-this.x)
            if finish>start {
                a := this.join.start, b := this.join.end
                gapStart := Min(b,finish), gapEnd := Max(a,start)
                if gapEnd>gapStart
                    this.join.gap := {start:gapStart,end:gapEnd}
                this.join.start := Min(a,start), this.join.end := Max(b,finish)
            }
        }
        this.Render()
    }
    MoveTo(x,y) {
        MonitorGetWorkArea(this.settings.ActiveMonitor(),&l,&t,&r,&b)
        this.x := Max(l,Min(x,r-this.width)), this.y := Max(t,Min(y,b-this.height))
        ; Move without activation or Z-order changes, and without repainting the bitmap.
        DllCall("User32\SetWindowPos","Ptr",this.gui.Hwnd,"Ptr",0,"Int",this.x,"Int",this.y,"Int",0,"Int",0,"UInt",0x215,"Int")
        this.SyncBackdrop()
    }
    Destroy() {
        if this.backdrop
            this.backdrop.Dispose()
        if this.dropTarget
            this.dropTarget.Dispose()
        this.gui.Destroy()
        this.canvas.Dispose()
    }
}
