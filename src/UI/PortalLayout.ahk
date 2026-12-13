; Geometry shared by the toolbar and the paged panel. All values are physical pixels.
class PortalLayout {
    static CellWidth(settings, scale) {
        ; Width changes only the cell and label area, never the chosen icon size.
        logical := settings.HasOwnProp("gridCellWidth") ? settings.gridCellWidth : 116
        return Round(Max(logical,settings.iconSize+16)*scale)
    }
    static Padding(scale) {
        return Round(8*scale)
    }
    static ListMargin(scale) {
        return Round(4*scale)
    }
    ; Only the painted highlight is inset. Tile geometry and hit testing
    ; remain full width. Radius follows the panel preference, capped at 5 DIP.
    static ListHoverRect(settings, scale, tile) {
        inset := Min(this.ListMargin(scale),Max(0,(tile.w-1)//2))
        w := tile.w-2*inset
        radius := settings.rounded ? Round(Min(5,settings.radius)*scale) : 0
        radius := Max(0,Min(radius,(Min(w,tile.h)-1)//2))
        return {x:tile.x+inset,y:tile.y,w:w,h:tile.h,radius:radius}
    }
    static IsList(settings) {
        return settings.HasOwnProp("itemView") && settings.itemView="List"
    }
    static ListWidth(settings, scale) {
        return Round((settings.HasOwnProp("listWidth") ? settings.listWidth : 248)*scale)
    }
    static HeaderWidth(settings, scale, available) {
        if this.IsList(settings)
            return Min(available,this.ListWidth(settings,scale))
        cell := this.CellWidth(settings,scale), pad := this.Padding(scale)
        cols := settings.layoutMode="Vertical" ? settings.verticalColumns : 1
        ; If the selected display is too narrow, fit complete grid columns.
        ; Only a physically narrower-than-one-cell display needs a partial cell.
        if available>=cell+2*pad
            cols := Min(cols,(available-2*pad)//cell)
        return Min(available,cell*cols+2*pad)
    }
    static PanelColumns(settings, cell, pad, segmentWidth, available, count) {
        if this.IsList(settings)
            return 1
        if settings.layoutMode="Vertical"
            return Max(1,Min(settings.verticalColumns,(segmentWidth-2*pad)//cell))
        return Max(1,Min(settings.columns,Max(1,count),(available-2*pad)//cell))
    }
    ; Fit complete rows and reserve the pagination footer if needed.
    static PageRows(settings, scale, available, count, cols, cellH, titleH, pad) {
        listMode := this.IsList(settings)
        limit := listMode ? settings.listRows : (settings.layoutMode="Vertical" ? settings.verticalRows : 2147483647)
        budget := listMode || settings.layoutMode="Vertical" ? available : Min(available,Round(500*scale))
        rows := Max(1,Min(limit,Max(1,Ceil(count/cols)),(budget-titleH-pad)//cellH))
        footer := count>cols*rows ? Round(26*scale) : 0
        if footer
            rows := Max(1,Min(rows,(budget-titleH-pad-footer)//cellH))
        return {rows:rows,footer:footer}
    }
    static GridX(width, cell, columns) {
        ; Center the complete grid once, not the contents of individual rows.
        return Max(0,(width-columns*cell)//2)
    }
    ; A boundary is a one-based insertion position in the complete item list.
    ; The marker is on the selected cell edge, including the end of a row.
    static ItemInsertion(x,y,gridX,gridY,cellW,cellH,cols,rows,first,count) {
        if count<=0 || x<gridX || x>=gridX+cols*cellW || y<gridY || y>=gridY+rows*cellH
            return 0
        col := (x-gridX)//cellW, row := (y-gridY)//cellH
        slot := row*cols+col
        if slot>=count {
            slot := count-1, after := true
        } else
            after := x-gridX-col*cellW>=cellW/2
        return {boundary:first+slot+(after?1:0),x:gridX+(Mod(slot,cols)+(after?1:0))*cellW,
            y:gridY+(slot//cols)*cellH,h:cellH}
    }
    ; List rows use top/bottom halves, not left/right halves. Return the
    ; same absolute insertion boundary consumed by the repository.
    static ListInsertion(x,y,gridX,gridY,cellW,cellH,rows,first,count) {
        if count<=0 || x<gridX || x>=gridX+cellW || y<gridY || y>=gridY+rows*cellH
            return 0
        slot := (y-gridY)//cellH
        if slot>=count
            slot := count-1, after := true
        else
            after := y-gridY-slot*cellH>=cellH/2
        return {boundary:first+slot+(after?1:0),x:gridX,y:gridY+(slot+(after?1:0))*cellH,w:cellW,h:cellH}
    }
    static EaseProgress(elapsed, duration) {
        if duration<=0
            return 1
        t := Max(0,Min(1,elapsed/duration))
        return t*t*(3-2*t)
    }
    static EaseHeight(height, elapsed, duration) {
        return Max(1,Min(height,Round(height*this.EaseProgress(elapsed,duration))))
    }
    static RevealZone(x,y,barX,barWidth,barHeight,monitorLeft,monitorTop,monitorRight,margin,scope := "ScreenEdge",method := "Hover") {
        depth := barHeight+margin
        if method="Shortcut" || x<monitorLeft || x>=monitorRight || y<monitorTop || y>=monitorTop+depth
            return false
        if method="ClickLeft"
            return x<Min(monitorRight,monitorLeft+depth)
        if method="ClickRight"
            return x>=Max(monitorLeft,monitorRight-depth)
        return scope!="ToolbarWidth" || (x>=Max(monitorLeft,barX-margin) && x<Min(monitorRight,barX+barWidth+margin))
    }
}
