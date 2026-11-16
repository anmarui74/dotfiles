@echo off
REM Atajo: backup completo de Hermes en Windows (backup + verificación + espejo Obsidian + auditoría).
REM Lo que hay que lanzar cuando se pide «haz un backup». Sale con 0 si todo va bien.
REM Uso:  hermes-backup-completo [-SinEspejo] [-SinAuditoria] [-Json]
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\Linux\Config\Hermes-Win\backup-completo-win.ps1" %*
