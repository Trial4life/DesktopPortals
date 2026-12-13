; WCAG relative luminance, with conservative black/white backdrop bounds.
class ContrastPolicy {
    ; Composition's raw HostBackdrop has no guaranteed themed luminosity layer.
    ; Default to a baseline tint at slider zero; explicit values may span 0–100.
    ; A base of 100 is intentionally constant; zero exposes the raw backdrop.
    ; The inherited dark/light colors remain legible on a wider backdrop range.
    ; A custom RGB override and explicit text color remain authoritative.
    ; A saved value of -1 uses the theme default. Recovery flags take precedence.
    static TintProfile() {
        previous := false
        for arg in A_Args {
            if arg="--composition-tint-072"
                return true
            if arg="--composition-tint-073"
                previous := "073"
        }
        return previous
    }
    static NormalizeBaseTint(value) {
        return !IsInteger(value) || Integer(value)<0 ? -1 : Min(100,Integer(value))
    }
    static MaterialBaseTint(theme,previous := unset,baseTint := -1) {
        if !IsSet(previous)
            previous := this.TintProfile()
        if previous="073"
            return theme="Dark" ? 50 : 46
        if previous
            return theme="Dark" ? 65 : 58
        baseTint := this.NormalizeBaseTint(baseTint)
        return baseTint=-1 ? (theme="Dark" ? 38 : 36) : baseTint
    }
    static MaterialOpacity(theme,opacity,previous := unset,baseTint := -1) {
        if !IsSet(previous)
            previous := this.TintProfile()
        base := this.MaterialBaseTint(theme,previous,baseTint)
        t := Max(0,Min(100,opacity))/100.0
        return base+(100-base)*t*t
    }
    ; Neutral source-over hover shared by Acrylic and the Dark list theme.
    ; A very light custom tint needs a dark veil to remain distinguishable.
    static ListHoverOverlay(bg) {
        return this.Luminance(bg)>0.75 ? 0x20000000 : 0x26FFFFFF
    }
    static UseListHoverOverlay(theme,acrylic) {
        return acrylic || theme="Dark"
    }
    static Luminance(rgb) {
        n := Integer("0x" rgb), total := 0
        for i, shift in [16,8,0] {
            v := ((n>>shift)&255)/255
            linear := v<=0.04045 ? v/12.92 : ((v+0.055)/1.055)**2.4
            total += linear*[0.2126,0.7152,0.0722][i]
        }
        return total
    }
    static Blend(rgb, backdrop, opacity) {
        n := Integer("0x" rgb), b := Integer("0x" backdrop), out := 0
        for shift in [16,8,0]
            out |= Round(((n>>shift)&255)*opacity/100+((b>>shift)&255)*(100-opacity)/100)<<shift
        return Format("{:06X}",out)
    }
    static MinimumRatio(fg,bg,opacity) {
        lo := this.Luminance(this.Blend(bg,"000000",opacity))
        hi := this.Luminance(this.Blend(bg,"FFFFFF",opacity))
        f := this.Luminance(fg)
        if f>=lo && f<=hi
            return 1.0
        return f<lo ? (lo+0.05)/(f+0.05) : (f+0.05)/(hi+0.05)
    }
    static Ratio(fg,bg) {
        f := this.Luminance(fg), b := this.Luminance(bg)
        return (Max(f,b)+0.05)/(Min(f,b)+0.05)
    }
    ; Stable, solid colors only. Prefer softer neutrals if they pass the
    ; conservative contrast target. No halo, shadow, outline or pixel sampling.
    static Pick(bg,opacity,candidates,target,secondary := "",backdrop := "Conservative") {
        best := candidates[1], score := -1
        for fg in candidates {
            ratio := this.MinimumRatio(fg,bg,opacity)
            if secondary!=""
                ratio := Min(ratio,this.MinimumRatio(fg,secondary,opacity))
            if ratio>=target
                return fg
            if ratio>score
                best := fg, score := ratio
        }
        ; If no neutral can satisfy the full black-to-white range, a stable
        ; user-selected backdrop hint is more useful than a fake text outline.
        if backdrop="Dark" || backdrop="Light" {
            reference := backdrop="Dark"?"101418":"F4F4F4"
            composed := this.Blend(bg,reference,opacity)
            composedActive := secondary!=""?this.Blend(secondary,reference,opacity):""
            score := -1
            for fg in candidates {
                ratio := this.Ratio(fg,composed)
                if composedActive!=""
                    ratio := Min(ratio,this.Ratio(fg,composedActive))
                if ratio>=target
                    return fg
                if ratio>score
                    best := fg, score := ratio
            }
        }
        return best
    }
    static Choose(bg,opacity,custom := "",backdrop := "Conservative") {
        if custom!=""
            return custom
        return this.Pick(bg,opacity,["17212D","F1F4F8","101820","FAFAFA","000000","FFFFFF"],4.5,"",backdrop)
    }
    static Separator(bg,opacity,preferred,active := "",backdrop := "Conservative") {
        return this.Pick(bg,opacity,[preferred,"455569","B5C4D4","263344","DCE4EF","101820","FAFAFA","000000","FFFFFF"],3.0,active,backdrop)
    }
}
