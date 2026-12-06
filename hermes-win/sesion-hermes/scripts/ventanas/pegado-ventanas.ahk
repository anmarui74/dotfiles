#Requires AutoHotkey v2.0
#SingleInstance Force
CoordMode "Mouse", "Screen"
SetWinDelay -1
SetControlDelay -1
Persistent

; ---------------------------------------------------------------------------
;  pegado-ventanas.ahk
;
;  1) MAYÚSCULAS + arrastrar una ventana y soltarla ENCIMA de otra:
;     se pega a la esquina interior de la ventana de destino más cercana
;     al punto donde sueltas (mantiene el tamaño).
;
;  2) Al estirar un borde para redimensionar, si lo sueltas a menos de 15 px
;     del borde de otra ventana, el borde se pega exactamente a él. No hace
;     falta pulsar nada.
; ---------------------------------------------------------------------------

SnapZone := 15      ; px de atracción al soltar una redimensión
BorderZone := 10    ; px desde el borde de la ventana para saber que estiras

DragOn := false
DragHwnd := 0
DragWX := 0
DragWY := 0
ResOn := false
ResHwnd := 0
ResBefore := 0

~*LButton:: {
    global DragOn, DragHwnd, DragWX, DragWY, ResOn, ResHwnd, ResBefore, BorderZone
    MouseGetPos &mx, &my, &hw, , 2
    DragOn := false
    ResOn := false
    if !hw
        return
    try WinGetPos &wx, &wy, , , "ahk_id " hw
    catch
        return
    DragOn := true
    DragHwnd := hw
    DragWX := wx
    DragWY := wy
    r := Rect(hw)
    if (mx <= r.l + BorderZone || mx >= r.r - BorderZone || my <= r.t + BorderZone || my >= r.b - BorderZone) {
        st := DllCall("GetWindowLongPtrW", "ptr", hw, "int", -16, "ptr")
        if (st & 0x00040000) {          ; WS_THICKFRAME: la ventana se puede estirar
            ResOn := true
            ResHwnd := hw
            ResBefore := r
        }
    }
}

~*LButton Up:: {
    global DragOn, DragHwnd, DragWX, DragWY, ResOn, ResHwnd, ResBefore
    wasDrag := DragOn
    hSrc := DragHwnd
    DragOn := false

    ; --- 2) acabar una redimensión ---
    if ResOn {
        ResOn := false
        h := ResHwnd
        if (h && WinExist("ahk_id " h))
            SnapResize(h, ResBefore, Rect(h))
        return
    }

    ; --- 1) pegar a la esquina interior de otra ventana ---
    if !wasDrag || !hSrc || !WinExist("ahk_id " hSrc)
        return
    if !GetKeyState("Shift", "P")
        return
    try WinGetPos &sx, &sy, , , "ahk_id " hSrc
    catch
        return
    if (Abs(sx - DragWX) < 10 && Abs(sy - DragWY) < 10)
        return                      ; no ha sido un arrastre
    MouseGetPos &mx, &my
    hDst := WindowUnder(mx, my, hSrc)
    if !hDst
        return
    SnapCorner(hSrc, hDst, mx, my)
}

; Pega la ventana arrastrada a la esquina interior del destino más próxima al cursor
SnapCorner(hSrc, hDst, mx, my) {
    tr := Rect(hDst)
    sr := Rect(hSrc)
    w := sr.r - sr.l
    h := sr.b - sr.t
    tw := tr.r - tr.l
    th := tr.b - tr.t
    if (tw < 200 || th < 150)
        return
    if (w > tw)
        w := tw
    if (h > th)
        h := th
    d1 := (mx - tr.l) ** 2 + (my - tr.t) ** 2      ; esquina superior izquierda
    d2 := (mx - tr.r) ** 2 + (my - tr.t) ** 2      ; superior derecha
    d3 := (mx - tr.l) ** 2 + (my - tr.b) ** 2      ; inferior izquierda
    d4 := (mx - tr.r) ** 2 + (my - tr.b) ** 2      ; inferior derecha
    if (d1 <= d2 && d1 <= d3 && d1 <= d4)
        x := tr.l, y := tr.t
    else if (d2 <= d3 && d2 <= d4)
        x := tr.r - w, y := tr.t
    else if (d3 <= d4)
        x := tr.l, y := tr.b - h
    else
        x := tr.r - w, y := tr.b - h
    try WinMove x, y, w, h, "ahk_id " hSrc
}

