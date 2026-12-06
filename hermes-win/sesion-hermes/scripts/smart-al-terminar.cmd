@echo off
REM Lectura SMART de los discos cuando el chkdsk haya terminado.
REM Lo lanza la tarea HermesSmartDiscos a traves de lanzar-oculto.vbs (sin ventana).
powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\Users\anmarui74\AppData\Local\hermes\cache\scratch\smart-al-terminar.ps1"
exit /b %ERRORLEVEL%
