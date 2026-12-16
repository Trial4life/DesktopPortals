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
Visible(hwnd) {
    return DllCall("User32\IsWindowVisible","Ptr",hwnd,"Int")!=0
}
Topmost(hwnd) {
    return (DllCall("User32\GetWindowLongPtrW","Ptr",hwnd,"Int",-20,"Ptr")&8)!=0
}
Bounds(hwnd) {
    b := Buffer(16,0)
    Assert(DllCall("User32\GetWindowRect","Ptr",hwnd,"Ptr",b,"Int"),"get window bounds")
    return {x:NumGet(b,0,"Int"),y:NumGet(b,4,"Int"),w:NumGet(b,8,"Int")-NumGet(b,0,"Int"),h:NumGet(b,12,"Int")-NumGet(b,4,"Int")}
}
class ObservedAcrylicBackdrop extends AcrylicBackdrop {
    calls := 0
    firstVisible := false
    firstHeight := 0
    ApplyMaterial() {
        this.calls++
        if this.calls=1 {
            this.firstVisible := Visible(this.hwnd)
            this.firstHeight := Bounds(this.hwnd).h
        }
        super.ApplyMaterial()
    }
}
Assert(AcrylicBackdrop.SelectBackend([])="DWM","Legacy class retains validated native backend")
Assert(AcrylicBackdrop.OverlapEnabled([]),"default preserves 0.2.52 joined helpers")
Assert(AcrylicBackdrop.OverlapEnabled(["--acrylic-overlap"]),"explicit overlap accepted")
Assert(!AcrylicBackdrop.OverlapEnabled(["--acrylic-overlap","--acrylic-no-join"]),"no-join overrides overlap")
Assert(!AcrylicBackdrop.NeedsMaterial(true,false,false,false,false),"prepared hidden material not reapplied on show")
Assert(!AcrylicBackdrop.NeedsMaterial(true,false,true,true,false),"no reapply at end of slide")
Assert(AcrylicBackdrop.NeedsMaterial(false,false,true,false,false),"failed hidden initialization retries")
Assert(AcrylicBackdrop.NeedsMaterial(true,true,true,true,false),"legacy path retries at full size")
Assert(AcrylicBackdrop.SelectBackend(["--acrylic-accent"])="Accent","Accent requires explicit opt-in")
Assert(AcrylicBackdrop.SelectBackend(["--acrylic-dwm"])="DWM","explicit native backend")
Assert(AcrylicBackdrop.SelectBackend(["--acrylic-accent","--acrylic-dwm"])="DWM","last backend argument wins")
Assert(AcrylicBackdrop.SelectBackend(["--no-acrylic"])="DWM","recovery does not change backend selection")
s := SettingsStore.Defaults()
Assert(!s.acrylic && !s.acrylicShadow,"off by default")
Assert(AcrylicBackdrop.HoverOverlay("222C39")=0x26FFFFFF,"dark Acrylic uses a translucent white veil")
Assert(ContrastPolicy.UseListHoverOverlay("Dark",false),"plain dark List uses same neutral hover")
Assert(!ContrastPolicy.UseListHoverOverlay("Light",false),"plain light List retains original hover")
Assert(ContrastPolicy.UseListHoverOverlay("Light",true),"Acrylic retains existing policy")
Assert(ContrastPolicy.ListHoverOverlay("222C39")=AcrylicBackdrop.HoverOverlay("222C39"),"shared hover policy")
Assert(AcrylicBackdrop.HoverOverlay("FFFFFF")=0x20000000,"very light Acrylic uses a restrained contrast veil")
front := Gui("-Caption +ToolWindow +E0x08000000 -DPIScale","DesktopPortals Acrylic smoke test")
back := 0, result := "PASS: region and backdrop lifecycle. Visual blur still requires inspection."
try {
    Assert(!AcrylicBackdrop.Create(s,front.Hwnd),"disabled path allocates no helper")
    s.acrylic := 1, s.opacity := 100
    Assert(!AcrylicBackdrop.Create(s,front.Hwnd),"opaque path allocates no helper")
    s.opacity := 50, s.radius := 7, s.rounded := 1
    Assert(AcrylicBackdrop.NativeCorner(s)=2,"standard native corners")
    s.radius := 4
    Assert(AcrylicBackdrop.NativeCorner(s)=3,"small native corners")
    s.rounded := 0
    Assert(AcrylicBackdrop.NativeCorner(s)=1,"square native corners")
    s.rounded := 1, s.radius := 7
    bar := {x:100,y:100,w:400,h:30}
    f := AcrylicBackdrop.JoinedFrame(s,1,300,130,200,100,{edge:"top",start:0,end:200},bar)
    Assert(f.overlap=10 && f.y=120 && f.h=110 && f.y+f.h=230,"downward join hides native top corners")
    f := AcrylicBackdrop.JoinedFrame(s,1,100,50,200,50,{edge:"bottom",start:0,end:200},bar)
    Assert(f.overlap=10 && f.y=50 && f.h=60,"upward join hides native bottom corners")
    f := AcrylicBackdrop.JoinedFrame(s,1,300,130,200,1,{edge:"top",start:0,end:200},bar)
    Assert(f.y=120 && f.h=11 && f.y+f.h=131,"animation retains exposed edge")
    f := AcrylicBackdrop.JoinedFrame(s,1,350,130,200,100,{edge:"top",start:0,end:150},bar)
    Assert(!f.overlap && f.y=130 && f.h=100,"partial width cannot spill outside toolbar")
    f := AcrylicBackdrop.JoinedFrame(s,1,300,131,200,100,{edge:"top",start:0,end:200},bar)
    Assert(!f.overlap,"detached panel does not overlap")
    f := AcrylicBackdrop.JoinedFrame(s,2,300,130,200,100,{edge:"top",start:0,end:200},bar)
    Assert(!f.overlap,"insufficient toolbar height at high DPI does not overlap")
    s.rounded := 0
    f := AcrylicBackdrop.JoinedFrame(s,1,300,130,200,100,{edge:"top",start:0,end:200},bar)
    Assert(!f.overlap,"square corners need no workaround")
    s.rounded := 1
    c := AcrylicBackdrop.Corners(s,200,100,true,0)
    Assert(c.tl=0 && c.tr=0 && c.bl>0 && c.br>0,"snapped header corners")
    c := AcrylicBackdrop.Corners(s,200,100,false,{edge:"top",start:0,end:200})
    Assert(c.tl=0 && c.tr=0,"joined panel corners")
    joined := AcrylicBackdrop.BuildRegion(200,100,100,0,c)
    try {
        Assert(DllCall("Gdi32\PtInRegion","Ptr",joined,"Int",0,"Int",0,"Int"),"join top-left remains square")
        Assert(DllCall("Gdi32\PtInRegion","Ptr",joined,"Int",199,"Int",0,"Int"),"join top-right remains square")
        Assert(!DllCall("Gdi32\PtInRegion","Ptr",joined,"Int",199,"Int",99,"Int"),"free lower corner rounded")
    } finally DllCall("Gdi32\DeleteObject","Ptr",joined)
    edge := AcrylicBackdrop.Corners(s,200,100,true,{edge:"bottom",start:100,end:200})
    Assert(edge.tl=0 && edge.tr=0 && edge.bl>0 && edge.br=0,"only attached end of snapped toolbar is squared")
    joined := AcrylicBackdrop.BuildRegion(200,100,100,0,edge)
    try {
        Assert(!DllCall("Gdi32\PtInRegion","Ptr",joined,"Int",0,"Int",99,"Int"),"free toolbar corner rounded")
        Assert(DllCall("Gdi32\PtInRegion","Ptr",joined,"Int",199,"Int",99,"Int"),"joined toolbar corner square")
    } finally DllCall("Gdi32\DeleteObject","Ptr",joined)
    ; This exercises the Legacy/Accent GDI region, not Composition's
    ; pixel-center scanlines (which are covered by CompositionTests).
    ; Native rounded regions can exclude their outermost bottom/right pixels.
    ; Verify the crop against the full native silhouette instead of requiring
    ; a particular rasterization of the last row of a rounded rectangle.
    full := AcrylicBackdrop.BuildRegion(200,100,100,0,c)
    try {
        for sourceY in [0,25,50] {
            region := AcrylicBackdrop.BuildRegion(200,100,50,sourceY,c)
            try {
                Assert(DllCall("Gdi32\PtInRegion","Ptr",region,"Int",100,"Int",0,"Int"),"cropped region top interior")
                Assert(DllCall("Gdi32\PtInRegion","Ptr",region,"Int",100,"Int",47,"Int"),"cropped region lower interior")
                Loop 50 {
                    y := A_Index-1
                    for x in [0,1,7,50,100,150,192,198,199] {
                        expected := DllCall("Gdi32\PtInRegion","Ptr",full,"Int",x,"Int",y+sourceY,"Int")
                        actual := DllCall("Gdi32\PtInRegion","Ptr",region,"Int",x,"Int",y,"Int")
                        Assert(actual=expected,"crop preserves native silhouette at " x "," y " sourceY=" sourceY)
                    }
                }
                Assert(!DllCall("Gdi32\PtInRegion","Ptr",region,"Int",100,"Int",-1,"Int"),"crop excludes row above")
                Assert(!DllCall("Gdi32\PtInRegion","Ptr",region,"Int",100,"Int",50,"Int"),"crop excludes remainder")
            } finally DllCall("Gdi32\DeleteObject","Ptr",region)
        }
    } finally DllCall("Gdi32\DeleteObject","Ptr",full)
    ; Square regions have an exact half-open boundary and must retain the
    ; final visible row. This is a separate strict off-by-one check.
    square := {r:0,tl:0,tr:0,bl:0,br:0}
    region := AcrylicBackdrop.BuildRegion(200,100,50,50,square)
    try {
        Assert(DllCall("Gdi32\PtInRegion","Ptr",region,"Int",100,"Int",49,"Int"),"square crop retains last visible row")
        Assert(!DllCall("Gdi32\PtInRegion","Ptr",region,"Int",100,"Int",50,"Int"),"square crop excludes first hidden row")
        Assert(DllCall("Gdi32\PtInRegion","Ptr",region,"Int",199,"Int",49,"Int"),"square crop retains rightmost pixel")
        Assert(!DllCall("Gdi32\PtInRegion","Ptr",region,"Int",200,"Int",49,"Int"),"square crop excludes right edge")
    } finally DllCall("Gdi32\DeleteObject","Ptr",region)
    back := AcrylicBackdrop.Create(s,front.Hwnd)
    if !back
        result := "PASS: region and disabled paths. SKIP: system transparency or recovery mode disabled Acrylic."
    else {
        front.Show("NA x100 y100 w200 h100")
        back.Sync(100,100,200,100,100,0,true,0)
        if back.failed {
            Assert(!back.hwnd,"fallback destroys rejected helper")
            result := "PASS: fallback. SKIP: Windows backdrop rejected: " back.lastError
        } else {
            Assert(Visible(back.hwnd),"helper visible")
            Assert(DesktopLayer.backdrops.Has(back.hwnd),"helper registered as non-anchor")
            Assert(!DllCall("User32\IsWindowEnabled","Ptr",back.hwnd,"Int"),"helper cannot receive input")
            Assert(DllCall("User32\GetWindow","Ptr",back.hwnd,"UInt",3,"Ptr")=front.Hwnd,"directly behind foreground")
            Assert(Bounds(back.hwnd).h=100,"initial size")
            if back.backend="DWM" {
                Assert(AcrylicBackdrop.activeWindows.Has(back.hwnd),"scoped activation handler")
                reg := DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",1,"Int",1,"Ptr")
                try Assert(DllCall("User32\GetWindowRgn","Ptr",back.hwnd,"Ptr",reg,"Int")=0,"native DWM has no custom region")
                finally DllCall("Gdi32\DeleteObject","Ptr",reg)
            } else {
                reg := DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",1,"Int",1,"Ptr")
                try {
                    Assert(DllCall("User32\GetWindowRgn","Ptr",back.hwnd,"Ptr",reg,"Int")>0,"Accent helper has explicit region")
                    Assert(DllCall("Gdi32\PtInRegion","Ptr",reg,"Int",0,"Int",0,"Int"),"snapped helper top square")
                    Assert(!DllCall("Gdi32\PtInRegion","Ptr",reg,"Int",199,"Int",99,"Int"),"helper free bottom corner rounded")
                } finally DllCall("Gdi32\DeleteObject","Ptr",reg)
            }
            Assert(back.materialReady && back.fullMaterial,"material configured at full size")
            ; A short snapped toolbar must follow the same material lifecycle.
            focusBefore := DllCall("User32\GetForegroundWindow","Ptr")
            back.Sync(100,100,200,30,30,0,true,0)
            Assert(Bounds(back.hwnd).h=30,"short toolbar height")
            Assert(DllCall("User32\GetForegroundWindow","Ptr")=focusBefore,"backdrop sync does not activate helper")
            if back.backend="DWM" {
                panelFront := Gui("-Caption +ToolWindow +E0x08000000 -DPIScale","Joined Acrylic smoke test")
                panelBack := 0
                try {
                    panelFront.Show("NA x100 y130 w200 h100")
                    panelBack := ObservedAcrylicBackdrop(s,panelFront.Hwnd)
                    Assert(panelBack,"second helper available")
                    focusBefore := DllCall("User32\GetForegroundWindow","Ptr")
                    panelBack.Sync(100,130,200,100,1,99,false,{edge:"top",start:0,end:200},back)
                    dpi := DllCall("User32\GetDpiForWindow","Ptr",panelFront.Hwnd,"UInt")
                    cold := back.joinEnabled ? AcrylicBackdrop.JoinedFrame(s,(dpi?dpi:A_ScreenDPI)/96,100,130,200,1,{edge:"top",start:0,end:200},Bounds(back.hwnd)) : {h:1}
                    if !panelBack.legacyInit {
                        Assert(panelBack.calls=1 && !panelBack.firstVisible,"first DWM material requested while hidden")
                        Assert(panelBack.firstHeight=cold.h+99,"first material requested at full joined height")
                    }
                    panelBack.Sync(100,130,200,100,100,0,false,{edge:"top",start:0,end:200},back)
                    if !panelBack.legacyInit
                        Assert(panelBack.calls=1,"no material reapplication at slide completion")
                    Assert(!panelBack.failed && panelBack.materialReady,"joined helper retains material")
                    actual := Bounds(panelBack.hwnd)
                    dpi := DllCall("User32\GetDpiForWindow","Ptr",panelFront.Hwnd,"UInt")
                    expected := back.joinEnabled ? AcrylicBackdrop.JoinedFrame(s,(dpi?dpi:A_ScreenDPI)/96,100,130,200,100,{edge:"top",start:0,end:200},Bounds(back.hwnd)) : {x:100,y:130,w:200,h:100,overlap:0}
                    Assert(actual.y=expected.y && actual.h=expected.h,"joined helper follows calculated bounds")
                    if !back.joinEnabled
                        Assert(actual.y=130 && actual.h=100,"no-join helper has no overlap")
                    anchor := expected.overlap ? AcrylicBackdrop.LowerAnchor(panelFront.Hwnd,back.hwnd) : panelFront.Hwnd
                    Assert(DllCall("User32\GetWindow","Ptr",panelBack.hwnd,"UInt",3,"Ptr")=anchor,"joined helper below both foregrounds")
                    Assert(Bounds(panelFront.Hwnd).y=130 && Bounds(panelFront.Hwnd).h=100,"foreground geometry unchanged")
                    Assert(DllCall("User32\GetForegroundWindow","Ptr")=focusBefore,"joined sync does not steal focus")
                    panelFront.Hide(), panelBack.CheckVisibility()
                    Assert(!Visible(panelBack.hwnd),"joined helper hides with panel")
                    panelFront.Show("NA x100 y130 w200 h100")
                    panelBack.Sync(100,130,200,100,1,99,false,{edge:"top",start:0,end:200},back)
                    panelBack.Sync(100,130,200,100,100,0,false,{edge:"top",start:0,end:200},back)
                    if !panelBack.legacyInit
                        Assert(panelBack.calls=1,"warm reopen retains prepared material")
                } finally {
                    if panelBack
                        panelBack.Dispose()
                    panelFront.Destroy()
                }
            }
            back.Hide()
            back.Sync(100,100,200,100,100,0,true,0)
            Assert(back.materialReady && back.fullMaterial,"material restored after hide")
            back.Sync(100,100,200,100,50,50,true,0)
            Assert(Bounds(back.hwnd).h=50,"cropped animation size")
            Assert(!back.fullMaterial,"partial reveal state")
            back.Sync(100,100,200,100,100,0,true,0)
            Assert(back.fullMaterial,"material refreshed at full reveal")
            back.Sync(100,100,200,100,50,50,true,0)
            DesktopLayer.SetZ(front.Hwnd,-1)
            back.Sync(100,100,200,100,50,50,true,0)
            Assert(Topmost(back.hwnd) && Topmost(front.Hwnd),"overlay Z-order")
            DesktopLayer.SetZ(front.Hwnd,-2)
            back.Sync(100,100,200,100,50,50,true,0)
            Assert(!Topmost(back.hwnd),"desktop demotion")
            front.Hide(), back.CheckVisibility()
            Assert(!Visible(back.hwnd),"foreground hide removes backdrop")
            hwnd := back.hwnd
            back.Dispose()
            Assert(!DllCall("User32\IsWindow","Ptr",hwnd,"Int") && !DesktopLayer.backdrops.Has(hwnd),"dispose removes native window and registry entry")
            Assert(!AcrylicBackdrop.activeWindows.Has(hwnd),"activation handler unregistered")
        }
    }
} finally {
    if back
        back.Dispose()
    front.Destroy()
}
DPTestComplete(result,"DesktopPortals Acrylic tests")
