#Requires AutoHotkey v2.0
#Include ..\..\src\Services\PortalRepository.ahk
#Include ..\..\src\Services\PortalArchive.ahk
#Include TestSupport.ahk
Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
root := A_Temp "\DesktopPortals-order-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test folder already exists.")
DirCreate(root)
try {
    source := PortalRepository(root "\Source"), dest := PortalRepository(root "\Destination")
    source.Create("Design"), source.Create("Work")
    folder := source.root "\Design"
    for name in ["After Effects","AutoCAD","Inventor","Premiere Pro"]
        FileAppend("[InternetShortcut]`nURL=https://example.com/`n",folder "\" name ".url","UTF-8-RAW")
    original := source.ItemOrder("Design")
    Assert(original[1]="After Effects.url" && original[4]="Premiere Pro.url","initial alphabetical")
    moved := PortalRepository.MoveItem(original,1,4)
    Assert(moved[1]="AutoCAD.url" && moved[4]="After Effects.url","move forward shifts intervening tiles")
    Assert(PortalRepository.MoveItem(moved,4,1)[1]=original[1],"move backward")
    source.SaveItemOrder("Design",moved), source.SaveCategoryOrder(["Work","Design"])
    Assert(source.Items("Design").Length=4,"metadata is never a tile")
    Assert(source.Items("Design")[4].label="After Effects","saved custom order")
    source.RenameItem("Design",folder "\After Effects.url","After Effects 2022")
    Assert(source.ItemOrder("Design")[4]="After Effects 2022.url","rename retains position")
    FileAppend("[InternetShortcut]`nURL=https://example.com/`n",folder "\AAA.url","UTF-8-RAW")
    Assert(source.ItemOrder("Design")[5]="AAA.url","new item appends")
    backup := root "\orders.zip"
    result := PortalArchive.Export(source.root,backup)
    Assert(result.files=5 && result.skipped=0,"metadata not counted as shortcuts or skipped")
    archive := PortalArchive.Read(backup)
    report := PortalArchive.Merge(dest.root,archive)
    Assert(report.files=5 && dest.CategoryOrder()[1]="Work","category order restored")
    Assert(dest.ItemOrder("Design")[4]="After Effects 2022.url","item order restored")
    dest.SaveItemOrder("Design",["Premiere Pro.url"])
    PortalArchive.Merge(dest.root,archive)
    Assert(dest.ItemOrder("Design")[1]="Premiere Pro.url","local explicit order wins on merge")
    dest.SaveItemOrder("Design",[])
    Assert(dest.ItemOrder("Design")[1]="AAA.url","reset alphabetical")
    dest.SaveCategoryOrder([])
    PortalArchive.Merge(dest.root,archive)
    Assert(dest.CategoryOrder()[1]="Work","incoming order replaces empty marker")
    dest.SaveItemOrder("Work",[])
    Assert(!dest.HasContents("Work"),"metadata does not count as content")
} finally DirDelete(root,true)
DPTestComplete("PASS: portal item order and ZIP round trip.","DesktopPortals tests")
