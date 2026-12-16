#Requires AutoHotkey v2.0
#SingleInstance Ignore
#Include ..\..\src\Services\HotkeyManager.ahk
#Include TestSupport.ahk

Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
Reject(manager,id,spec) {
    try manager.Register(id,spec)
    catch
        return true
    return false
}
; Close DesktopPortals and competing shortcuts before this test. No input is
; simulated; physical interception, Start suppression and repeat need manual QA.
received := []
manager := HotkeyManager(A_ScriptHwnd,(id)=>received.Push(id))
try {
    Assert(HotkeyManager.Describe("#").mode="winTap","standalone Win tap")
    for spec in ["#Space","#e","#1","#+s","^#F8","#Left","!^#p"] {
        desc := HotkeyManager.Describe(spec)
        Assert(desc.mode="hook" && (desc.modifiers & 8),"Win hook policy: " spec)
    }
    Assert(HotkeyManager.Describe("^!Space").mode="native","non-Win stays native")
    Assert(HotkeyManager.Describe("#e").key="e","actual suffix for repeat suppression")
    Assert(Reject(manager,1,"+") && Reject(manager,1,"#LWin") && Reject(manager,1,"F8"),"reject invalid syntax")
    manager.Register(1,"")
    Assert(manager.registered.Count=0,"empty is disabled")
    manager.Register(1,"^!+F24")
    native := manager.registered[1]
    Assert(native.mode="native" && native.hooks.Length=0,"Win32 registration")
    manager.OnHotkey(1,0,0x312,A_ScriptHwnd)
    Assert(received.Length=1 && received[1]=1,"native dispatch")
    manager.Register(2,"#Space")
    space := manager.registered[2]
    Assert(space.mode="hook" && space.hooks.Length=1,"legacy Win+Space hook")
    Assert(Reject(manager,3,"#vk20"),"duplicate alias rejected")
    manager.Register(3,"#")
    tap := manager.registered[3]
    Assert(tap.hooks.Length=2 && tap.hooks[1]="~LWin" && tap.hooks[2]="~RWin","both Win keys registered")
    Assert(Reject(manager,4,"#"),"duplicate standalone Win rejected")
    manager.OnHotkey(2,0,0x312,A_ScriptHwnd)
    Assert(received.Length=1,"stale WM_HOTKEY cannot dispatch a hook binding")
    manager.Clear()
    Assert(manager.registered.Count=0 && !manager.IsCurrent(3,tap),"clear invalidates taps")
    manager.OnWinTap(3,tap,"LWin")
    manager.OnHook(2,space)
    Assert(received.Length=1,"stale callbacks cannot dispatch")
    manager.Register(1,"#^F8")
    Assert(Reject(manager,2,"^#f8"),"modifier order and case duplicate rejected")
    manager.Register(2,"#e")
    manager.Register(3,"#")
    Assert(manager.registered.Count=3,"mixed Win shortcuts can coexist")
    manager.Clear()
    manager.Register(1,"^!+F24")
    manager.Register(2,"#Space")
    manager.Register(3,"#")
    Assert(manager.registered.Count=3 && !manager.IsCurrent(3,tap),"re-register cleanly with new entries")
} finally manager.Dispose()
Assert(manager.registered.Count=0,"dispose clears all registrations")
DPTestComplete("PASS: Hotkey registration and lifecycle. Physical keyboard testing still required.","DesktopPortals tests")
