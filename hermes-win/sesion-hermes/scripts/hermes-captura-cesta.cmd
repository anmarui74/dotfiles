@echo off
REM Muestra de PCIe/eventos para el diagnostico de la GPU.
REM Lo lanza la tarea HermesCestaGPU a traves de lanzar-oculto.vbs (sin ventana).
powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\Users\anmarui74\AppData\Local\hermes\scripts\hermes-captura-cesta-win.ps1"
exit /b %ERRORLEVEL%
