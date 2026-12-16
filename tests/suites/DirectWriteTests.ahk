#Requires AutoHotkey v2.0
#Include ..\..\src\Platform\DirectWriteText.ahk
#Include ..\..\src\Platform\LayeredCanvas.ahk
#Include TestSupport.ahk

Assert(condition,message) {
    if !condition
        throw Error("FAIL: " message)
}
CheckGlyphs(c, rgb, size, style := 0, wrap := false) {
    c.Clear()
    c.Text("Photoshop & Illustrator",8,8,144,42,LayeredCanvas.Color(rgb),13,style,false,wrap,false,size)
    Assert(!c.directText.failed,"DirectWrite must actually run: " c.directText.lastError)
    DllCall("Gdiplus\GdipFlush","Ptr",c.g,"Int",1)
    painted := 0, partial := 0
    Loop c.width*c.height {
        off := (A_Index-1)*4, x := Mod(A_Index-1,c.width), y := (A_Index-1)//c.width
        a := NumGet(c.bits,off+3,"UChar")
        Assert(NumGet(c.bits,off,"UChar")<=a && NumGet(c.bits,off+1,"UChar")<=a && NumGet(c.bits,off+2,"UChar")<=a,"valid premultiplied pixel")
        if a {
            Assert(x>=8 && x<152 && y>=8 && y<50,"text clipped to layout bounds")
            painted++
            if a<255
                partial++
        }
    }
    Assert(painted>0,"visible glyphs")
    Assert(partial>0,"antialiased glyph coverage")
}
LayeredCanvas.Start()
; Exercise factory creation and destruction before the first window uses it.
; All COM objects must be released while their implementation DLLs are loaded.
Loop 3 {
    probe := DirectWriteText()
    try {
        probe.Start()
        for name in ["dwrite.dll","d2d1.dll"] {
            Assert(DirectWriteText.modules.Has(name),"explicit loader reference: " name)
            Assert(DllCall("Kernel32\GetModuleHandleW","WStr",name,"Ptr")=DirectWriteText.modules[name],"resident module: " name)
        }
        probeRaster := probe.Rasterize("Inventor",120,30,0xFF17212D,12,0,false,false,false)
        LayeredCanvas.FreeImage(probeRaster)
    } finally probe.Dispose()
}
c := LayeredCanvas(180,72)
try {
    for px in [12,15,18,24] {
        for rgb in ["17212D","F1F4F8"] {
            CheckGlyphs(c,rgb,px)
            CheckGlyphs(c,rgb,px,4,true)
        }
    }
    before := c.directText.cache.Count
    CheckGlyphs(c,"F1F4F8",24,4,true)
    Assert(c.directText.cache.Count=before,"identical layout reuses cached raster")
    Assert(c.directText.cacheBytes<=4194304,"bounded text cache")
    c.Clear()
    c.Fill(0,0,c.width,c.height,LayeredCanvas.Color("BECCDE",128))
    c.Text("Inventor",8,8,144,42,LayeredCanvas.Color("17212D"),13,0,false,false,false,12)
    DllCall("Gdiplus\GdipFlush","Ptr",c.g,"Int",1)
    Assert(Abs(NumGet(c.bits,(65*c.width+175)*4+3,"UChar")-128)<=1,"unrelated background alpha is preserved")
    ; Force fallback and confirm that the optional native size is ignored by
    ; the original renderer (same pixels as a call with the original size).
    c.directText.failed := true
    c.Clear()
    c.Text("Inventor",8,8,144,42,LayeredCanvas.Color("17212D"),13,0,false,false,false,12)
    DllCall("Gdiplus\GdipFlush","Ptr",c.g,"Int",1)
    expected := Buffer(c.width*c.height*4)
    DllCall("Ntdll\RtlMoveMemory","Ptr",expected,"Ptr",c.bits,"UPtr",expected.Size)
    c.Clear()
    c.Text("Inventor",8,8,144,42,LayeredCanvas.Color("17212D"),13,0,false,false,false)
    DllCall("Gdiplus\GdipFlush","Ptr",c.g,"Int",1)
    Assert(DllCall("Ntdll\RtlCompareMemory","Ptr",expected,"Ptr",c.bits,"UPtr",expected.Size,"UPtr")=expected.Size,"exact fallback")

} finally {
    c.Dispose()
    LayeredCanvas.Stop()
}
DPTestComplete("PASS: DirectWrite alpha, clipping, cache, scaling and fallback.","DesktopPortals tests")
