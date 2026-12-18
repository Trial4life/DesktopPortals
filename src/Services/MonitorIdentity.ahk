; A monitor number is an enumeration position, not a persistent identity.
; EDD_GET_DEVICE_INTERFACE_NAME returns a per-monitor PnP interface path.
; Do not substitute the adapter's DISPLAYn name or a non-unique model name.
class MonitorIdentity {
    static ValidId(id) {
        return StrLen(id)>4 && StrLen(id)<=255 && SubStr(id,1,4)="\\?\" && !InStr(id,"`r") && !InStr(id,"`n")
    }
    static Device(source) {
        if source=""
            return {id:"",label:""}
        ids := [], label := "", unidentified := false
        ; DISPLAY_DEVICEW: cb=840, StateFlags=324, DeviceID=328.
        ; Only active monitor devices can identify this desktop source.
        Loop 64 {
            dd := Buffer(840,0), NumPut("UInt",dd.Size,dd)
            if !DllCall("User32\EnumDisplayDevicesW","WStr",source,"UInt",A_Index-1,"Ptr",dd,"UInt",1,"Int")
                break
            if !(NumGet(dd,324,"UInt")&1)
                continue
            id := StrGet(dd.Ptr+328,128,"UTF-16")
            if !this.ValidId(id) {
                unidentified := true
                continue
            }
            duplicate := false
            for known in ids
                if known=id
                    duplicate := true
            if !duplicate {
                ids.Push(id)
                label := StrGet(dd.Ptr+68,128,"UTF-16")
            }
        }
        ; Mirroring can map several physical monitors to one desktop source.
        ; Never guess which of those devices the user meant.
        return ids.Length=1 && !unidentified ? {id:ids[1],label:label} : {id:"",label:""}
    }
    ; UI-only model name lookup. Match the same PnP path already used for identity.
    ; QDC_ONLY_ACTIVE_PATHS; structures contain fixed-width values, no pointers.
    static FriendlyNames() {
        names := Map(), names.CaseSense := "Off"
        Loop 3 {
            pc := 0, mc := 0
            if DllCall("User32\GetDisplayConfigBufferSizes","UInt",2,"UInt*",&pc,"UInt*",&mc,"Int")!=0
                return names
            if !pc || pc>4096 || mc>8192
                return names
            paths := Buffer(pc*72,0), modes := Buffer(Max(1,mc)*64,0)
            status := DllCall("User32\QueryDisplayConfig","UInt",2,"UInt*",&pc,"Ptr",paths,"UInt*",&mc,"Ptr",modes,"Ptr",0,"Int")
            if status=122 ; ERROR_INSUFFICIENT_BUFFER: topology changed
                continue
            if status!=0
                return names
            Loop pc {
                target := (A_Index-1)*72+20
                ; DISPLAYCONFIG_TARGET_DEVICE_NAME: 420 bytes, header type=2.
                info := Buffer(420,0)
                NumPut("UInt",2,"UInt",info.Size,"Int64",NumGet(paths,target,"Int64"),"UInt",NumGet(paths,target+8,"UInt"),info)
                if DllCall("User32\DisplayConfigGetDeviceInfo","Ptr",info,"Int")!=0
                    continue
                id := StrGet(info.Ptr+164,128,"UTF-16")
                name := Trim(StrGet(info.Ptr+36,64,"UTF-16"))
                if this.ValidId(id) && name!=""
                    names[id] := name
            }
            break
        }
        return names
    }
    static DisplayName(device,names,width,height) {
        name := device.id!="" && names.Has(device.id) ? names[device.id] : device.label
        name := Trim(RegExReplace(name,"[\r\n\t]+"," "))
        ; Generic driver names offer no useful distinction. Use geometry instead.
        if name="" || RegExMatch(name,"i)^(Generic (PnP|Non-PnP) Monitor|Generic Monitor|Monitor|Default Monitor)$")
            name := width " x " height
        return name
    }
    static Capture(includeNames := false) {
        count := MonitorGetCount(), primary := MonitorGetPrimary(), rows := []
        if count<1 || primary<1 || primary>count
            throw Error("Display topology temporarily unavailable")
        signature := count ":" primary ":" A_ScreenDPI
        names := Map(), names.CaseSense := "Off"
        if includeNames {
            ; Name lookup is best-effort; never make Settings or hotplug depend on it.
            try names := this.FriendlyNames()
        }
        Loop count {
            i := A_Index, source := MonitorGetName(i)
            MonitorGet(i,&l,&t,&r,&b)
            MonitorGetWorkArea(i,&wl,&wt,&wr,&wb)
            device := this.Device(source)
            rows.Push({index:i,id:device.id,label:includeNames ? this.DisplayName(device,names,r-l,b-t) : device.label,source:source})
            signature .= "|" i ":" source ":" StrLower(device.id) ":" l "," t "," r "," b ":" wl "," wt "," wr "," wb
        }
        ; A change during enumeration is retried by the next watcher tick.
        if count!=MonitorGetCount() || primary!=MonitorGetPrimary()
            throw Error("Display topology changed during enumeration")
        return {rows:rows,primary:primary,signature:signature}
    }
    static Match(snapshot,id) {
        if id=""
            return 0
        found := 0
        for row in snapshot.rows {
            if row.id=id {
                if found
                    return 0
                found := row.index
            }
        }
        return found
    }
    static Resolve(snapshot,index,id,byNumber := false) {
        if !byNumber && id!="" {
            match := this.Match(snapshot,id)
            return match ? match : snapshot.primary
        }
        return index>=1 && index<=snapshot.rows.Length ? index : snapshot.primary
    }
    static BindLegacy(snapshot,index) {
        if index<1 || index>snapshot.rows.Length
            return ""
        id := snapshot.rows[index].id
        return this.Match(snapshot,id)=index ? id : ""
    }
    static Choices(snapshot,index,id,byNumber := false) {
        if byNumber
            id := ""
        choices := [], labels := [], selected := 0
        match := id!="" ? this.Match(snapshot,id) : (index<=snapshot.rows.Length && index>=1 ? index : 0)
        for row in snapshot.rows {
            ; An ambiguous ID must not be stored for an explicit new choice.
            key := this.Match(snapshot,row.id)=row.index ? row.id : ""
            choices.Push({index:row.index,id:byNumber ? "" : key,offline:false})
            label := "Monitor " row.index
            if row.label!=""
                label .= " - " row.label
            labels.Push(label)
            if row.index=match
                selected := choices.Length
        }
        if !selected {
            choices.Push({index:index,id:id,offline:true})
            labels.Push(byNumber ? "Monitor " index " (unavailable)" : "Preferred display (unavailable)")
            selected := choices.Length
        }
        return {choices:choices,labels:labels,selected:selected}
    }
    static Collect(choice,oldSnapshot,current,byNumber := false) {
        if byNumber
            return {index:choice.index,id:""}
        if choice.id!="" {
            match := this.Match(current,choice.id)
            return {index:match ? match : choice.index,id:choice.id}
        }
        if choice.offline
            return {index:choice.index,id:""}
        if oldSnapshot.signature!=current.signature
            throw Error("Display configuration changed while Settings was open. Reopen Settings and select the display again.")
        return {index:choice.index,id:this.BindLegacy(current,choice.index)}
    }
}
