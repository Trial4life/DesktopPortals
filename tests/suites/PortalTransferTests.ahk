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
RejectMove(repo,sourceName,path,destName,boundary := 0,expected := 0) {
    try repo.TransferItem(sourceName,path,destName,boundary,expected)
    catch
        return true
    return false
}
MakeUrl(path,value) {
    FileAppend("[InternetShortcut]`r`nURL=" value "`r`n",path,"UTF-8-RAW")
}
DragFor(panel,action := 1,pinned := false) {
    tile := panel.ItemAt(action)
    return {kind:"item",hwnd:panel.gui.Hwnd,index:(panel.page-1)*panel.perPage+action,action:action,page:panel.page,revision:panel.revision,
        sourceName:panel.name,path:tile.path,wasPinned:pinned,threshold:5,x:panel.x+tile.x+2,y:panel.y+tile.y+2,moved:true,hoverIndex:0,hoverAt:0}
}
s := SettingsStore.Defaults()
Assert(s.listRows=6 && s.listIconSize=24,"list factory defaults")
for size in SettingsStore.ListIconSizes {
    for scale in [1,1.25,1.5,2] {
        rowH := Round(SettingsStore.ListRowHeight(size)*scale)
        Assert(rowH>Round(size*scale),"list row includes vertical padding")
    }
}
Assert(s.verticalRows=5,"default max rows")
s.verticalRows := 2
p := PortalLayout.PageRows(s,1,1000,13,2,84,6,8)
Assert(p.rows=2 && p.footer=26,"vertical limit and pagination")
p := PortalLayout.PageRows(s,1,180,13,2,84,6,8)
Assert(p.rows=1 && p.footer=26,"footer included in monitor fit")
p := PortalLayout.PageRows(s,1,1000,1,2,84,6,8)
Assert(p.rows=1 && !p.footer,"small portals remain compact")
s.layoutMode := "Horizontal"
p := PortalLayout.PageRows(s,1,1000,30,2,84,6,8)
Assert(p.rows=5 && p.footer=26,"horizontal behavior unchanged")
s.itemView := "List", s.listRows := 8
for layout in ["Vertical","Horizontal"] {
    s.layoutMode := layout
    p := PortalLayout.PageRows(s,1,1000,30,1,34,0,0)
    Assert(p.rows=8 && p.footer=26,"independent list height in " layout)
    p := PortalLayout.PageRows(s,1,180,30,1,34,0,0)
    Assert(p.rows=4 && p.footer=26,"list fits monitor with footer")
    p := PortalLayout.PageRows(s,1,1000,2,1,34,0,0)
    Assert(p.rows=2 && !p.footer,"small list remains compact")
    s.listRows := 30
    p := PortalLayout.PageRows(s,1,1000,30,1,34,0,0)
    Assert(p.rows=28 && p.footer=26,"list can exceed old 500px budget")
    s.listRows := 8
}
root := A_Temp "\DesktopPortals-transfer-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test folder already exists.")
DirCreate(root)
app := 0
try {
    app := Application(root)
    repo := app.repo
    repo.Create("A"), repo.Create("B"), repo.Create("C")
    a := repo.root "\A", b := repo.root "\B", c := repo.root "\C"
    MakeUrl(a "\One.url","https://example.com/one")
    MakeUrl(a "\Two.url","https://example.com/two")
    MakeUrl(b "\One.url","https://example.com/existing")
    MakeUrl(b "\Last.url","https://example.com/last")
    repo.SaveItemOrder("A",["Two.url","One.url"])
    repo.SaveItemOrder("B",["Last.url","One.url"])
    before := FileRead(a "\One.url")
    Assert(RejectMove(repo,"A",a "\One.url","B",1,["One.url"]),"stale target rejected")
    Assert(FileExist(a "\One.url"),"failed move preserves original shortcut")
    result := repo.TransferItem("A",a "\One.url","B",2,["Last.url","One.url"])
    Assert(result.position=2 && result.path=b "\One (2).url","collision-safe insertion")
    Assert(!FileExist(a "\One.url") && FileRead(result.path)=before,"shortcut bytes moved intact")
    Assert(InStr(FileRead(b "\One.url"),"existing"),"collision never overwritten")
    Assert(repo.ItemOrder("A").Length=1 && repo.ItemOrder("A")[1]="Two.url","source order updated")
    Assert(repo.ItemOrder("B")[2]="One (2).url","destination order updated")
    FileAppend("real file",a "\Physical.txt")
    Assert(RejectMove(repo,"A",a "\Physical.txt","B"),"physical files protected")
    Assert(FileExist(a "\Physical.txt"),"protected file stays put")
    FileDelete(a "\Physical.txt")
    originalTarget := root "\Original.txt"
    FileAppend("target contents",originalTarget)
    FileCreateShortcut(originalTarget,a "\Native.lnk",root)
    nativeBytes := FileRead(a "\Native.lnk","RAW")
    nativeMove := repo.TransferItem("A",a "\Native.lnk","C")
    movedBytes := FileRead(nativeMove.path,"RAW")
    Assert(nativeBytes.Size=movedBytes.Size && !DllCall("msvcrt\memcmp","Ptr",nativeBytes,"Ptr",movedBytes,"UPtr",nativeBytes.Size,"CDecl Int"),"native link bytes preserved")
    Assert(FileRead(originalTarget)="target contents","external target unchanged")
    FileDelete(nativeMove.path)
    repo.SaveItemOrder("C",[])
    app.settings.verticalRows := 1
    app.Build(), app.OpenPanel(1,false)
    origin := app.panel
    drag := DragFor(origin,1,true)
    app.pinned := true, app.drag := drag
    app.UpdateItemPreview(drag,origin,drag.x+20,drag.y+20)
    Assert(app.itemPreview,"drag preview created")
    ghost := app.itemPreview, ghostHwnd := ghost.gui.Hwnd
    styles := DllCall("User32\GetWindowLongPtrW","Ptr",ghostHwnd,"Int",-20,"Ptr")
    Assert((styles&0x08080028)=0x08080028,"preview layered, transparent, topmost and nonactivating")
    Assert(DllCall("User32\IsWindowVisible","Ptr",ghostHwnd,"Int"),"preview visible")
    app.OpenPanel(3,false,true)
    Assert(app.drag=drag && app.ItemDragSource(drag)=origin,"source survives hover switch")
    Assert(app.itemPreview=ghost,"same snapshot survives destination change")
    destView := app.panel
    x := destView.x+destView.width//2, y := destView.y+destView.titleH+2
    marker := destView.DropInsertion(x,y)
    Assert(marker && marker.boundary=1,"empty destination accepts first position")
    app.UpdateItemPreview(drag,origin,x,y)
    Assert(app.itemPreview=ghost,"preview moves without recreation")
    expected := ghost.Position(x,y)
    rect := Buffer(16,0)
    Assert(DllCall("User32\GetWindowRect","Ptr",ghostHwnd,"Ptr",rect,"Int"),"preview rectangle available")
    Assert(NumGet(rect,0,"Int")=expected.x && NumGet(rect,4,"Int")=expected.y,"preview follows pointer")
    app.FinishDrag(x,y,destView.gui.Hwnd,drag)
    Assert(!app.itemPreview && !DllCall("User32\IsWindow","Ptr",ghostHwnd,"Int"),"drop destroys preview")
    Assert(FileExist(c "\Two.url") && !FileExist(a "\Two.url"),"cross-panel drop moves shortcut")
    Assert(app.pinned && app.panel.name="A","original pin restored")
    app.OpenPanel(3,false)
    drag := DragFor(app.panel)
    app.drag := drag
    app.UpdateItemPreview(drag,app.panel,drag.x+20,drag.y+20)
    Assert(app.itemPreview,"new drag gets fresh preview")
    ghostHwnd := app.itemPreview.gui.Hwnd
    tab := app.toolbar.tabs[2]
    app.FinishDrag(app.toolbar.x+tab.x+2,app.toolbar.y+tab.y+2,app.toolbar.gui.Hwnd,drag)
    Assert(!app.itemPreview && !DllCall("User32\IsWindow","Ptr",ghostHwnd,"Int"),"header drop destroys preview")
    Assert(FileExist(b "\Two.url") && !FileExist(c "\Two.url"),"header drop moves shortcut")
    Assert(repo.ItemOrder("B")[4]="Two.url","header drop appends")
    ; Re-export and import the modified metadata in a clean repository.
    archivePath := root "\transfer.zip"
    PortalArchive.Export(repo.root,archivePath)
    restored := PortalRepository(root "\Restored")
    PortalArchive.Merge(restored.root,PortalArchive.Read(archivePath))
    Assert(restored.ItemOrder("B")[2]="One (2).url" && restored.ItemOrder("B")[4]="Two.url","backup preserves new order")
    app.settings.itemView := "List", app.settings.listRows := 5
    app.Build(), app.OpenPanel(2,false)
    origin := app.panel
    Assert(origin.iconPx=Round(24*origin.scale) && origin.cellH=Round(34*origin.scale),"default list geometry")
    app.settings.listIconSize := 48
    app.Build(), app.OpenPanel(2,false)
    origin := app.panel
    Assert(origin.iconPx=Round(48*origin.scale) && origin.cellH=Round(58*origin.scale),"larger list row uses native icon size")
    drag := DragFor(origin,1)
    app.drag := drag
    app.OpenPanel(3,false,true)
    destView := app.panel
    marker := destView.DropInsertion(destView.x+destView.width//2,destView.y+destView.titleH+2)
    Assert(destView.listMode && marker.boundary=1 && marker.HasOwnProp("w"),"empty list accepts transfer")
    app.FinishDrag(destView.x+destView.width//2,destView.y+destView.titleH+2,destView.gui.Hwnd,drag)
    Assert(FileExist(c "\Last.url") && !FileExist(b "\Last.url"),"list cross-portal transfer")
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
DPTestComplete("PASS: vertical row sizing, cross-portal transfer and order persistence.","DesktopPortals tests")
