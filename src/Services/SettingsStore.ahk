class SettingsStore {
    static ListIconSizes := [16,20,24,28,32,40,48,64]
    static ListIconIndex(size) {
        best := 1
        for i, candidate in this.ListIconSizes
            if Abs(candidate-size)<Abs(this.ListIconSizes[best]-size)
                best := i
        return best
    }
    ; A passive held-key gesture uses a single keyboard virtual key, not a
    ; registered shortcut. Escape is reserved for dismissing the overlay.
    static HoldKeyVK(name) {
        if !RegExMatch(name,"i)^[a-z0-9]+$")
            return 0
        try {
            vk := GetKeyVK(name)
            return vk>6 && vk<255 && vk!=27 ? vk : 0
        } catch
            return 0
    }
    static ListRowHeight(size) {
        return size+10 ; Five logical pixels of vertical padding on either side.
    }
    __New(root, sourcePath := "") {
        ; A rootless store is an in-memory draft, optionally loaded from an INI.
        this.path := root="" ? sourcePath : root "\config\settings.ini"
        if root!=""
            DirCreate(root "\config")
        this.Load()
    }
    static Defaults() {
        return SettingsStore("")
    }
    static Import(path) {
        if !FileExist(path) || DirExist(path) || FileGetSize(path)>1048576
            throw Error("Select a valid DesktopPortals INI file (up to 1 MB).")
        version := IniRead(path,"Meta","SchemaVersion","")
        if !IsInteger(version) || Integer(version)<1 || Integer(version)>20
            throw Error("Unsupported or missing DesktopPortals settings schema.")
        ; Require identifying fields shared by the versioned settings format.
        for pair in [["Appearance","Theme"],["Behavior","HoverMs"],["Layout","Locked"],["Hotkeys","Overlay"]] {
            if IniRead(path,pair[1],pair[2],"__DP_MISSING__")="__DP_MISSING__"
                throw Error("Invalid DesktopPortals INI: missing " pair[1] "/" pair[2] ".")
        }
        return SettingsStore("",path)
    }
    Read(section,key,fallback) {
        return this.path="" ? fallback : IniRead(this.path,section,key,fallback)
    }
    Load() {
        this.theme := this.Read("Appearance", "Theme", "Light") = "Light" ? "Light" : "Dark"
        this.hoverMs := this.Number("Behavior", "HoverMs", 50, 0, 1000)
        this.closeMs := this.Number("Behavior", "CloseMs", 150, 100, 2000)
        this.overlayKey := this.Read("Hotkeys", "Overlay", "^!Space")
        this.settingsKey := this.Read("Hotkeys", "Settings", "^!+p")
        this.visibilityKey := this.Read("Hotkeys", "Visibility", "^!+Space")
        this.holdRevealKey := Trim(this.Read("Hotkeys","HoldReveal",""))
        if !SettingsStore.HoldKeyVK(this.holdRevealKey)
            this.holdRevealKey := ""
        this.monitorIndex := this.Number("Layout", "MonitorIndex", 1, 1, 64)
        this.monitorByNumber := this.Number("Layout","FollowMonitorNumber",0,0,1)
        this.monitorId := this.Read("Layout","MonitorDeviceId","")
        if !MonitorIdentity.ValidId(this.monitorId)
            this.monitorId := ""
        this.activeMonitorIndex := 0 ; runtime only, never persisted
        this.locked := this.Number("Layout", "Locked", 0, 0, 1)
        this.columns := this.Number("Appearance", "Columns", 4, 1, 8)
        this.layoutMode := this.Read("Layout","PanelLayout","Vertical") = "Horizontal" ? "Horizontal" : "Vertical"
        this.verticalColumns := this.Number("Layout","VerticalColumns",2,1,8)
        this.itemView := this.Read("Layout","ItemView","Grid") = "List" ? "List" : "Grid"
        this.gridCellWidth := SettingsStore.SnapWidth(this.Number("Layout","GridCellWidth",116,80,200),80,200,4)
        this.listWidth := SettingsStore.SnapWidth(this.Number("Layout","ListWidth",248,128,480),128,480,8)
        this.verticalRows := this.Number("Layout","VerticalRows",5,1,30)
        ; List has its own defaults; preserve any explicitly saved ListRows.
        this.listRows := this.Number("Layout","ListRows",6,1,30)
        this.listIconSize := SettingsStore.ListIconSizes[SettingsStore.ListIconIndex(this.Number("Layout","ListIconSize",24,16,64))]
        this.animationMs := this.Number("Behavior","AnimationMs",100,0,600)
        this.animatePortalClosing := this.Number("Behavior","AnimatePortalClosing",1,0,1)
        this.hideAfterLaunch := this.Number("Behavior","HideAfterLaunch",0,0,1)
        this.autoHideToolbar := this.Number("Behavior","AutoHideToolbar",0,0,1)
        ; Migrate the former seconds field without changing existing preferences.
        legacySeconds := this.Read("Behavior","AutoHideSeconds","")
        legacyMs := IsInteger(legacySeconds) ? Max(1,Min(300,Integer(legacySeconds)))*1000 : 1500
        this.autoHideMs := this.Number("Behavior","AutoHideMs",legacyMs,100,300000)
        this.revealMethod := this.Read("Behavior","RevealMethod","Hover")
        if !RegExMatch(this.revealMethod,"^(Shortcut|Hover|ClickLeft|ClickRight|ClickArea)$")
            this.revealMethod := "Hover"
        this.revealScope := this.Read("Behavior","RevealScope","ScreenEdge")="ToolbarWidth" ? "ToolbarWidth" : "ScreenEdge"
        this.showLabels := this.Number("Appearance", "ShowLabels", 1, 0, 1)
        this.iconSize := this.Number("Appearance", "IconSize", 32, 24, 64)
        this.opacity := this.Number("Appearance", "Opacity", 75, 0, 100)
        this.acrylic := this.Number("Appearance", "DesktopAcrylic", 0, 0, 1)
        this.acrylicShadow := this.Number("Appearance", "AcrylicShadow", 0, 0, 1)
        this.acrylicTint := ContrastPolicy.NormalizeBaseTint(this.Read("Appearance","AcrylicTint",-1))
        this.acrylicBlur := SettingsStore.NormalizeBlur(this.Read("Appearance","AcrylicBlur",20))
        this.backdropHint := this.Read("Appearance","BackdropHint","Dark")
        if !RegExMatch(this.backdropHint,"^(Dark|Light|Conservative)$")
            this.backdropHint := "Dark"
        this.textColor := this.Read("Appearance", "TextColor", "")
        if !RegExMatch(this.textColor,"i)^[0-9a-f]{6}$")
            this.textColor := ""
        this.headerHeight := this.Number("Appearance", "HeaderHeight", 30, 24, 64)
        this.border := this.Number("Appearance", "Border", 0, 0, 1)
        this.rounded := this.Number("Appearance", "Rounded", 1, 0, 1)
        this.radius := this.Number("Appearance", "CornerRadius", 7, 0, 20)
        this.separators := this.Number("Appearance", "Separators", 1, 0, 1)
        this.color := this.Read("Appearance", "Color", "")
        ; Through schema 19 Light stored its default as a literal RGB value.
        ; Migrate only that historical combination; other overrides survive.
        schema := this.Read("Meta","SchemaVersion",19)
        if IsInteger(schema) && Integer(schema)<=19 && this.theme="Light" && StrUpper(this.color)="BECCDE"
            this.color := ""
        if !RegExMatch(this.color,"i)^[0-9a-f]{6}$")
            this.color := ""
        this.snap := this.Number("Layout", "SnapTop", 1, 0, 1)
        this.alignment := this.Read("Layout", "Alignment", "Center")
        if !RegExMatch(this.alignment,"^(Left|Center|Right)$")
            this.alignment := "Center"
        this.offsetX := this.Number("Layout", "OffsetX", 0, -10000, 10000)
        this.offsetY := this.Number("Layout", "OffsetY", 24, 0, 10000)
        this.order := []
        count := this.Number("Layout", "Count", 0, 0, 500)
        Loop count {
            name := this.Read("Layout", "Item" A_Index, "")
            if name != ""
                this.order.Push(name)
        }
    }
    ActiveMonitor() {
        ; Views and reveal gestures use the same runtime selection. Clamp only
        ; against a transient topology change before the watcher rebuilds.
        count := MonitorGetCount()
        index := this.activeMonitorIndex ? this.activeMonitorIndex : (!this.monitorByNumber && this.monitorId!="" ? MonitorGetPrimary() : this.monitorIndex)
        return index>=1 && index<=count ? index : MonitorGetPrimary()
    }
    Number(section, key, fallback, low, high) {
        raw := this.Read(section, key, fallback)
        return IsInteger(raw) ? Max(low, Min(high, Integer(raw))) : fallback
    }
    static NormalizeBlur(value) => IsInteger(value) ? Max(0,Min(50,Integer(value))) : 20
    static SnapWidth(value, low, high, step) {
        return Max(low,Min(high,low+Round((value-low)/step)*step))
    }
    Serialize() {
        text := "[Meta]`r`nSchemaVersion=20`r`n[Appearance]`r`nTheme=" this.theme
        for key, value in Map("Columns",this.columns,"ShowLabels",this.showLabels,"IconSize",this.iconSize,"Opacity",this.opacity,"DesktopAcrylic",this.acrylic,"AcrylicShadow",this.acrylicShadow,"AcrylicTint",this.acrylicTint,"AcrylicBlur",SettingsStore.NormalizeBlur(this.acrylicBlur),"TextColor",this.textColor,"BackdropHint",this.backdropHint,"HeaderHeight",this.headerHeight,"Border",this.border,"Rounded",this.rounded,"CornerRadius",Max(0,Min(20,this.radius)),"Separators",this.separators,"Color",this.color)
            text .= "`r`n" key "=" value
        text .= "`r`n[Behavior]`r`nHoverMs=" this.hoverMs
        text .= "`r`nCloseMs=" this.closeMs "`r`nAnimationMs=" this.animationMs "`r`nAnimatePortalClosing=" this.animatePortalClosing "`r`nHideAfterLaunch=" this.hideAfterLaunch "`r`nAutoHideToolbar=" this.autoHideToolbar "`r`nAutoHideMs=" this.autoHideMs "`r`nRevealMethod=" this.revealMethod "`r`nRevealScope=" this.revealScope "`r`n[Hotkeys]`r`nOverlay=" this.overlayKey
        text .= "`r`nSettings=" this.settingsKey "`r`nVisibility=" this.visibilityKey "`r`nHoldReveal=" this.holdRevealKey "`r`n[Layout]`r`nLocked=" this.locked
        text .= "`r`nPanelLayout=" this.layoutMode "`r`nVerticalColumns=" this.verticalColumns "`r`nVerticalRows=" this.verticalRows "`r`nItemView=" this.itemView "`r`nGridCellWidth=" this.gridCellWidth "`r`nListWidth=" this.listWidth "`r`nListRows=" this.listRows "`r`nListIconSize=" this.listIconSize
        text .= "`r`nSnapTop=" this.snap "`r`nMonitorIndex=" this.monitorIndex "`r`nFollowMonitorNumber=" this.monitorByNumber "`r`nMonitorDeviceId=" this.monitorId "`r`nAlignment=" this.alignment "`r`nOffsetX=" this.offsetX "`r`nOffsetY=" this.offsetY
        text .= "`r`nCount=" this.order.Length "`r`n"
        for i, name in this.order
            text .= "Item" i "=" name "`r`n"
        return text
    }
    Save() {
        if this.path=""
            throw Error("An in-memory settings draft has no destination.")
        ; Preserve the existing live settings replacement behavior.
        tmp := this.path ".tmp"
        f := FileOpen(tmp,"w","UTF-16")
        try f.Write(this.Serialize())
        finally f.Close()
        if !DllCall("Kernel32\MoveFileExW","Str",tmp,"Str",this.path,"UInt",0x9,"Int")
            throw OSError()
    }
    Export(path) {
        SettingsStore.WriteIni(path,this.Serialize())
    }
    static WriteIni(path,text) {
        ; Use a unique temporary file in the destination directory. Never overwrite
        ; an unrelated .tmp file; replacing the destination is the final step.
        SplitPath(path,,&directory)
        if directory=""
            directory := A_WorkingDir
        buf := Buffer(520,0)
        if !DllCall("Kernel32\GetTempFileNameW","Str",directory,"Str","dpt","UInt",0,"Ptr",buf,"UInt")
            throw OSError()
        tmp := StrGet(buf,"UTF-16")
        try {
            f := FileOpen(tmp,"w","UTF-16")
            try f.Write(text)
            finally f.Close()
            if !DllCall("Kernel32\MoveFileExW","Str",tmp,"Str",path,"UInt",0x9,"Int")
                throw OSError()
        } finally {
            if FileExist(tmp)
                try FileDelete(tmp)
        }
    }
    Palette(sharedTint := false) {
        p := this.theme = "Light"
            ? {bg:"BECCDE", tab:"BECCDE", hot:"A5B5C9", fg:"263344", muted:"526477"}
            : {bg:"222C39", tab:"2B394A", hot:"405D7C", fg:"E7EDF5", muted:"ADBDCF"}
        ; Preserve the exact historical Light palette even when its default
        ; is inherited instead of stored as an explicit BECCDE override.
        if this.color != "" || this.theme="Light" {
            if this.color!=""
                p.bg := this.color, p.tab := this.color
            rgb := Integer("0x" p.bg)
            lum := 0.299*((rgb>>16)&255)+0.587*((rgb>>8)&255)+0.114*(rgb&255)
            p.fg := lum > 145 ? "17212D" : "F1F4F8"
            p.muted := p.fg
            p.hot := Format("{:06X}", (Round(((rgb>>16)&255)*.86)<<16) | (Round(((rgb>>8)&255)*.86)<<8) | Round((rgb&255)*.86))
        }
        p.sharedTint := sharedTint
        effective := sharedTint ? ContrastPolicy.MaterialOpacity(this.theme,this.opacity,ContrastPolicy.TintProfile(),this.acrylicTint) : this.opacity
        p.fg := ContrastPolicy.Choose(p.bg,effective,this.textColor,this.backdropHint)
        ; Traditional hover stays unchanged; actual Acrylic uses a separate
        ; low-alpha neutral overlay at render time.
        p.activeOpacity := this.itemView="List" ? this.opacity+(100-this.opacity)*0.30 : this.opacity
        p.rowOpacity := this.opacity+(100-this.opacity)*0.15
        p.rowBg := ContrastPolicy.Blend(p.hot,p.bg,40)
        p.rowFg := ContrastPolicy.Choose(p.rowBg,p.rowOpacity,this.textColor,this.backdropHint)
        p.activeFg := ContrastPolicy.Choose(p.hot,p.activeOpacity,this.textColor,this.backdropHint)
        p.muted := p.fg
        p.border := ContrastPolicy.Separator(p.bg,effective,this.theme="Dark"?"455569":"8B9CAF",p.hot,this.backdropHint)
        return p
    }
}
