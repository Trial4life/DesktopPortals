; Passive reveal gesture state. A click must begin and end in the zone.
; Coordinates are physical screen pixels; the caller checks desktop hit testing.
class RevealGesture {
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

; Independent held-key gesture. The first eligible key-down sample is an
; anchor, never a reveal. Only subsequent cursor displacement can qualify.
; All coordinates and the caller's DPI-scaled threshold are physical pixels.
class HeldRevealGesture {
    __New() {
        this.Reset()
    }
    Reset() {
        this.armed := false, this.latched := false
        this.anchorX := 0, this.anchorY := 0
    }
    Sample(held,inside,x,y,threshold,blocked := false) {
        if !held {
            this.Reset()
            return false
        }
        ; Leaving after a reveal rearms the gesture from a fresh position.
        if !inside && this.latched
            this.armed := false, this.latched := false
        ; Never count movement from a click/drag toward the next reveal.
        ; Keep a completed latch while still inside to avoid repeat reveals.
        if blocked {
            this.armed := false
            return false
        }
        if !this.armed {
            this.anchorX := x, this.anchorY := y, this.armed := true
            return false
        }
        if !inside || this.latched
            return false
        if Max(Abs(x-this.anchorX),Abs(y-this.anchorY)) < Max(1,threshold)
            return false
        this.latched := true
        return true
    }
}
