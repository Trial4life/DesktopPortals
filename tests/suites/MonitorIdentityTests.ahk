#Requires AutoHotkey v2.0
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include TestSupport.ahk
Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
DisplayRow(index,id,label := "Test monitor") {
    return {index:index,id:id,label:label,source:"DISPLAY" index}
}
Snapshot(rows,primary,signature) {
    return {rows:rows,primary:primary,signature:signature}
}
a := "\\?\DISPLAY#TESTA#5&111&0&UID1#{e6f07b5f-ee97-4a90-b076-33f57bf4eaa7}"
b := "\\?\DISPLAY#TESTB#5&222&0&UID2#{e6f07b5f-ee97-4a90-b076-33f57bf4eaa7}"
Assert(MonitorIdentity.ValidId(a) && !MonitorIdentity.ValidId("\\.\DISPLAY1"),"physical interface, not ordinal")
initial := Snapshot([DisplayRow(1,a),DisplayRow(2,b)],1,"initial")
unplugged := Snapshot([DisplayRow(1,b)],1,"unplugged")
replugged := Snapshot([DisplayRow(1,b),DisplayRow(2,a)],1,"replugged")
Assert(MonitorIdentity.BindLegacy(initial,1)=a,"explicit save binds original display")
Assert(MonitorIdentity.Resolve(initial,1,a)=1,"initial preferred display")
Assert(MonitorIdentity.Resolve(unplugged,1,a)=1,"primary fallback while preferred absent")
Assert(MonitorIdentity.Resolve(replugged,1,a)=2,"same physical interface restored despite index change")
Assert(MonitorIdentity.Resolve(replugged,1,StrLower(a))=2,"case-insensitive device identity")
Assert(MonitorIdentity.Resolve(Snapshot([DisplayRow(1,b),DisplayRow(2,"")],2,"other"),1,a)=2,"fallback is current primary, not old ordinal")
Assert(MonitorIdentity.Resolve(initial,2,"")=2,"old INI still uses its available ordinal")
Assert(MonitorIdentity.BindLegacy(unplugged,2)="","never bind nonexistent ordinal to fallback")
model := MonitorIdentity.Choices(unplugged,1,a)
Assert(model.choices.Length=2 && model.choices[model.selected].offline,"retain unavailable preference in Settings")
choice := MonitorIdentity.Collect(model.choices[model.selected],unplugged,unplugged)
Assert(choice.id=a && choice.index=1,"unrelated Save while disconnected preserves preference")
choice := MonitorIdentity.Collect(model.choices[model.selected],unplugged,replugged)
Assert(choice.id=a && choice.index=2,"save after reconnection follows physical identity")
choice := MonitorIdentity.Collect(model.choices[1],unplugged,replugged)
Assert(choice.id=b && choice.index=1,"explicit selection replaces previous preference")
model := MonitorIdentity.Choices(initial,1,a)
choice := MonitorIdentity.Collect(model.choices[model.selected],initial,replugged)
Assert(choice.id=a && choice.index=2,"renumbering while Settings is open does not retarget draft")
ambiguous := Snapshot([DisplayRow(1,a),DisplayRow(2,a)],2,"duplicate")
Assert(MonitorIdentity.Match(ambiguous,a)=0 && MonitorIdentity.Resolve(ambiguous,1,a)=2,"ambiguous identity never guessed")
Assert(MonitorIdentity.BindLegacy(ambiguous,1)="","do not persist duplicate identity")
unknown := Snapshot([DisplayRow(1,"")],1,"unknown")
model := MonitorIdentity.Choices(unknown,1,"")
rejected := false
try MonitorIdentity.Collect(model.choices[1],unknown,replugged)
catch
    rejected := true
