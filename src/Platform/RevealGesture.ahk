; Passive reveal gesture state. A click must begin and end in the zone.
; Coordinates are physical screen pixels; the caller checks desktop hit testing.
class RevealGesture {
    ; Latch once for each held-key/zone entry. Releasing the key or leaving
    ; the zone rearms it; no repeats while the pointer remains inside.
    static HeldEntry(latched,held,inside) {
        return {latched:held && inside,trigger:held && inside && !latched}
    }
    __New() {
        this.Reset(false,false)
    }
    Reset(inside, down) {
        this.hoverBlocked := inside
        this.wasPressed := down
        this.clickStart := 0
    }
    Sample(method, inside, down, x, y, slop) {
        if method="Shortcut" {
            this.Reset(inside,down)
            return false
        }
        if method="Hover" {
            this.wasPressed := down, this.clickStart := 0
            if !inside {
                this.hoverBlocked := false
                return false
            }
            if this.hoverBlocked
                return false
            this.hoverBlocked := true
            return true
        }
        if down && !this.wasPressed
            this.clickStart := inside ? {x:x,y:y} : 0
        start := this.clickStart
        if start && (!inside || Abs(x-start.x)>slop || Abs(y-start.y)>slop)
            this.clickStart := 0
        reveal := !down && this.wasPressed && this.clickStart
        if !down
            this.clickStart := 0
        this.wasPressed := down
        return reveal
    }
}
