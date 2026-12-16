#Requires AutoHotkey v2.0 64-bit
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include ..\..\src\Platform\DesktopLayer.ahk
#Include ..\..\src\Platform\AcrylicBackdrop.ahk
#Include ..\..\src\Platform\CompositionBackdrop.ahk
#Include TestSupport.ahk

Assert(ok,message) {
    if !ok
        throw Error("FAIL: " message)
}
InRegion(region,x,y) => DllCall("Gdi32\PtInRegion","Ptr",region,"Int",x,"Int",y,"Int")!=0
RoundContains(rect,x,y) {
    if x<rect.x || y<rect.y || x>=rect.x+rect.w || y>=rect.y+rect.h
        return false
    r := rect.r
    dx := Max(0,rect.x+r-x,x-(rect.x+rect.w-r))
    dy := Max(0,rect.y+r-y,y-(rect.y+rect.h-r))
    return dx*dx+dy*dy<=r*r
}
ClipContains(rects,x,y) {
    for i,rect in rects
        if (i=1 || rect.r) && !RoundContains(rect,x,y)
            return false
    return true
}
PieceContains(e,p,x,y) {
    lx := x-(p.x-e.x), row := y-(p.y-e.y)
    if lx<0 || lx>=p.w || row<0 || row>=p.n
        return false
    ly := row+p.sourceY, c := p.c
    for corner in [[c.tl,true,true],[c.tr,false,true],[c.bl,true,false],[c.br,false,false]] {
        r := corner[1]
        if !r
            continue
        dx := corner[2]?Max(0,r-lx):Max(0,lx-(p.w-r))
        dy := corner[3]?Max(0,r-ly):Max(0,ly-(p.h-r))
        if dx*dx+dy*dy>r*r
            return false
    }
    return true
}
UnionContains(owner,x,y) {
    ; Query the real geometry behind the WinRT path, not the mock or HRGN.
    io := 0, geo := 0, inside := 0
    try {
        io := owner.runtime.QI(owner.currentSource,"{0657AF73-53FD-47CF-84FF-C8492D2A80A3}")
        ComCall(3,io,"Ptr*",&geo)
        Assert(geo,"native union geometry available")
        point := CompositionRuntime.V2(x-owner.envelope.x,y-owner.envelope.y)
        ComCall(7,geo,"Int64",point,"Ptr",0,"Float",0.025,"Int*",&inside)
        return inside!=0
    } finally {
        if geo
            ObjRelease(geo)
        if io
            ObjRelease(io)
    }
}
CompositionBackdrop.helperPath := A_ScriptDir "\..\..\assets\native\GaussianEffect.dll"
CompositionBackdrop.unionHelperPath := A_ScriptDir "\..\..\assets\native\UnionGeometry.dll"
Assert(CompositionBackdrop.AARequestedByArgs([]),"AA enabled without arguments")
Assert(CompositionBackdrop.AARequestedByArgs(["--composition-trace"]),"trace does not disable AA")
Assert(CompositionBackdrop.AARequestedByArgs(["--composition-aa"]),"old opt-in remains compatible")
Assert(!CompositionBackdrop.AARequestedByArgs(["--no-composition-aa"]),"explicit recovery disables AA")
Assert(!CompositionBackdrop.AARequestedByArgs(["--no-composition-aa","--composition-aa"]),"recovery wins over old flag")
Assert(!CompositionBackdrop.AARequestedByArgs(["--composition-aa","--no-composition-aa"]),"recovery independent of argument order")
e := {x:-1000,y:-800,w:1000,h:800}
; Mixed corner configurations, both animation crops and a negative monitor origin.
for radius in [0,1,7,8,19,30,40] {
    Loop 16 {
        mask := A_Index-1
        for crop in [[90,0],[11,0],[11,79]] {
            p := {x:-960,y:-720,w:100,h:90,n:crop[1],sourceY:crop[2],
                c:{tl:(mask&1)?radius:0,tr:(mask&2)?radius:0,bl:(mask&4)?radius:0,br:(mask&8)?radius:0}}
            rects := CompositionBackdrop.AAClipRects(e,p)
            if crop[1]=90 && (mask=0 || mask=15 || radius=0)
                Assert(rects.Length=1,"full symmetric piece needs one clip")
            if crop[1]=90 && (mask=3 || mask=12) && radius>0
                Assert(rects.Length=2,"equal corner pair shares one clip")
            hard := CompositionBackdrop.UnionRegion(e,[p],false)
            soft := CompositionBackdrop.UnionRegion(e,[p],true)
            try {
                ; Sample all scanlines, selected columns and fractional points.
                Loop p.n {
                    row := A_Index-1
                    for col in [0,1,5,7,15,29,39,49,60,70,84,92,98,99] {
                        px := p.x-e.x+col, py := p.y-e.y+row
                        if InRegion(hard,px,py)
                            Assert(InRegion(soft,px,py),"conservative region includes baseline")
                        for sample in [[.125,.125],[.5,.5],[.875,.875],[.125,.875],[.875,.125]] {
                            x := px+sample[1], y := py+sample[2]
                            inside := PieceContains(e,p,x,y)
                            Assert(ClipContains(rects,x,y)=inside,"clip matches original shape/crop")
                            if inside
                                Assert(InRegion(soft,px,py),"fractional coverage retained")
                        }
                    }
                }
                Assert(!InRegion(soft,p.x-e.x+50,p.y-e.y-1),"no hit above visible slice")
                Assert(!InRegion(soft,p.x-e.x+50,p.y-e.y+p.n),"no hit below visible slice")
            } finally {
                DllCall("Gdi32\DeleteObject","Ptr",soft)
                DllCall("Gdi32\DeleteObject","Ptr",hard)
            }
        }
    }
}
for radius in [1,7,8,14] {
    bar := {x:-960,y:-800,w:248,h:30,n:30,sourceY:0,c:{tl:0,tr:0,bl:radius,br:radius}}
    clips := CompositionBackdrop.AAClipRects(e,bar)
    Assert(clips.Length=2,"snapped toolbar uses one bottom-pair clip")
    Loop bar.n {
        row := A_Index-1
        Loop 16 {
            col := A_Index-1
            for fx in [.125,.5,.875] {
                x := bar.x-e.x+col+fx, y := row+.5
                mirror := bar.x-e.x+bar.w-col-fx
                Assert(ClipContains(clips,x,y)=ClipContains(clips,mirror,y),"toolbar clip mirror symmetry")
            }
        }
    }
}
Assert(CompositionBackdrop.CoverageInset(0,100,7,7)=3,"r7 conservative first row")
Assert(CompositionBackdrop.CornerInset(0,100,7,7)=4,"r7 baseline first row")
a := {x:0,y:0,w:100,n:30}, b := {x:20,y:30,w:80,n:80}
Assert(!CompositionBackdrop.PiecesOverlap(a,b),"adjacent pieces permitted")
b.y--
Assert(CompositionBackdrop.PiecesOverlap(a,b),"overlap requires baseline fallback")
; Live Windows smoke test: AA must actually activate (no silent fallback PASS).
s := SettingsStore.Defaults(), s.rounded := 1, s.radius := 7, s.acrylic := 1, s.opacity := 30
s.monitorIndex := MonitorGetPrimary()
front := Gui("-Caption -Border +ToolWindow +E0x08000000 -DPIScale","AA smoke toolbar")
panel := Gui("-Caption -Border +ToolWindow +E0x08000000 -DPIScale","AA smoke panel")
secondPanel := Gui("-Caption -Border +ToolWindow +E0x08000000 -DPIScale","AA smoke second panel")
owner := 0, borrowed := 0, borrowedSecond := 0, result := "PASS: AA geometry and conservative region"
try {
    owner := CompositionBackdrop.Create(s,front.Hwnd)
    if !(owner is CompositionBackdrop) {
        result .= "; SKIP: Acrylic disabled/unavailable"
    } else {
        Assert(owner.aaRequested,"AA must be enabled by default; run this test without recovery flags")
        owner.traceEnabled := true
        MonitorGetWorkArea(s.monitorIndex,&l,&t,&r,&b)
        x := l+40, y := t+40
        front.Show(Format("NA x{} y{} w400 h40",x,y))
        owner.Sync(x,y,400,40,40,0,true,0)
        Assert(!owner.failed && owner.aaEnabled && owner.aaActive,"AA actually initialized; inspect trace on failure")
        if CompositionBackdrop.GaussianRequestedByArgs()
            Assert(owner.materialSource="BackdropBrush" && owner.blurSigma=20,"Gaussian brush initialized; not HostBackdrop fallback")
        else
            Assert(owner.materialSource="HostBackdrop","HostBackdrop recovery selected")
        if CompositionBackdrop.GaussianRequestedByArgs() {
            Assert(owner.unionAA && owner.clipAttached && owner.aaGroups.Length=0,"Gaussian uses single root clip, not split sprites")
            Assert(owner.currentPath && owner.currentSource,"current native geometry retained")
        } else
            Assert(!owner.unionAA && owner.aaGroups.Length=3,"HostBackdrop uses validated paired clips")
        hwnd := owner.hwnd, refCount := owner.refs.Length
        borrowed := CompositionBackdrop.Create(s,panel.Hwnd,owner,true)
        Assert(borrowed is CompositionPanelBackdrop,"panel borrows owner")
        panel.Show(Format("NA x{} y{} w200 h120",x+100,y+40))
        owner.Sync(x,y,400,40,40,0,true,{edge:"bottom",start:100,end:300})
        for n in [1,5,40,80,120,40,1] {
            borrowed.Sync(x+100,y+40,200,120,n,120-n,false,{edge:"top",start:0,end:200})
            Assert(owner.aaActive && !owner.failed && owner.hwnd=hwnd,"AA stays active on adjacent cropped panel")
            Assert(owner.refs.Length=refCount,"no retained COM interfaces added per frame")
            if owner.unionAA {
                Assert(UnionContains(owner,x+200,y+39.5),"native union includes toolbar above join")
                Assert(UnionContains(owner,x+200,y+40.5),"native union includes panel below join")
                Assert(UnionContains(owner,x+200,y+40+n-.5),"native union contains last visible row")
                Assert(!UnionContains(owner,x+200,y+40+n+.5),"native union excludes area below crop")
                Assert(!UnionContains(owner,x+50,y+40.5),"native union excludes area beside panel")
            }
        }
        borrowed.Sync(x+100,y+39,200,120,120,0,false,{edge:"top",start:0,end:200})
        Assert(owner.aaEnabled && !owner.aaActive && !owner.failed,"overlap uses baseline")
        Assert(!owner.clipAttached,"baseline overlap detaches root clip")
        borrowed.Sync(x+100,y+40,200,120,120,0,false,{edge:"top",start:0,end:200})
        Assert(owner.aaActive && !owner.failed,"AA recovers on adjacent frame")
        borrowedSecond := CompositionBackdrop.Create(s,secondPanel.Hwnd,owner,true)
        secondPanel.Show(Format("NA x{} y{} w100 h90",x+300,y+40))
        owner.Sync(x,y,400,40,40,0,true,{edge:"bottom",start:100,end:400})
        for n in [1,20,45,90] {
            borrowed.Sync(x+100,y+40,200,120,120-n, n,false,{edge:"top",start:0,end:200})
            borrowedSecond.Sync(x+300,y+40,100,90,n,90-n,false,{edge:"top",start:0,end:100})
            Assert(owner.panels.Count=2 && owner.aaActive && !owner.failed,"two non-overlapping panels share AA material")
            Assert(owner.hwnd=hwnd && owner.refs.Length=refCount,"two-panel frames reuse existing resources")
            if owner.unionAA {
                Assert(UnionContains(owner,x+350,y+40+n-.5),"native union includes incoming panel")
                Assert(!UnionContains(owner,x+350,y+40+n+.5),"native union respects incoming crop")
                Assert(UnionContains(owner,x+200,y+40.5),"native union preserves outgoing panel")
            }
        }
        borrowed.Hide(), panel.Hide()
        Assert(owner.panels.Count=1 && owner.panels.Has(secondPanel.Hwnd),"hiding departing panel preserves incoming region")
        borrowedSecond.Hide(), secondPanel.Hide()
        owner.Sync(x,y,400,40,40,0,true,0)
        Assert(owner.aaActive && owner.refs.Length=refCount && owner.hwnd=hwnd,"close reuses visual tree")
        owner.Dispose()
        Assert(!owner.currentPath && !owner.currentSource && !owner.clipAttached,"union references cleared")
        Assert(!DllCall("User32\IsWindow","Ptr",hwnd,"Int"),"owner disposal removes HWND")
        result .= "; PASS: AA shared HWND lifecycle (visual/input still manual)"
    }
} finally {
    if borrowed
        borrowed.Dispose()
    if borrowedSecond
        borrowedSecond.Dispose()
    if owner
        owner.Dispose()
    secondPanel.Destroy(), panel.Destroy(), front.Destroy()
}
DPTestComplete(result,"Composition AA tests")
