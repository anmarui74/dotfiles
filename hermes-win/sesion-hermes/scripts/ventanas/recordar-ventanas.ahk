#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent
SetWinDelay -1
DetectHiddenWindows true

; ---------------------------------------------------------------------------
;  recordar-ventanas.ahk
;
;  Guarda el tamaño y la posición de las ventanas de las aplicaciones que
;  estén en ventanas.ini y los restaura cuando vuelven a abrirse.
;
;  Cada línea de ventanas.ini es:
;      ejecutable.exe              -> todas las ventanas de ese proceso
;      ejecutable.exe|texto        -> solo las que lleven "texto" en el título
;
;  Guarda cada 2 s la ventana que esté encima de cada aplicación, así que no
;  depende de que la app se cierre de forma ordenada (bandeja, kill, update).
;  Si la ventana está maximizada, conserva el último tamaño "normal".
; ---------------------------------------------------------------------------

scriptDir := A_ScriptDir
cfgFile := scriptDir "\ventanas.ini"
stateFile := scriptDir "\ventanas-estado.ini"

apps := LoadApps()
seen := Map()
pending := Map()
lastSaved := Map()
startupPass := true

SetTimer SaveStates, 2000
SetTimer CheckNew, 40
CheckNew()
SaveStates()

LoadApps() {
    global cfgFile
    list := []
    if !FileExist(cfgFile)
        return list
    i := 1
    while true {
        v := Trim(IniRead(cfgFile, "apps", String(i), ""))
        if (v = "")
            break
        parts := StrSplit(v, "|")
        exe := Trim(parts[1])
        filt := (parts.Length > 1) ? Trim(parts[2]) : ""
        if (exe != "")
            list.Push({key: v, exe: exe, filter: filt})
        i += 1
    }
    return list
}

; ¿la ventana encaja con la entrada de ventanas.ini?
Matches(h, a) {
    if (a.filter = "")
        return true
    return InStr(WinGetTitle("ahk_id " h), a.filter, false) > 0
}

CheckNew() {
    global apps, seen, pending, startupPass
    for a in apps {
        try hwnds := WinGetList("ahk_exe " a.exe)
        catch
            continue
        for h in hwnds {
            if !Matches(h, a)
                continue
            if !seen.Has(h) {
                seen[h] := 1
                if !startupPass {
                    ; vale también si aún está oculta: se coloca antes de que se vea
                    st := IsCandidate(h, a) ? ReadState(a.key) : 0
                    if st {
                        ApplyGeometry(h, st)
                        pending[h] := {exe: a.key, target: st, phase: 1, t: A_TickCount}
                    }
                }
                continue
            }
            if !pending.Has(h)
                continue
            p := pending[h]
            if (A_TickCount - p.t < 300)
                continue
            ; la app ha podido recolocarse sola: corregir
            if Drifted(h, p.target) && p.phase <= 2 {
                if (ClassOf(h) = "RAIL_WINDOW") {
                    ApplyGeometry(h, p.target)     ; WSLg: ocultar/mostrar rompe ratón y teclado
                } else {
                    try WinHide "ahk_id " h
                    Sleep 30
                    ApplyGeometry(h, p.target)
                    try WinShow "ahk_id " h
                }
                pending[h] := {exe: p.exe, target: p.target, phase: p.phase + 1, t: A_TickCount}
            } else {
                pending.Delete(h)
            }
        }
    }
    startupPass := false
}

; Candidata a restaurar: con barra de títulos, no es tool window y tiene tamaño creíble.
; Si la entrada lleva filtro de título se acepta aunque no tenga barra (p. ej. WSLg).
IsCandidate(h, a) {
    if (a.filter = "" && (DllCall("GetWindowLongPtrW", "ptr", h, "int", -16, "ptr") & 0x00C00000 = 0))
        return false
    if (DllCall("GetWindowLongPtrW", "ptr", h, "int", -20, "ptr") & 0x00000080)
        return false
    r := Rect(h)
    return (r.r - r.l >= 300 && r.b - r.t >= 200)
}

