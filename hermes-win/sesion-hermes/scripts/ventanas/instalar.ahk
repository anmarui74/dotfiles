#Requires AutoHotkey v2.0
#SingleInstance Force
; ============================================================================
;  Instalador de «Pegado de ventanas» y «Recordar ventanas»
;
;  Instala en  %LOCALAPPDATA%\Programs\PegadoVentanas:
;     PegadoVentanas.exe    - Mayúsculas + arrastrar una ventana sobre otra:
;                             la pega a la esquina interior y reparte el espacio
;     RecordarVentanas.exe  - Cada app de ventanas.ini abre en su última
;                             posición y tamaño
;     ventanas.ini          - Lista de aplicaciones (editable)
;
;  Uso:
;     Instalar-Pegado-Ventanas.exe              instala (o actualiza) y arranca
;     Instalar-Pegado-Ventanas.exe /silent      lo mismo, sin diálogos
;     Instalar-Pegado-Ventanas.exe /desinstalar quita accesos, procesos y carpeta
; ============================================================================

destino   := EnvGet("LOCALAPPDATA") "\Programs\PegadoVentanas"
inicio    := EnvGet("APPDATA") "\Microsoft\Windows\Start Menu\Programs\Startup"
iniDest   := destino "\ventanas.ini"

silencioso := false
for a in A_Args {
    if (a = "/desinstalar" || a = "-u" || a = "/uninstall")
        Desinstalar()
    if (a = "/silent" || a = "-s" || a = "/silencioso")
        silencioso := true
}

Instalar()

Instalar() {
    global destino, inicio, iniDest, silencioso

    ; 1. parar instancias anteriores para poder sobrescribir los .exe
    Parar("PegadoVentanas.exe")
    Parar("RecordarVentanas.exe")

    ; 2. copiar programa (ventanas.ini solo si no existe: no pisar la del usuario)
    try DirCreate destino
    catch as e {
        MsgBox "No se pudo crear la carpeta:`n" destino "`n`n" e.Message, "Pegado de ventanas", "Iconx"
        ExitApp 1
    }
    FileInstall "dist\PegadoVentanas.exe",   destino "\PegadoVentanas.exe",   1
    FileInstall "dist\RecordarVentanas.exe", destino "\RecordarVentanas.exe", 1
    FileInstall "ventanas.dist.ini",         iniDest,                        0

    for f in ["PegadoVentanas.exe", "RecordarVentanas.exe"] {
        if !FileExist(destino "\" f) {
            MsgBox "Falta " destino "\" f "`ntras la instalación. Algo falló.", "Pegado de ventanas", "Iconx"
            ExitApp 1
        }
    }

    ; 3. accesos de inicio
    for par in [[inicio "\Pegado de ventanas.lnk",   destino "\PegadoVentanas.exe"]
              , [inicio "\Recordar ventanas.lnk",    destino "\RecordarVentanas.exe"]] {
        try CrearAcceso(par[1], par[2])
        catch as e {
            MsgBox "No se pudo crear el acceso de inicio:`n" par[1] "`n`n" e.Message, "Pegado de ventanas", "Iconx"
        }
    }

    ; 4. arrancar
    try Run destino "\PegadoVentanas.exe"
    try Run destino "\RecordarVentanas.exe"

    if !silencioso
        MsgBox "Instalado en:`n" destino "`n`n"
             . "Ya está funcionando y arrancará con Windows.`n`n"
             . "· Mayúsculas + arrastrar una ventana sobre otra → se pega a la esquina interior más cercana, con su tamaño.`n"
             . "· Estirar un borde y soltarlo junto al borde de otra ventana → se ajusta exacto.`n`n"
             . "Para elegir qué aplicaciones recuerdan su posición, edita ventanas.ini en esa carpeta.`n`n"
             . "Para desinstalar: ejecuta este mismo archivo con /desinstalar",
             "Pegado de ventanas", "Iconi"
}

Desinstalar() {
    global destino, inicio
    Parar("PegadoVentanas.exe")
    Parar("RecordarVentanas.exe")
    for f in ["Pegado de ventanas.lnk", "Recordar ventanas.lnk"]
        try FileDelete inicio "\" f
    try DirDelete destino, true
    MsgBox "Desinstalado: procesos cerrados, accesos de inicio borrados y carpeta eliminada.`n`n" destino,
           "Pegado de ventanas", "Iconi"
    ExitApp 0
}

Parar(nombre) {
    if ProcessExist(nombre)
        try RunWait 'taskkill /F /IM "' nombre '"',, "Hide"
}

CrearAcceso(rutaLnk, rutaExe) {
    sh := ComObject("WScript.Shell")
    lnk := sh.CreateShortcut(rutaLnk)
    lnk.TargetPath := rutaExe
    lnk.WorkingDirectory := RegExReplace(rutaExe, "\\[^\\]+$")
    lnk.WindowStyle := 7
    lnk.Description := "Pegado de ventanas tipo GNOME"
    lnk.Save()
}
