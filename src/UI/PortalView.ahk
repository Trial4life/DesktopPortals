class PortalView {
    __New(settings, tab, toolbar, items, onLaunch, onContext, onDrop) {
        this.gui := Gui("-Caption +ToolWindow +E0x08080000 -DPIScale", "DesktopPortals — " tab.name)
        this.palette := settings.Palette(), this.settings := settings, this.name := tab.name
        this.items := items, this.onLaunch := onLaunch, this.pages := Map(), this.page := 1, this.hover := 0
        this.animating := false, this.animStart := 0, this.visibleHeight := 0, this.dropMarker := 0
        this.closing := false, this.animFrom := 0
        this.updating := false, this.rendering := false, this.disposed := false, this.revision := 0
        this.gui.OnEvent("ContextMenu", onContext)
        this.dropTarget := 0
        this.scale := A_ScreenDPI/96, s := this.scale
        MonitorGetWorkArea(settings.ActiveMonitor(), &left,&top,&right,&bottom)
        this.listMode := PortalLayout.IsList(settings)
        ; List uses full-width hit regions and a separate decorative inset.
        ; Vertical margins affect the panel budget, not the height of any row.
        this.pad := this.listMode ? 0 : PortalLayout.Padding(s)
        this.bottomPad := this.listMode ? PortalLayout.ListMargin(s) : this.pad
        this.titleH := this.listMode ? PortalLayout.ListMargin(s) : Round(6*s), this.footerH := 0
        this.footerPad := PortalLayout.Padding(s)
        this.iconPx := Round((this.listMode?settings.listIconSize:settings.iconSize)*s)
        this.cellW := this.listMode ? PortalLayout.ListWidth(settings,s)-2*this.pad : PortalLayout.CellWidth(settings,s)
        this.cellH := this.listMode ? Round(SettingsStore.ListRowHeight(settings.listIconSize)*s) : this.iconPx+Round((settings.showLabels?52:20)*s)
        anchorX := toolbar.x+tab.leftEdge
        segmentWidth := tab.rightEdge-tab.leftEdge
        this.cols := PortalLayout.PanelColumns(settings,this.cellW,this.pad,segmentWidth,right-anchorX,items.Length)
        if settings.layoutMode="Vertical"
            width := segmentWidth
        else
            width := Min(right-left,Max(this.cols*this.cellW+2*this.pad,segmentWidth))
        this.cellW := this.listMode ? Max(1,width-2*this.pad) : Min(this.cellW,Max(1,(width-2*this.pad)//this.cols))
        this.x := Max(left,Min(anchorX,right-width))
        below := bottom-(toolbar.y+toolbar.height), above := toolbar.y-top
        upward := below < this.titleH+this.cellH+this.bottomPad && above > below
        this.upward := upward
        available := upward ? above : below
        sizing := PortalLayout.PageRows(settings,s,available,items.Length,this.cols,this.cellH,this.titleH,this.bottomPad)
        this.rows := sizing.rows, this.footerH := sizing.footer
        this.perPage := this.cols*this.rows
        this.pageCount := Max(1,Ceil(items.Length/this.perPage))
        listRowHeight := this.cellH
        if !items.Length
            this.cellH := Round(56*s)
        height := this.titleH+this.rows*this.cellH+this.footerH+this.bottomPad
        ; Keep the foreground windows exactly adjacent. The Acrylic helper
        ; alone owns the overlap; moving this HWND breaks JoinedFrame.
        this.y := upward ? Max(top,toolbar.y-height) : Min(bottom-height,toolbar.y+toolbar.height)
        this.y := Max(top,this.y)
        this.width := width, this.height := height, this.visibleHeight := height
        this.panelRadius := this.listMode ? PortalLayout.ListCornerRadius(settings,s,width,height,listRowHeight) : -1
        start := Max(0,toolbar.x+tab.leftEdge-this.x), finish := Min(width,toolbar.x+tab.rightEdge-this.x)
        if settings.layoutMode="Horizontal"
            start := Max(0,toolbar.x-this.x), finish := Min(width,toolbar.x+toolbar.width-this.x)
        this.join := finish>start ? {edge:upward?"bottom":"top",start:start,end:finish} : 0
        this.canvas := LayeredCanvas(width,height)
        this.backdrop := CompositionBackdrop.Create(settings,this.gui.Hwnd,toolbar.backdrop,true)
        this.palette := settings.Palette(CompositionBackdrop.UsesSharedTint(this.backdrop))
        this.toolbarBackdrop := toolbar.backdrop
        this.toolbarView := toolbar
        this.gui.Show(Format("Hide x{} y{} w{} h{}",this.x,this.y,width,height))
        this.RenderPage(1)
        this.dropTarget := ShellDropTarget.Attach(this.gui,onDrop)
    }
    BuildTiles(number,items) {
        tiles := [], start := (number-1)*this.perPage+1
        visible := Max(0,Min(this.perPage,items.Length-start+1))
        gridX := PortalLayout.GridX(this.width,this.cellW,this.cols)
        try {
            Loop visible {
                i := A_Index-1, item := items[start+i], row := i//this.cols
                x := gridX+Mod(i,this.cols)*this.cellW, y := this.titleH+row*this.cellH
                tile := {x:x,y:y,w:this.cellW,h:this.cellH,path:item.path,label:item.label,
                    image:LayeredCanvas.FromIcon(IconProvider.Get(item.path,this.iconPx,item.HasOwnProp("iconPath")?item.iconPath:""))}
                tiles.Push(tile)
            }
            return tiles
        } catch as err {
            for tile in tiles
                LayeredCanvas.FreeImage(tile.image)
            throw err
        }
    }
    CurrentTiles() {
        if this.disposed || this.updating
            return []
        return this.pages.Get(this.page,[])
    }
    ItemAt(index) {
        tiles := this.CurrentTiles()
        return index>0 && index<=tiles.Length ? tiles[index] : 0
    }
    RenderPage(number) {
        previous := A_IsCritical
        Critical("On")
        try {
            if this.disposed || this.updating || this.rendering
                return
            this.updating := true
            try {
                number := Max(1,Min(this.pageCount,number))
                ; Publish the page only after its complete tile array is ready.
                if !this.pages.Has(number)
                    this.pages[number] := this.BuildTiles(number,this.items)
                this.hover := 0, this.page := number, this.dropMarker := 0
            } finally this.updating := false
            this.Render()
        } finally Critical(previous)
    }
    Render() {
        previous := A_IsCritical
        Critical("On")
        try {
            if this.disposed || this.updating || this.rendering || !this.pages.Has(this.page)
                return
            this.rendering := true
            try this.DrawPage()
            finally this.rendering := false
        } finally Critical(previous)
    }
    RefreshMaterialPalette() {
        shared := CompositionBackdrop.UsesSharedTint(this.backdrop)
        if this.palette.sharedTint=shared
            return false
        this.palette := this.settings.Palette(shared)
        return true
    }
    DrawPage() {
        this.RefreshMaterialPalette()
        c := this.canvas, s := this.scale, fg := LayeredCanvas.Color(this.palette.fg)
        shade := 0
        if this.listMode && this.hover>0 && !this.dropMarker {
            hovered := this.ItemAt(this.hover)
            if hovered {
                shade := PortalLayout.ListHoverRect(this.settings,s,hovered,this.panelRadius)
                acrylic := this.backdrop && !this.backdrop.failed
                shade.neutral := ContrastPolicy.UseListHoverOverlay(this.settings.theme,acrylic)
                shade.color := shade.neutral ? ContrastPolicy.ListHoverOverlay(this.palette.bg) : LayeredCanvas.Color(this.palette.rowBg,Round(this.palette.rowOpacity*255/100))
                shade.overlay := true
            }
        }
        c.Surface(this.settings,this.palette,false,this.join,shade,CompositionBackdrop.WantsAA(this.backdrop),this.panelRadius)
        for i,tile in this.pages[this.page] {
            drawSize := Min(this.iconPx,this.cellW)
            if this.listMode {
                ; Preserve content alignment while the hit region spans the
                ; full width, including the decorative hover margins.
                inset := Round(14*s), gap := Round(8*s)
                iconX := tile.x+inset, labelX := iconX+drawSize+gap
                c.Image(tile.image,iconX,tile.y+(tile.h-drawSize)//2,drawSize,drawSize)
                rowFg := shade && i=this.hover && !shade.neutral ? LayeredCanvas.Color(this.palette.rowFg) : fg
                ; Single line, character ellipsis supplied by LayeredCanvas.
                labelW := tile.x+tile.w-labelX-inset
                if labelW>0
                    c.Text(tile.label,labelX,tile.y,labelW,tile.h,rowFg,Round(13*s),0,false,false,false,Round(12*s))
            } else {
                c.Image(tile.image,tile.x+(this.cellW-drawSize)//2,tile.y+Round(4*s),drawSize,drawSize)
                if this.settings.showLabels || !tile.image
                    c.Text(tile.label,tile.x+Round(3*s),tile.y+this.iconPx+Round(6*s),this.cellW-Round(6*s),Round(36*s),fg,Round(13*s),i=this.hover?4:0,true,true,true,Round(12*s))
            }
        }
        if this.dropMarker {
            m := this.dropMarker, stroke := Max(2,Round(2*s))
            if this.listMode {
                inset := Min(Round(7*s),Max(0,(m.w-2)//2))
                lineY := Max(0,Min(this.height-stroke,m.y-stroke//2))
                c.Fill(m.x+inset,lineY,Max(1,m.w-2*inset),stroke,fg)
            } else {
                inset := Min(Round(7*s),(m.h-2)//2)
                lineX := Max(0,Min(this.width-stroke,m.x-stroke//2))
                c.Fill(lineX,m.y+inset,stroke,Max(1,m.h-2*inset),fg)
            }
        }
        if !this.items.Length
            c.Text("Drop files or folders",this.footerPad,this.titleH,this.width-2*this.footerPad,this.cellH,fg,Round(12*s),0,true,true)
        footerY := this.height-this.footerH, arrowW := Round(26*s), p := this.footerPad
        if this.pageCount>1 {
            c.Text("‹",p,footerY,arrowW,this.footerH,fg,Round(22*s),this.hover=-1?4:0)
            c.Text("›",this.width-p-arrowW,footerY,arrowW,this.footerH,fg,Round(22*s),this.hover=-2?4:0)
        }
        if this.pageCount>1
            c.Text(this.page "/" this.pageCount,p+arrowW,footerY,this.width-2*p-2*arrowW,this.footerH,fg,Round(12*s))
        this.PresentFrame()
    }
    DropInsertion(x,y) {
        if this.animating || this.updating || this.disposed || !this.pages.Has(this.page)
            return 0
        first := (this.page-1)*this.perPage+1
        ; Empty destination portals accept insertion at the first cell.
        if !this.items.Length {
            if x>=this.x && x<this.x+this.width && y>=this.y+this.titleH && y<this.y+this.titleH+this.cellH
                return {boundary:1,x:PortalLayout.GridX(this.width,this.cellW,this.cols),y:this.titleH,h:this.cellH,w:this.cellW}
            return 0
        }
        if this.listMode
            return PortalLayout.ListInsertion(x-this.x,y-this.y,PortalLayout.GridX(this.width,this.cellW,this.cols),
                this.titleH,this.cellW,this.cellH,this.rows,first,this.CurrentTiles().Length)
        return PortalLayout.ItemInsertion(x-this.x,y-this.y,PortalLayout.GridX(this.width,this.cellW,this.cols),
            this.titleH,this.cellW,this.cellH,this.cols,this.rows,first,this.CurrentTiles().Length)
    }
    SetDropMarker(marker) {
        if this.updating || this.rendering || this.disposed
            return
        old := this.dropMarker
        if !marker && !old
            return
        if marker && old && marker.boundary=old.boundary && marker.x=old.x && marker.y=old.y
            return
        this.dropMarker := marker
        this.Render()
    }
    ReorderItems(items) {
        previous := A_IsCritical
        Critical("On")
        try {
            if this.disposed || this.updating || this.rendering
                return
            if items.Length!=this.items.Length
                throw Error("Item count changed; rebuild the portal instead.")
            this.updating := true
            try {
                ; Build the replacement first. Never expose a cleared cache to mouse events.
                replacement := Map()
                replacement[this.page] := this.BuildTiles(this.page,items)
                oldPages := this.pages
                this.pages := replacement, this.items := items
                this.revision++, this.hover := 0, this.dropMarker := 0
                for number,tiles in oldPages
                    for tile in tiles
                        LayeredCanvas.FreeImage(tile.image)
            } finally this.updating := false
            this.Render()
        } finally Critical(previous)
    }
    ChangePage(delta) {
        target := Max(1,Min(this.pageCount,this.page+delta))
        if target != this.page
            this.RenderPage(target)
    }
    Hit(x,y) {
        if this.animating || this.updating || this.disposed || !this.pages.Has(this.page)
            return 0
        x -= this.x, y -= this.y
        for i,tile in this.CurrentTiles() {
            if ToolbarView.Contains(tile,x,y)
                return i
        }
        if this.pageCount>1 && y>=this.height-this.footerH && y<this.height {
            w := Round(26*this.scale)
            if x>=this.footerPad && x<this.footerPad+w
                return -1
            if x>=this.width-this.footerPad-w && x<this.width-this.footerPad
                return -2
        }
        return 0
    }
    Activate(action) {
        if this.updating || this.rendering || this.disposed
            return
        if action=-1
            this.ChangePage(-1)
        else if action=-2
            this.ChangePage(1)
        else if (tile := this.ItemAt(action))
            this.onLaunch.Call(tile.path)
    }
    SetHover(index) {
        if this.updating || this.rendering || this.disposed || index = this.hover
            return
        this.hover := index
        this.Render()
    }
    ; Reveal a cropped section of the already-rendered image. The visible
    ; window grows along the joined edge, without fading text or icons.
    PresentFrame() {
        n := Max(1,Min(this.height,this.visibleHeight))
        try {
            if this.upward
                this.canvas.Present(this.gui.Hwnd,this.x,this.y+this.height-n,n,0)
            else
                this.canvas.Present(this.gui.Hwnd,this.x,this.y,n,this.height-n)
        } catch as err {
            ; If the OS rejects a cropped presentation, fail gracefully to the
            ; regular full-size path, not a partially visible or broken panel.
            if n=this.height
                throw err
            this.animating := false, this.visibleHeight := this.height
            this.canvas.Present(this.gui.Hwnd,this.x,this.y)
        }
        this.SyncBackdrop()
    }
    SyncBackdrop() {
        if this.backdrop {
            n := this.visibleHeight
            this.backdrop.Sync(this.x,this.upward?this.y+this.height-n:this.y,this.width,this.height,n,this.upward?0:this.height-n,false,this.join,this.toolbarBackdrop,this.panelRadius)
        }
        ; If this frame failed in the shared owner, restore the toolbar too.
        if this.backdrop is CompositionPanelBackdrop && this.backdrop.failed && this.toolbarView.RefreshMaterialPalette()
            this.toolbarView.Render()
        if this.RefreshMaterialPalette() && !this.disposed && !this.updating && this.pages.Has(this.page) {
            ; One redraw on a shared owner failure, including when the error
            ; occurs within DrawPage -> PresentFrame -> SyncBackdrop.
            if this.rendering
                this.DrawPage()
            else
                this.Render()
        }
    }
    BeginClose(now) {
        if this.closing
            return true
        if !this.settings.animatePortalClosing || this.settings.animationMs<=0 || this.visibleHeight<=1
            return false
        this.closing := true, this.animating := true
        this.animStart := now, this.animFrom := this.visibleHeight
        this.SetHover(0)
        return true
    }
    ResumeOpening(now) {
        if !this.closing
            return
        ; Reverse from the currently presented crop, not a fresh 1px frame.
        this.closing := false, this.animFrom := this.visibleHeight
        this.animStart := now, this.animating := this.visibleHeight<this.height
    }
    Advance(now) {
        if !this.animating
            return this.closing
        elapsed := now-this.animStart
        if this.closing || this.animFrom {
            target := this.closing ? 1 : this.height
            progress := PortalLayout.EaseProgress(elapsed,this.settings.animationMs)
            n := Max(1,Min(this.height,Round(this.animFrom+(target-this.animFrom)*progress)))
        } else
            n := PortalLayout.EaseHeight(this.height,elapsed,this.settings.animationMs)
        if n!=this.visibleHeight {
            this.visibleHeight := n
            this.PresentFrame()
        }
        if elapsed>=this.settings.animationMs
            this.animating := false
        ; The application owns the final Hide and toolbar join reset.
        ; Also finish a close if the cropped presentation fell back to full size.
        return this.closing && !this.animating
    }
    SetRevealHeight(n) {
        ; A whole-toolbar visibility transition takes over any panel-only slide.
        this.animating := false, this.closing := false, this.animFrom := 0
        n := Max(1,Min(this.height,n))
        if n!=this.visibleHeight {
            this.visibleHeight := n
            this.PresentFrame()
        }
    }
    FinishAnimation() {
        this.closing := false, this.animFrom := 0
        if this.animating {
            this.animating := false, this.visibleHeight := this.height
            this.PresentFrame()
        }
    }
    Show(animate := true) {
        this.closing := false, this.animFrom := 0
        this.animating := animate && this.settings.animationMs>0
        this.animStart := A_TickCount, this.visibleHeight := this.animating?1:this.height
        this.PresentFrame()
        ; Show without activation or resetting the cropped window geometry.
        ; SWP_NOSIZE | NOMOVE | NOZORDER | NOACTIVATE | SHOWWINDOW.
        if !DllCall("User32\SetWindowPos","Ptr",this.gui.Hwnd,"Ptr",0,"Int",0,"Int",0,"Int",0,"Int",0,"UInt",0x57,"Int")
            throw OSError()
        this.SyncBackdrop()
    }
    Hide() {
        if this.backdrop
            this.backdrop.Hide()
        this.gui.Hide()
        this.closing := false, this.animFrom := 0
        this.animating := false, this.visibleHeight := this.height
        this.SetDropMarker(0)
        this.SetHover(0)
    }
    Destroy() {
        if this.disposed
            return
        this.disposed := true
        if this.backdrop
            this.backdrop.Dispose()
        if this.dropTarget
            this.dropTarget.Dispose()
        this.gui.Destroy()
        for number,tiles in this.pages
            for tile in tiles
                LayeredCanvas.FreeImage(tile.image)
        this.canvas.Dispose()
    }
}
