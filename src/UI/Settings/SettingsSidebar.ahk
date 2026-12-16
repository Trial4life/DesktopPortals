; Borderless bitmap navigation rows. Native picture controls provide the
; click target; the rounded background, icon and label are one image.
class SettingsSidebar {
    ; Optional explicit asset directory for isolated test scripts.
    static assetDirectory := ""
    __New(gui,callback) {
        this.gui := gui, this.callback := callback, this.disposed := false
        this.names := ["Appearance","Categories","Layout","Behavior","Hotkeys","Configuration"]
        this.keys := ["appearance","categories","layout","behavior","hotkeys","configuration"]
        this.rows := [], this.byHwnd := Map(), this.active := 1, this.hover := 0
        this.bitmaps := Map(), this.states := Map()
        this.mouseFn := ObjBindMethod(this,"TrackHover")
        this.keyFn := ObjBindMethod(this,"OnKey")
        gui.SetFont("s17 w600","Segoe UI")
        this.heading := gui.AddText("x14 y20 w180 h36","Settings")
        gui.SetFont("s10 w400","Segoe UI")
        assetDir := SettingsSidebar.assetDirectory
        if assetDir = "" {
            assetDir := A_ScriptDir "\assets\settings"
            if !DirExist(assetDir)
                assetDir := A_ScriptDir "\..\assets\settings"
        }
        scale := A_ScreenDPI/96
        try {
            for i,name in this.names {
                for state in ["normal","hover","selected"] {
                    key := i ":" state
                    path := assetDir "\" this.keys[i] "-" state ".bmp"
                    this.bitmaps[key] := SettingsSidebar.RenderRow(path,name,Round(180*scale),Round(40*scale))
                }
                state := i=1?"selected":"normal"
                row := gui.AddPicture(Format("x10 y{} w180 h40 +0x100 +0x10000",78+(i-1)*44),"HBITMAP:*" this.bitmaps[i ":" state])
                this.rows.Push(row), this.byHwnd[row.Hwnd] := i, this.states[i] := state
                row.OnEvent("Click",ObjBindMethod(this,"Choose",i))
            }
            OnMessage(0x100,this.keyFn)
            SetTimer(this.mouseFn,40)
        } catch as err {
            this.Dispose()
            throw err
        }
        gui.SetFont("s9 w400","Segoe UI")
    }
    static RenderRow(path,label,w,h) {
        ; 24-bit DIB: no alpha interpretation by the static picture control.
        ; Native Segoe UI text is drawn once at the target DPI, not stretched.
        src := DllCall("User32\LoadImageW","Ptr",0,"Str",path,"UInt",0,"Int",0,"Int",0,"UInt",0x2010,"Ptr")
        if !src
            throw Error("Missing settings navigation asset: " path)
        srcDC := 0, dstDC := 0, bmp := 0, font := 0, oldSrc := 0, oldDst := 0, oldFont := 0, ok := false
        try {
            srcDC := DllCall("Gdi32\CreateCompatibleDC","Ptr",0,"Ptr")
            dstDC := DllCall("Gdi32\CreateCompatibleDC","Ptr",0,"Ptr")
            bi := Buffer(40,0), bits := 0
            NumPut("UInt",40,"Int",w,"Int",-h,"UShort",1,"UShort",24,bi)
            bmp := DllCall("Gdi32\CreateDIBSection","Ptr",dstDC,"Ptr",bi,"UInt",0,"Ptr*",&bits,"Ptr",0,"UInt",0,"Ptr")
            font := DllCall("Gdi32\CreateFontW","Int",-Round(10*A_ScreenDPI/72),"Int",0,"Int",0,"Int",0,"Int",400,"UInt",0,"UInt",0,"UInt",0,"UInt",1,"UInt",0,"UInt",0,"UInt",5,"UInt",0,"Str","Segoe UI","Ptr")
            if !srcDC || !dstDC || !bmp || !bits || !font
                throw OSError()
            oldSrc := DllCall("Gdi32\SelectObject","Ptr",srcDC,"Ptr",src,"Ptr")
            oldDst := DllCall("Gdi32\SelectObject","Ptr",dstDC,"Ptr",bmp,"Ptr")
            oldFont := DllCall("Gdi32\SelectObject","Ptr",dstDC,"Ptr",font,"Ptr")
            DllCall("Gdi32\SetStretchBltMode","Ptr",dstDC,"Int",4)
            DllCall("Gdi32\SetBrushOrgEx","Ptr",dstDC,"Int",0,"Int",0,"Ptr",0)
            if !DllCall("Gdi32\StretchBlt","Ptr",dstDC,"Int",0,"Int",0,"Int",w,"Int",h,"Ptr",srcDC,"Int",0,"Int",0,"Int",540,"Int",120,"UInt",0xCC0020,"Int")
                throw OSError()
            SettingsSidebar.MatchDialogBackground(bits,w,h)
            DllCall("Gdi32\SetBkMode","Ptr",dstDC,"Int",1)
            DllCall("Gdi32\SetTextColor","Ptr",dstDC,"UInt",0x242120)
            rect := Buffer(16,0)
            NumPut("Int",Round(w*40/180),"Int",0,"Int",w-Round(w*8/180),"Int",h,rect)
            if !DllCall("User32\DrawTextW","Ptr",dstDC,"Str",label,"Int",-1,"Ptr",rect,"UInt",0x824,"Int")
                throw OSError()
            ok := true
            return bmp
        } finally {
            if oldFont
                DllCall("Gdi32\SelectObject","Ptr",dstDC,"Ptr",oldFont)
            if oldDst
                DllCall("Gdi32\SelectObject","Ptr",dstDC,"Ptr",oldDst)
            if oldSrc
                DllCall("Gdi32\SelectObject","Ptr",srcDC,"Ptr",oldSrc)
            if font
                DllCall("Gdi32\DeleteObject","Ptr",font)
            if srcDC
                DllCall("Gdi32\DeleteDC","Ptr",srcDC)
            if dstDC
                DllCall("Gdi32\DeleteDC","Ptr",dstDC)
            DllCall("Gdi32\DeleteObject","Ptr",src)
            if bmp && !ok
                DllCall("Gdi32\DeleteObject","Ptr",bmp)
        }
    }
    static MatchDialogBackground(bits,w,h) {
        ; The BMP masters use #F3F4F6 as the outside/background color.
        ; Only that color is replaced; icons, selected tint and hover stay intact.
        color := DllCall("User32\GetSysColor","Int",15,"UInt") ; COLOR_BTNFACE
        if color=0xF6F4F3
            return
        DllCall("Gdi32\GdiFlush","Int")
        stride := ((w*3+3)//4)*4
        Loop h {
            y := A_Index-1
            Loop w {
                offset := y*stride+(A_Index-1)*3
                if NumGet(bits,offset,"UChar")=0xF6 && NumGet(bits,offset+1,"UChar")=0xF4 && NumGet(bits,offset+2,"UChar")=0xF3 {
                    NumPut("UChar",(color>>16)&255,"UChar",(color>>8)&255,"UChar",color&255,bits,offset)
                }
            }
        }
    }
    Choose(index,*) {
        if index>=1 && index<=this.names.Length
            this.callback.Call(index)
    }
    Select(index) {
        if index<1 || index>this.names.Length
            return
        this.active := index
        this.Paint()
    }
    Paint() {
        for i,row in this.rows {
            state := i=this.active?"selected":i=this.hover?"hover":"normal"
            if this.states[i]!=state {
                row.Value := "HBITMAP:*" this.bitmaps[i ":" state]
                this.states[i] := state
            }
        }
    }
    TrackHover() {
        if this.disposed || !DllCall("User32\IsWindowVisible","Ptr",this.gui.Hwnd,"Int")
            return
        pt := Buffer(8,0)
        DllCall("User32\GetCursorPos","Ptr",pt)
        under := DllCall("User32\WindowFromPoint","Int64",NumGet(pt,0,"Int64"),"Ptr")
        next := this.byHwnd.Get(under,0)
        if next!=this.hover {
            this.hover := next
            this.Paint()
        }
    }
    OnKey(wParam,lParam,msg,hwnd) {
        ; Ctrl+PageUp/PageDown works from every page, even if a static
        ; picture cannot receive keyboard focus on a given Windows build.
        if this.disposed || DllCall("User32\GetForegroundWindow","Ptr")!=this.gui.Hwnd
            return
        i := this.byHwnd.Get(hwnd,0)
        if GetKeyState("Ctrl","P") && (wParam=0x21 || wParam=0x22) {
            this.Choose(Mod(this.active-1+(wParam=0x21?5:1),6)+1)
            return 0
        }
        if i && (wParam=0x0D || wParam=0x20) {
            this.Choose(i)
            return 0
        }
        if i && (wParam=0x26 || wParam=0x28) {
            next := Mod(i-1+(wParam=0x26?5:1),6)+1
            this.Choose(next)
            this.rows[next].Focus()
            return 0
        }
    }
    Dispose() {
        if this.disposed
            return
        this.disposed := true
        SetTimer(this.mouseFn,0)
        OnMessage(0x100,this.keyFn,0)
        ; Detach shared bitmaps before releasing them.
        for row in this.rows
            try row.Value := ""
        for key,bitmap in this.bitmaps
            DllCall("Gdi32\DeleteObject","Ptr",bitmap)
        this.bitmaps.Clear()
    }
}
