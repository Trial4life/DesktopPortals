; Text-only DirectWrite/Direct2D backend. WIC gives us native premultiplied
; BGRA, not a luminance-derived glyph mask. No extra windows or dependencies.
class DirectWriteText {
    ; COM vtables point into these DLLs after the factory call returns.
    ; Keep one loader reference per module for the entire process lifetime.
    ; Do not unload while any canvas (or cached COM implementation) can use it.
    static modules := Map()
    static LoadSystemModule(name) {
        if !this.modules.Has(name) {
            ; LOAD_LIBRARY_SEARCH_SYSTEM32: only trusted system DLLs.
            module := DllCall("Kernel32\LoadLibraryExW","WStr",name,"Ptr",0,"UInt",0x800,"Ptr")
            if !module
                throw OSError()
            this.modules[name] := module
        }
        return this.modules[name]
    }
    static FactoryEntry(moduleName, exportName) {
        module := this.LoadSystemModule(moduleName)
        entry := DllCall("Kernel32\GetProcAddress","Ptr",module,"AStr",exportName,"Ptr")
        if !entry
            throw OSError()
        return entry
    }
    __New() {
        this.dwrite := 0, this.d2d := 0, this.wic := 0
        this.cache := Map(), this.cache.CaseSense := "On", this.cacheBytes := 0
        this.failed := false, this.lastError := ""
        ; Recovery mode must bypass native calls entirely (access violations
        ; cannot reliably be recovered by an AHK catch block).
        for arg in A_Args {
            if arg="--legacy-text" {
                this.failed := true, this.lastError := "Legacy text requested"
                break
            }
        }
    }
    static Guid(value) {
        b := Buffer(16,0)
        DllCall("Ole32\CLSIDFromString","WStr",value,"Ptr",b,"HRESULT")
        return b
    }
    Locale() {
        name := Buffer(170,0) ; LOCALE_NAME_MAX_LENGTH UTF-16 characters
        if DllCall("Kernel32\GetUserDefaultLocaleName","Ptr",name,"Int",85,"Int")
            return StrGet(name,"UTF-16")
        return "en-US"
    }
    Start() {
        if this.dwrite && this.d2d && this.wic
            return
        dw := 0, d2 := 0
        dwEntry := DirectWriteText.FactoryEntry("dwrite.dll","DWriteCreateFactory")
        d2Entry := DirectWriteText.FactoryEntry("d2d1.dll","D2D1CreateFactory")
        DllCall(dwEntry,"Int",0,"Ptr",DirectWriteText.Guid("{B859EE5A-D838-4B5B-A2E8-1ADC7D93DB48}"),"Ptr*",&dw,"HRESULT")
        this.dwrite := dw
        DllCall(d2Entry,"Int",0,"Ptr",DirectWriteText.Guid("{06152247-6F50-465A-9245-118BFD3B6007}"),"Ptr",0,"Ptr*",&d2,"HRESULT")
        this.d2d := d2
        if !this.dwrite || !this.d2d
            throw Error("Native text factory returned a null interface.")
        this.wic := ComObject("{CACAF262-9370-4615-A13B-9F5539DA4C0A}","{EC5EC8A9-C395-4314-9C77-54D7A935FF70}")
    }
    Draw(graphics,value,x,y,w,h,color,pixels,style,center,wrap,topAlign) {
        if this.failed
            return false
        w := Floor(w), h := Floor(h)
        if w<=0 || h<=0 || w*h*4>4194304
            return false
        key := w ":" h ":" color ":" pixels ":" style ":" center ":" wrap ":" topAlign ":" value
        try {
            this.Start()
            if !this.cache.Has(key) {
                if this.cache.Count>=128 || this.cacheBytes+w*h*4>4194304
                    this.ClearCache()
                img := this.Rasterize(value,w,h,color,pixels,style,center,wrap,topAlign)
                this.cache[key] := img, this.cacheBytes += w*h*4
            }
            img := this.cache[key]
            ; Explicit source pixel rectangle: no DPI scaling or interpolation.
            LayeredCanvas.Check(DllCall("Gdiplus\GdipSetInterpolationMode","Ptr",graphics,"Int",5,"Int"))
            try LayeredCanvas.Check(DllCall("Gdiplus\GdipDrawImageRectRectI","Ptr",graphics,"Ptr",img.ptr,
                "Int",Round(x),"Int",Round(y),"Int",w,"Int",h,"Int",0,"Int",0,"Int",w,"Int",h,
                "Int",2,"Ptr",0,"Ptr",0,"Ptr",0,"Int"))
            finally DllCall("Gdiplus\GdipSetInterpolationMode","Ptr",graphics,"Int",7)
            return true
        } catch as err {
            this.failed := true, this.lastError := err.Message
            OutputDebug("DesktopPortals: DirectWrite fallback: " err.Message)
            this.Dispose()
            return false
        }
    }
    Rasterize(value,w,h,color,pixels,style,center,wrap,topAlign) {
        fmt := 0, ellipsis := 0, layout := 0, bitmap := 0, target := 0, brush := 0, img := 0
        drawing := false
        try {
            ; IDWriteFactory::CreateTextFormat. Regular for both polarities.
            ComCall(15,this.dwrite,"WStr","Segoe UI","Ptr",0,"Int",(style&1)?700:400,
                "Int",(style&2)?2:0,"Int",5,"Float",pixels,"WStr",this.Locale(),"Ptr*",&fmt)
            ComCall(3,fmt,"Int",center?2:0) ; text alignment
            ComCall(4,fmt,"Int",topAlign?0:2) ; paragraph alignment
            ComCall(5,fmt,"Int",wrap?0:1) ; wrap / no wrap
            ComCall(20,this.dwrite,"Ptr",fmt,"Ptr*",&ellipsis)
            trimming := Buffer(12,0)
            NumPut("Int",1,trimming) ; character granularity
            ComCall(9,fmt,"Ptr",trimming,"Ptr",ellipsis)
            length := StrLen(value)
            ComCall(18,this.dwrite,"WStr",value,"UInt",length,"Ptr",fmt,"Float",w,"Float",h,"Ptr*",&layout)
            ; DWRITE_TEXT_RANGE passed by value (8 bytes on Win64).
            if style&4
                ComCall(36,layout,"Int",1,"Int64",length<<32)
            if style&8
                ComCall(37,layout,"Int",1,"Int64",length<<32)
            ; IWICImagingFactory::CreateBitmap, 32bppPBGRA, cache on load.
            ComCall(17,this.wic,"UInt",w,"UInt",h,"Ptr",DirectWriteText.Guid("{6FDDC324-4E03-4BFE-B185-3D77768DC910}"),"Int",2,"Ptr*",&bitmap)
            props := Buffer(28,0)
            ; SOFTWARE target, DXGI B8G8R8A8_UNORM, premultiplied alpha, 96 DPI.
            ; Caller already scales layout and font size to physical pixels.
            NumPut("Int",1,"Int",87,"Int",1,"Float",96,"Float",96,"Int",0,"Int",0,props)
            if !bitmap
                throw Error("WIC returned a null bitmap interface.")
            ; ID2D1Factory::CreateWicBitmapRenderTarget (SDK slot 13).
            ComCall(13,this.d2d,"Ptr",bitmap,"Ptr",props,"Ptr*",&target)
            if !target
                throw Error("Direct2D returned a null render target.")
            ComCall(34,target,"Int",2,"Int") ; GRAYSCALE (not ClearType)
            rgba := Buffer(16,0)
            NumPut("Float",((color>>16)&255)/255,"Float",((color>>8)&255)/255,
                "Float",(color&255)/255,"Float",((color>>24)&255)/255,rgba)
            ComCall(8,target,"Ptr",rgba,"Ptr",0,"Ptr*",&brush)
            ComCall(48,target,"Int"), drawing := true
            ComCall(47,target,"Ptr",Buffer(16,0),"Int") ; transparent clear
            ; D2D1_POINT_2F {0,0} passed by value; clip to the layout bounds.
            ComCall(28,target,"Int64",0,"Ptr",layout,"Ptr",brush,"UInt",2,"Int")
            drawing := false
            ComCall(49,target,"Ptr",0,"Ptr",0)
            ; Release the target before reading WIC pixels, so no outstanding
            ; render-target bitmap lock can interfere with CopyPixels.
            ObjRelease(brush), brush := 0
            ObjRelease(target), target := 0
            ; Read the rendered premultiplied pixels directly, no white mask.
            data := Buffer(w*h*4,0)
            ComCall(7,bitmap,"Ptr",0,"UInt",w*4,"UInt",data.Size,"Ptr",data)
            LayeredCanvas.Check(DllCall("Gdiplus\GdipCreateBitmapFromScan0","Int",w,"Int",h,"Int",w*4,"Int",0xE200B,"Ptr",data,"Ptr*",&img,"Int"))
            return {ptr:img,pixels:data}
        } finally {
            if drawing
                try ComCall(49,target,"Ptr",0,"Ptr",0)
            for ptr in [brush,target,bitmap,layout,ellipsis,fmt]
                if ptr
                    ObjRelease(ptr)
        }
    }
    ClearCache() {
        for key,img in this.cache
            LayeredCanvas.FreeImage(img)
        this.cache.Clear(), this.cacheBytes := 0
    }
    Dispose() {
        this.ClearCache()
        this.wic := 0
        if this.d2d
            ObjRelease(this.d2d), this.d2d := 0
        if this.dwrite
            ObjRelease(this.dwrite), this.dwrite := 0
    }
}
