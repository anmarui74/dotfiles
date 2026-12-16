' Lanzador oculto del rescate automatico de la GPU (Hermes).
' Estilo 0 = sin ventana; False = no esperar (el Programador de tareas cierra la tarea al salir).
' Sin -WindowStyle Hidden y sin cmd.exe: con Windows Terminal esa opcion vuelve a pintar consola.
Set sh = CreateObject("WScript.Shell")
comando = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File ""C:\Users\anmarui74\AppData\Local\hermes\scripts\hermes-rescate-gpu-win.ps1"" -Modo rescate -DirEstado ""C:\Users\anmarui74\AppData\Local\hermes\state\hermes-gpu"""
sh.Run comando, 0, False
