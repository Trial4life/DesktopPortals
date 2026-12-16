#Requires AutoHotkey v2.0
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include ..\..\src\Platform\DesktopLayer.ahk
#Include ..\..\src\Platform\AcrylicBackdrop.ahk
#Include ..\..\src\Platform\CompositionBackdrop.ahk
#Include TestSupport.ahk
Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
InRegion(region,x,y) => DllCall("Gdi32\PtInRegion","Ptr",region,"Int",x,"Int",y,"Int")!=0
CheckRegion(owner,x,y,inside) {
    region := DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",0,"Int",0,"Ptr")
    try {
        Assert(DllCall("User32\GetWindowRgn","Ptr",owner.hwnd,"Ptr",region,"Int")>0,"material has a window region")
        Assert(InRegion(region,x-owner.envelope.x,y-owner.envelope.y)=inside,"expected material hit-test region at " x "," y)
    } finally DllCall("Gdi32\DeleteObject","Ptr",region)
}
CompositionBackdrop.helperPath := A_ScriptDir "\..\..\assets\native\GaussianEffect.dll"
CompositionBackdrop.unionHelperPath := A_ScriptDir "\..\..\assets\native\UnionGeometry.dll"
Assert(CompositionBackdrop.GaussianRequestedByArgs([]),"Gaussian default in trial")
Assert(!CompositionBackdrop.GaussianRequestedByArgs(["--composition-host-backdrop"]),"explicit HostBackdrop recovery")
Assert(!CompositionBackdrop.GaussianRequestedByArgs(["--acrylic-dwm"]),"legacy remains independent")
Assert(!AcrylicLegacyRequested([]),"Composition default")
Assert(AcrylicLegacyRequested(["--acrylic-dwm"]),"Legacy recovery")
Assert(AcrylicLegacyRequested(["--acrylic-accent"]),"Accent recovery")
Assert(!AcrylicLegacyRequested(["--no-acrylic"]),"no-acrylic is not a backend selection")
s := SettingsStore.Defaults(), s.rounded := 1, s.radius := 7
for theme in ["Light","Dark"] {
    s.theme := theme, s.opacity := 0, s.textColor := ""
    Assert(ContrastPolicy.MaterialOpacity(theme,0)>0,"zero slider retains material base tint")
    previousTint := -1
    Loop 101 {
        a := ContrastPolicy.MaterialOpacity(theme,A_Index-1)
        Assert(a>previousTint && a<=100,"strictly increasing material tint")
        previousTint := a
    }
    Assert(previousTint=100,"material tint reaches opaque")
    pal := s.Palette(true), ordinary := s.Palette()
    Assert(pal.sharedTint && !ordinary.sharedTint,"only the shared backend suppresses foreground tint")
    a := ContrastPolicy.MaterialOpacity(theme,0)
    Assert(ContrastPolicy.MaterialOpacity(theme,0,false)=(theme="Dark"?38:36),"0.2.74 floor")
    Assert(ContrastPolicy.MaterialOpacity(theme,0,"073")=(theme="Dark"?50:46),"0.2.73 recovery floor")
    for profile in [false,"073",true] {
        Assert(ContrastPolicy.MaterialOpacity(theme,100,profile)=100,"opaque endpoint for each profile")
    }
    Assert(ContrastPolicy.MaterialOpacity(theme,50,false)<ContrastPolicy.MaterialOpacity(theme,50,"073"),"richer mid-range")
    Assert(ContrastPolicy.MaterialOpacity(theme,0,false)<ContrastPolicy.MaterialOpacity(theme,0,true),"new curve passes more backdrop")
    Assert(pal.fg=ContrastPolicy.Choose(pal.bg,a,s.textColor,s.backdropHint),"automatic contrast uses actual material tint")
    Assert(ContrastPolicy.MinimumRatio(ContrastPolicy.Choose(pal.bg,ContrastPolicy.MaterialOpacity(theme,0,true)),pal.bg,ContrastPolicy.MaterialOpacity(theme,0,true))>=4.5,"0.2.72 recovery curve keeps prior contrast")
    s.textColor := "ABCDEF"
    Assert(s.Palette(true).fg="ABCDEF","manual text override retained")
}
; Every manually selected floor shares the previous curve shape and endpoints.
for theme in ["Light","Dark"] {
    Loop 101 {
        base := A_Index-1
        prev := -1
        Loop 101 {
            val := ContrastPolicy.MaterialOpacity(theme,A_Index-1,false,base)
            Assert(val>=prev && val<=100 && (base=100 || val>prev),"custom tint monotonic and bounded")
            prev := val
        }
        Assert(ContrastPolicy.MaterialOpacity(theme,0,false,base)=base && prev=100,"custom endpoints")
    }
    s.theme := theme, s.opacity := 0, s.textColor := "", s.acrylicTint := 60
    p := s.Palette(true), ordinary := s.Palette()
    actual := ContrastPolicy.MaterialOpacity(theme,0,ContrastPolicy.TintProfile(),60)
    Assert(p.fg=ContrastPolicy.Choose(p.bg,actual,"",s.backdropHint),"custom tint drives contrast")
    s.acrylicTint := -1
    Assert(s.Palette().fg=ordinary.fg && s.Palette().border=ordinary.border,"non-Composition palette independent of base tint")
    Assert(ContrastPolicy.MaterialOpacity(theme,0,"073",25)=(theme="Dark"?50:46),"recovery flag overrides custom tint")
}
s.theme := "Dark", s.textColor := "", s.opacity := 75
; Region geometry including a negative monitor origin, both directions, and
; visible slices of the same full-height foreground bitmap.
e := {x:-1000,y:-800,w:1000,h:800}
bar := CompositionBackdrop.Piece(1,-900,-600,400,40,40,0,s,true,{edge:"bottom",start:100,end:300})
for upward in [false,true] {
    for n in [1,40,120] {
        y := upward ? -600-n : -560
        p := CompositionBackdrop.Piece(2,-800,y,200,120,n,upward?0:120-n,s,false,{edge:upward?"bottom":"top",start:0,end:200})
        region := CompositionBackdrop.UnionRegion(e,[bar,p])
        try {
            Assert(InRegion(region,200,220),"bar present")
            Assert(InRegion(region,300,y-e.y),"panel visible slice present")
            Assert(!InRegion(region,120,y-e.y),"blank beside panel excluded")
            Assert(!InRegion(region,300,upward?y-e.y-1:y-e.y+n),"area outside crop excluded")
        } finally DllCall("Gdi32\DeleteObject","Ptr",region)
    }
}
; Every column at the shared edge must include both adjacent rows, even
; when the panel touches an outer corner or extends beyond the toolbar.
for x in [-960,-900,-800,-700,-500] {
    for upward in [false,true] {
        start := Max(-900,x), finish := Min(-500,x+200)
        if finish<=start
            continue
        b := CompositionBackdrop.Piece(1,-900,-600,400,40,40,0,s,true,{edge:upward?"top":"bottom",start:start+900,end:finish+900})
        p := CompositionBackdrop.Piece(2,x,upward?-720:-560,200,120,120,0,s,false,{edge:upward?"bottom":"top",start:start-x,end:finish-x})
        region := CompositionBackdrop.UnionRegion(e,[b,p])
        try {
            edgeY := upward?-600:-560
            Loop finish-start {
                px := start+A_Index-1-e.x
                Assert(InRegion(region,px,edgeY-1-e.y) && InRegion(region,px,edgeY-e.y),"seam is fully covered")
            }
        } finally DllCall("Gdi32\DeleteObject","Ptr",region)
    }
}
region := CompositionBackdrop.UnionRegion(e,[bar,0])
try {
    Assert(InRegion(region,100,200),"anchored top corner square")
    Assert(!InRegion(region,300,260),"closed panel area freed")
} finally DllCall("Gdi32\DeleteObject","Ptr",region)
; Windows smoke test. Actual backdrop pixels and cross-process input are manual.
front := Gui("-Caption -Border +ToolWindow +E0x08000000 -DPIScale","Composition test toolbar")
panel := Gui("-Caption -Border +ToolWindow +E0x08000000 -DPIScale","Composition test panel")
owner := 0, borrowed := 0, result := "PASS: union geometry"
try {
    Assert(!CompositionBackdrop.Create(s,front.Hwnd),"disabled path creates nothing")
    s.acrylic := 1, s.opacity := 100
    Assert(!CompositionBackdrop.Create(s,front.Hwnd),"opaque path creates nothing")
    s.opacity := 0, s.monitorIndex := MonitorGetPrimary()
    if AcrylicLegacyRequested()
        result .= "; SKIP: Legacy selected"
    else {
        owner := CompositionBackdrop.Create(s,front.Hwnd)
        if !owner
            result .= "; SKIP: Acrylic disabled by system or command line"
        else {
            MonitorGetWorkArea(s.monitorIndex,&l,&t,&r,&b)
            x := l+40, y := t+40
            front.Show(Format("NA x{} y{} w400 h40",x,y))
            owner.Sync(x,y,400,40,40,0,true,0)
            if owner.failed {
                Assert(!owner.hwnd,"failure removes helper")
                result .= "; SKIP: Composition unavailable: " owner.lastError
            } else {
                hwnd := owner.hwnd
                if CompositionBackdrop.GaussianRequestedByArgs()
                    Assert(owner.materialSource="BackdropBrush" && owner.blurSigma=20,"Gaussian source initialized, no silent fallback")
                else
                    Assert(owner.materialSource="HostBackdrop","HostBackdrop recovery selected")
                Assert(CompositionBackdrop.UsesSharedTint(owner),"zero opacity retains material")
                Assert(DesktopLayer.backdrops.Has(hwnd),"material excluded from desktop anchors")
                Assert(DllCall("User32\IsWindowEnabled","Ptr",hwnd,"Int"),"not a disabled HWND")
                borrowed := CompositionBackdrop.Create(s,panel.Hwnd,owner,true)
                Assert(borrowed.owner=owner,"panel borrows existing material")
                panel.Show(Format("NA x{} y{} w200 h120",x+100,y+40))
                owner.Sync(x,y,400,40,40,0,true,{edge:"bottom",start:100,end:300})
                borrowed.Sync(x+100,y+40,200,120,120,0,false,{edge:"top",start:0,end:200})
                Assert(!borrowed.failed && owner.hwnd=hwnd,"same HWND for bar and open panel")
                CheckRegion(owner,x+200,y+39,true)
                CheckRegion(owner,x+200,y+40,true)
                CheckRegion(owner,x+200,y+100,true)
                CheckRegion(owner,x+20,y+100,false)
                borrowed.Sync(x+100,y+40,200,120,40,80,false,{edge:"top",start:0,end:200})
                CheckRegion(owner,x+200,y+79,true)
                CheckRegion(owner,x+200,y+80,false)
                borrowed.Hide(), panel.Hide()
                owner.Sync(x,y,400,40,40,0,true,0)
                Assert(owner.hwnd=hwnd,"close retains material target")
                CheckRegion(owner,x+200,y+100,false)
                owner.Hide()
                Assert(!CompositionBackdrop.IsShown(hwnd),"hide all material")
                owner.Sync(x,y,400,40,40,0,true,0)
                Assert(owner.hwnd=hwnd && CompositionBackdrop.IsShown(hwnd),"reuse material on reveal")
                borrowed.Dispose()
                Assert(owner.hwnd=hwnd,"borrowed panel cannot destroy toolbar material")
                owner.Dispose()
                Assert(!DllCall("User32\IsWindow","Ptr",hwnd,"Int") && !DesktopLayer.backdrops.Has(hwnd),"owner disposal removes material and registration")
                result .= "; PASS: shared HWND lifecycle (visual and input tests still manual)"
            }
        }
    }
} finally {
    if borrowed
        borrowed.Dispose()
    if owner
        owner.Dispose()
    panel.Destroy(), front.Destroy()
}
DPTestComplete(result,"Composition tests")
