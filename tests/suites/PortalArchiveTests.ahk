#Requires AutoHotkey v2.0
#Include ..\..\src\Services\PortalRepository.ahk
#Include ..\..\src\Services\PortalArchive.ahk
#Include TestSupport.ahk
Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
Reject(callable) {
    try callable.Call()
    catch
        return true
    return false
}
root := A_Temp "\DesktopPortals-archive-test-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test folder already exists.")
DirCreate(root)
try {
    source := PortalRepository(root "\Source"), dest := PortalRepository(root "\Destination")
    source.Create("Utilità"), source.Create("Empty")
    folder := source.root "\Utilità"
    DirCreate(folder "\Nested")
    target := root "\Target.txt"
    FileAppend("Do not delete",target,"UTF-8-RAW")
    FileCreateShortcut(target,folder "\Original.lnk")
    FileAppend("[InternetShortcut]`r`nURL=https://example.com/`r`n",folder "\Nested\Web.url","UTF-8-RAW")
    FileAppend("Not a shortcut",folder "\Real.txt","UTF-8-RAW")
    path := source.RenameItem("Utilità",folder "\Original.lnk","Renamed")
    Assert(FileExist(path) && !FileExist(folder "\Original.lnk"),"rename preserves extension")
    FileGetShortcut(path,&shortcutTarget)
    Assert(shortcutTarget=target,"target unchanged")
    Assert(Reject(()=>source.RenameItem("Utilità",path,"..\Escape")),"reject traversal rename")
    source.RenamePortal("Utilità","Progetti")
    Assert(DirExist(source.root "\Progetti") && !DirExist(folder),"portal folder renamed")
    backup := root "\portals.zip"
    result := PortalArchive.Export(source.root,backup)
    Assert(result.files=2 && result.folders=3 && result.skipped=1,"export counts and skip non-shortcuts")
    archive := PortalArchive.Read(backup)
    Assert(archive.entries.Length=6,"root plus three directories plus two shortcuts")
    report := PortalArchive.Merge(dest.root,archive)
    Assert(report.files=2 && report.folders=3 && report.skipped=0,"merge report")
    Assert(DirExist(dest.root "\Empty"),"empty category retained")
    Assert(!FileExist(dest.root "\Progetti\Real.txt"),"actual data not copied")
    FileGetShortcut(dest.root "\Progetti\Renamed.lnk",&shortcutTarget)
    Assert(shortcutTarget=target,"import retains original target")
    web := dest.root "\Progetti\Nested\Web.url"
    FileDelete(web), FileAppend("existing",web,"UTF-8-RAW")
    report := PortalArchive.Merge(dest.root,archive)
    Assert(report.skipped=2 && report.files=0 && FileRead(web)="existing","duplicates not overwritten")
    for e in archive.entries {
        if !e.dir && e.size {
            NumPut("UChar",NumGet(archive.data,e.offset,"UChar")^1,archive.data,e.offset)
            break
        }
    }
    damaged := root "\damaged.zip"
    f := FileOpen(damaged,"w","UTF-8-RAW")
    try f.RawWrite(archive.data)
    finally f.Close()
    Assert(Reject(()=>PortalArchive.Read(damaged)),"reject bad CRC")
    seen := Map("Portals",true)
    Assert(Reject(()=>PortalArchive.ValidateEntry("Portals/../Escape.lnk",false,seen)),"reject traversal")
    Assert(Reject(()=>PortalArchive.ValidateEntry("Portals/C:/Escape.lnk",false,seen)),"reject colon")
    Assert(FileRead(target)="Do not delete","shortcut target unchanged")
} finally DirDelete(root,true)
DPTestComplete("PASS: portal archive, merge and rename tests.","DesktopPortals tests")
