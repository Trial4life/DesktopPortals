#Requires AutoHotkey v2.0
#Include ..\..\src\Services\PortalRepository.ahk
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include TestSupport.ahk

Assert(condition, description) {
    if !condition
        throw Error("FAIL: " description)
}
root := A_Temp "\DesktopPortals-test-" DllCall("Kernel32\GetCurrentProcessId", "UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test directory already exists.")
DirCreate(root)
try {
    repo := PortalRepository(root)
    Assert(repo.Names().Length = 0, "fresh repository starts empty")
    for name in ["Work","SYS Tools","Other","Browsers"]
        repo.Create(name)
    invalidRejected := false
    try repo.Create("..")
    catch
        invalidRejected := true
    Assert(invalidRejected,"invalid folder names rejected")
    source := root "\source.txt"
    FileAppend("sample",source)
    Assert(repo.AddFiles("Work",[source]).Length=0,"drop creates shortcut")
    Assert(FileExist(source) && FileExist(repo.root "\Work\source.txt.lnk"),"original remains; shortcut exists")
    Assert(repo.AddFiles("Work",[source]).Length=0 && FileExist(repo.root "\Work\source.txt (2).lnk"),"duplicate name does not overwrite")
    ; Exercise the real .lnk launch without changing the user's Start menu.
    ; The child must receive the original arguments and shortcut working directory.
    launchDir := root "\Launch working dir"
    DirCreate(launchDir)
    worker := root "\Launch worker.ahk"
    marker := root "\launched.txt"
    inputLink := root "\Launch probe.LNK"
    FileAppend('#Requires AutoHotkey v2.0`n'
        . 'if A_Args.Length != 1`n    ExitApp(1)`n'
        . 'FileAppend(A_Args[1] . "``n" . A_InitialWorkingDir, A_ScriptDir "\launch.tmp", "UTF-8-RAW")`n'
        . 'FileMove(A_ScriptDir "\launch.tmp", A_ScriptDir "\launched.txt")`n'
        . 'ExitApp(0)`n', worker, "UTF-8-RAW")
    FileCreateShortcut(A_AhkPath, inputLink, launchDir, '"' worker '" "argument with spaces"')
    Assert(repo.AddFiles("Other", [inputLink]).Length = 0, "launch test shortcut imported")
    importedLink := repo.root "\Other\Launch probe.LNK"
    Assert(FileExist(importedLink), "launch test shortcut exists")
    repo.Launch(importedLink)
    deadline := A_TickCount + 10000
    while !FileExist(marker) && A_TickCount < deadline
        Sleep(25)
    Assert(FileExist(marker), "imported shortcut launches its target")
    Assert(StrCompare(FileRead(marker, "UTF-8"), "argument with spaces" . "`n" . launchDir, false) = 0,
        "shortcut arguments and working directory preserved")
    Assert(FileExist(inputLink) && FileExist(importedLink), "both shortcut files remain")
    FileDelete(importedLink)
    names := repo.Ordered([])
    Assert(names.Length = 4 && names[1] = "Browsers" && names[4] = "Work", "default alphabetical order")
    ordered := repo.Ordered(["Work", "missing", "work", "Browsers"])
    Assert(ordered.Length = 4 && ordered[1] = "Work" && ordered[2] = "Browsers", "deduplication and missing folders")
    DirCreate(repo.root "\Archive")
    ordered := repo.Ordered(["Work", "Browsers"])
    Assert(ordered[1] = "Work" && ordered[3] = "Archive", "new folders appended")
    s := SettingsStore(root)
    Assert(s.theme="Light" && s.color="" && s.Palette().bg="BECCDE" && s.hoverMs=50 && s.closeMs=150 && s.separators=1 && s.radius=7 && s.opacity=75 && s.iconSize=32 && !s.border && s.headerHeight=30 && s.alignment="Center" && s.offsetX=0,"new defaults")
    Assert(repo.HasContents("Work"),"nonempty folder detected")
    Assert(!repo.HasContents("Other"),"empty folder detected")
    rejected := false
    try repo.DeletePath("..")
    catch
        rejected := true
    Assert(rejected,"parent directory deletion rejected")
    repo.Create("Delete-test")
    repo.Delete("Delete-test")
    Assert(!DirExist(repo.root "\Delete-test"),"test-only folder removed")
    Assert(s.layoutMode="Vertical" && s.verticalColumns=2 && s.columns=4 && s.animationMs=100 && s.visibilityKey="^!+Space","new layout and animation defaults")
    Assert(s.animatePortalClosing=1,"portal closing animation is on by default")
    Assert(!s.hideAfterLaunch,"hide after launch is opt-in")
    Assert(!s.autoHideToolbar && s.autoHideMs=1500 && s.revealScope="ScreenEdge" && s.revealMethod="Hover","idle hide is opt-in; 1500 ms and full edge defaults")
    s.autoHideToolbar := 1, s.autoHideMs := 1250, s.revealScope := "ToolbarWidth", s.revealMethod := "ClickRight"
    s.hideAfterLaunch := 1
    s.animatePortalClosing := 0
    s.radius := 18, s.separators := 0
    s.layoutMode := "Horizontal", s.verticalColumns := 3, s.columns := 5, s.animationMs := 240, s.backdropHint := "Light"
    s.textColor := "123456", s.headerHeight := 36, s.alignment := "Right"
    s.visibilityKey := "^!h"
    s.order := ["Work", "SYS Tools"]
    s.theme := "Light"
    s.iconSize := 64, s.showLabels := 0, s.snap := 0, s.offsetY := 56, s.color := "ABCDEF", s.opacity := 85
    s.Save()
    r := SettingsStore(root)
    Assert(r.order.Length = 2 && r.order[2] = "SYS Tools" && r.theme = "Light", "settings round trip")
    Assert(r.iconSize=64 && !r.showLabels && !r.snap && r.offsetY=56 && r.color="ABCDEF" && r.opacity=85,"appearance and layout round trip")
    Assert(r.radius=18 && !r.separators,"new appearance fields round trip")
    Assert(r.textColor="123456" && r.headerHeight=36 && r.alignment="Right","new settings round trip")
    Assert(r.hideAfterLaunch=1,"hide after launch preference round trip")
    Assert(r.animatePortalClosing=0,"closing animation off survives save and load")
    IniDelete(r.path,"Behavior","AnimatePortalClosing")
    Assert(SettingsStore(root).animatePortalClosing=1,"older INI defaults to animated closing")
    Assert(r.autoHideToolbar=1 && r.autoHideMs=1250 && r.revealScope="ToolbarWidth" && r.revealMethod="ClickRight","idle hide settings round trip")
    IniDelete(r.path,"Behavior","AutoHideToolbar")
    IniDelete(r.path,"Behavior","AutoHideMs")
    IniDelete(r.path,"Behavior","RevealScope")
    legacy := SettingsStore(root)
    Assert(!legacy.autoHideToolbar && legacy.autoHideMs=1500 && legacy.revealScope="ScreenEdge","missing preferences use new defaults")
    IniWrite(3,r.path,"Behavior","AutoHideSeconds")
    Assert(SettingsStore(root).autoHideMs=3000,"legacy seconds migrate to milliseconds")
    IniWrite(750,r.path,"Behavior","AutoHideMs")
    Assert(SettingsStore(root).autoHideMs=750,"new millisecond setting takes precedence")
    IniWrite(0,r.path,"Behavior","AutoHideMs")
    Assert(SettingsStore(root).autoHideMs=100,"idle delay lower bound")
    IniWrite(300001,r.path,"Behavior","AutoHideMs")
    Assert(SettingsStore(root).autoHideMs=300000,"idle delay upper bound")
    IniWrite("Invalid",r.path,"Behavior","RevealScope")
    Assert(SettingsStore(root).revealScope="ScreenEdge","invalid scope falls back to full edge")
    IniDelete(r.path,"Behavior","HideAfterLaunch")
    Assert(!SettingsStore(root).hideAfterLaunch,"legacy INI missing preference defaults to off")
    Assert(r.Palette().fg="123456","manual foreground respected")
    Assert(ContrastPolicy.MinimumRatio("17212D","BECCDE",75)>=4.5,"default automatic contrast on black or white backdrop")
    Assert(r.layoutMode="Horizontal" && r.verticalColumns=3 && r.columns=5 && r.animationMs=240 && r.backdropHint="Light" && r.visibilityKey="^!h","layout, animation, visibility hotkey and backdrop hint round trip")
    Assert(RegExMatch(ContrastPolicy.Choose("BECCDE",40),"i)^[0-9a-f]{6}$"),"low-opacity returns solid RGB only")
    Assert(ContrastPolicy.Choose("222C39",100)="F1F4F8","light foreground for dark background")
    Assert(ContrastPolicy.Choose("BECCDE",75,"ABCDEF")="ABCDEF","manual color is exact")
    lowDark := ContrastPolicy.Choose("BECCDE",40,"","Dark")
    Assert(ContrastPolicy.Luminance(lowDark)>0.5,"low opacity over dark wallpaper uses light text")
    Assert(ContrastPolicy.Luminance(ContrastPolicy.Choose("BECCDE",40,"","Light"))<0.5,"low opacity over light wallpaper uses dark text")
    separator := ContrastPolicy.Separator("BECCDE",75,"8B9CAF","A3AFC1")
    Assert(ContrastPolicy.MinimumRatio(separator,"BECCDE",75)>=3,"separator visible against normal panel")
    ; Preserve supported explicit values; clamp old values above the new maximum.
    for savedRadius in [0,7,8,18,20,21,30,40] {
        IniWrite(savedRadius,r.path,"Appearance","CornerRadius")
        Assert(SettingsStore(root).radius=Min(20,savedRadius),"corner radius migration")
    }
    r.radius := 40
    r.Save()
    Assert(IniRead(r.path,"Appearance","CornerRadius")=20,"saved radius bounded")
    IniDelete(r.path,"Appearance","CornerRadius")
    Assert(SettingsStore(root).radius=7,"missing corner radius uses new default")

} finally DirDelete(root, true)
DPTestComplete("PASS: repository and settings checks.", "DesktopPortals tests")
