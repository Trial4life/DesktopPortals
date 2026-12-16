#Requires AutoHotkey v2.0
#Include ..\..\src\Platform\ShellDropData.ahk
#Include ..\..\src\Platform\ShellDropTarget.ahk
#Include ..\..\src\Services\PortalRepository.ahk
#Include TestSupport.ahk

Assert(condition,description) {
    if !condition
        throw Error("FAIL: " description)
}
NoOp(*) {
}
ParsePath(path) {
    pidl := 0
    hr := DllCall("Shell32\SHParseDisplayName","WStr",path,"Ptr",0,"Ptr*",&pidl,"UInt",0,"Ptr",0,"Int")
    if hr<0 || !pidl {
        if pidl
            DllCall("Ole32\CoTaskMemFree","Ptr",pidl)
        throw Error("SHParseDisplayName failed: " path " (HRESULT " Format("0x{:08X}",hr&0xFFFFFFFF) ")")
    }
    return pidl
}
; Use the documented Known Folder identifier, not the namespace CLSID as
; an assumed parsing name. Return the real PIDL and report the exact HRESULT.
TryKnownFolder(id,&hr) {
    guid := ShellDropData.Guid(id), pidl := 0
    hr := DllCall("Shell32\SHGetKnownFolderIDList","Ptr",guid,"UInt",0,"Ptr",0,"Ptr*",&pidl,"Int")
    if hr>=0 && pidl
        return pidl
    if pidl
        DllCall("Ole32\CoTaskMemFree","Ptr",pidl)
    return 0
}
VirtualFixture(&label,&note) {
    label := "AppsFolder", note := "AppsFolder resolved through FOLDERID_AppsFolder."
    pidl := TryKnownFolder("{1E87508D-89C2-42F0-8A7E-645A0F50CA58}",&hr)
    if pidl
        return pidl
    failure := "AppsFolder Known Folder HRESULT " Format("0x{:08X}",hr&0xFFFFFFFF)
    ; Some Shell configurations only expose the canonical shell: alias.
    try {
        pidl := ParsePath("shell:AppsFolder")
        note := "AppsFolder resolved through shell: alias; " failure
        return pidl
    } catch as err {
        failure .= "; " err.Message
    }
    ; If AppsFolder is unavailable, exercise the same virtual-PIDL link
    ; serialization with This PC. Report the untested AppsFolder case;
    ; errors in link creation/import itself are never suppressed.
    pidl := TryKnownFolder("{0AC0837C-BBF8-452A-850D-79D08E667CA7}",&hr)
    if !pidl
        throw Error(failure "; ComputerFolder HRESULT " Format("0x{:08X}",hr&0xFFFFFFFF))
    label := "ComputerFolder"
    note := "SKIP: AppsFolder unavailable (" failure "). Virtual PIDL tested with ComputerFolder."
    return pidl
}

root := A_Temp "\DesktopPortals-shell-test-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if FileExist(root)
    throw Error("Test folder already exists.")
DirCreate(root)
g := 0, target := 0, sourceFolder := 0, sourceItem := 0, data := 0, payload := 0, virtualPayload := 0, apps := 0
try {
    ShellDropTarget.Init()
    Assert(ShellDropTarget.Effect(2,true)=0,"MOVE-only rejected")
    Assert(ShellDropTarget.Effect(7,true)=4,"prefer LINK")
    Assert(ShellDropTarget.Effect(3,true)=1,"COPY fallback")
    Assert(ShellDropTarget.Effect(7,false)=0,"unsupported format rejected")
    f := ShellDropData.FormatEtc(15,-1,1)
    Assert(f.Size=32 && NumGet(f,16,"UInt")=1 && NumGet(f,20,"Int")=-1 && NumGet(f,24,"UInt")=1,"FORMATETC x64 layout")
    g := Gui()
    g.Show("Hide w100 h100")
    target := ShellDropTarget(g,NoOp)
    id := ShellDropData.Guid("{00000122-0000-0000-C000-000000000046}"), p := 0
    Assert(ComCall(0,target.native.Ptr,"Ptr",id,"Ptr*",&p,"Int")=0 && p=target.native.Ptr,"native QueryInterface")
    ComCall(2,p,"UInt")
    id := ShellDropData.Guid("{00020400-0000-0000-C000-000000000046}")
    Assert(ComCall(0,target.native.Ptr,"Ptr",id,"Ptr*",&p,"Int")<0 && !p,"unsupported interface")
    path := root "\example.txt"
    FileAppend("sample",path,"UTF-8-RAW")
    sourceFolder := ParsePath(root), sourceItem := ParsePath(path)
    child := DllCall("Shell32\ILFindLastID","Ptr",sourceItem,"Ptr")
    children := Buffer(A_PtrSize), NumPut("Ptr",child,children)
    iid := ShellDropData.Guid("{0000010E-0000-0000-C000-000000000046}") ; IDataObject
    hr := DllCall("Shell32\SHCreateDataObject","Ptr",sourceFolder,"UInt",1,"Ptr",children,"Ptr",0,"Ptr",iid,"Ptr*",&data,"Int")
    Assert(hr>=0 && data,"create real Shell data object")
    Assert(ShellDropData.Accepted(data),"Shell data object accepted")
    payload := ShellDropData.Extract(data)
    Assert(payload.paths.Length=1 && payload.paths[1]=path,"physical file recovered")
    repo := PortalRepository(root), name := repo.Create("Test")
    Assert(repo.AddFiles(name,payload.paths).Length=0,"existing import pipeline")
    Assert(FileExist(path) && FileExist(repo.root "\Test\example.txt.lnk"),"original remains intact")
    ; A real virtual Shell namespace item. Interactive app-specific drops
    ; remain a manual test, independent of this serialization fixture.
    apps := VirtualFixture(&virtualLabel,&virtualNote)
    virtualPayload := {paths:[],tempDir:"",failures:[]}
    shortcut := ShellDropData.SaveShellLink(virtualPayload,apps,virtualLabel)
    Assert(FileExist(shortcut),"native virtual Shell link saved")
    Assert(repo.AddFiles(name,[shortcut]).Length=0 && FileExist(repo.root "\Test\" virtualLabel ".lnk"),"virtual shortcut copied")
    target.Dispose(), target := 0
    Assert(!ShellDropTarget.instances.Count,"native target revoked and released")
} finally {
    if target
        target.Dispose()
    if g
        g.Destroy()
    if data
        ComCall(2,data,"UInt")
    for pidl in [sourceFolder,sourceItem,apps]
        if pidl
            DllCall("Ole32\CoTaskMemFree","Ptr",pidl)
    for item in [payload,virtualPayload]
        if item
            ShellDropData.Cleanup(item)
    ShellDropTarget.Stop()
    DirDelete(root,true)
}
DPTestComplete("PASS: native drop registration, data object, and PIDL shortcut tests.`n`n" virtualNote,"DesktopPortals tests")
