; Experimental shadow-free Composition backend. One material HWND per toolbar;
; cached portals borrow it, while their existing layered foregrounds own input.
; WinRT ABI calls are taken from the Windows-tested CompositionLab PoC1b/Final.
AcrylicLegacyRequested(args := 0) {
    if !IsObject(args)
        args := A_Args
    for arg in args
        if arg="--acrylic-dwm" || arg="--acrylic-accent" || arg="--acrylic-no-join" || arg="--acrylic-overlap" || arg="--acrylic-legacy-init"
            return true
    return false
}
class CompositionRuntime {
    ; A dispatcher queue belongs to the thread, not to an individual toolbar.
    ; Keep it and the compositor for the process lifetime, as in the lab.
    static instance := 0
    static unavailable := ""
    static Get() {
        if this.unavailable!=""
            throw Error(this.unavailable)
        if !this.instance {
            try this.instance := CompositionRuntime()
            catch as err {
                this.unavailable := err.Message
                throw err
            }
        }
        return this.instance
    }
    __New() {
        this.refs := [], this.initialized := false
        try {
            this.Check(DllCall("Combase\RoInitialize","UInt",0,"Int"))
            this.initialized := true
            options := Buffer(12,0), NumPut("UInt",12,"Int",2,"Int",0,options)
            queue := 0
            this.Check(DllCall("CoreMessaging\CreateDispatcherQueueController","Ptr",options,"Ptr*",&queue,"Int"))
            this.Keep(queue)
            hstr := 0, raw := 0, cls := "Windows.UI.Composition.Compositor"
            this.Check(DllCall("Combase\WindowsCreateString","WStr",cls,"UInt",StrLen(cls),"Ptr*",&hstr,"Int"))
            try this.Check(DllCall("Combase\RoActivateInstance","Ptr",hstr,"Ptr*",&raw,"Int"))
            finally DllCall("Combase\WindowsDeleteString","Ptr",hstr,"Int")
            raw := this.Keep(raw)
            this.comp := this.Keep(this.QI(raw,"{B403CA50-7F8C-4E83-985F-CC45060036D8}"))
            this.comp3 := this.Keep(this.QI(raw,"{C9DD8EF0-6EB1-4E3C-A658-675D9C64D4AB}"))
            this.interop := this.Keep(this.QI(raw,"{29E691FA-4567-4DCA-B319-D0F207EB6807}"))
            ; Queue is retained until process exit, even across Settings rebuilds.
        } catch as err {
            while this.refs.Length
                try ObjRelease(this.refs.Pop())
            if this.initialized
                DllCall("Combase\RoUninitialize")
            throw err
        }
    }
    Keep(p) {
        if !p
            throw Error("Composition returned a null interface")
        this.refs.Push(p)
        return p
    }
    Check(hr) {
        if hr<0
            throw Error("Composition HRESULT " Format("0x{:08X}",hr&0xFFFFFFFF))
    }
    QI(p,iid) {
        b := Buffer(16,0), q := 0
        this.Check(DllCall("Ole32\CLSIDFromString","WStr",iid,"Ptr",b,"Int"))
        ComCall(0,p,"Ptr",b,"Ptr*",&q)
        if !q
            throw Error("Null Composition interface " iid)
        return q
    }
    static V2(x,y) {
        b := Buffer(8,0), NumPut("Float",x,"Float",y,b)
        return NumGet(b,0,"Int64")
    }
    static V3(x,y,z) {
        b := Buffer(12,0), NumPut("Float",x,"Float",y,"Float",z,b)
        return b
    }
}
class CompositionBackdrop {
    ; Absolute path in both the AHK and compiled portable distributions.
    ; Tests launched from tests/ explicitly point to the repository asset.
    static helperPath := A_ScriptDir "\assets\native\GaussianEffect.dll"
    static unionHelperPath := A_ScriptDir "\assets\native\UnionGeometry.dll"
    ; Diagnostic-only: a shared timeline for the application and material.
    static DiagnosticEnabled() {
        static enabled := -1
        if enabled=-1 {
            enabled := false
            for arg in A_Args
                if arg="--acrylic-diagnostic"
                    enabled := true
        }
        return enabled
    }
    static Diagnostic(msg) {
        if !this.DiagnosticEnabled()
            return
        try FileAppend(FormatTime(,"yyyy-MM-dd HH:mm:ss") " tick=" A_TickCount " pid=" DllCall("Kernel32\GetCurrentProcessId","UInt") " " msg "`n", A_Temp "\DesktopPortals-acrylic-diagnostic.log","UTF-8")
    }
    static GaussianRequestedByArgs(args := 0) {
        if !IsObject(args)
            args := A_Args
        for arg in args
            if arg="--composition-host-backdrop"
                return false
        return !AcrylicLegacyRequested(args)
    }
    static Create(settings,front,toolbarBackdrop := 0,isPanel := false) {
        if AcrylicLegacyRequested()
            return AcrylicBackdrop.Create(settings,front)
        if isPanel
            return (toolbarBackdrop is CompositionBackdrop) ? CompositionPanelBackdrop(toolbarBackdrop,front) : 0
        ; Reuse the legacy factory's preference/accessibility checks. Its
        ; constructor does not allocate any HWND or apply any material.
        if !AcrylicBackdrop.Create(settings,front)
            return 0
        return CompositionBackdrop(settings,front)
    }
    static UsesSharedTint(backdrop) {
        return IsObject(backdrop) && (backdrop is CompositionBackdrop || backdrop is CompositionPanelBackdrop) && !backdrop.failed
    }
    static WantsAA(backdrop) {
        if backdrop is CompositionPanelBackdrop
            backdrop := backdrop.owner
        return (backdrop is CompositionBackdrop) && backdrop.aaRequested && !backdrop.failed
    }
    static AARequestedByArgs(args := 0) {
        if !IsObject(args)
            args := A_Args
        ; Default on for Composition only. Recovery wins over the old opt-in flag.
        for arg in args
            if arg="--no-composition-aa"
                return false
        return true
    }
    __New(settings,front) {
        this.settings := settings, this.foreground := front
        this.failed := false, this.disposed := false, this.gui := 0, this.hwnd := 0
        this.target := 0, this.refs := [], this.bar := 0, this.panels := Map()
        this.regionKey := "", this.visible := false
        this.lastError := "", this.backend := "Composition"
        this.materialSource := "", this.blurSigma := -1
        this.traceEnabled := CompositionBackdrop.DiagnosticEnabled()
        this.diagnosticState := ""
        this.aaRequested := CompositionBackdrop.AARequestedByArgs(), this.aaEnabled := false, this.aaActive := false
        this.aaGroups := [], this.aaLastMode := ""
        this.unionAA := false, this.rootVisual := 0, this.clipAttached := false
        this.currentPath := 0, this.currentSource := 0, this.aaFrames := 0
        for arg in A_Args {
            if arg="--composition-trace"
                this.traceEnabled := true
        }
        ; Fixed physical monitor envelope: no resize or reposition when a
        ; portal is switched or closed. Actual HWND region is only the union.
        monitor := settings.ActiveMonitor()
        MonitorGet(monitor,&l,&t,&r,&b)
        this.envelope := {x:l,y:t,w:r-l,h:b-t}
    }
    Keep(p) {
        if !p
            throw Error("Null Composition interface")
        this.refs.Push(p)
        return p
    }
    QI(p,iid) => this.Keep(this.runtime.QI(p,iid))
    Out(p,slot,args*) {
        out := 0, args.Push("Ptr*",&out)
        ComCall(slot,p,args*)
        return this.Keep(out)
    }
    Init() {
        this.runtime := CompositionRuntime.Get(), e := this.envelope
        ; Enabled, no activation, no redirection bitmap. Do NOT disable this
        ; window or rely on WS_EX_TRANSPARENT/HTTRANSPARENT for other processes.
        this.gui := Gui("-Caption -Border +ToolWindow +E0x08200000 -DPIScale","DesktopPortals — Composition backdrop")
        this.hwnd := this.gui.Hwnd
        ; Prevent Shell fullscreen classification of the monitor-sized backdrop.
        ; Set the property before any Show, even the initial hidden sizing.
        marked := DllCall("User32\SetPropW","Ptr",this.hwnd,"WStr","NonRudeHWND","Ptr",1,"Int")
        markError := A_LastError
        markValue := DllCall("User32\GetPropW","Ptr",this.hwnd,"WStr","NonRudeHWND","Ptr")
        this.Trace("NonRudeHWND: set=" marked " value=" markValue " error=" (marked?0:markError))
        this.gui.Show(Format("Hide x{} y{} w{} h{}",e.x,e.y,e.w,e.h))
        ; Explicit outer geometry, independent of AHK's client-area sizing.
        if !DllCall("User32\SetWindowPos","Ptr",this.hwnd,"Ptr",0,"Int",e.x,"Int",e.y,"Int",e.w,"Int",e.h,"UInt",0x214,"Int")
            throw OSError()
        bounds := AcrylicBackdrop.WindowBounds(this.hwnd)
        if !bounds || bounds.x!=e.x || bounds.y!=e.y || bounds.w!=e.w || bounds.h!=e.h
            throw Error("Composition HWND bounds do not match monitor envelope")
        DesktopLayer.backdrops[this.hwnd] := true
        this.runtime.Check(AcrylicBackdrop.Attribute(this.hwnd,17,1))
        this.runtime.Check(AcrylicBackdrop.Attribute(this.hwnd,2,1)) ; no NC rendering/shadow
        this.runtime.Check(AcrylicBackdrop.Attribute(this.hwnd,33,1)) ; no DWM corners
        this.runtime.Check(AcrylicBackdrop.Attribute(this.hwnd,34,0xFFFFFFFE)) ; no DWM border
        AcrylicBackdrop.Attribute(this.hwnd,3,1)
        rawTarget := this.Out(this.runtime.interop,3,"Ptr",this.hwnd,"Int",1)
        this.target := this.QI(rawTarget,"{A1BEA8BA-D726-4663-8129-6B5E7927FFA6}")
        root := this.Out(this.runtime.comp,9)
        rootVisual := this.QI(root,"{117E202D-A859-4C89-873B-C2AA566788E3}")
        ComCall(36,rootVisual,"Int64",CompositionRuntime.V2(e.w,e.h))
        ComCall(7,this.target,"Ptr",rootVisual)
        container := this.QI(root,"{02F6BC74-ED20-4773-AFE6-D49B4A93DB32}")
        this.children := this.Out(container,6)
        this.brush := this.CreateBackdropMaterial()
        ; One host sprite and one continuous tint sprite, both clipped by the
        ; exact same union HRGN. The foregrounds supply input/text/icons,
        ; not the visible material tint. This matches the lab's separation.
        this.baseHostVisual := this.AddMaterialSprite(this.brush)
        rgb := Integer("0x" this.settings.Palette().bg)
        ; Windows.UI.Color ABI: A,R,G,B in memory (lab-validated slot 8).
        color := 255 | (((rgb>>16)&255)<<8) | (((rgb>>8)&255)<<16) | ((rgb&255)<<24)
        rawTint := this.Out(this.runtime.comp,8,"UInt",color)
        tintBrush := this.QI(rawTint,"{AB0D7608-30C0-40E9-B568-B60A6BD1FB46}")
        tintVisual := this.AddMaterialSprite(tintBrush)
        effective := ContrastPolicy.MaterialOpacity(this.settings.theme,this.settings.opacity,ContrastPolicy.TintProfile(),this.settings.acrylicTint)
        ComCall(23,tintVisual,"Float",effective/100.0)
        this.baseTintVisual := tintVisual
        if this.aaRequested {
            try {
                if this.materialSource="BackdropBrush" {
                    this.unionAA := true
                    this.InitUnionAA(rootVisual)
                } else {
                    this.InitAA(tintBrush,effective/100.0)
                    this.Trace("AA initialized: shared HWND, paired corner clips (HostBackdrop)")
                }
                this.aaEnabled := true
            } catch as err {
                this.aaEnabled := false
                this.RestoreBaseVisuals()
                this.Trace("AA unavailable; using pixel-centre HRGN: " err.Message " line=" err.Line)
            }
        }
        this.Trace("initialized " e.w "x" e.h " shadow=off requested=" this.settings.opacity " effectiveTint=" Round(effective,2) " rgb=" Format("{:06X}",rgb))
    }
    CreateBackdropMaterial() {
        if CompositionBackdrop.GaussianRequestedByArgs() {
            checkpoint := this.refs.Length
            try {
                sigma := SettingsStore.NormalizeBlur(this.settings.acrylicBlur)
                comp2 := this.QI(this.runtime.comp,"{735081DC-5E24-45DA-A38F-E32CC349A9A0}")
                raw := this.Out(comp2,8)
                backdrop := this.QI(raw,"{AB0D7608-30C0-40E9-B568-B60A6BD1FB46}")
                brush := sigma ? this.BlurBrush(backdrop,sigma) : backdrop
                this.materialSource := "BackdropBrush", this.blurSigma := sigma
                this.Trace("material source=BackdropBrush sigma=" sigma)
                return brush
            } catch as err {
                while this.refs.Length>checkpoint
                    try ObjRelease(this.refs.Pop())
                this.Trace("Gaussian initialization failed; using HostBackdrop: " err.Message " line=" err.Line)
            }
        }
        raw := this.Out(this.runtime.comp3,6)
        brush := this.QI(raw,"{AB0D7608-30C0-40E9-B568-B60A6BD1FB46}")
        this.materialSource := "HostBackdrop", this.blurSigma := -1
        this.Trace("material source=HostBackdrop")
        return brush
    }
    MakeString(value) {
        h := 0
        this.runtime.Check(DllCall("Combase\WindowsCreateString","WStr",value,"UInt",StrLen(value),"Ptr*",&h,"Int"))
        return h
    }
    Factory(className,iid) {
        h := this.MakeString(className), b := Buffer(16,0), p := 0
        try {
            this.runtime.Check(DllCall("Ole32\CLSIDFromString","WStr",iid,"Ptr",b,"Int"))
            this.runtime.Check(DllCall("Combase\RoGetActivationFactory","Ptr",h,"Ptr",b,"Ptr*",&p,"Int"))
            return this.Keep(p)
        } finally DllCall("Combase\WindowsDeleteString","Ptr",h,"Int")
    }
    BlurBrush(backdrop,sigma) {
        ; Keep the native descriptor DLL loaded for the entire process.
        ; COM may retain the descriptor after CreateEffectFactory returns.
        static module := 0, create := 0, allocator := 0
        if !module {
            module := DllCall("Kernel32\LoadLibraryExW","WStr",CompositionBackdrop.helperPath,"Ptr",0,"UInt",0x1100,"Ptr")
            if !module
                throw OSError()
        }
        if !create
            create := DllCall("Kernel32\GetProcAddress","Ptr",module,"AStr","CreateGaussianEffect","Ptr")
        if !allocator {
            ole := DllCall("Kernel32\GetModuleHandleW","WStr","ole32.dll","Ptr")
            allocator := DllCall("Kernel32\GetProcAddress","Ptr",ole,"AStr","CoTaskMemAlloc","Ptr")
        }
        if !create || !allocator
            throw Error("Missing native Gaussian effect export or allocator")
        this.Trace("blur: activating source and property factories")
        sf := this.Factory("Windows.UI.Composition.CompositionEffectSourceParameter","{B3D9F276-ABA3-4724-ACF3-D0397464DB1C}")
        pf := this.Factory("Windows.Foundation.PropertyValue","{629BDBC8-D932-4FF4-96B9-8D96C5C1E858}")
        h := this.MakeString("source")
        try {
            param := this.Out(sf,6,"Ptr",h)
            input := this.QI(param,"{2D8F9DDC-4339-4EB9-9216-F9DEB75658A2}")
            pvIid := "{4BD682DD-7554-40E9-9A9B-82654EDE7E62}"
            deviation := this.QI(this.Out(pf,14,"Float",sigma),pvIid)
            optimization := this.QI(this.Out(pf,11,"UInt",1),pvIid) ; balanced
            border := this.QI(this.Out(pf,11,"UInt",1),pvIid) ; hard
            desc := 0
            this.runtime.Check(DllCall(create,"Ptr",input,"Ptr",deviation,"Ptr",optimization,"Ptr",border,"Ptr",allocator,"Ptr*",&desc,"Int"))
            desc := this.Keep(desc)
            this.Trace("blur: CreateEffectFactory sigma=" sigma " hardBorder=1 optimization=balanced")
            factory := this.Out(this.runtime.comp,11,"Ptr",desc)
            ; ICompositionEffectFactory::LoadStatus / ExtendedError.
            status := 0, ext := 0
            ComCall(8,factory,"Int*",&status)
            ComCall(7,factory,"Int*",&ext)
            this.Trace("blur: factory status=" status " extended=" Format("0x{:08X}",ext&0xFFFFFFFF))
            this.runtime.Check(ext)
            ; Pending (2) is normal during asynchronous shader compilation.
            if status!=0 && status!=2
                throw Error("Gaussian effect factory status " status)
            effectBrush := this.Out(factory,6)
            eb := this.QI(effectBrush,"{BF7F795E-83CC-44BF-A447-3E3C071789EC}")
            ComCall(7,eb,"Ptr",h,"Ptr",backdrop)
            this.Trace("blur: source bound")
            return this.QI(effectBrush,"{AB0D7608-30C0-40E9-B568-B60A6BD1FB46}")
        } finally DllCall("Combase\WindowsDeleteString","Ptr",h,"Int")
    }
    AddMaterialSprite(brush,parentChildren := 0) {
        e := this.envelope
        sprite := this.Out(this.runtime.comp,22)
        visual := this.QI(sprite,"{117E202D-A859-4C89-873B-C2AA566788E3}")
        brushSlot := this.QI(sprite,"{08E05581-1AD1-4F97-9757-402D76E4233B}")
        ComCall(7,brushSlot,"Ptr",brush)
        ComCall(36,visual,"Int64",CompositionRuntime.V2(e.w,e.h))
        ComCall(9,parentChildren?parentChildren:this.children,"Ptr",visual)
        return visual
    }
    InitUnionAA(rootVisual) {
        ; One clip on the common ancestor. Preserve the two G sprites.
        static module := 0
        if !module {
            module := DllCall("Kernel32\LoadLibraryExW","WStr",CompositionBackdrop.unionHelperPath,"Ptr",0,"UInt",0x1100,"Ptr")
            if !module
                throw OSError()
        }
        this.createUnion := DllCall("Kernel32\GetProcAddress","Ptr",module,"AStr","CreatePiecesGeometry","Ptr")
        ole := DllCall("Kernel32\GetModuleHandleW","WStr","ole32.dll","Ptr")
        this.alloc := DllCall("Kernel32\GetProcAddress","Ptr",ole,"AStr","CoTaskMemAlloc","Ptr")
        this.free := DllCall("Kernel32\GetProcAddress","Ptr",ole,"AStr","CoTaskMemFree","Ptr")
        if !this.createUnion || !this.alloc || !this.free
            throw Error("Missing union geometry export or allocator")
        iid := Buffer(16,0), factory := 0
        this.runtime.Check(DllCall("Ole32\CLSIDFromString","WStr","{06152247-6F50-465A-9245-118BFD3B6007}","Ptr",iid,"Int"))
        ; DllCall can unload a DLL it loaded temporarily. A factory and its
        ; geometries retain native vtables, so own a loader reference until
        ; process exit, just as for the two helper DLLs. Never FreeLibrary here.
        static d2dModule := 0, createFactory := 0
        before := DllCall("Kernel32\GetModuleHandleW","WStr","d2d1.dll","Ptr")
        if !d2dModule {
            ; LOAD_LIBRARY_SEARCH_SYSTEM32; do not search the application directory.
            d2dModule := DllCall("Kernel32\LoadLibraryExW","WStr","d2d1.dll","Ptr",0,"UInt",0x800,"Ptr")
            if !d2dModule
                throw OSError()
        }
        if !createFactory
            createFactory := DllCall("Kernel32\GetProcAddress","Ptr",d2dModule,"AStr","D2D1CreateFactory","Ptr")
        if !createFactory
            throw OSError()
        this.Trace("AA union D2D module before=" Format("0x{:X}",before) " retained=" Format("0x{:X}",d2dModule) " export=" Format("0x{:X}",createFactory))
        ; MULTI_THREADED factory: the immutable native source may be called by COM.
        this.runtime.Check(DllCall(createFactory,"UInt",1,"Ptr",iid,"Ptr",0,"Ptr*",&factory,"Int"))
        this.d2dFactory := this.Keep(factory)
        after := DllCall("Kernel32\GetModuleHandleW","WStr","d2d1.dll","Ptr")
        this.Trace("AA union D2D factory=" Format("0x{:X}",factory) " module after=" Format("0x{:X}",after))
        if after!=d2dModule
            throw Error("D2D module lifetime check failed")
        ; Real Windows preflight: call the factory without the helper or WinRT
        ; geometry bridge. This separates a bad native factory from bridge errors.
        probe := 0
        this.Trace("AA union D2D factory preflight CreatePathGeometry")
        ComCall(10,factory,"Ptr*",&probe)
        if !probe
            throw Error("D2D factory returned null path")
        this.Trace("AA union D2D factory preflight release path")
        ObjRelease(probe)
        this.Trace("AA union D2D factory preflight PASS")
        this.pathFactory := this.Factory("Windows.UI.Composition.CompositionPath","{9C1E8C6A-0F33-4751-9437-EB3FB9D3AB07}")
        c5 := this.QI(this.runtime.comp,"{48EA31AD-7FCD-4076-A79C-90CC4B852C9B}")
        c6 := this.QI(this.runtime.comp,"{7A38B2BD-CEC8-4EEB-830F-D8D07AEDEBC3}")
        rawGeo := this.Out(c5,16)
        this.pathGeo := this.QI(rawGeo,"{0B6A417E-2C77-4C23-AF5E-6304C147BB61}")
        baseGeo := this.QI(rawGeo,"{E985217C-6A17-4207-ABD8-5FD3DD612A9D}")
        rawClip := this.Out(c6,7,"Ptr",baseGeo)
        this.unionClip := this.QI(rawClip,"{1CCD2A52-CFC7-4ACE-9983-146BB8EB6A3C}")
        this.rootVisual := rootVisual
        ComCall(11,rootVisual,"Int",1) ; Soft
        this.clipAttached := false
        this.Trace("AA union initialized: one root geometric clip, one material sprite, one tint sprite")
    }
    ; One clip on the root, never one Gaussian sprite per piece. Native
    ; source owns a prebuilt Direct2D union of the exact visible crops.
    static UnionParameters(e,pieces) {
        count := 0
        for p in pieces
            if p
                count++
        if count<1 || count>3
            throw Error("Invalid AA union piece count")
        params := Buffer(40*count,0), offset := 0
        for p in pieces {
            if !p
                continue
            c := p.c
            NumPut("Float",p.x-e.x,"Float",p.y-e.y,"Float",p.w,"Float",p.h,
                "Float",p.n,"Float",p.sourceY,"Float",c.tl,"Float",c.tr,"Float",c.bl,"Float",c.br,params,offset)
            offset += 40
        }
        return {buffer:params,count:count}
    }
    UpdateUnionAA(pieces) {
        args := CompositionBackdrop.UnionParameters(this.envelope,pieces)
        source := 0, path := 0, stage := "build native geometry"
        try {
            this.runtime.Check(DllCall(this.createUnion,"Ptr",this.d2dFactory,"Ptr",args.buffer,"UInt",args.count,
                "Ptr",this.alloc,"Ptr",this.free,"Ptr*",&source,"Int"))
            if !source
                throw Error("Null native geometry source")
            stage := "CompositionPath.Create"
            ComCall(6,this.pathFactory,"Ptr",source,"Ptr*",&path)
            if !path
                throw Error("Null CompositionPath")
            stage := "CompositionPathGeometry.Path"
            ComCall(7,this.pathGeo,"Ptr",path)
            oldPath := this.currentPath, oldSource := this.currentSource
            this.currentPath := path, this.currentSource := source
            path := 0, source := 0
            if oldPath
                ObjRelease(oldPath)
            if oldSource
                ObjRelease(oldSource)
            if !this.clipAttached {
                stage := "root Visual.Clip"
                ComCall(15,this.rootVisual,"Ptr",this.unionClip)
                this.clipAttached := true
            }
            this.aaFrames++
            this.aaActive := true
        } catch as err {
            this.Trace("AA union error stage=" stage " " err.Message " line=" err.Line " extra=" err.Extra)
            throw err
        } finally {
            if path
                ObjRelease(path)
            if source
                ObjRelease(source)
        }
    }
    ; Use the same WinRT interfaces as Corner AA 01-r1b.
    ; Each piece has an integer crop and independent rounded corners. All
    ; sprites share the single HWND, host brush, tint and monitor coordinates.
    ; The original sprites remain available for immediate baseline fallback.
    InitAA(tintBrush,opacity) {
        c5 := this.QI(this.runtime.comp,"{48EA31AD-7FCD-4076-A79C-90CC4B852C9B}")
        c6 := this.QI(this.runtime.comp,"{7A38B2BD-CEC8-4EEB-830F-D8D07AEDEBC3}")
        Loop 3 {
            parent := this.AddAAContainer(this.children,true)
            group := {visual:parent.visual,clips:[]}
            this.aaGroups.Push(group)
            ; One crop clip, then up to four independent corner clips. The
            ; nodes and their geometries are reused, never allocated per frame.
            Loop 5 {
                if A_Index>1
                    parent := this.AddAAContainer(parent.children,false)
                rawGeo := this.Out(c5,20)
                geo := this.QI(rawGeo,"{8770C822-1D50-4B8B-B013-7C9A0E46935F}")
                baseGeo := this.QI(rawGeo,"{E985217C-6A17-4207-ABD8-5FD3DD612A9D}")
                rawClip := this.Out(c6,7,"Ptr",baseGeo)
                clip := this.QI(rawClip,"{1CCD2A52-CFC7-4ACE-9983-146BB8EB6A3C}")
                ComCall(11,parent.visual,"Int",1) ; Soft
                group.clips.Push({visual:parent.visual,geo:geo,clip:clip,key:""})
            }
            this.AddMaterialSprite(this.brush,parent.children)
            tint := this.AddMaterialSprite(tintBrush,parent.children)
            ComCall(23,tint,"Float",opacity)
        }
    }
    AddAAContainer(parentChildren,hidden) {
        e := this.envelope
        raw := this.Out(this.runtime.comp,9)
        visual := this.QI(raw,"{117E202D-A859-4C89-873B-C2AA566788E3}")
        ComCall(36,visual,"Int64",CompositionRuntime.V2(e.w,e.h))
        if hidden
            ComCall(19,visual,"UChar",0)
        container := this.QI(raw,"{02F6BC74-ED20-4773-AFE6-D49B4A93DB32}")
        children := this.Out(container,6)
        ComCall(9,parentChildren,"Ptr",visual)
        return {visual:visual,children:children}
    }
    static AAClipRects(e,p) {
        x := p.x-e.x, y := p.y-e.y-p.sourceY, w := p.w, h := p.h, c := p.c
        ; Use one native rounded rectangle whenever all four corners match.
        ; For equal top or bottom pairs use one clip per pair, not two
        ; nested corner clips. This avoids asymmetric repeated soft clipping.
        crop := {x:x,y:y+p.sourceY,w:w,h:p.n,r:0}
        if c.tl=c.tr && c.tl=c.bl && c.tl=c.br {
            full := {x:x,y:y,w:w,h:h,r:c.tl}
            return p.n=h ? [full] : (c.tl ? [crop,full] : [crop])
        }
        rects := [crop]
        if c.tl && c.tl=c.tr
            rects.Push({x:x,y:y,w:w,h:h+c.tl,r:c.tl})
        else {
            if c.tl
                rects.Push({x:x,y:y,w:w+c.tl,h:h+c.tl,r:c.tl})
            if c.tr
                rects.Push({x:x-c.tr,y:y,w:w+c.tr,h:h+c.tr,r:c.tr})
        }
        if c.bl && c.bl=c.br
            rects.Push({x:x,y:y-c.bl,w:w,h:h+c.bl,r:c.bl})
        else {
            if c.bl
                rects.Push({x:x,y:y-c.bl,w:w+c.bl,h:h+c.bl,r:c.bl})
            if c.br
                rects.Push({x:x-c.br,y:y-c.br,w:w+c.br,h:h+c.br,r:c.br})
        }
        return rects
    }
    ApplyAAClip(node,rect,enabled := true) {
        key := enabled ? rect.x ":" rect.y ":" rect.w ":" rect.h ":" rect.r : "off"
        if node.key=key
            return
        if enabled {
            ComCall(7,node.geo,"Int64",CompositionRuntime.V2(rect.r,rect.r))
            ComCall(9,node.geo,"Int64",CompositionRuntime.V2(rect.x,rect.y))
            ComCall(11,node.geo,"Int64",CompositionRuntime.V2(rect.w,rect.h))
            ComCall(15,node.visual,"Ptr",node.clip)
        } else
            ComCall(15,node.visual,"Ptr",0)
        node.key := key
    }
    ApplyAAGroup(group,p) {
        if !p {
            ComCall(19,group.visual,"UChar",0)
            return
        }
        rects := CompositionBackdrop.AAClipRects(this.envelope,p)
        ; Disable unused nodes explicitly when switching between layouts.
        for i,node in group.clips {
            if i<=rects.Length
                this.ApplyAAClip(node,rects[i])
            else
                this.ApplyAAClip(node,0,false)
        }
        ComCall(19,group.visual,"UChar",1)
    }
    static PiecesOverlap(a,b) {
        return a && b && a.x<b.x+b.w && b.x<a.x+a.w && a.y<b.y+b.n && b.y<a.y+a.n
    }
    ApplyAA(bar,panel,other := 0) {
        this.ApplyAAGroup(this.aaGroups[1],bar)
        this.ApplyAAGroup(this.aaGroups[2],panel)
        this.ApplyAAGroup(this.aaGroups[3],other)
        if !this.aaActive {
            ComCall(19,this.baseHostVisual,"UChar",0)
            ComCall(19,this.baseTintVisual,"UChar",0)
            this.aaActive := true
        }
    }
    RestoreBaseVisuals() {
        if this.clipAttached {
            ComCall(15,this.rootVisual,"Ptr",0)
            this.clipAttached := false
        }
        for group in this.aaGroups
            ComCall(19,group.visual,"UChar",0)
        ComCall(19,this.baseHostVisual,"UChar",1)
        ComCall(19,this.baseTintVisual,"UChar",1)
        this.aaActive := false
    }
    SelectAA(bar,panel,other := 0) {
        if !this.aaEnabled
            return false
        ; The visual groups must not overlap (double tint). The normal
        ; layout is adjacent. A constrained/overlapping frame uses baseline.
        if CompositionBackdrop.PiecesOverlap(bar,panel) || CompositionBackdrop.PiecesOverlap(bar,other) || CompositionBackdrop.PiecesOverlap(panel,other) {
            if this.aaActive
                this.RestoreBaseVisuals()
            if this.aaLastMode!="overlap"
                this.Trace("AA frame fallback: overlapping foreground bounds")
            this.aaLastMode := "overlap"
            return false
        }
        try {
            if this.unionAA
                this.UpdateUnionAA([bar,panel,other])
            else
                this.ApplyAA(bar,panel,other)
            if this.aaLastMode!="active"
                this.Trace(this.unionAA ? "AA active: unified root geometry + conservative HRGN" : "AA active: conservative HRGN + geometric clips")
            this.aaLastMode := "active"
            return true
        } catch as err {
            this.aaEnabled := false
            this.RestoreBaseVisuals()
            this.Trace("AA update failed; using pixel-centre HRGN: " err.Message " line=" err.Line)
            return false
        }
    }
    static IsShown(hwnd) {
        return hwnd && DllCall("User32\IsWindowVisible","Ptr",hwnd,"Int") && !DllCall("User32\IsIconic","Ptr",hwnd,"Int")
    }
    static Piece(front,x,y,w,h,n,sourceY,settings,snapped,join,radiusOverride := -1) {
        n := Max(1,Min(h,n)), sourceY := Max(0,Min(h-n,sourceY))
        c := AcrylicBackdrop.Corners(settings,w,h,snapped,join,radiusOverride)
        return {front:front,x:x,y:y,w:w,h:h,n:n,sourceY:sourceY,c:c}
    }
    static PieceKey(p) {
        if !p
            return "-"
        c := p.c
        return p.x ":" p.y ":" p.w ":" p.h ":" p.n ":" p.sourceY ":" c.tl ":" c.tr ":" c.bl ":" c.br
    }
    static CornerInset(y,h,top,bottom) {
        r := y<top ? top : y>=h-bottom ? bottom : 0
        if !r
            return 0
        dy := y<top ? r-y-.5 : y-(h-r)+.5
        return Max(0,Ceil(r-Sqrt(Max(0,r*r-dy*dy))-.5))
    }
    static CoverageInset(y,h,top,bottom) {
        r := y<top ? top : y>=h-bottom ? bottom : 0
        if !r
            return 0
        ; Include every pixel with possible fractional coverage, using the
        ; nearest edge of the pixel row rather than its centre (lab C).
        dy := y<top ? r-y-1 : y-(h-r)
        return Max(0,Floor(r-Sqrt(Max(0,r*r-dy*dy))))
    }
    static RowInsets(p,row,conservative := false) {
        y := row+p.sourceY, c := p.c
        if conservative
            return [this.CoverageInset(y,p.h,c.tl,c.bl),this.CoverageInset(y,p.h,c.tr,c.br)]
        return [this.CornerInset(y,p.h,c.tl,c.bl),this.CornerInset(y,p.h,c.tr,c.br)]
    }
    static ShapeRegion(p,conservative := false) {
        ; Exact pixel-center geometry from the validated lab. Consecutive
        ; identical scanlines are batched into one rectangle; no bitmap work.
        region := DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",0,"Int",0,"Ptr")
        if !region
            throw OSError()
        try {
            row := 0
            while row<p.n {
                inset := this.RowInsets(p,row,conservative), end := row+1
                ; Jump across the long flat middle in one step.
                middleStart := Max(p.c.tl,p.c.tr)-p.sourceY
                middleEnd := p.h-Max(p.c.bl,p.c.br)-p.sourceY
                if row>=middleStart && row<middleEnd
                    end := Min(p.n,middleEnd)
                else {
                    while end<p.n {
                        next := this.RowInsets(p,end,conservative)
                        if next[1]!=inset[1] || next[2]!=inset[2]
                            break
                        if end>=middleStart && end<middleEnd
                            end := Min(p.n,middleEnd)
                        else
                            end++
                    }
                }
                if p.w>inset[1]+inset[2] {
                    band := DllCall("Gdi32\CreateRectRgn","Int",inset[1],"Int",row,"Int",p.w-inset[2],"Int",end,"Ptr")
                    if !band
                        throw OSError()
                    try {
                        if !DllCall("Gdi32\CombineRgn","Ptr",region,"Ptr",region,"Ptr",band,"Int",2,"Int")
                            throw OSError()
                    } finally DllCall("Gdi32\DeleteObject","Ptr",band)
                }
                row := end
            }
            result := region, region := 0
            return result
        } finally {
            if region
                DllCall("Gdi32\DeleteObject","Ptr",region)
        }
    }
    static UnionRegion(envelope,pieces,conservative := false) {
        region := DllCall("Gdi32\CreateRectRgn","Int",0,"Int",0,"Int",0,"Int",0,"Ptr")
        if !region
            throw OSError()
        try {
            for p in pieces {
                if !p
                    continue
                if p.x<envelope.x || p.y<envelope.y || p.x+p.w>envelope.x+envelope.w || p.y+p.n>envelope.y+envelope.h
                    throw Error("Foreground extends outside Composition monitor envelope")
                piece := CompositionBackdrop.ShapeRegion(p,conservative)
                try {
                    if !DllCall("Gdi32\OffsetRgn","Ptr",piece,"Int",p.x-envelope.x,"Int",p.y-envelope.y,"Int")
                        throw OSError()
                    if !DllCall("Gdi32\CombineRgn","Ptr",region,"Ptr",region,"Ptr",piece,"Int",2,"Int")
                        throw OSError()
                } finally DllCall("Gdi32\DeleteObject","Ptr",piece)
            }
            result := region, region := 0
            return result
        } finally {
            if region
                DllCall("Gdi32\DeleteObject","Ptr",region)
        }
    }
    Sync(x,y,w,h,n,sourceY,snapped,join,joinedTo := 0) {
        if this.failed || this.disposed
            return
        if !CompositionBackdrop.IsShown(this.foreground) {
            this.Hide()
            return
        }
        this.bar := CompositionBackdrop.Piece(this.foreground,x,y,w,h,n,sourceY,this.settings,snapped,join)
        this.Update()
    }
    SyncPanel(front,x,y,w,h,n,sourceY,snapped,join,radiusOverride := -1) {
        if this.failed || this.disposed
            return
        if !CompositionBackdrop.IsShown(front) {
            this.HidePanel(front)
            return
        }
        this.panels[front] := CompositionBackdrop.Piece(front,x,y,w,h,n,sourceY,this.settings,snapped,join,radiusOverride)
        this.Update()
    }
    HidePanel(front) {
        if this.panels.Has(front) {
            this.panels.Delete(front)
            this.Update()
        }
    }
    Update() {
        if this.failed || this.disposed
            return
        previous := A_IsCritical
        Critical("On")
        try {
            if !this.bar || !CompositionBackdrop.IsShown(this.foreground) {
                this.Hide()
                return
            }
            frontTop := DesktopLayer.Topmost(this.foreground)
            pieces := [], hidden := []
            for front,piece in this.panels {
                if !CompositionBackdrop.IsShown(front)
                    hidden.Push(front)
                else if DesktopLayer.Topmost(front)=frontTop
                    pieces.Push(piece)
            }
            for front in hidden
                this.panels.Delete(front)
            p := pieces.Length>=1 ? pieces[1] : 0
            other := pieces.Length>=2 ? pieces[2] : 0
            if !this.hwnd
                this.Init()
            key := CompositionBackdrop.PieceKey(this.bar) "|" CompositionBackdrop.PieceKey(p) "|" CompositionBackdrop.PieceKey(other)
            if key!=this.regionKey {
                regionStart := A_TickCount
                useAA := this.SelectAA(this.bar,p,other)
                region := CompositionBackdrop.UnionRegion(this.envelope,[this.bar,p,other],useAA)
                if !DllCall("User32\SetWindowRgn","Ptr",this.hwnd,"Ptr",region,"Int",1,"Int") {
                    DllCall("Gdi32\DeleteObject","Ptr",region)
                    throw OSError()
                }
                this.regionKey := key
                if this.traceEnabled
                    this.Trace("region " key " aa=" useAA " ms=" (A_TickCount-regionStart))
            }
            hwnd := this.hwnd, anchor := this.foreground
            if p
                anchor := AcrylicBackdrop.LowerAnchor(anchor,p.front)
            if other
                anchor := AcrylicBackdrop.LowerAnchor(anchor,other.front)
            if DesktopLayer.Topmost(hwnd)!=frontTop && !DesktopLayer.SetZ(hwnd,frontTop?-1:-2)
                throw OSError()
            if !CompositionBackdrop.IsShown(hwnd) || DllCall("User32\GetWindow","Ptr",hwnd,"UInt",3,"Ptr")!=anchor {
                ; NOSIZE | NOMOVE | NOACTIVATE | SHOWWINDOW | NOOWNERZORDER
                if !DllCall("User32\SetWindowPos","Ptr",hwnd,"Ptr",anchor,"Int",0,"Int",0,"Int",0,"Int",0,"UInt",0x253,"Int")
                    throw OSError()
            }
            this.visible := true
            if CompositionBackdrop.DiagnosticEnabled() {
                try {
                    state := "hwnd=" hwnd " front=" this.foreground " frontTop=" frontTop " materialTop=" DesktopLayer.Topmost(hwnd)
                        . " anchor=" anchor " previous=" DllCall("User32\GetWindow","Ptr",hwnd,"UInt",3,"Ptr")
                        . " next=" DllCall("User32\GetWindow","Ptr",hwnd,"UInt",2,"Ptr")
                        . " source=" this.materialSource " sigma=" this.blurSigma " aa=" this.aaActive
                        . " aaMode=" (this.aaActive ? (this.unionAA ? "union" : "split") : "off")
                        . " barN=" this.bar.n " barH=" this.bar.h " barSourceY=" this.bar.sourceY
                        . " panels=" pieces.Length " trackedPanels=" this.panels.Count
                    if state!=this.diagnosticState {
                        this.diagnosticState := state
                        CompositionBackdrop.Diagnostic("material state " state)
                    }
                }
            }
        } catch as err {
            this.failed := true, this.lastError := err.Message
            this.Trace("fallback to translucent foreground: " err.Message " (line " err.Line ")")
            this.ReleaseSurface()
            ; Never automatically revive a shadow-bearing legacy helper.
            try TrayTip("Composition unavailable. Using ordinary transparency. See README for Legacy recovery.","DesktopPortals")
        } finally Critical(previous)
    }
    Hide() {
        if this.visible && CompositionBackdrop.DiagnosticEnabled() {
            CompositionBackdrop.Diagnostic("material hide hwnd=" this.hwnd)
            this.diagnosticState := ""
        }
        if this.hwnd
            DllCall("User32\ShowWindow","Ptr",this.hwnd,"Int",0)
        this.visible := false, this.bar := 0
    }
    CheckVisibility() {
        if !CompositionBackdrop.IsShown(this.foreground)
            this.Hide()
        else {
            hidden := []
            for front,piece in this.panels
                if !CompositionBackdrop.IsShown(front)
                    hidden.Push(front)
            if hidden.Length {
                for front in hidden
                    this.panels.Delete(front)
                this.Update()
            }
        }
    }
    Trace(msg) {
        try OutputDebug("DesktopPortals Composition: " msg)
        if CompositionBackdrop.DiagnosticEnabled()
            CompositionBackdrop.Diagnostic("material " msg)
        else if this.traceEnabled
            try FileAppend(FormatTime(,"yyyy-MM-dd HH:mm:ss") " " msg "`n", A_Temp (this.aaRequested?"\DesktopPortals-composition-aa.log":"\DesktopPortals-0.2.73-composition.log"),"UTF-8")
    }
    ReleaseSurface() {
        if this.unionAA && this.aaFrames
            this.Trace("AA union dispose frames=" this.aaFrames)
        if this.clipAttached && this.rootVisual
            try ComCall(15,this.rootVisual,"Ptr",0)
        this.clipAttached := false
        if this.target
            try ComCall(7,this.target,"Ptr",0)
        if this.hwnd && DesktopLayer.backdrops.Has(this.hwnd)
            DesktopLayer.backdrops.Delete(this.hwnd)
        if this.hwnd
            try DllCall("User32\RemovePropW","Ptr",this.hwnd,"WStr","NonRudeHWND","Ptr")
        if this.gui
            try this.gui.Destroy()
        while this.refs.Length
            try ObjRelease(this.refs.Pop())
        if this.currentPath
            ObjRelease(this.currentPath)
        if this.currentSource
            ObjRelease(this.currentSource)
        this.currentPath := 0, this.currentSource := 0, this.rootVisual := 0
        this.unionAA := false, this.aaFrames := 0
        this.target := 0, this.gui := 0, this.hwnd := 0
        this.aaGroups := [], this.aaEnabled := false, this.aaActive := false
        this.regionKey := "", this.visible := false
        this.diagnosticState := ""
        this.materialSource := "", this.blurSigma := -1
    }
    Dispose() {
        if this.disposed
            return
        this.disposed := true
        this.bar := 0, this.panels.Clear()
        this.ReleaseSurface()
    }
}
class CompositionPanelBackdrop {
    __New(owner,front) {
        this.owner := owner, this.foreground := front
    }
    failed {
        get => this.owner.failed || this.owner.disposed
    }
    Sync(x,y,w,h,n,sourceY,snapped,join,joinedTo := 0,radiusOverride := -1) {
        this.owner.SyncPanel(this.foreground,x,y,w,h,n,sourceY,snapped,join,radiusOverride)
    }
    Hide() => this.owner.HidePanel(this.foreground)
    CheckVisibility() {
        if !CompositionBackdrop.IsShown(this.foreground)
            this.Hide()
    }
    Dispose() => this.Hide()
}