Drifted(h, t) {
    if t.max
        return !DllCall("IsZoomed", "ptr", h, "int")
    r := Rect(h)
    return (Abs(r.l - t.x) > 3 || Abs(r.t - t.y) > 3
         || Abs(r.r - (t.x + t.w)) > 6 || Abs(r.b - (t.y + t.h)) > 6)
}

ApplyGeometry(h, st) {
    if !WinExist("ahk_id " h)
        return false
    if !RectOnScreen(st.x, st.y, st.w, st.h)
        return false
    if st.max {
        try WinMove st.x, st.y, st.w, st.h, "ahk_id " h
        try WinMaximize "ahk_id " h
    } else {
        try WinMove st.x, st.y, st.w, st.h, "ahk_id " h
    }
    return true
}

ReadState(exe) {
    global stateFile
    if !FileExist(stateFile)
        return 0
    x := IniRead(stateFile, exe, "x", "")
    if (x = "")
        return 0
    return {x: Integer(x), y: Integer(IniRead(stateFile, exe, "y", "0")),
            w: Integer(IniRead(stateFile, exe, "w", "800")), h: Integer(IniRead(stateFile, exe, "h", "600")),
            max: (IniRead(stateFile, exe, "max", "0") = "1") ? 1 : 0}
}

SaveStates() {
    global apps, lastSaved, stateFile, pending
    for a in apps {
        try hwnds := WinGetList("ahk_exe " a.exe)
        catch
            continue
        h := 0
        for cand in hwnds {
            if pending.Has(cand)
                continue                  ; esperando restauración: no guardar todavía
            if !Matches(cand, a)
                continue
            if IsNormalWindow(cand, a) && !DllCall("IsIconic", "ptr", cand, "int") {
                h := cand
                break
            }
        }
        if !h
            continue
        key := a.key
        isMax := DllCall("IsZoomed", "ptr", h, "int") ? 1 : 0
        if isMax {
            line := "max"
            if (lastSaved.Has(key) && lastSaved[key] = line)
                continue
            IniWrite 1, stateFile, key, "max"
            lastSaved[key] := line
            continue
        }
        r := Rect(h)
        w := r.r - r.l
        hh := r.b - r.t
        if (w < 200 || hh < 150)
            continue
        line := r.l "," r.t "," w "," hh ",0"
        if (lastSaved.Has(key) && lastSaved[key] = line)
            continue
        IniWrite r.l, stateFile, key, "x"
        IniWrite r.t, stateFile, key, "y"
        IniWrite w, stateFile, key, "w"
        IniWrite hh, stateFile, key, "h"
        IniWrite 0, stateFile, key, "max"
        lastSaved[key] := line
    }
}

IsNormalWindow(h, a) {
    if !DllCall("IsWindowVisible", "ptr", h, "int")
        return false
    if !DllCall("GetWindowTextLengthW", "ptr", h, "int")
        return false
    if (a.filter = "" && (DllCall("GetWindowLongPtrW", "ptr", h, "int", -16, "ptr") & 0x00C00000 = 0))
        return false
    if (DllCall("GetWindowLongPtrW", "ptr", h, "int", -20, "ptr") & 0x00000080)
        return false
    r := Rect(h)
    if (r.r - r.l < 300 || r.b - r.t < 200)
        return false
    return true
}

RectOnScreen(x, y, w, h) {
    cx := x + w // 2
    cy := y + h // 2
    loop MonitorGetCount() {
        MonitorGet A_Index, &ml, &mt, &mr, &mb
        if (cx >= ml && cx < mr && cy >= mt && cy < mb)
            return true
    }
    return false
}

ClassOf(h) {
    buf := Buffer(512, 0)
    if DllCall("GetClassNameW", "ptr", h, "ptr", buf, "int", 256, "int")
        return StrGet(buf, "UTF-16")
    return ""
}

Rect(h) {
    buf := Buffer(16, 0)
    if !DllCall("GetWindowRect", "ptr", h, "ptr", buf, "int")
        return {l: 0, t: 0, r: 0, b: 0}
    return {l: NumGet(buf, 0, "int"), t: NumGet(buf, 4, "int"), r: NumGet(buf, 8, "int"), b: NumGet(buf, 12, "int")}
}