Assert(rejected,"stale ordinal without identity must be reselected")
; Friendly names are display-only and must not affect identity or choice order.
names := Map(), names.CaseSense := "Off", names[a] := "Dell U2723QE"
Assert(MonitorIdentity.DisplayName({id:StrLower(a),label:"Generic PnP Monitor"},names,2560,1440)="Dell U2723QE","friendly name matched by interface")
Assert(MonitorIdentity.DisplayName({id:b,label:"Generic PnP Monitor"},names,1920,1080)="1920 x 1080","generic description falls back to resolution")
Assert(MonitorIdentity.DisplayName({id:b,label:"LG UltraGear"},names,1920,1080)="LG UltraGear","non-generic driver name fallback")
model := MonitorIdentity.Choices(initial,1,a)
Assert(model.labels[1]="Monitor 1 - Test monitor" && model.labels[2]="Monitor 2 - Test monitor","no primary suffix")
Assert(model.choices[1].id=a && model.choices[2].id=b,"same model labels cannot change identity")
Assert(MonitorIdentity.Resolve(replugged,1,a,true)=1,"number mode ignores physical identity")
Assert(MonitorIdentity.Resolve(unplugged,2,b,true)=1,"missing number falls back to primary")
Assert(MonitorIdentity.Resolve(replugged,2,b,true)=2,"number restored with different display")
model := MonitorIdentity.Choices(unplugged,2,b,true)
Assert(model.labels[model.selected]="Monitor 2 (unavailable)","missing number stays selected")
choice := MonitorIdentity.Collect(model.choices[model.selected],unplugged,replugged,true)
Assert(choice.index=2 && choice.id="","number draft survives topology changes")
model := MonitorIdentity.Choices(replugged,2,b,true)
Assert(model.selected=2 && model.choices[2].id="","number mode selects ordinal, not identity")
root := A_Temp "\DesktopPortals-monitor-test-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test folder already exists")
DirCreate(root)
try {
    s := SettingsStore(root)
    Assert(s.monitorId="","old/default settings are not silently bound")
    s.monitorIndex := 1, s.monitorId := a, s.activeMonitorIndex := 2
    s.Save()
    loaded := SettingsStore(root)
    Assert(loaded.monitorIndex=1 && loaded.monitorId=a && loaded.activeMonitorIndex=0,"runtime fallback is not persisted")
    Assert(!loaded.monitorByNumber,"legacy settings default to physical mode")
    path := root "\export.ini"
    loaded.Export(path)
    imported := SettingsStore.Import(path)
    Assert(imported.monitorId=a && imported.monitorIndex=1,"backup round trip preserves preferred physical interface")
    loaded.monitorByNumber := 1, loaded.monitorIndex := 2, loaded.monitorId := ""
    loaded.Save()
    Assert(SettingsStore(root).monitorByNumber=1 && SettingsStore(root).monitorIndex=2,"number mode persisted")
    loaded.Export(path)
    Assert(SettingsStore.Import(path).monitorByNumber=1,"number mode export/import")
    loaded.monitorByNumber := 0, loaded.monitorIndex := 1, loaded.monitorId := a
    loaded.Export(path)
    IniDelete(path,"Layout","FollowMonitorNumber")
    IniDelete(path,"Layout","MonitorDeviceId")
    imported := SettingsStore.Import(path)
    Assert(imported.monitorId="" && imported.monitorIndex=1,"old schema-20 backup still works")
    IniWrite("\\.\DISPLAY1",path,"Layout","MonitorDeviceId")
    Assert(SettingsStore.Import(path).monitorId="","reject unstable adapter name as physical identity")
} finally DirDelete(root,true)
native := MonitorIdentity.Capture(true), identifiable := 0
Assert(native.rows.Length=MonitorGetCount(),"native active display enumeration")
for row in native.rows
    if row.id!=""
        identifiable++
DPTestComplete("PASS: monitor identity/resolution/persistence; " identifiable "/" native.rows.Length " native display(s) identifiable. Physical unplug/replug still requires manual testing.","Monitor identity tests")
