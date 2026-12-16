#Requires AutoHotkey v2.0
#Include ..\..\src\Services\IconLibrary.ahk
#Include ..\..\src\Services\PortalRepository.ahk
#Include ..\..\src\Services\PortalArchive.ahk
#Include ..\..\src\Services\IconProvider.ahk
#Include TestSupport.ahk

Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
SameBytes(a,b) {
    return a.Size=b.Size && DllCall("ntdll\RtlCompareMemory","Ptr",a,"Ptr",b,"UPtr",a.Size,"UPtr")=a.Size
}
CopyBytes(ptr,size) {
    b := Buffer(size,0)
    DllCall("ntdll\RtlMoveMemory","Ptr",b,"Ptr",ptr,"UPtr",size)
    return b
}
WriteBinary(path,b) {
    f := FileOpen(path,"w","CP0")
    try Assert(f.RawWrite(b)=b.Size,"complete binary write")
    finally f.Close()
}
ExpectError(fn,message) {
    rejected := false
    try fn.Call()
    catch
        rejected := true
    Assert(rejected,message)
}
; A deterministic PNG fixture with per-pixel alpha, encoded without a third-party
; runtime. The 256px ICO directory width and height are both zero by definition.
PngFixture() {
    hex := "89504e470d0a1a0a0000000d49484452000001000000010008060000005c72a866000002624944415478daedd4b10000000800c148c2892bd06012c8a01b4ee0878fa96ce0a710010c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000310010c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000310010c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000310020c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c00000030003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c00000030003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c00000030003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003000c003000c0000003002e0b3eee1a414182cc910000000049454e44ae426082"
    data := Buffer(StrLen(hex)//2,0)
    Loop data.Size
        NumPut("UChar",Integer("0x" SubStr(hex,2*A_Index-1,2)),data,A_Index-1)
    return data
}
ParseIcoFrames(ico) {
    result := []
    Assert(NumGet(ico,0,"UShort")=0 && NumGet(ico,2,"UShort")=1,"ICO header")
    count := NumGet(ico,4,"UShort")
    Loop count {
        pos := 6+16*(A_Index-1), size := NumGet(ico,pos+8,"UInt"), offset := NumGet(ico,pos+12,"UInt")
        Assert(offset>=6+16*count && offset+size<=ico.Size,"ICO payload bounds")
        result.Push({header:CopyBytes(ico.Ptr+pos,12),data:CopyBytes(ico.Ptr+offset,size)})
    }
    return result
}
; Build a disposable multi-group PE fixture using the Windows resource writer.
; Only a COPY of the local interpreter is modified. It is never executed.
Update(handle,resourceType,id,data) {
    Assert(DllCall("Kernel32\UpdateResourceW","Ptr",handle,"Ptr",resourceType,"Ptr",id,"UShort",0,
        "Ptr",data,"UInt",data.Size,"Int"),"write fixture resource " id)
}
AddGroup(handle,id,frames,firstImage,omitLast := false) {
    group := Buffer(6+14*frames.Length,0)
    NumPut("UShort",1,group,2), NumPut("UShort",frames.Length,group,4)
    for i,frame in frames {
        entry := 6+14*(i-1), imageId := firstImage+i-1
        DllCall("ntdll\RtlMoveMemory","Ptr",group.Ptr+entry,"Ptr",frame.header,"UPtr",12)
        NumPut("UShort",imageId,group,entry+12)
        if !omitLast || i!=frames.Length
            Update(handle,3,imageId,frame.data)
    }
    Update(handle,14,id,group)
}
Fixture(path,frames,broken := false) {
    FileCopy(A_AhkPath,path)
    handle := DllCall("Kernel32\BeginUpdateResourceW","Str",path,"Int",1,"Ptr")
    Assert(handle!=0,"open disposable PE fixture for resource update")
    ok := false
    try {
        AddGroup(handle,100,frames,1000,broken)
        AddGroup(handle,200,[frames[2]],2000)
        ok := true
    } finally {
        saved := DllCall("Kernel32\EndUpdateResourceW","Ptr",handle,"Int",!ok,"Int")
        if ok
            Assert(saved,"finalize PE fixture")
    }
}
CheckFrames(ico,expected,message) {
    actual := ParseIcoFrames(ico)
    Assert(actual.Length=expected.Length,message " — count")
    for i,frame in actual {
        Assert(SameBytes(frame.header,expected[i].header),message " — entry " i)
        Assert(SameBytes(frame.data,expected[i].data),message " — original payload " i)
    }
}
CheckLoad(path,pixels) {
    h := DllCall("User32\LoadImageW","Ptr",0,"Str",path,"UInt",1,"Int",pixels,"Int",pixels,"UInt",0x10,"Ptr")
    Assert(h!=0,"Windows loaded " pixels "px")
    DllCall("User32\DestroyIcon","Ptr",h)
}

root := A_Temp "\DesktopPortals-icon-library-test-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test folder already exists.")
DirCreate(root)
try {
    original := A_ScriptDir "\..\..\assets\tray\desktopportals-tray.ico"
    raw := FileRead(original,"RAW"), frames := ParseIcoFrames(raw)
    png := PngFixture(), header := Buffer(12,0)
    NumPut("UShort",1,"UShort",32,"UInt",png.Size,header,4)
    frames.Push({header:header,data:png})
    source := root "\Multi.dll", broken := root "\Broken.dll"
    Fixture(source,frames), Fixture(broken,frames,true)
    before := FileRead(source,"RAW")
    full := IconLibrary.Extract(source,0)
    CheckFrames(full,frames,"all original frames incl. 256px PNG")
    Assert(SameBytes(full,IconLibrary.Extract(source,-100)),"ordinal and resource ID resolve same group")
    CheckFrames(IconLibrary.Extract(source,1),[frames[2]],"second icon group by ordinal")
    CheckFrames(IconLibrary.Extract(source,-200),[frames[2]],"second icon group by resource ID")
    ExpectError(() => IconLibrary.Extract(source,99),"out-of-range ordinal rejected")
    ExpectError(() => IconLibrary.Extract(source,-999),"missing group ID rejected")
    Assert(SameBytes(before,FileRead(source,"RAW")),"resource library left unchanged")
    ; Same PE resources are supported in executable and resource-module containers.
    for extension in ["exe","mun","icl"] {
        copy := root "\Multi." extension
        FileCopy(source,copy)
        CheckFrames(IconLibrary.Extract(copy,-100),frames,"container " extension)
    }
    invalid := root "\Invalid.dll"
    FileAppend("not a PE file",invalid,"UTF-8-RAW")
    repo := PortalRepository(root "\Source"), dest := PortalRepository(root "\Destination")
    repo.Create("Design"), repo.Create("Tools")
    target := root "\Target.txt", item := repo.root "\Design\Target.lnk"
    FileAppend("test target",target,"UTF-8-RAW"), FileCreateShortcut(target,item)
    shortcut := FileRead(item,"RAW")
    slot := IconLibrary.Apply(repo,"Design",item,{path:original,index:0})
    Assert(SameBytes(FileRead(slot,"RAW"),raw),"ICO import retains exact original bytes")
    slot := IconLibrary.Apply(repo,"Design",item,{path:source,index:0})
    saved := FileRead(slot,"RAW")
    Assert(SameBytes(saved,full),"resource import stores full portable ICO")
    for size in [16,20,24,28,32,40,48,64,256]
        CheckLoad(slot,size)
    ExpectError(() => IconLibrary.Apply(repo,"Design",item,{path:broken,index:0}),"missing image in selected group rejected")
    ExpectError(() => IconLibrary.Apply(repo,"Design",item,{path:invalid,index:0}),"invalid DLL rejected")
    Assert(SameBytes(FileRead(slot,"RAW"),saved),"failed import preserves existing icon")
    Assert(SameBytes(FileRead(item,"RAW"),shortcut),"shortcut content unchanged")
    FileDelete(source)
    CheckLoad(slot,256)
    item := repo.RenameItem("Design",item,"Renamed")
    result := repo.TransferItem("Design",item,"Tools")
    slot := PortalRepository.FindIcon(result.path)
    Assert(SameBytes(FileRead(slot,"RAW"),saved),"icon follows rename and portal transfer")
    backup := root "\portals.zip"
    PortalArchive.Export(repo.root,backup)
    PortalArchive.Merge(dest.root,PortalArchive.Read(backup))
    restored := dest.root "\Tools\Renamed.lnk"
    Assert(SameBytes(FileRead(PortalRepository.FindIcon(restored),"RAW"),saved),"full multiresolution asset survives backup and restore")
    dest.ResetCustomIcon("Tools",restored)
    Assert(PortalRepository.FindIcon(restored)="" && SameBytes(FileRead(restored,"RAW"),shortcut),"reset only removes sidecar")
} finally DirDelete(root,true)
DPTestComplete("PASS: original multiresolution frames, PNG alpha, two resource groups, portable storage, validation and backup.","DesktopPortals tests")
