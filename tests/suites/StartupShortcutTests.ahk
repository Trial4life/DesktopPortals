#Requires AutoHotkey v2.0
#Include ..\..\src\Services\StartupShortcut.ahk
#Include TestSupport.ahk

Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
root := A_Temp "\DesktopPortals-startup-link-test-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test directory already exists.")
DirCreate(root)
try {
    ; All shortcut operations are isolated from the real Startup folder.
    registration := StartupShortcut(root,A_ScriptFullPath,A_ScriptDir,A_AhkPath)
    Assert(!registration.IsEnabled(),"initially disabled")
    registration.SetEnabled(true)
    Assert(registration.IsEnabled(),"enable")
    FileGetShortcut(registration.linkPath,&target,&dir,&args)
    Assert(target=A_AhkPath,"explicit interpreter")
    Assert(dir=A_ScriptDir,"working directory")
    Assert(args=Chr(34) A_ScriptFullPath Chr(34),"quoted script path")
    registration.SetEnabled(true)
    registration.SetEnabled(false)
    Assert(!FileExist(registration.linkPath),"remove registration")
    registration.SetEnabled(false)
    FileCreateShortcut(A_AhkPath,registration.linkPath,,,"Unrelated shortcut")
    Assert(!registration.IsEnabled(),"unrelated shortcut not managed")
    registration.SetEnabled(false)
    Assert(FileExist(registration.linkPath),"unrelated shortcut preserved")
    blocked := false
    try registration.SetEnabled(true)
    catch
        blocked := true
    Assert(blocked,"unrelated shortcut not overwritten")
} finally DirDelete(root,true)
DPTestComplete("PASS: isolated Startup shortcut registration tests.","DesktopPortals tests")