; Pega el borde que se acaba de estirar al borde de otra ventana más cercano
SnapResize(h, b, a) {
    dl := a.l - b.l
    dr := a.r - b.r
    dt := a.t - b.t
    db := a.b - b.b
    if (Abs((a.r - a.l) - (b.r - b.l)) < 3 && Abs((a.b - a.t) - (b.b - b.t)) < 3)
        return                      ; no ha cambiado el tamaño
    rects := WindowRects(h)
    newL := a.l
    newR := a.r
    newT := a.t
    newB := a.b
    if (Abs(dl) >= 3 && Abs(dl) >= Abs(dr))
        newL := NearestEdge(a.l, rects, "x")
    else if (Abs(dr) >= 3)
        newR := NearestEdge(a.r, rects, "x")
    if (Abs(dt) >= 3 && Abs(dt) >= Abs(db))
        newT := NearestEdge(a.t, rects, "y")
    else if (Abs(db) >= 3)
        newB := NearestEdge(a.b, rects, "y")
    if (newL = a.l && newR = a.r && newT = a.t && newB = a.b)
        return
    w := newR - newL
    hh := newB - newT
    if (w < 120 || hh < 80)
        return
    try WinMove newL, newT, w, hh, "ahk_id " h
}

; Valor de borde (x o y) más cercano dentro del radio de atracción
NearestEdge(val, rects, axis) {
    global SnapZone
    best := val
    bestd := SnapZone + 1
    for r in rects {
        cands := (axis = "x") ? [r.l, r.r] : [r.t, r.b]
        for cand in cands {
            d := Abs(cand - val)
            if (d <= SnapZone && d < bestd) {
                best := cand
                bestd := d
            }
        }
    }
    return best
}

; Primera ventana con barra de títulos que contiene el punto, saltando la indicada
WindowUnder(x, y, skip) {
    h := DllCall("GetTopWindow", "ptr", 0, "ptr")
    while h {
        if (h != skip && DllCall("IsWindowVisible", "ptr", h, "int") && !DllCall("IsIconic", "ptr", h, "int")) {
            style := DllCall("GetWindowLongPtrW", "ptr", h, "int", -16, "ptr")
            ex := DllCall("GetWindowLongPtrW", "ptr", h, "int", -20, "ptr")
            cls := ClassOf(h)
            if ((style & 0x00C00000) && !(ex & 0x00000080) && !(ex & 0x00080000)
                && !(ex & 0x00000008) && cls != "Progman" && cls != "WorkerW" && cls != "Shell_TrayWnd") {
                rc := Rect(h)
                if (x >= rc.l && x < rc.r && y >= rc.t && y < rc.b)
                    return h
            }
        }
        h := DllCall("GetWindow", "ptr", h, "uint", 2, "ptr")
    }
    return 0
}

; Rectángulos de todas las ventanas normales menos la indicada
WindowRects(skip) {
    out := []
    h := DllCall("GetTopWindow", "ptr", 0, "ptr")
    while h {
        if (h != skip && DllCall("IsWindowVisible", "ptr", h, "int") && !DllCall("IsIconic", "ptr", h, "int")) {
            style := DllCall("GetWindowLongPtrW", "ptr", h, "int", -16, "ptr")
            ex := DllCall("GetWindowLongPtrW", "ptr", h, "int", -20, "ptr")
            cls := ClassOf(h)
            if ((style & 0x00C00000) && !(ex & 0x00000080) && !(ex & 0x00080000)
                && !(ex & 0x00000008) && cls != "Progman" && cls != "WorkerW" && cls != "Shell_TrayWnd")
                out.Push(Rect(h))
        }
        h := DllCall("GetWindow", "ptr", h, "uint", 2, "ptr")
    }
    return out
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
