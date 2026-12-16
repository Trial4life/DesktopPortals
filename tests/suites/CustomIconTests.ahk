#Requires AutoHotkey v2.0
#Include ..\..\src\Services\PortalRepository.ahk
#Include ..\..\src\Services\PortalArchive.ahk
#Include ..\..\src\Services\IconProvider.ahk
#Include TestSupport.ahk

Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
SameBytes(a,b) {
    x := FileRead(a,"RAW"), y := FileRead(b,"RAW")
    return x.Size=y.Size && DllCall("ntdll\RtlCompareMemory","Ptr",x.Ptr,"Ptr",y.Ptr,"UPtr",x.Size,"UPtr")=x.Size
}
root := A_Temp "\DesktopPortals-icons-test-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test folder already exists.")
DirCreate(root)
try {
    repo := PortalRepository(root "\Source"), dest := PortalRepository(root "\Destination")
    repo.Create("Design"), repo.Create("Tools")
    folder := repo.root "\Design"
    DirCreate(repo.root "\.assets\nested"), DirCreate(folder "\.other")
    fixture := A_ScriptDir "\..\..\assets\tray\desktopportals-tray.ico"
    FileCopy(fixture,repo.root "\.assets\nested\Library.ico")
    FileAppend("not an asset",folder "\.other\Skip.txt","UTF-8-RAW")
    target := root "\Target.txt"
    FileAppend("original target",target,"UTF-8-RAW")
    path := folder "\Editor.lnk"
    FileCreateShortcut(target,path)
    original := root "\Original.lnk"
    FileCopy(path,original)
    Assert(repo.Names().Length=2,"private root directory hidden")
    Assert(repo.ItemNames("Design").Length=1,"private portal directory hidden")
    before := repo.Signature("Design")
    icon := repo.SetCustomIcon("Design",path,fixture)
    Assert(icon=folder "\.icons\Editor.lnk.ico" && SameBytes(icon,fixture),"relative sidecar and exact ICO bytes")
    Assert(repo.Signature("Design")!=before,"icon signature updated")
    Assert(repo.Items("Design")[1].iconPath=icon,"sidecar resolved")
    Assert(SameBytes(path,original),"shortcut bytes unchanged")
    h := IconProvider.Get(path,32,icon)
    Assert(h!=0,"Windows loaded custom icon")
    DllCall("User32\DestroyIcon","Ptr",h)
    path := repo.RenameItem("Design",path,"Editor 2")
    Assert(!FileExist(icon) && SameBytes(PortalRepository.FindIcon(path),fixture),"icon follows rename")
    collision := repo.root "\Tools\Editor 2.lnk"
    FileCreateShortcut(target,collision)
    result := repo.TransferItem("Design",path,"Tools")
    Assert(result.path=repo.root "\Tools\Editor 2 (2).lnk","collision safe move")
    Assert(!FileExist(path) && SameBytes(PortalRepository.FindIcon(result.path),fixture),"icon follows cross-portal move")
    Assert(SameBytes(result.path,original),"move preserves link bytes")
    backup := root "\portals.zip"
    report := PortalArchive.Export(repo.root,backup)
    Assert(report.assets=2 && report.files=2 && report.skipped=1,"backup includes image assets only in private folders")
    archive := PortalArchive.Read(backup)
    report := PortalArchive.Merge(dest.root,archive)
    restored := dest.root "\Tools\Editor 2 (2).lnk"
    Assert(report.assets=2 && SameBytes(PortalRepository.FindIcon(restored),fixture),"restore portable icon under different root")
    Assert(SameBytes(dest.root "\.assets\nested\Library.ico",fixture),"nested library retained")
    Assert(!FileExist(dest.root "\Design\.other\Skip.txt"),"unsupported asset excluded")
    report := PortalArchive.Merge(dest.root,archive)
    Assert(report.assets=0 && report.files=0,"merge does not overwrite existing icons or shortcuts")
    dest.ResetCustomIcon("Tools",restored)
    Assert(PortalRepository.FindIcon(restored)="" && SameBytes(restored,original),"reset only removes managed copy")
    Assert(FileRead(target)="original target" && FileExist(fixture),"original files remain intact")
} finally DirDelete(root,true)
DPTestComplete("PASS: private directories, portable icons and backup tests.","DesktopPortals tests")
