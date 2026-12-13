; Per-user startup registration; the actual shortcut is the source of truth.
class StartupShortcut {
    __New(directory, entryPath, workingDir, interpreter := "") {
        this.directory := directory
        this.linkPath := directory "\DesktopPortals.lnk"
        this.target := interpreter="" ? entryPath : interpreter
        this.arguments := interpreter="" ? "" : Chr(34) entryPath Chr(34)
        this.workingDir := workingDir
        this.iconPath := workingDir "\assets\tray\desktopportals-tray.ico"
        this.description := "DesktopPortals (managed startup shortcut)"
    }
    IsEnabled() {
        if !FileExist(this.linkPath)
            return false
        try {
            FileGetShortcut(this.linkPath,,,,&description)
            return description=this.description
        } catch {
            return false
        }
    }
    SetEnabled(enabled) {
        exists := FileExist(this.linkPath)
        owned := this.IsEnabled()
        if !enabled {
            if owned
                FileDelete(this.linkPath)
            return
        }
        if exists && !owned
            throw Error("A shortcut named DesktopPortals.lnk already exists in Startup and is not managed by this application. Rename or remove it manually first.")
        if !DirExist(this.directory)
            DirCreate(this.directory)
        if owned {
            FileGetShortcut(this.linkPath,&target,&dir,&args)
            if target=this.target && dir=this.workingDir && args=this.arguments
                return
        }
        iconFile := FileExist(this.iconPath) ? this.iconPath : ""
        FileCreateShortcut(this.target,this.linkPath,this.workingDir,this.arguments,this.description,iconFile)
    }
}
