; Shared reporting for the independent DesktopPortals test scripts.
; Keep the usual warnings enabled, but send them to stdout for the runner.
#Warn All, StdOut
#Warn LocalSameAsGlobal, Off

DPTestBatch() {
    for arg in A_Args
        if arg = "--test-batch"
            return true
    return false
}

DPTestOnError(err, mode) {
    try FileAppend("FAIL: " err.Message "`n" err.File " (line " err.Line ")`n" err.Stack "`n", "**", "UTF-8-RAW")
    ExitApp(1)
}

DPTestComplete(message, title := "DesktopPortals tests") {
    if DPTestBatch() {
        ; A partial pass is not an unconditional pass. Preserve the reason.
        status := InStr(message, "SKIP:") ? "SKIP" : "PASS"
        detail := StrReplace(StrReplace(message, "`r", ""), "`n", " | ")
        FileAppend("DP_TEST_RESULT: " status " | " detail "`n", "*", "UTF-8-RAW")
        ExitApp(status = "SKIP" ? 2 : 0)
    }
    MsgBox(message, title)
    ExitApp()
}

if DPTestBatch() {
    OnError(DPTestOnError)
    if A_PtrSize != 8 {
        FileAppend("FAIL: AutoHotkey v2 x64 required.`n", "**", "UTF-8-RAW")
        ExitApp(1)
    }
}
