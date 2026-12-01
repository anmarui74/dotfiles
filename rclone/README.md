# Rclone Google Drive 🗂️

Configuración completa de rclone para montar Google Drive en Arch Linux + GNOME con backup automático.

## 📁 Estructura

| Ruta | Descripción |
|------|-------------|
| `~/Config/rclone/setup-rclone.sh` | Instalación desde cero y configuración completa |
| `~/Config/rclone/backup-rclone-weekly.sh` | Script de backup semanal de `rclone.conf` |
| `~/Config/rclone/rclone.conf` | Copia estática actualizada del config |
| `~/Config/rclone/rclone.conf.*` | Backups con fecha |
| `~/GoogleDrive` | Punto de montaje del Drive |

## 🚀 Uso

### Instalación inicial
```bash
bash ~/Config/rclone/setup-rclone.sh
```
El script:
* Instala rclone automáticamente si no está presente (Arch Linux, requiere sudo)
* Restaura `rclone.conf` desde el backup más reciente si falta
* Crea backup con fecha
* Configura remote `gdrive` con Client ID/Secret propios
* Crea servicio usuario `rclone-gdrive.service`
* Crea backup semanal automático con systemd timer

### Backup manual
```bash
~/Config/rclone/backup-rclone-weekly.sh
```

### Servicios
```bash
systemctl --user status rclone-gdrive.service
systemctl --user status rclone-backup.timer
```

## 🔐 Credenciales

Remote `gdrive` usa Client ID propio de Google Cloud para evitar el retiro del client_id compartido de rclone en 2026.

### Obtener Client ID y Secret propios

1. Abre https://console.cloud.google.com/
2. Crea proyecto → `rclone-drive`
3. **APIs y servicios → Biblioteca** → Habilita *Google Drive API*
4. **APIs y servicios → Pantalla de consentimiento de OAuth**
   * Tipo: Externo
   * Añade usuarios de prueba: `anmarui74@gmail.com`
5. **APIs y servicios → Credenciales → + Crear credenciales → ID de cliente de OAuth**
   * Tipo: Aplicación de escritorio
   * Copia **Client ID** y **Client Secret**
6. Guarda los valores en `~/Config/rclone/credenciales.txt` (permisos 600) y en `setup-rclone.sh` **local**; nunca en el repo.

> Guarda las credenciales en un lugar seguro. Nunca las compartas.

**Ubicación segura en este sistema**

| Dónde | Qué | ¿Se versiona? |
|-------|-----|---------------|
| `~/.config/rclone/rclone.conf` | Config viva con `client_secret` y `token` (permisos 600) | No |
| `~/Config/rclone/rclone.conf` + `rclone.conf.*` | Copias de seguridad con fecha (600) | No |
| `~/Config/rclone/credenciales.txt` | Client ID y Secret del proyecto (600) | **No** |
| `rclone/rclone.conf` en el repo | Plantilla **vacía** (solo la estructura) | Sí |

⚠️ **Este repo es público.** El `refresh_token` de Google Drive da acceso completo a la cuenta, así que no se copia nunca: `rclone/credenciales.txt` y `rclone/*.conf.*` están en `.gitignore` y el hook `scripts/pre-commit-secretos.sh` aborta el commit si aparece un `GOCSPX-`, un `apps.googleusercontent.com` o un `refresh_token`.

### Incidente del 01/12/2026

El 25/09/2026 se publicó por error `rclone/rclone.conf` con el `refresh_token` completo. Estuvo accesible en el repo público hasta el 01/12/2026, cuando se detectó al revisar un rechazo de GitHub Push Protection. Se purgó la historia con `git filter-repo` (`main` reescrita) y se añadieron el `.gitignore` y el hook. **El token se considera comprometido: hay que revocarlo en https://myaccount.google.com/permissions (acción pendiente) y reconectar.**

```bash
# Tras revocar, reconectar el montaje:
rclone config reconnect gdrive:
systemctl --user restart rclone-gdrive.service
```

## 🗓️ Backup automático

* Frecuencia: cada domingo 03:00
* Retención: 30 días
* Ubicación: `~/Config/rclone/`

## 🛠️ Comandos rápidos

| Acción | Comando |
|--------|---------|
| Instalar / reconfigurar todo | `bash ~/Config/rclone/setup-rclone.sh` |
| Estado del montaje | `systemctl --user status rclone-gdrive.service` |
| Iniciar montaje | `systemctl --user start rclone-gdrive.service` |
| Parar montaje | `systemctl --user stop rclone-gdrive.service` |
| Backup manual | `~/Config/rclone/backup-rclone-weekly.sh` |
| Estado del timer semanal | `systemctl --user status rclone-backup.timer` |
| Listar próximos timers | `systemctl --user list-timers` |
| Ver contenido montado | `ls ~/GoogleDrive` |
| Restaurar config desde backup | `cp ~/Config/rclone/rclone.conf ~/.config/rclone/rclone.conf && systemctl --user restart rclone-gdrive.service` |

## 📝 Notas

* No necesita paquetes adicionales más allá de rclone
* Requiere `user_allow_other` en `/etc/fuse.conf`
* Montaje con `--vfs-cache-mode writes`
* Servicio usuario, sin necesidad de root
