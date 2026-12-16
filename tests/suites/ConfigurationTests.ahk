#Requires AutoHotkey v2.0
#Include ..\..\src\Services\ContrastPolicy.ahk
#Include ..\..\src\Services\MonitorIdentity.ahk
#Include ..\..\src\Services\SettingsStore.ahk
#Include TestSupport.ahk

Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
Reject(path) {
    try SettingsStore.Import(path)
    catch
        return true
    return false
}
root := A_Temp "\DesktopPortals-config-test-" DllCall("Kernel32\GetCurrentProcessId","UInt") "-" A_TickCount
if DirExist(root)
    throw Error("Test folder already exists.")
DirCreate(root)
try {
    live := SettingsStore(root)
    live.opacity := 81, live.order := ["Work","Utilità"]
    live.Save()
    before := FileRead(live.path,"UTF-16")
    defaults := SettingsStore.Defaults()
    Assert(defaults.color="" && defaults.textColor="" && defaults.Palette().bg="BECCDE","both default RGB fields are automatic")
    legacyLight := root "\legacy-light.ini"
    defaults.Export(legacyLight)
    IniWrite(19,legacyLight,"Meta","SchemaVersion")
    IniWrite("BECCDE",legacyLight,"Appearance","Color")
    inherited := SettingsStore.Import(legacyLight)
    Assert(inherited.color="" && inherited.Palette().bg="BECCDE","legacy Light default migrates")
    explicit := SettingsStore.Defaults(), explicit.color := "BECCDE"
    p := explicit.Palette(), q := inherited.Palette()
    for key,value in p.OwnProps()
        Assert(q.%key%=value,"inherited Light palette parity: " key)
    explicit.Export(legacyLight)
    Assert(SettingsStore.Import(legacyLight).color="BECCDE","schema 20 preserves explicit default-valued override")
    IniWrite(19,legacyLight,"Meta","SchemaVersion")
    IniWrite("Dark",legacyLight,"Appearance","Theme")
    Assert(SettingsStore.Import(legacyLight).color="BECCDE","legacy Dark custom color preserved")
    IniWrite("Light",legacyLight,"Appearance","Theme")
    IniWrite("123456",legacyLight,"Appearance","Color")
    Assert(SettingsStore.Import(legacyLight).color="123456","legacy Light custom color preserved")
    Assert(defaults.opacity=75 && defaults.autoHideMs=1500 && defaults.headerHeight=30,"factory defaults")
    Assert(!defaults.acrylic && !defaults.acrylicShadow,"Acrylic and shadow are opt-in")
    Assert(defaults.itemView="Grid","grid remains default")
    Assert(defaults.listRows=6 && defaults.listIconSize=24,"default list height and icon size")
    Assert(defaults.gridCellWidth=116 && defaults.listWidth=248,"width defaults preserve the original vertical geometry")
    Assert(defaults.order.Length=0 && defaults.offsetX=0 && defaults.offsetY=24 && defaults.verticalRows=5,"factory layout")
    Assert(defaults.overlayKey="^!Space" && defaults.visibilityKey="^!+Space","factory hotkeys")
    Assert(defaults.holdRevealKey="","held reveal is opt-in")
    Assert(SettingsStore.HoldKeyVK("LAlt")=0xA4 && SettingsStore.HoldKeyVK("F8")=0x77,"single physical key resolution")
    Assert(!SettingsStore.HoldKeyVK("^!Space") && !SettingsStore.HoldKeyVK("Escape") && !SettingsStore.HoldKeyVK("LButton"),"reject chords and conflicting/non-keyboard controls")
    Assert(defaults.path="","defaults have no file destination")
    draft := SettingsStore.Defaults()
    draft.itemView := "List"
    draft.gridCellWidth := 156, draft.listWidth := 320, draft.listRows := 9, draft.listIconSize := 40
    draft.theme := "Dark", draft.color := "112233", draft.opacity := 61, draft.acrylic := 1, draft.acrylicShadow := 1
    Assert(defaults.acrylicBlur=20,"factory blur sigma")
    draft.acrylicTint := 57, draft.acrylicBlur := 30
    draft.order := ["Utilità","Work"], draft.autoHideMs := 1800, draft.verticalRows := 3
    draft.overlayKey := "#", draft.settingsKey := "^#F8", draft.visibilityKey := "#Space", draft.revealMethod := "ClickRight"
    draft.holdRevealKey := "RCtrl"
    draft.animatePortalClosing := 0
    backup := root "\export.ini"
    draft.Export(backup)
    loaded := SettingsStore.Import(backup)
    Assert(loaded.acrylic && loaded.acrylicShadow,"Acrylic and shadow round-trip")
    Assert(loaded.acrylicTint=57,"base tint round-trip")
    Assert(loaded.acrylicBlur=30,"blur round-trip")
    Assert(loaded.itemView="List","list selection survives export/import")
    Assert(loaded.listRows=9 && loaded.listIconSize=40,"list height and icon size round-trip independently of grid")
    Assert(loaded.gridCellWidth=156 && loaded.listWidth=320,"independent widths survive export/import")
    Assert(loaded.holdRevealKey="RCtrl","held reveal preference round-trip")
    Assert(loaded.animatePortalClosing=0,"closing animation off survives backup import")
    Assert(loaded.overlayKey="#" && loaded.settingsKey="^#F8" && loaded.visibilityKey="#Space","Win tap and chords round-trip")
    Assert(loaded.Serialize()=draft.Serialize(),"all fields round-trip")
    Assert(loaded.order[1]="Utilità","Unicode category name preserved")
    Assert(FileRead(live.path,"UTF-16")=before,"export and import leave live settings intact")
    draft.opacity := 93
    draft.Export(backup)
    Assert(SettingsStore.Import(backup).opacity=93,"replace backup")
    draft.opacity := 0
    draft.Export(backup)
    Assert(SettingsStore.Import(backup).opacity=0,"zero opacity survives export and import")
    IniWrite(-1,backup,"Appearance","Opacity")
    Assert(SettingsStore.Import(backup).opacity=0,"opacity clamped at zero")
    IniWrite(101,backup,"Appearance","Opacity")
    Assert(SettingsStore.Import(backup).opacity=100,"opacity clamped at 100")
    draft.opacity := 93
    draft.Export(backup)
    bad := root "\invalid.ini"
    FileAppend("[Unrelated]`r`nvalue=1`r`n",bad,"UTF-16")
    Assert(Reject(bad),"reject unrelated INI")
    IniWrite(999,backup,"Meta","SchemaVersion")
    Assert(Reject(backup),"reject newer schema")
    Assert(Reject(root "\missing.ini"),"reject missing file")
    draft.Export(backup)
    IniWrite(8,backup,"Meta","SchemaVersion")
    IniDelete(backup,"Behavior","AnimatePortalClosing")
    Assert(SettingsStore.Import(backup).animatePortalClosing=1,"old backups default to animated closing")
    IniDelete(backup,"Hotkeys","HoldReveal")
    Assert(SettingsStore.Import(backup).holdRevealKey="","old backups default to disabled hold gesture")
    IniDelete(backup,"Behavior","AutoHideMs")
    IniWrite(3,backup,"Behavior","AutoHideSeconds")
    Assert(SettingsStore.Import(backup).autoHideMs=3000,"legacy seconds migration on import")
    IniDelete(backup,"Appearance","AcrylicBlur")
    Assert(SettingsStore.Import(backup).acrylicBlur=20,"old INI inherits blur default")
    for spec in [[0,0],[3,3],[20,20],[50,50],[-1,0],[51,50],["invalid",20]] {
        IniWrite(spec[1],backup,"Appearance","AcrylicBlur")
        Assert(SettingsStore.Import(backup).acrylicBlur=spec[2],"blur import normalized: " spec[1])
    }
    IniDelete(backup,"Appearance","AcrylicTint")
    Assert(SettingsStore.Import(backup).acrylicTint=-1,"old INI inherits base tint")
    for tint in [0,1,25,70,75,99,100] {
        IniWrite(tint,backup,"Appearance","AcrylicTint")
        imported := SettingsStore.Import(backup)
        Assert(imported.acrylicTint=tint,"explicit tint import: " tint)
    }
    IniWrite(101,backup,"Appearance","AcrylicTint")
    Assert(SettingsStore.Import(backup).acrylicTint=100,"clamp excessive tint")
    IniWrite(-1,backup,"Appearance","AcrylicTint")
    Assert(SettingsStore.Import(backup).acrylicTint=-1,"automatic tint sentinel distinct from zero")
    IniWrite("invalid",backup,"Appearance","AcrylicTint")
    Assert(SettingsStore.Import(backup).acrylicTint=-1,"invalid tint uses default")
    IniDelete(backup,"Appearance","DesktopAcrylic")
    Assert(!SettingsStore.Import(backup).acrylic,"legacy config remains off")
    IniDelete(backup,"Layout","ItemView")
    Assert(SettingsStore.Import(backup).itemView="Grid","legacy INI defaults to grid")
    IniDelete(backup,"Layout","ListRows")
    Assert(SettingsStore.Import(backup).listRows=6,"missing list limit uses independent six-row default")
    IniDelete(backup,"Layout","ListIconSize")
    Assert(SettingsStore.Import(backup).listIconSize=24,"legacy list icon defaults to 24")
    IniWrite(29,backup,"Layout","ListIconSize")
    Assert(SettingsStore.Import(backup).listIconSize=28,"nonstandard icon size snaps to nearest supported value")
    IniDelete(backup,"Layout","VerticalRows")
    Assert(SettingsStore.Import(backup).listRows=6,"older settings default to six list rows")
    Assert(SettingsStore.Import(backup).verticalRows=5,"legacy row limit defaults to five")
    IniDelete(backup,"Layout","GridCellWidth"), IniDelete(backup,"Layout","ListWidth")
    old := SettingsStore.Import(backup)
    Assert(old.gridCellWidth=116 && old.listWidth=248,"older backups get unchanged widths")
    IniWrite(117,backup,"Layout","GridCellWidth"), IniWrite(253,backup,"Layout","ListWidth")
    snapped := SettingsStore.Import(backup)
    Assert(snapped.gridCellWidth=116 && snapped.listWidth=256,"manual INI values snap to valid steps")
} finally DirDelete(root,true)
DPTestComplete("PASS: Configuration defaults and INI round-trip.","DesktopPortals tests")
