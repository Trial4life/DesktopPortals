#Requires AutoHotkey v2.0
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include ..\..\src\Platform\ShellDropData.ahk
#Include ..\..\src\Platform\ShellDropTarget.ahk
#Include ..\..\src\Platform\DirectWriteText.ahk
#Include ..\..\src\Platform\LayeredCanvas.ahk
#Include ..\..\src\Platform\DesktopLayer.ahk
#Include ..\..\src\Platform\AcrylicBackdrop.ahk
#Include ..\..\src\Platform\CompositionBackdrop.ahk
#Include ..\..\src\UI\PortalLayout.ahk
#Include ..\..\src\UI\ToolbarView.ahk
#Include TestSupport.ahk
Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
AlphaAt(canvas,x,y) {
    DllCall("Gdiplus\GdipFlush","Ptr",canvas.g,"Int",1)
    return NumGet(canvas.bits,(y*canvas.width+x)*4+3,"UChar")
}
c := LayeredCanvas(100,80)
try {
    settings := {opacity:50,rounded:0,border:0,theme:"Dark"}
    palette := {bg:"222C39"}
    c.Surface(settings,palette)
    Assert(Abs(AlphaAt(c,50,40)-128)<=1,"50% panel alpha in actual DIB")
    c.Fill(40,30,20,20,LayeredCanvas.Color("FFFFFF"))
    Assert(AlphaAt(c,50,40)=255,"opaque foreground over translucent background")
    Assert(Abs(AlphaAt(c,20,20)-128)<=1,"background stays translucent")
    palette.sharedTint := true
    c.Surface(settings,palette)
    Assert(AlphaAt(c,50,40)=1,"shared material tint not painted twice by foreground")
    c.Fill(40,30,20,20,LayeredCanvas.Color("FFFFFF"))
    Assert(AlphaAt(c,50,40)=255 && AlphaAt(c,20,20)=1,"foreground stays opaque over shared material")
    palette.sharedTint := false
    c.Surface(settings,palette)
    Assert(Abs(AlphaAt(c,50,40)-128)<=1,"fallback restores normal foreground tint")
    ; Experimental outline: test pixels in a real GDI+ bitmap, independently
    ; of Windows Composition availability. Shared edge must remain unpainted.
    palette.sharedTint := true, palette.border := "FFFFFF", settings.border := 1
    c.Surface(settings,palette,false,0,0,true)
    Assert(AlphaAt(c,0,40)>=240 && AlphaAt(c,99,40)>=240,"inset outline covers both vertical sides")
    Assert(AlphaAt(c,50,0)>=240 && AlphaAt(c,50,79)>=240,"inset outline covers both horizontal sides")
    c.Surface(settings,palette,false,{edge:"top",start:0,end:100},0,true)
    Assert(AlphaAt(c,50,0)=1,"shared top edge omitted")
    Assert(AlphaAt(c,0,1)>=240 && AlphaAt(c,99,1)>=240,"vertical outline continues to top join")
    Assert(AlphaAt(c,0,0)>=240 && AlphaAt(c,99,0)>=240,"vertical outline covers actual top seam pixels")
    c.Surface(settings,palette,false,{edge:"bottom",start:0,end:100},0,true)
    Assert(AlphaAt(c,50,79)=1,"shared bottom edge omitted")
    Assert(AlphaAt(c,0,79)>=240 && AlphaAt(c,99,79)>=240,"vertical outline covers actual bottom seam pixels")
    ; A nonzero radius still produces square corners on a fully joined edge.
    settings.rounded := 1, settings.radius := 14
    c.Surface(settings,palette,false,{edge:"top",start:0,end:100},0,true)
    Assert(AlphaAt(c,0,0)>=240 && AlphaAt(c,99,0)>=240 && AlphaAt(c,50,0)=1,"rounded panel top join is continuous")
    c.Surface(settings,palette,false,{edge:"bottom",start:0,end:100},0,true)
    Assert(AlphaAt(c,0,79)>=240 && AlphaAt(c,99,79)>=240 && AlphaAt(c,50,79)=1,"rounded panel bottom join is continuous")
    c.Surface(settings,palette,false,{edge:"top",start:0,end:80},0,true)
    Assert(AlphaAt(c,0,0)>=240 && AlphaAt(c,40,0)=1 && AlphaAt(c,84,0)>=240,"partial top join flush left")
    c.Surface(settings,palette,false,{edge:"bottom",start:20,end:100},0,true)
    Assert(AlphaAt(c,99,79)>=240 && AlphaAt(c,60,79)=1 && AlphaAt(c,16,79)>=240,"partial bottom join flush right")
    settings.rounded := 0
    c.Surface(settings,palette,false,{edge:"bottom",start:20,end:80},0,true)
    Assert(AlphaAt(c,50,79)=1,"partial bottom join omitted")
    Assert(AlphaAt(c,10,79)>=240 && AlphaAt(c,90,79)>=240,"unjoined bottom segments retained")
    settings.border := 0, palette.sharedTint := false
    settings.opacity := 0
    c.Surface(settings,palette)
    Assert(AlphaAt(c,50,40)=1,"zero setting retains one alpha unit for mouse hit testing")
    c.Fill(40,30,20,20,LayeredCanvas.Color("FFFFFF"))
    Assert(AlphaAt(c,50,40)=255 && AlphaAt(c,20,20)=1,"zero opacity preserves foreground and hit surface")
    settings.rounded := 1, settings.radius := 14
    c.Surface(settings,palette,false)
    Assert(AlphaAt(c,0,0)=0 && AlphaAt(c,50,40)=1,"transparent rounded exterior with interactive interior")
    settings.opacity := 50
    c.Surface(settings,palette,true)
    Assert(AlphaAt(c,50,1)>0,"attached top has no vertical padding")
    c.Surface(settings,palette,false)
    Assert(AlphaAt(c,0,0)=0,"detached rounded corner transparent")
    c.Surface(settings,palette,false,{edge:"top",start:0,end:75})
    Assert(AlphaAt(c,1,1)>0,"joined top left is square")
    Assert(AlphaAt(c,50,0)>0,"joined edge has no gap")
    c.Surface(settings,palette,false,{edge:"top",start:0,end:100},{x:0,y:40,w:100,h:40,flush:true,color:LayeredCanvas.Color("405060",180)})
    Assert(AlphaAt(c,0,60)=180 && AlphaAt(c,99,60)=180,"full-width hover reaches sides")
    Assert(AlphaAt(c,50,79)=180,"full-width hover reaches bottom")
    Assert(AlphaAt(c,0,79)=0 && AlphaAt(c,99,79)=0,"hover preserves rounded transparent corners")
    Assert(Abs(AlphaAt(c,50,39)-128)<=1,"unhovered row stays at base opacity")
    settings.radius := 7
    hoverRect := PortalLayout.ListHoverRect(settings,1,{x:0,y:24,w:100,h:34})
    Assert(hoverRect.x=4 && hoverRect.w=92 && hoverRect.y=24 && hoverRect.h=34 && hoverRect.radius=5,"restore original default list hover geometry")
    hoverRect.color := LayeredCanvas.Color("405060",180)
    c.Surface(settings,palette,false,0,hoverRect)
    Assert(AlphaAt(c,50,40)=180,"rounded hover replaces alpha")
    Assert(Abs(AlphaAt(c,0,40)-128)<=1 && Abs(AlphaAt(c,99,40)-128)<=1,"side margins retain base alpha")
    Assert(Abs(AlphaAt(c,3,24)-128)<=1,"pixel outside highlight retains base alpha")
    settings.radius := 3
    Assert(PortalLayout.ListHoverRect(settings,1,{x:0,y:24,w:100,h:34}).radius=3,"small radii preserve legacy appearance")
    settings.radius := 0
    Assert(PortalLayout.ListHoverRect(settings,1,{x:0,y:24,w:100,h:34}).radius=0,"zero radius stays square")
    settings.radius := 7
    settings.rounded := 0
    Assert(PortalLayout.ListHoverRect(settings,1,{x:0,y:24,w:100,h:34}).radius=0,"square panel uses square highlight")
    settings.rounded := 1, settings.radius := 7
    defaultDpiRect := PortalLayout.ListHoverRect(settings,1.5,{x:0,y:6,w:150,h:51})
    Assert(defaultDpiRect.x=6 && defaultDpiRect.radius=8,"default highlight matches legacy at 150% DPI")
    expectedRadii := [0,1,2,3,4,5,5,5,6,6,7,8,9,9,10,11,12,13,14,15,16]
    for expected in expectedRadii {
        settings.radius := A_Index-1
        Assert(PortalLayout.ListHoverRect(settings,1,{x:0,y:4,w:100,h:34}).radius=expected,"radius progression at 100% DPI")
    }
    ; One radius for every List portal using the same row size. The
    ; smaller physical window bound is still respected on narrow displays.
    settings.radius := 20, settings.rounded := 1
    Assert(PortalLayout.ListCornerRadius(settings,1,100,34,26)=16,"16px icons cap panel radius at 16")
    Assert(PortalLayout.ListCornerRadius(settings,1,100,38,30)=18,"20px icons cap panel radius at 18")
    Assert(PortalLayout.ListCornerRadius(settings,1,100,42,34)=20,"24px icons allow full radius")
    for scale in [1,1.25,1.5,1.75,2,2.5] {
        margin := PortalLayout.ListMargin(scale), panelW := Round(100*scale)
        for iconSize in [16,20,24,28,32,40,48,64] {
            rowH := Round((iconSize+10)*scale)
            previousRadius := -1
            Loop 21 {
                requested := A_Index-1, settings.radius := requested
                reference := PortalLayout.ListCornerRadius(settings,scale,panelW,rowH+2*margin,rowH)
                firstRect := PortalLayout.ListHoverRect(settings,scale,{x:0,y:margin,w:panelW,h:rowH},reference)
                Assert(firstRect.radius>=previousRadius,"highlight radius grows monotonically")
                previousRadius := firstRect.radius
                if requested<=7
                    Assert(firstRect.radius=Round(Min(5,requested)*scale),"legacy highlight preserved through the default at every DPI")
                for count in [1,2,6] {
                    panelH := count*rowH+2*margin
                    actual := PortalLayout.ListCornerRadius(settings,scale,panelW,panelH,rowH)
                    Assert(actual=reference,"radius independent of row count")
                    for row in [0,count-1] {
                        rect := PortalLayout.ListHoverRect(settings,scale,{x:0,y:margin+row*rowH,w:panelW,h:rowH},actual)
                        Assert(rect.radius=firstRect.radius,"uniform highlight radius across all rows")
                        Assert(rect.radius>=Max(0,actual-margin),"highlight is at least as rounded as the safe inset silhouette")
                        Assert(rect.radius<=actual,"highlight never exceeds outer radius")
                        Assert(2*rect.radius<rect.h && 2*rect.radius<rect.w,"hover fits row")
                        Assert(rect.x=margin && rect.w=panelW-2*margin && rect.h=rowH,"hit geometry remains unchanged")
                    }
                    for edge in ["top","bottom"] {
                        join := {edge:edge,start:0,end:panelW}
                        piece := CompositionBackdrop.Piece(1,0,0,panelW,panelH,1,0,settings,false,join,actual)
                        Assert(piece.c.r=actual,"material uses same physical radius as List foreground")
                        Assert(edge="top" ? (piece.c.tl=0 && piece.c.br=actual) : (piece.c.bl=0 && piece.c.tr=actual),"joined corners remain square")
                    }
                }
            }
        }
    }
    ; Actual GDI+ bitmap: the rounded highlight fits within the panel with
    ; a fixed 4px inset at maximum radius and the shortest logical row.
    shortCanvas := LayeredCanvas(100,34)
    try {
        settings.radius := 20, settings.opacity := 50, palette.sharedTint := false
        inner := PortalLayout.ListHoverRect(settings,1,{x:0,y:4,w:100,h:26},16)
        inner.color := LayeredCanvas.Color("405060",180)
        shortCanvas.Surface(settings,palette,false,0,inner,false,16)
        Assert(AlphaAt(shortCanvas,50,17)=180,"uniform highlight centre")
        Assert(AlphaAt(shortCanvas,4,4)<=129,"highlight corner remains unpainted")
        Assert(AlphaAt(shortCanvas,50,30)<=129,"bottom inset remains unpainted")
        Assert(AlphaAt(shortCanvas,0,0)=0,"foreground uses effective outer radius")
    } finally shortCanvas.Dispose()
    ; On a taller panel the override must win over the stored 20px value.
    c.Surface(settings,palette)
    oldCornerAlpha := AlphaAt(c,5,5)
    c.Surface(settings,palette,false,0,0,false,16)
    Assert(AlphaAt(c,5,5)>oldCornerAlpha,"foreground honors the supplied physical radius")
    settings.radius := 14
    tile := {x:12,y:36,w:92,h:86}
    Assert(ToolbarView.Contains(tile,58,36+48+5),"gap between icon and label is inside hit region")
    Assert(!ToolbarView.Contains(tile,104,60),"adjacent tile boundary excluded")
    Assert(ToolbarView.AnchorX("Left",0,1920,200)=0,"left alignment")
    Assert(ToolbarView.AnchorX("Center",0,1920,200)=860,"center alignment")
    Assert(ToolbarView.AnchorX("Right",0,1920,200)=1720,"right alignment")
    c.Surface(settings,palette)
    c.Text("Portal",10,10,80,40,LayeredCanvas.Color("F1F4F8"),14)
    Assert(Abs(AlphaAt(c,50,65)-128)<=1,"solid text does not change remote background alpha")
    Assert((c.BorderColor(settings,{border:"455569"})>>24)=255,"separator and border share opaque color")
    cfg := {iconSize:32,layoutMode:"Vertical",verticalColumns:2,columns:4}
    cell := PortalLayout.CellWidth(cfg,1), pad := PortalLayout.Padding(1)
    width := PortalLayout.HeaderWidth(cfg,1,1920)
    Assert(width=2*cell+2*pad,"vertical header matches panel width")
    Assert(PortalLayout.PanelColumns(cfg,cell,pad,width,1920,1)=2,"vertical uses fixed column count")
    Assert(PortalLayout.GridX(width,cell,2)=pad,"fixed column origin for all rows")
    Assert(LayeredCanvas.IsLightText(LayeredCanvas.Color("F1F4F8")),"light foreground weight policy")
    Assert(!LayeredCanvas.IsLightText(LayeredCanvas.Color("17212D")),"dark foreground weight policy")
    c.Text("Portal",10,10,80,40,LayeredCanvas.Color("F1F4F8"),13,4)
    c.Text("Portal",10,10,80,40,LayeredCanvas.Color("17212D"),13,0)
    cfg.layoutMode := "Horizontal"
    Assert(PortalLayout.HeaderWidth(cfg,1,1920)=cell+2*pad,"horizontal compact header")
    Assert(PortalLayout.PanelColumns(cfg,cell,pad,width,1920,7)=4,"horizontal width can expand")
    Assert(PortalLayout.PanelColumns(cfg,cell,pad,width,1920,1)=1,"horizontal adapts to actual count")
    cfg.gridCellWidth := 80, cfg.iconSize := 64, cfg.layoutMode := "Vertical"
    Assert(PortalLayout.CellWidth(cfg,1)=80,"large icon fits narrow grid cell without resizing")
    Assert(PortalLayout.HeaderWidth(cfg,1,1920)=176,"narrow grid header")
    cfg.verticalColumns := 8
    Assert(PortalLayout.HeaderWidth(cfg,1,500)=496,"narrow display fits complete columns")
    Assert(PortalLayout.GridX(496,80,6)=8,"capped grid remains centered")
    cfg.gridCellWidth := 152, cfg.verticalColumns := 3
    Assert(PortalLayout.HeaderWidth(cfg,1,1920)=472,"wide grid header")
    cfg.itemView := "List", cfg.listWidth := 320
    Assert(PortalLayout.HeaderWidth(cfg,1,1920)=320,"list width controls vertical header")
    cfg.layoutMode := "Horizontal"
    Assert(PortalLayout.HeaderWidth(cfg,1,1920)=320,"list width also controls horizontal header")
    Assert(PortalLayout.HeaderWidth(cfg,1.5,1920)=480,"list width scales with DPI")
    Assert(PortalLayout.EaseHeight(200,0,180)=1,"animation starts cropped")
    Assert(PortalLayout.EaseHeight(200,90,180)=100,"smoothstep midpoint")
    Assert(PortalLayout.EaseHeight(200,180,180)=200,"animation reaches full height")
    Assert(PortalLayout.EaseHeight(200,0,0)=200,"zero disables animation")
    Assert(PortalLayout.EaseProgress(0,100)=0 && PortalLayout.EaseProgress(50,100)=0.5 && PortalLayout.EaseProgress(100,100)=1,"shared forward/reverse easing")
    Assert(PortalLayout.RevealZone(100,0,100,200,30,0,0,1920,8,"ToolbarWidth"),"top edge included")
    Assert(PortalLayout.RevealZone(92,37,100,200,30,0,0,1920,8,"ToolbarWidth"),"margin included")
    Assert(!PortalLayout.RevealZone(91,37,100,200,30,0,0,1920,8,"ToolbarWidth"),"outside left margin")
    Assert(!PortalLayout.RevealZone(308,37,100,200,30,0,0,1920,8,"ToolbarWidth"),"outside right margin")
    Assert(!PortalLayout.RevealZone(150,38,100,200,30,0,0,1920,8,"ToolbarWidth"),"outside height")
    Assert(PortalLayout.RevealZone(-1800,-100, -1800,200,30,-1920,-100,0,8),"negative monitor coordinates")
    Assert(PortalLayout.RevealZone(0,37,100,200,30,0,0,1920,8),"full edge reveals left of toolbar")
    Assert(PortalLayout.RevealZone(1919,0,100,200,30,0,0,1920,8),"full edge reveals right of toolbar")
    Assert(!PortalLayout.RevealZone(1920,0,100,200,30,0,0,1920,8),"full edge excludes adjacent monitor")
    Assert(!PortalLayout.RevealZone(0,38,100,200,30,0,0,1920,8),"full edge excludes below strip")
    Assert(!PortalLayout.RevealZone(0,-1,100,200,30,0,0,1920,8),"full edge excludes above monitor")
    Assert(PortalLayout.RevealZone(-1920,-100,-1800,200,30,-1920,-100,0,8),"full edge supports negative monitor coordinates")

} finally {
    c.Dispose()
    LayeredCanvas.Stop()
}
DPTestComplete("PASS: renderer, layout, animation math and hit-region checks.","DesktopPortals tests")
