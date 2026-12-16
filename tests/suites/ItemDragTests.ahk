#Requires AutoHotkey v2.0
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include ..\..\src\Services\StartupShortcut.ahk
#Include ..\..\src\Services\PortalRepository.ahk
#Include ..\..\src\Services\PortalArchive.ahk
#Include ..\..\src\Services\IconProvider.ahk
#Include ..\..\src\Services\IconLibrary.ahk
#Include ..\..\src\Services\HotkeyManager.ahk
#Include ..\..\src\Platform\DesktopLayer.ahk
#Include ..\..\src\Platform\RevealGesture.ahk
#Include ..\..\src\Platform\ShellDropData.ahk
#Include ..\..\src\Platform\ShellDropTarget.ahk
#Include ..\..\src\Platform\DirectWriteText.ahk
#Include ..\..\src\Platform\LayeredCanvas.ahk
#Include ..\..\src\Platform\AcrylicBackdrop.ahk
#Include ..\..\src\Platform\CompositionBackdrop.ahk
#Include ..\..\src\UI\PortalLayout.ahk
#Include ..\..\src\UI\ToolbarView.ahk
#Include ..\..\src\UI\PortalView.ahk
#Include ..\..\src\UI\ItemDragPreview.ahk
#Include ..\..\src\Core\AppInfo.ahk
#Include ..\..\src\UI\Settings\SettingsDialogLayout.ahk
#Include ..\..\src\UI\Settings\SettingsSidebar.ahk
#Include ..\..\src\UI\Settings\SettingsScrollHost.ahk
#Include ..\..\src\UI\Settings\SettingsWindow.ahk
#Include ..\..\src\UI\Settings\CategoriesPage.ahk
#Include ..\..\src\UI\Settings\HotkeysPage.ahk
#Include ..\..\src\UI\Settings\AppearancePage.ahk
#Include ..\..\src\UI\Settings\LayoutPage.ahk
#Include ..\..\src\UI\Settings\BehaviorPage.ahk
#Include ..\..\src\UI\Settings\ConfigurationPage.ahk
#Include ..\..\src\UI\SettingsView.ahk
#Include ..\..\src\Core\Application.ahk
#Include TestSupport.ahk

