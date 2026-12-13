; A nonactivating, click-through snapshot of the dragged item's native icon.
class ItemDragPreview {
    __New(tile, iconPx, scale, x, y) {
        this.gui := 0, this.canvas := 0, this.disposed := false
        this.offset := Max(1,Round(12*scale))
        this.width := tile.image ? Max(1,iconPx) : Max(1,Round(120*scale))
        this.height := tile.image ? Max(1,iconPx) : Max(1,Round(30*scale))
        try {
            this.canvas := LayeredCanvas(this.width,this.height)
            this.canvas.Clear()
            if tile.image
                this.canvas.Image(tile.image,0,0,this.width,this.height)
            else {
                ; Only used if the Shell could not supply an icon.
                this.canvas.Fill(0,0,this.width,this.height,LayeredCanvas.Color("263544"))
                this.canvas.Text(tile.label,2,0,this.width-4,this.height,LayeredCanvas.Color("FFFFFF"),Max(1,Round(12*scale)))
            }
            ; WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_NOACTIVATE | TOOLWINDOW.
            ; The ghost never becomes a drop target or receives mouse input.
            this.gui := Gui("-Caption +ToolWindow +AlwaysOnTop +E0x08080020 -DPIScale","DesktopPortals — Drag preview")
            p := this.Position(x,y)
            this.gui.Show(Format("Hide x{} y{} w{} h{}",p.x,p.y,this.width,this.height))
            ; Copy pixels once, with 67% overall opacity. Subsequent moves only
            ; reposition this window; no borrowed image pointers are retained.
            this.canvas.Present(this.gui.Hwnd,p.x,p.y,0,0,170)
            this.Move(x,y,true)
        } catch as err {
            this.Dispose()
            throw err
        }
    }
    Position(x,y) {
        ; Keep the cursor hotspot outside the preview. Flip at virtual screen edges.
        left := SysGet(76), top := SysGet(77)
        right := left+SysGet(78), bottom := top+SysGet(79)
        px := x+this.offset, py := y+this.offset
        if px+this.width>right
            px := x-this.offset-this.width
        if py+this.height>bottom
            py := y-this.offset-this.height
        return {x:px,y:py}
    }
    Move(x,y,show := false) {
        if this.disposed
            return
        p := this.Position(x,y)
        ; Reassert TOPMOST after a destination panel is raised. No activation.
        flags := 0x211 | (show?0x40:0) ; NOSIZE | NOACTIVATE | NOOWNERZORDER | SHOWWINDOW
        if !DllCall("User32\SetWindowPos","Ptr",this.gui.Hwnd,"Ptr",-1,"Int",p.x,"Int",p.y,"Int",0,"Int",0,"UInt",flags,"Int")
            throw OSError()
    }
    Dispose() {
        if this.disposed
            return
        this.disposed := true
        try {
            if this.gui
                this.gui.Destroy()
        } finally {
            this.gui := 0
            if this.canvas
                this.canvas.Dispose()
            this.canvas := 0
        }
    }
}
