' hermes-captura-cesta-oculto.vbs - lanza la muestra PCIe sin ninguna ventana.
' WScript.Shell.Run con estilo 0: ni cmd.exe ni powershell.exe crean ventana visible
' (con Windows Terminal como terminal por defecto, -WindowStyle Hidden no basta).
Option Explicit
Dim fso, sh, q, script
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh  = CreateObject("WScript.Shell")
q = Chr(34)
script = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\hermes\scripts\hermes-captura-cesta-win.ps1"

If Not fso.FileExists(script) Then WScript.Quit 0
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File " & q & script & q, 0, False