SettingsSidebar.assetDirectory := A_ScriptDir "\..\..\assets\settings"

Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
; Test the marker independently from any screen or monitor geometry.
; Two columns of 100 pixels, three rows, three occupied cells.
a := PortalLayout.ItemInsertion(30,40,10,20,100,80,2,3,1,3)
b := PortalLayout.ItemInsertion(90,40,10,20,100,80,2,3,1,3)
c := PortalLayout.ItemInsertion(130,40,10,20,100,80,2,3,1,3)
d := PortalLayout.ItemInsertion(190,40,10,20,100,80,2,3,1,3)
e := PortalLayout.ItemInsertion(190,120,10,20,100,80,2,3,1,3)
Assert(a.boundary=1 && a.x=10 && a.y=20,"before first tile")
Assert(b.boundary=2 && c.boundary=2 && b.x=c.x,"shared boundary between neighboring tiles")
Assert(d.boundary=3 && d.x=210 && d.y=20,"after last tile on row")
Assert(e.boundary=4 && e.x=110 && e.y=100,"empty cell maps to end of last occupied row")
Assert(!PortalLayout.ItemInsertion(0,40,10,20,100,80,2,3,1,3),"outside grid rejected")
Assert(!PortalLayout.ItemInsertion(30,40,10,20,100,80,2,3,1,0),"empty portal rejected")
Assert(PortalLayout.ItemInsertion(30,40,10,20,100,80,2,3,7,3).boundary=7,"page offset applied")
; List boundary uses row halves and an absolute page offset.
la := PortalLayout.ListInsertion(30,25,10,20,200,34,4,1,3)
lb := PortalLayout.ListInsertion(30,40,10,20,200,34,4,1,3)
lc := PortalLayout.ListInsertion(30,60,10,20,200,34,4,1,3)
ld := PortalLayout.ListInsertion(30,140,10,20,200,34,4,1,3)
Assert(la.boundary=1 && la.y=20 && la.w=200,"list before first row")
Assert(lb.boundary=2 && lc.boundary=2 && lb.y=lc.y,"shared horizontal boundary")
Assert(ld.boundary=4 && ld.y=122,"unused rows map to end")
Assert(!PortalLayout.ListInsertion(5,25,10,20,200,34,4,1,3),"outside list rejected")
Assert(PortalLayout.ListInsertion(30,25,10,20,200,34,4,7,3).boundary=7,"list page offset")
Loop 20 {
    count := A_Index
    order := []
    Loop count
        order.Push(A_Index)
    Loop count {
        from := A_Index
        Loop count+1 {
            boundary := A_Index
            target := PortalRepository.InsertionDestination(count,from,boundary)
            Assert(target>=1 && target<=count,"insertion target in bounds")
            moved := PortalRepository.MoveItem(order,from,target)
            Assert(moved[target]=from && moved.Length=count,"source at marker destination")
            if boundary=from || boundary=from+1
                Assert(target=from,"adjacent source boundaries are no-op")
        }
    }
}
root := A_Temp "\DesktopPortals-drag-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test folder already exists.")
DirCreate(root)
app := 0
try {
    app := Application(root)
    app.repo.Create("Test")
    Loop 3
        FileAppend("sample",app.repo.root "\Test\" A_Index ".txt")
    app.settings.layoutMode := "Vertical", app.settings.verticalColumns := 2
    app.Build(), app.OpenPanel(1,false)
    panel := app.panel
    tile := panel.ItemAt(1)
    x := panel.x+tile.x+2, y := panel.y+tile.y+2
    Assert(panel.Hit(x,y)=1,"initial hit")
    pages := panel.pages
    panel.pages := Map()
    try {
        Assert(!panel.Hit(x,y) && !panel.ItemAt(1),"missing page is safe")
        Assert(!panel.DropInsertion(x,y),"missing page rejects drop")
        panel.Render(), panel.SetHover(1)
    } finally panel.pages := pages
    panel.updating := true
    try {
        Assert(!panel.Hit(x,y) && !panel.ItemAt(1),"mouse events ignored during cache replacement")
        Assert(!panel.DropInsertion(x,y),"drop ignored during replacement")
        panel.Render(), panel.Activate(1)
    } finally panel.updating := false
    Loop 12 {
        revision := panel.revision
        items := panel.items.Clone()
        items.Push(items.RemoveAt(1))
        panel.ReorderItems(items)
        Assert(panel.revision=revision+1,"cache revision increments")
        Assert(panel.Hit(x,y)=1 && panel.ItemAt(1).path=items[1].path,"published page matches new order")
        marker := panel.DropInsertion(x,y)
        panel.SetDropMarker(marker)
        Assert(panel.dropMarker.boundary=(panel.page-1)*panel.perPage+1,"marker matches insertion boundary")
        panel.SetDropMarker(0)
        Assert(!panel.dropMarker,"marker cleared")
    }
    app.drag := {kind:"item",revision:panel.revision}
    activeDrag := app.drag
    app.FinishDrag(x,y,panel.gui.Hwnd,{kind:"item"})
    Assert(app.drag=activeDrag,"stale queued release cannot finish newer drag")
    app.drag := 0
    tile := panel.ItemAt(1)
    app.drag := {kind:"item",hwnd:panel.gui.Hwnd,index:(panel.page-1)*panel.perPage+1,action:1,page:panel.page,revision:panel.revision,x:x,y:y,moved:true,
        sourceName:panel.name,path:tile.path,wasPinned:false,threshold:5,hoverIndex:0,hoverAt:0}
    activeDrag := app.drag
    app.UpdateItemPreview(activeDrag,panel,x+12,y+12)
    Assert(app.itemPreview,"in-portal preview created")
    ghostHwnd := app.itemPreview.gui.Hwnd
    app.FinishDrag(x,y,panel.gui.Hwnd,{kind:"item"})
    Assert(app.itemPreview && app.drag=activeDrag,"stale release cannot dispose a newer preview")
    app.FinishDrag(x,y,0,activeDrag)
    Assert(!app.itemPreview && !app.drag && !DllCall("User32\IsWindow","Ptr",ghostHwnd,"Int"),"outside drop clears preview")
    app.drag := activeDrag
    app.UpdateItemPreview(activeDrag,panel,x+20,y+20)
    Assert(app.itemPreview,"preview recreated for next drag")
    ghostHwnd := app.itemPreview.gui.Hwnd
    app.ClosePanel()
    Assert(!app.itemPreview && !app.drag && !DllCall("User32\IsWindow","Ptr",ghostHwnd,"Int"),"closing panel cancels preview")
    app.settings.itemView := "List", app.settings.listRows := 2
    app.Build(), app.OpenPanel(1,false)
    panel := app.panel
    Assert(panel.listMode && panel.cols=1 && panel.pageCount=2,"compact single-column list paginates")
    Assert(panel.width=app.toolbar.tabs[1].w,"vertical list matches header")
    margin := PortalLayout.ListMargin(panel.scale)
    Assert(panel.pad=0 && panel.titleH=margin && panel.bottomPad=margin && panel.cellW=panel.width,"list margins do not narrow hit regions")
    Assert(panel.height=panel.rows*panel.cellH+panel.footerH+2*margin,"pagination includes vertical margins")
    tile := panel.ItemAt(1)
    x := panel.x+tile.x+2, y := panel.y+tile.y+2
    Assert(panel.Hit(x,y)=1,"list row hit region")
    Assert(tile.x=0 && tile.y=margin && tile.w=panel.width,"first row below decorative margin")
    Assert(panel.Hit(panel.x,panel.y+tile.y+tile.h//2)=1 && panel.Hit(panel.x+panel.width-1,panel.y+tile.y+tile.h//2)=1,"list hit regions reach both sides")
    panel.SetHover(1)
    ; The actual layered buffer shows higher row alpha without making the
    ; rest of the panel opaque. Sample away from icon, text and borders.
    DllCall("Gdiplus\GdipFlush","Ptr",panel.canvas.g,"Int",1)
    sampleX := tile.x+tile.w-Round(20*panel.scale), sampleY := tile.y+tile.h//2
    rowAlpha := NumGet(panel.canvas.bits,(sampleY*panel.width+sampleX)*4+3,"UChar")
    baseAlpha := NumGet(panel.canvas.bits,((sampleY+tile.h)*panel.width+sampleX)*4+3,"UChar")
    Assert(rowAlpha>baseAlpha,"hover increases row alpha")
    marker := panel.DropInsertion(x,y+tile.h-4)
    Assert(marker.boundary=2 && marker.y=tile.y+tile.h,"list lower half inserts after row")
    panel.SetDropMarker(marker)
    Assert(panel.dropMarker.w=tile.w,"horizontal marker spans row")
    panel.ChangePage(1)
    tile := panel.ItemAt(1)
    marker := panel.DropInsertion(panel.x+tile.x+2,panel.y+tile.y+2)
    Assert(marker.boundary=3,"list second page uses absolute insertion index")
    ; Without pagination, the last row retains the same height as the
    ; first, with a decorative bottom margin and clipped rounded highlight.
    app.settings.listRows := 6, app.settings.rounded := 1, app.settings.radius := 14, app.settings.border := 0
    app.Build(), app.OpenPanel(1,false)
    panel := app.panel
    first := panel.ItemAt(1), last := panel.ItemAt(3)
    Assert(!panel.footerH && first.h=last.h && last.y+last.h+panel.bottomPad=panel.height,"last row equal height with bottom margin")
    panel.SetHover(3)
    DllCall("Gdiplus\GdipFlush","Ptr",panel.canvas.g,"Int",1)
    Assert(NumGet(panel.canvas.bits,((panel.height-1)*panel.width)*4+3,"UChar")=0,"bottom corner stays transparent on hover")
    edgeAlpha := NumGet(panel.canvas.bits,((last.y+last.h//2)*panel.width)*4+3,"UChar")
    bottomAlpha := NumGet(panel.canvas.bits,((panel.height-1)*panel.width+panel.width//2)*4+3,"UChar")
    expectedAlpha := Round(panel.palette.rowOpacity*255/100)
    baseAlpha := Round(app.settings.opacity*255/100)
    Assert(Abs(edgeAlpha-baseAlpha)<=1 && Abs(bottomAlpha-baseAlpha)<=1,"hover leaves side and bottom margin at base opacity")
    shade := PortalLayout.ListHoverRect(app.settings,panel.scale,last)
    innerX := shade.x+shade.w-Round(20*panel.scale), innerY := shade.y+shade.h//2
    innerAlpha := NumGet(panel.canvas.bits,(innerY*panel.width+innerX)*4+3,"UChar")
    Assert(Abs(innerAlpha-(expectedAlpha+baseAlpha*(255-expectedAlpha)/255))<=2,"highlight uses source-over alpha")
    ; Dark without Acrylic uses the exact same white veil as Acrylic.
    app.settings.theme := "Dark", app.settings.color := "", app.settings.acrylic := 0, app.settings.opacity := 40
    app.Build(), app.OpenPanel(1,false)
    panel := app.panel, tile := panel.ItemAt(1)
    panel.SetHover(0)
    x := tile.x+tile.w-Round(20*panel.scale), y := tile.y+tile.h//2
    pos := (y*panel.width+x)*4
    DllCall("Gdiplus\GdipFlush","Ptr",panel.canvas.g,"Int",1)
    before := NumGet(panel.canvas.bits,pos,"UInt")
    panel.SetHover(1)
    DllCall("Gdiplus\GdipFlush","Ptr",panel.canvas.g,"Int",1)
    after := NumGet(panel.canvas.bits,pos,"UInt")
    Assert(Abs((after>>24)-(38+102*(255-38)/255))<=2,"dark hover uses 15 percent source-over alpha")
    for shift in [0,8,16] {
        channel := (before>>shift)&255
        Assert(Abs(((after>>shift)&255)-(38+channel*(255-38)/255))<=2,"dark hover adds white rather than darkening the tint")
    }
} finally {
    if app {
        app.ClosePanel()
        for name, view in app.cache
            view.Destroy()
        if app.toolbar
            app.toolbar.Destroy()
    }
    LayeredCanvas.Stop()
    DirDelete(root,true)
}
DPTestComplete("PASS: insertion geometry, page cache guards and repeated reordering.","DesktopPortals tests")
