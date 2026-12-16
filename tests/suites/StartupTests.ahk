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

Assert(condition, description) {
    if !condition
        throw Error("FAIL: " description)
}
NoOp(*) {
}
root := A_Temp "\DesktopPortals-startup-test-" DllCall("Kernel32\GetCurrentProcessId", "UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test directory already exists.")
DirCreate(root)
view := 0
try {
    settings := SettingsStore(root)
    view := ToolbarView(settings, [], NoOp, NoOp)
    Assert(view.tabs.Length=0 && view.HasOwnProp("add"), "empty toolbar construction")
    Assert(view.insertionMarker=0, "initial marker state")
    view.Insertion(0)
    view.Destroy()
    view := 0
    view := ToolbarView(settings, ["Browsers","Work"], NoOp, NoOp)
    Assert(view.tabs.Length=2, "populated toolbar construction")
    view.Insertion(1,true)
    Assert(view.insertionMarker.index=1 && view.insertionMarker.after, "set marker")
    view.Insertion(2,false)
    Assert(view.insertionMarker.index=2 && !view.insertionMarker.after, "move marker")
    view.Insertion(0)
    view.Insertion(0)
    Assert(view.insertionMarker=0, "clear marker repeatedly")
} finally {
    if view
        view.Destroy()
    LayeredCanvas.Stop()
    DirDelete(root,true)
}
DPTestComplete("PASS: toolbar startup and insertion marker regression.", "DesktopPortals tests")
