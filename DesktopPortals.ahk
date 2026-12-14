#Requires AutoHotkey v2.0
#SingleInstance Ignore
#Include src\Services\ContrastPolicy.ahk
#Include src\Services\MonitorIdentity.ahk
#Include src\Services\SettingsStore.ahk
#Include src\Services\StartupShortcut.ahk
#Include src\Services\PortalRepository.ahk
#Include src\Services\PortalArchive.ahk
#Include src\Services\IconProvider.ahk
#Include src\Services\IconLibrary.ahk
#Include src\Services\HotkeyManager.ahk
#Include src\Platform\DesktopLayer.ahk
#Include src\Platform\RevealGesture.ahk
#Include src\Platform\ShellDropData.ahk
#Include src\Platform\ShellDropTarget.ahk
#Include src\Platform\DirectWriteText.ahk
#Include src\Platform\LayeredCanvas.ahk
#Include src\Platform\AcrylicBackdrop.ahk
#Include src\Platform\CompositionBackdrop.ahk
#Include src\UI\PortalLayout.ahk
#Include src\UI\ToolbarView.ahk
#Include src\UI\PortalView.ahk
#Include src\UI\ItemDragPreview.ahk
#Include src\Core\AppInfo.ahk
#Include src\UI\Settings\SettingsDialogLayout.ahk
#Include src\UI\Settings\SettingsSidebar.ahk
#Include src\UI\Settings\SettingsScrollHost.ahk
#Include src\UI\Settings\SettingsWindow.ahk
#Include src\UI\Settings\CategoriesPage.ahk
#Include src\UI\Settings\HotkeysPage.ahk
#Include src\UI\Settings\AppearancePage.ahk
#Include src\UI\Settings\LayoutPage.ahk
#Include src\UI\Settings\BehaviorPage.ahk
#Include src\UI\Settings\ConfigurationPage.ahk
#Include src\UI\SettingsView.ahk
#Include src\Core\Application.ahk

if A_PtrSize != 8 {
    MsgBox("DesktopPortals requires AutoHotkey v2 (64-bit).", "DesktopPortals")
    ExitApp()
}
try {
    app := Application(A_ScriptDir)
    app.Start()
} catch as err {
    MsgBox("Startup failed:`n" err.Message "`n" err.File " (line " err.Line ")`n`n" err.Stack, "DesktopPortals")
    ExitApp(1)
}
