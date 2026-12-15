; Native GDI+ drawing into a premultiplied BGRA DIB, presented as a layered window.
; All coordinates are physical pixels. Normal surfaces stay fully opaque in the global blend; the drag preview can request a reduced global alpha.
class LayeredCanvas {
    static token := 0
    static module := 0
    static Start() {
        if this.token
            return
        this.module := DllCall("Kernel32\LoadLibraryW","WStr","gdiplus.dll","Ptr")
        if !this.module
            throw OSError()
        input := Buffer(24,0), token := 0
        NumPut("UInt",1,input)
        this.Check(DllCall("Gdiplus\GdiplusStartup","UPtr*",&token,"Ptr",input,"Ptr",0,"Int"))
        this.token := token
    }
    static Check(status) {
        if status != 0
            throw Error("GDI+ error " status)
    }
    __New(width,height) {
        LayeredCanvas.Start()
        this.width := width, this.height := height
        this.dc := 0, this.dib := 0, this.old := 0, this.bitmap := 0, this.g := 0
        this.directText := DirectWriteText()
        this.family := 0, this.lightTextFamily := 0, this.format := 0, this.fonts := Map(), this.brushes := Map()
        try {
            bmi := Buffer(40,0), bits := 0
            NumPut("UInt",40,"Int",width,"Int",-height,"UShort",1,"UShort",32,bmi)
            this.dc := DllCall("Gdi32\CreateCompatibleDC","Ptr",0,"Ptr")
            this.dib := DllCall("Gdi32\CreateDIBSection","Ptr",this.dc,"Ptr",bmi,"UInt",0,"Ptr*",&bits,"Ptr",0,"UInt",0,"Ptr")
            if !this.dc || !this.dib || !bits
                throw Error("Could not allocate drawing surface.")
            this.bits := bits
            this.old := DllCall("Gdi32\SelectObject","Ptr",this.dc,"Ptr",this.dib,"Ptr")
            bmp := 0, graphics := 0, family := 0, fmt := 0
            LayeredCanvas.Check(DllCall("Gdiplus\GdipCreateBitmapFromScan0","Int",width,"Int",height,"Int",width*4,"Int",0xE200B,"Ptr",bits,"Ptr*",&bmp,"Int"))
            this.bitmap := bmp
            LayeredCanvas.Check(DllCall("Gdiplus\GdipGetImageGraphicsContext","Ptr",bmp,"Ptr*",&graphics,"Int"))
            this.g := graphics
            DllCall("Gdiplus\GdipSetSmoothingMode","Ptr",graphics,"Int",4)
            DllCall("Gdiplus\GdipSetInterpolationMode","Ptr",graphics,"Int",7)
            DllCall("Gdiplus\GdipSetPixelOffsetMode","Ptr",graphics,"Int",4)
            DllCall("Gdiplus\GdipSetTextRenderingHint","Ptr",graphics,"Int",3)
            LayeredCanvas.Check(DllCall("Gdiplus\GdipCreateFontFamilyFromName","WStr","Segoe UI","Ptr",0,"Ptr*",&family,"Int"))
            this.family := family
            ; Light glyphs on transparent dark surfaces benefit from a modest
            ; increase in stroke weight. Use an installed native font family,
            ; not outlines, shadows, repeated draws or subpixel ClearType.
            semibold := 0
            if DllCall("Gdiplus\GdipCreateFontFamilyFromName","WStr","Segoe UI Semibold","Ptr",0,"Ptr*",&semibold,"Int")=0
                this.lightTextFamily := semibold
            LayeredCanvas.Check(DllCall("Gdiplus\GdipCreateStringFormat","Int",0x1000,"UShort",0,"Ptr*",&fmt,"Int"))
            this.format := fmt
            DllCall("Gdiplus\GdipSetStringFormatLineAlign","Ptr",fmt,"Int",1)
            DllCall("Gdiplus\GdipSetStringFormatTrimming","Ptr",fmt,"Int",3)
        } catch as err {
            this.Dispose()
            throw err
        }
    }
    static Color(rgb,alpha := 255) {
        return (alpha<<24) | Integer("0x" rgb)
    }
    Brush(color) {
        if !this.brushes.Has(color) {
            brush := 0
            LayeredCanvas.Check(DllCall("Gdiplus\GdipCreateSolidFill","UInt",color,"Ptr*",&brush,"Int"))
            this.brushes[color] := brush
        }
        return this.brushes[color]
    }
    Clear() {
        LayeredCanvas.Check(DllCall("Gdiplus\GdipGraphicsClear","Ptr",this.g,"UInt",0,"Int"))
    }
    Fill(x,y,w,h,color) {
        DllCall("Gdiplus\GdipFillRectangleI","Ptr",this.g,"Ptr",this.Brush(color),"Int",x,"Int",y,"Int",w,"Int",h)
    }
    Surface(settings,palette,snapped := false,join := 0,shade := 0,aaBorder := false,radiusOverride := -1) {
        this.Clear()
        radius := settings.rounded ? Round((settings.HasOwnProp("radius")?settings.radius:10)*A_ScreenDPI/96) : 0
        if radiusOverride>=0 && settings.rounded
            radius := radiusOverride
        w := this.width, h := this.height
        r := Max(0,Min(radius,Floor((Min(w,h)-1)/2)))
        tl := snapped?0:r, tr := snapped?0:r, bl := r, br := r
        if join {
            if join.edge="top" {
                if join.start<r
                    tl := 0
                if join.end>w-r
                    tr := 0
            } else {
                if join.start<r
                    bl := 0
                if join.end>w-r
                    br := 0
            }
        }
        ; Alpha 0 pixels in a layered HWND are click-through. Keep the
        ; interior interactive even at the user-visible 0% setting.
        opacity := Max(1,Round(settings.opacity*255/100))
        ; Only the Composition path moves tint to the common material HWND.
        ; One alpha unit keeps the actual foreground surface interactive.
        color := palette.HasOwnProp("sharedTint") && palette.sharedTint ? 0x01000000 : LayeredCanvas.Color(palette.bg,opacity)
        outline := this.BorderColor(settings,palette)
        shape := 0, pen := 0
        LayeredCanvas.Check(DllCall("Gdiplus\GdipCreatePath","Int",0,"Ptr*",&shape,"Int"))
        try {
            this.Line(shape,tl,0,w-tr,0)
            if tr
                this.Arc(shape,w-2*tr,0,2*tr,2*tr,270)
            this.Line(shape,w,tr,w,h-br)
            if br
                this.Arc(shape,w-2*br,h-2*br,2*br,2*br,0)
            this.Line(shape,w-br,h,bl,h)
            if bl
                this.Arc(shape,0,h-2*bl,2*bl,2*bl,90)
            this.Line(shape,0,h-bl,0,tl)
            if tl
                this.Arc(shape,0,0,2*tl,2*tl,180)
            DllCall("Gdiplus\GdipClosePathFigure","Ptr",shape)
            if shade && shade.HasOwnProp("flush") && shade.flush && shade.x=0 && shade.w=w {
                ; A full-width List row shares the exact outer silhouette.
                ; Paint disjoint horizontal bands using the same antialiased
                ; path, rather than clipping a rectangle to a rounded path.
                ; This preserves fractional edge alpha and leaves row height intact.
                try {
                    DllCall("Gdiplus\GdipSetClipRectI","Ptr",this.g,"Int",0,"Int",shade.y,"Int",w,"Int",shade.h,"Int",4)
                    DllCall("Gdiplus\GdipFillPath","Ptr",this.g,"Ptr",this.Brush(color),"Ptr",shape)
                    DllCall("Gdiplus\GdipSetClipRectI","Ptr",this.g,"Int",0,"Int",shade.y,"Int",w,"Int",shade.h,"Int",0)
                    DllCall("Gdiplus\GdipFillPath","Ptr",this.g,"Ptr",this.Brush(shade.color),"Ptr",shape)
                } finally DllCall("Gdiplus\GdipResetClip","Ptr",this.g)
            } else {
                DllCall("Gdiplus\GdipFillPath","Ptr",this.g,"Ptr",this.Brush(color),"Ptr",shape)
                if shade {
                    ; Clip the active fill to the outer shape, including rounded corners.
                    DllCall("Gdiplus\GdipSetClipPath","Ptr",this.g,"Ptr",shape,"Int",0)
                    try {
                        if shade.HasOwnProp("radius") && shade.radius>0 {
                            if shade.HasOwnProp("overlay") && shade.overlay
                                this.RoundedFill(shade.x,shade.y,shade.w,shade.h,shade.radius,shade.color)
                            else
                                this.RoundedTint(shade.x,shade.y,shade.w,shade.h,shade.radius,shade.color)
                        } else {
                            if shade.HasOwnProp("overlay") && shade.overlay
                                this.Fill(shade.x,shade.y,shade.w,shade.h,shade.color)
                            else
                                this.Tint(shade.x,shade.y,shade.w,shade.h,shade.color)
                        }
                    } finally DllCall("Gdiplus\GdipResetClip","Ptr",this.g)
                }
            }
            if settings.border && aaBorder {
                ; Experiment 02: use a real half-pixel inset centreline rather
                ; than asking GDI+ to align a stroke on the bitmap boundary.
                this.DrawInsetBorder(outline,{tl:tl,tr:tr,bl:bl,br:br},join)
            } else if settings.border {
                ; Draw an inset border, excluding the common edge between windows.
                LayeredCanvas.Check(DllCall("Gdiplus\GdipCreatePen1","UInt",outline,"Float",1,"Int",2,"Ptr*",&pen,"Int"))
                if join && join.end>join.start {
                    clipY := join.edge="top"?0:h-2
                    if join.HasOwnProp("gap") {
                        gap := join.gap
                        DllCall("Gdiplus\GdipSetClipRectI","Ptr",this.g,"Int",join.start,"Int",clipY,"Int",gap.start-join.start,"Int",2,"Int",4)
                        DllCall("Gdiplus\GdipSetClipRectI","Ptr",this.g,"Int",gap.end,"Int",clipY,"Int",join.end-gap.end,"Int",2,"Int",4)
                    } else
                        DllCall("Gdiplus\GdipSetClipRectI","Ptr",this.g,"Int",join.start,"Int",clipY,"Int",join.end-join.start,"Int",2,"Int",4)
                }
                ; Center the stroke just inside the surface. Keep the fill flush.
                DllCall("Gdiplus\GdipSetPenMode","Ptr",pen,"Int",1)
                DllCall("Gdiplus\GdipDrawPath","Ptr",this.g,"Ptr",pen,"Ptr",shape)
                DllCall("Gdiplus\GdipResetClip","Ptr",this.g)
            }
        } finally {
            if pen
                DllCall("Gdiplus\GdipDeletePen","Ptr",pen)
            DllCall("Gdiplus\GdipDeletePath","Ptr",shape)
        }
    }
    ; The centreline is offset by half the 1px stroke width. Keep the
    ; original outer corner centres, reducing each radius by half a pixel.
    ; For a joined edge, walk the remaining perimeter as one open path;
    ; do not erase a strip that can cut the adjacent vertical strokes.
    static InsetBorderSegments(w,h,c,join := 0) {
        l := .5, t := .5, right := w-.5, bottom := h-.5
        tl := Max(0,c.tl-.5), tr := Max(0,c.tr-.5)
        bl := Max(0,c.bl-.5), br := Max(0,c.br-.5)
        parts := [["line",l+tl,t,right-tr,t], ["arc",right-2*tr,t,2*tr,2*tr,270],
            ["line",right,t+tr,right,bottom-br], ["arc",right-2*br,bottom-2*br,2*br,2*br,0],
            ["line",right-br,bottom,l+bl,bottom], ["arc",l,bottom-2*bl,2*bl,2*bl,90],
            ["line",l,bottom-bl,l,t+tl], ["arc",l,t,2*tl,2*tl,180]]
        if !join || join.end<=join.start
            return {parts:parts,closed:true}
        edge := join.edge="top" ? 1 : 5
        line := parts[edge]
        lo := Min(line[2],line[4]), hi := Max(line[2],line[4])
        start := Max(lo,Min(hi,join.start)), finish := Max(lo,Min(hi,join.end))
        if finish<=start
            return {parts:parts,closed:true}
        y := line[3], topEdge := edge=1
        ; A flat pen cap on an open vertical segment ending at y=.5 or
        ; h-.5 leaves the seam pixel only partly covered. If the omitted
        ; horizontal edge reaches a square side, extend that vertical
        ; centreline to the actual bitmap boundary. Partial joins retain
        ; their original horizontal endpoints; no stroke crosses the seam.
        if topEdge {
            if finish=right && !tr
                parts[3][3] := 0
            if start=l && !tl
                parts[7][5] := 0
        } else {
            if start=l && !bl
                parts[7][3] := h
            if finish=right && !br
                parts[3][5] := h
        }
        after := topEdge ? finish : start, before := topEdge ? start : finish
        result := [["line",after,y,line[4],y]]
        Loop 7
            result.Push(parts[Mod(edge-1+A_Index,8)+1])
        result.Push(["line",line[2],y,before,y])
        return {parts:result,closed:false}
    }
    DrawInsetBorder(color,c,join := 0) {
        if this.width<2 || this.height<2
            return
        path := 0, pen := 0
        geometry := LayeredCanvas.InsetBorderSegments(this.width,this.height,c,join)
        LayeredCanvas.Check(DllCall("Gdiplus\GdipCreatePath","Int",0,"Ptr*",&path,"Int"))
        try {
            for seg in geometry.parts {
                if seg[1]="arc" {
                    if seg[4]>0
                        this.Arc(path,seg[2],seg[3],seg[4],seg[5],seg[6])
                } else if seg[2]!=seg[4] || seg[3]!=seg[5]
                    this.Line(path,seg[2],seg[3],seg[4],seg[5])
            }
            if geometry.closed
                LayeredCanvas.Check(DllCall("Gdiplus\GdipClosePathFigure","Ptr",path,"Int"))
            if join && join.HasOwnProp("gap") {
                ; Two disjoint panel seams leave an ordinary border between them.
                LayeredCanvas.Check(DllCall("Gdiplus\GdipStartPathFigure","Ptr",path,"Int"))
                y := join.edge="top" ? .5 : this.height-.5
                this.Line(path,join.gap.start,y,join.gap.end,y)
            }
            LayeredCanvas.Check(DllCall("Gdiplus\GdipCreatePen1","UInt",color,"Float",1,"Int",2,"Ptr*",&pen,"Int"))
            LayeredCanvas.Check(DllCall("Gdiplus\GdipDrawPath","Ptr",this.g,"Ptr",pen,"Ptr",path,"Int"))
        } finally {
            if pen
                DllCall("Gdiplus\GdipDeletePen","Ptr",pen)
            DllCall("Gdiplus\GdipDeletePath","Ptr",path)
        }
    }
    BorderColor(settings,palette) {
        rgb := palette.HasOwnProp("border")?palette.border:(settings.theme="Dark"?"455569":"8B9CAF")
        return LayeredCanvas.Color(rgb)
    }
    Tint(x,y,w,h,color) {
        ; SourceCopy replaces the underlying fill rather than increasing opacity.
        DllCall("Gdiplus\GdipSetCompositingMode","Ptr",this.g,"Int",1)
        try this.Fill(x,y,w,h,color)
        finally DllCall("Gdiplus\GdipSetCompositingMode","Ptr",this.g,"Int",0)
    }
    RoundedTint(x,y,w,h,r,color) {
        ; Replace the base alpha inside the antialiased rounded rectangle.
        ; The caller clips to the outer surface before painting this shape.
        r := Min(r,Max(0,(Min(w,h)-1)//2))
        if r<=0 {
            this.Tint(x,y,w,h,color)
            return
        }
        path := 0
        LayeredCanvas.Check(DllCall("Gdiplus\GdipCreatePath","Int",0,"Ptr*",&path,"Int"))
        try {
            this.Line(path,x+r,y,x+w-r,y)
            this.Arc(path,x+w-2*r,y,2*r,2*r,270)
            this.Line(path,x+w,y+r,x+w,y+h-r)
            this.Arc(path,x+w-2*r,y+h-2*r,2*r,2*r,0)
            this.Line(path,x+w-r,y+h,x+r,y+h)
            this.Arc(path,x,y+h-2*r,2*r,2*r,90)
            this.Line(path,x,y+h-r,x,y+r)
            this.Arc(path,x,y,2*r,2*r,180)
            LayeredCanvas.Check(DllCall("Gdiplus\GdipClosePathFigure","Ptr",path,"Int"))
            DllCall("Gdiplus\GdipSetCompositingMode","Ptr",this.g,"Int",1)
            try LayeredCanvas.Check(DllCall("Gdiplus\GdipFillPath","Ptr",this.g,"Ptr",this.Brush(color),"Ptr",path,"Int"))
            finally DllCall("Gdiplus\GdipSetCompositingMode","Ptr",this.g,"Int",0)
        } finally DllCall("Gdiplus\GdipDeletePath","Ptr",path)
    }
    RoundedFill(x,y,w,h,r,color) {
        ; Normal alpha blend over the existing panel fill.
        ; This avoids a darker halo along antialiased rounded edges.
        r := Min(r,Max(0,(Min(w,h)-1)//2))
        if r<=0 {
            this.Fill(x,y,w,h,color)
            return
        }
        path := 0
        LayeredCanvas.Check(DllCall("Gdiplus\GdipCreatePath","Int",0,"Ptr*",&path,"Int"))
        try {
            this.Line(path,x+r,y,x+w-r,y)
            this.Arc(path,x+w-2*r,y,2*r,2*r,270)
            this.Line(path,x+w,y+r,x+w,y+h-r)
            this.Arc(path,x+w-2*r,y+h-2*r,2*r,2*r,0)
            this.Line(path,x+w-r,y+h,x+r,y+h)
            this.Arc(path,x,y+h-2*r,2*r,2*r,90)
            this.Line(path,x,y+h-r,x,y+r)
            this.Arc(path,x,y,2*r,2*r,180)
            LayeredCanvas.Check(DllCall("Gdiplus\GdipClosePathFigure","Ptr",path,"Int"))
            LayeredCanvas.Check(DllCall("Gdiplus\GdipFillPath","Ptr",this.g,"Ptr",this.Brush(color),"Ptr",path,"Int"))
        } finally DllCall("Gdiplus\GdipDeletePath","Ptr",path)
    }
    Arc(shape,x,y,w,h,start) {
        DllCall("Gdiplus\GdipAddPathArc","Ptr",shape,"Float",x,"Float",y,"Float",w,"Float",h,"Float",start,"Float",90)
    }
    Line(shape,x1,y1,x2,y2) {
        DllCall("Gdiplus\GdipAddPathLine","Ptr",shape,"Float",x1,"Float",y1,"Float",x2,"Float",y2)
    }
    Text(value,x,y,w,h,color,pixels := 13,style := 0,center := true,wrap := false,topAlign := false,nativePixels := 0) {
        if value="" || w<=0 || h<=0
            return
        if this.directText.Draw(this.g,value,x,y,w,h,color,nativePixels?nativePixels:pixels,style,center,wrap,topAlign)
            return
        ; Exact v0.2.34 fallback, including previous sizes and weight.
        ; Use the same grayscale grid-fit antialiasing for both polarities.
        ; Only the family weight changes for bright foregrounds.
        light := LayeredCanvas.IsLightText(color)
        selectedFamily := light && this.lightTextFamily ? this.lightTextFamily : this.family
        key := selectedFamily ":" pixels ":" style
        if !this.fonts.Has(key) {
            font := 0
            status := DllCall("Gdiplus\GdipCreateFont","Ptr",selectedFamily,"Float",pixels,"Int",style,"Int",2,"Ptr*",&font,"Int")
            if status && selectedFamily!=this.family
                status := DllCall("Gdiplus\GdipCreateFont","Ptr",this.family,"Float",pixels,"Int",style,"Int",2,"Ptr*",&font,"Int")
            LayeredCanvas.Check(status)
            this.fonts[key] := font
        }
        rect := Buffer(16)
        NumPut("Float",x,"Float",y,"Float",w,"Float",h,rect)
        DllCall("Gdiplus\GdipSetStringFormatAlign","Ptr",this.format,"Int",center?1:0)
        ; Labels can wrap, other text remains single line. Both use the same
        ; glyph metrics and ellipsis policy whether hovered or not.
        DllCall("Gdiplus\GdipSetStringFormatFlags","Ptr",this.format,"Int",wrap?0x2000:0x1000)
        DllCall("Gdiplus\GdipSetStringFormatLineAlign","Ptr",this.format,"Int",topAlign?0:1)
        DllCall("Gdiplus\GdipDrawString","Ptr",this.g,"WStr",value,"Int",-1,"Ptr",this.fonts[key],"Ptr",rect,"Ptr",this.format,"Ptr",this.Brush(color))
    }
    static IsLightText(color) {
        ; A stable foreground-only classification, independent of panel alpha.
        return 0.2126*((color>>16)&255)+0.7152*((color>>8)&255)+0.0722*(color&255)>=160
    }
    Image(imagePtr,x,y,w,h) {
        if imagePtr
            DllCall("Gdiplus\GdipDrawImageRectI","Ptr",this.g,"Ptr",IsObject(imagePtr)?imagePtr.ptr:imagePtr,"Int",x,"Int",y,"Int",w,"Int",h)
    }
    static FromFile(path) {
        img := 0
        this.Check(DllCall("Gdiplus\GdipCreateBitmapFromFile","WStr",path,"Ptr*",&img,"Int"))
        return img
    }
    static FromIcon(handle) {
        if !handle
            return 0
        ; Draw modern alpha icons at their source size before high-quality resampling.
        ; GDI+ FromHICON alone may discard partial alpha. Legacy icons fall back to it.
        try {
            try {
                native := this.ReadIconPixels(handle)
                if native
                    return native
            }
            img := 0
            if DllCall("Gdiplus\GdipCreateBitmapFromHICON","Ptr",handle,"Ptr*",&img,"Int") != 0
                return 0
            return img
        } finally DllCall("User32\DestroyIcon","Ptr",handle)
    }
    static ReadIconPixels(handle) {
        info := Buffer(32,0)
        if !DllCall("User32\GetIconInfo","Ptr",handle,"Ptr",info,"Int")
            return 0
        mask := NumGet(info,16,"Ptr"), color := NumGet(info,24,"Ptr")
        dc := 0, dib := 0, old := 0, img := 0
        try {
            if !color
                return 0
            bm := Buffer(32,0)
            if !DllCall("Gdi32\GetObjectW","Ptr",color,"Int",bm.Size,"Ptr",bm,"Int")
                return 0
            w := NumGet(bm,4,"Int"), h := Abs(NumGet(bm,8,"Int"))
            if w<=0 || h<=0 || w>1024 || h>1024
                return 0
            bmi := Buffer(40,0), bits := 0
            NumPut("UInt",40,"Int",w,"Int",-h,"UShort",1,"UShort",32,bmi)
            dc := DllCall("Gdi32\CreateCompatibleDC","Ptr",0,"Ptr")
            if !dc
                return 0
            dib := DllCall("Gdi32\CreateDIBSection","Ptr",dc,"Ptr",bmi,"UInt",0,"Ptr*",&bits,"Ptr",0,"UInt",0,"Ptr")
            if !dib || !bits
                return 0
            old := DllCall("Gdi32\SelectObject","Ptr",dc,"Ptr",dib,"Ptr")
            data := Buffer(w*h*4,0)
            DllCall("Ntdll\RtlMoveMemory","Ptr",bits,"Ptr",data,"UPtr",data.Size)
            if !DllCall("User32\DrawIconEx","Ptr",dc,"Int",0,"Int",0,"Ptr",handle,"Int",w,"Int",h,"UInt",0,"Ptr",0,"UInt",3,"Int")
                return 0
            DllCall("Gdi32\GdiFlush")
            DllCall("Ntdll\RtlMoveMemory","Ptr",data,"Ptr",bits,"UPtr",data.Size)
            hasAlpha := false
            Loop w*h {
                if NumGet(data,(A_Index-1)*4+3,"UChar") {
                    hasAlpha := true
                    break
                }
            }
            if !hasAlpha
                return 0
            if DllCall("Gdiplus\GdipCreateBitmapFromScan0","Int",w,"Int",h,"Int",w*4,"Int",0xE200B,"Ptr",data,"Ptr*",&img,"Int") != 0
                return 0
            ; Retain the backing buffer for the entire image lifetime.
            return {ptr:img,pixels:data}
        } finally {
            if old && dc
                DllCall("Gdi32\SelectObject","Ptr",dc,"Ptr",old)
            if dib
                DllCall("Gdi32\DeleteObject","Ptr",dib)
            if dc
                DllCall("Gdi32\DeleteDC","Ptr",dc)
            if color
                DllCall("Gdi32\DeleteObject","Ptr",color)
            if mask
                DllCall("Gdi32\DeleteObject","Ptr",mask)
        }
    }
    static FreeImage(img) {
        if img
            DllCall("Gdiplus\GdipDisposeImage","Ptr",IsObject(img)?img.ptr:img)
    }
    static Stop() {
        if this.token {
            DllCall("Gdiplus\GdiplusShutdown","UPtr",this.token)
            this.token := 0
        }
        if this.module {
            DllCall("Kernel32\FreeLibrary","Ptr",this.module)
            this.module := 0
        }
    }
    Present(hwnd,x,y,visibleHeight := 0,sourceY := 0,alpha := 255) {
        DllCall("Gdiplus\GdipFlush","Ptr",this.g,"Int",1)
        ; POINT and SIZE are signed 32-bit pairs. BLENDFUNCTION: AC_SRC_OVER, global alpha, AC_SRC_ALPHA.
        pos := Buffer(8), size := Buffer(8), origin := Buffer(8,0), blend := Buffer(4,0)
        visibleHeight := visibleHeight ? Max(1,Min(this.height,visibleHeight)) : this.height
        sourceY := Max(0,Min(this.height-visibleHeight,sourceY))
        NumPut("Int",x,"Int",y,pos), NumPut("Int",this.width,"Int",visibleHeight,size)
        NumPut("Int",0,"Int",sourceY,origin)
        NumPut("UChar",Max(0,Min(255,alpha)),blend,2), NumPut("UChar",1,blend,3)
        if !DllCall("User32\UpdateLayeredWindow","Ptr",hwnd,"Ptr",0,"Ptr",pos,"Ptr",size,"Ptr",this.dc,"Ptr",origin,"UInt",0,"Ptr",blend,"UInt",2,"Int")
            throw OSError()
    }
    Dispose() {
        this.directText.Dispose()
        for key,font in this.fonts
            DllCall("Gdiplus\GdipDeleteFont","Ptr",font)
        this.fonts.Clear()
        for color,brush in this.brushes
            DllCall("Gdiplus\GdipDeleteBrush","Ptr",brush)
        this.brushes.Clear()
        if this.format
            DllCall("Gdiplus\GdipDeleteStringFormat","Ptr",this.format), this.format := 0
        if this.lightTextFamily
            DllCall("Gdiplus\GdipDeleteFontFamily","Ptr",this.lightTextFamily), this.lightTextFamily := 0
        if this.family
            DllCall("Gdiplus\GdipDeleteFontFamily","Ptr",this.family), this.family := 0
        if this.g
            DllCall("Gdiplus\GdipDeleteGraphics","Ptr",this.g), this.g := 0
        if this.bitmap
            LayeredCanvas.FreeImage(this.bitmap), this.bitmap := 0
        if this.old && this.dc
            DllCall("Gdi32\SelectObject","Ptr",this.dc,"Ptr",this.old), this.old := 0
        if this.dib
            DllCall("Gdi32\DeleteObject","Ptr",this.dib), this.dib := 0
        if this.dc
            DllCall("Gdi32\DeleteDC","Ptr",this.dc), this.dc := 0
    }
}
