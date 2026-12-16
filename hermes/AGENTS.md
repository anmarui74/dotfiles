# 🔄 Esquema de backup de Hermes Agent

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ activo | 07/10/2026 · rev. 07/11/2026 | Antonio |

> Esquema de backup de Hermes: respaldo canónico, tarball con `restore.sh` dentro, credenciales en 0600, retención de 30 días y copia saneada en dotfiles.

---

## 📑 Índice
1. [Estructura](#estructura)
2. [Qué se respalda y qué no](#qué-se-respalda-y-qué-no)
3. [Credenciales y claves de API](#credenciales-y-claves-de-api)
4. [Procedimientos](#procedimientos)
5. [Restauración](#restauración)
6. [Requisitos externos (no viajan en el tarball)](#requisitos-externos-no-viajan-en-el-tarball)
7. [Automatización (systemd)](#automatización-systemd)
8. [Aviso de arranque del gateway](#aviso-de-arranque-del-gateway)
9. [Voz local (Kokoro TTS + whisper STT)](#voz-local-kokoro-tts--whisper-stt)
10. [Comprobar qué modelos son viables como agente](#comprobar-qué-modelos-son-viables-como-agente)
11. [Parches locales del CLI](#parches-locales-del-cli-ctrlq-corta-el-audio-ctrlc-lo-corta-e-interrumpe)
12. [Fallos de la GPU (Xid 79 / WATCHDOG)](#fallos-de-la-gpu-xid-79--watchdog)
13. [Dual boot Linux ↔ Windows](#dual-boot-linux--windows)
14. [Herramientas propias: parche, unidades y atajos](#herramientas-propias-parche-del-cli-unidades-systemd-y-atajos)
15. [Skills propias](#skills-propias)
16. [Reglas que NO se deben romper](#reglas-que-no-se-deben-romper)
17. [Encargos automáticos del dual boot](#encargos-automáticos-del-dual-boot-gatewaystartup)
18. [Inventario del equipo](#inventario-del-equipo-sistema-cachyosmd)
19. [Documentación de configuración](#documentación-de-configuración-documentos)
20. [Espejo en Obsidian (automático)](#espejo-en-obsidian-automático)
21. [Traspaso de información entre Linux y Windows](#traspaso-de-información-entre-linux-y-windows)

---

## Estructura

- `~/.hermes/` → configuración **ACTIVA** (la que usa Hermes)
- `~/Config/hermes/` → copia de **SEGURIDAD** para instalaciones desde limpio

```
~/Config/hermes/
├── AGENTS.md                     # este documento (reglas del esquema)
├── SISTEMA-CACHYOS.md            # inventario completo del equipo (hardware, discos, dual boot, incidencias)
├── AUDITORIA-SEGURIDAD.md        # auditoría de seguridad del sistema (23/11/2026): hallazgos, severidad y estado
├── documentos/                   # copia de respaldo de los markdown de configuración (la regenera el backup)
├── backup-hermes.sh              # genera el tarball + restore.sh + copia dotfiles
├── sync-hermes.sh                # respaldo completo: sync + tarball + espejo + auditoría (systemd cada 30 min)
├── backup-conversaciones.sh      # respaldo del histórico de conversaciones (state.db → zstd, diario 21:30)
├── check-setup-completo.sh       # verificación automática (aborta el backup si falla)
├── bootstrap-hermes.sh           # atajo al instalador desde limpio
├── setup-hermes-completo.sh      # enlace simbólico → sesion-hermes/
├── backups/hermes/               # tarballs hermes-backup-*.tar.gz (0600, dir 0700)
├── dual-boot/                    # estado compartido Linux ↔ Windows (ver sección propia)
│   ├── hermes-dual-sync.sh       # motor de sincronización (Linux); enlace en ~/.local/bin
│   ├── windows/                  # material para el Hermes de Windows (lo publica el export)
│   ├── instalar-montaje.sh       # montaje permanente del disco compartido (pkexec)
│   ├── instalar-volumen-ldm.sh   # volumen LDM de Windows (espejo TOSHIBA) + regla udev (pkexec)
│   └── 90-ocultar-miembros-ldm.rules  # oculta los plexos del grupo dinámico a udisks/GNOME
├── units/                        # unidades systemd de usuario propias (backup, LM Studio, alias NVIDIA, aviso de arranque)
├── parches/                      # parches locales del CLI (Ctrl+Q corta la locución sin interrumpir el turno)
├── hermes-parche-ctrlq.sh        # estado / aplicar / revertir el parche del CLI
├── verificar-voz-teclas.sh       # comprueba Ctrl+C, Ctrl+Q y que un corte no repita el audio (tras cada update)
├── lm-studio-watchdog.sh         # vigilante del "servidor mudo" de LM Studio
├── lm-studio-gui.sh              # abre/cierra la ventana de LM Studio (lm-studio-gui-run.sh la lanza)
├── lm-studio-gui-run.sh          # ExecStart de lm-studio-gui.service (limpia el candado huérfano y lanza la app)
├── instalar-stack-voz.sh         # repone el stack de voz local (Kokoro TTS + whisper.cpp CUDA)
├── hermes-nvidia-aliases.{sh,py} # recompone los alias NVIDIA desde el whitelist de OpenCode
├── hermes-modelos-viables.{sh,py} # sondea qué modelos sirven como agente (200 real, ≥10 tok/s, tool calling)
├── hermes-auditoria-manual.{sh,py} # contrasta este documento, el espejo y las copias con el sistema vivo
├── logs/                         # logs de las utilidades propias (alias, modelos viables, watchdog, parches)
├── state/                        # estado efímero de esas utilidades (p. ej. alias NVIDIA aplicados)
├── sesion-hermes/                # respaldo canónico + instalador (única copia del setup)
└── sync.log                      # histórico de sincronizaciones
```

En `~/Documentos/dotfiles/hermes/` va la copia **SANEADA** (sin claves) que se versiona en el repo `anmarui74/dotfiles`. El commit/push lo hace Antonio a mano (el script solo deja la copia).

---

## Qué se respalda y qué no

| ✅ Se respalda | ❌ NO se respalda (regenerable o voluminoso) |
|---|---|
| `config.yaml`, `SOUL.md`, `install_id`, `channel_directory.json`, `shell-hooks-allowlist.json` | `hermes-agent/` (clon git de ~810 MB, se reclona solo) |
| `skills/`, `plugins/`, `hooks/`, `pets/`, `skins/`, `tui-widgets/`, `desktop-plugins/`, `scripts/` | `tools/` e `installs/` (~3 GB de descargas gestionadas por Hermes) |
| `memories/` (`MEMORY.md`, `USER.md`) | `cache/`, `audio_cache/`, `image_cache/`, `models_dev_cache.json` |
| `cron/` (trabajos, sin la BD de ejecuciones) | `state.db*` y `sessions/` (histórico de conversaciones) |
| `kanban.db` (copia con `sqlite3 .backup`) | `logs/`, `runtime/`, `sandboxes/`, `terminal-sessions/` |
| `credenciales/` → `.env`, `auth.json`, `google_token.json`, `google_client_secret.json` y `gmail-app-password.txt` (0600) y `shared/` (auth del Portal Nous) | clones temporales `.hermes-clone-*`, `pairing/`, `pending_messages/`, `state/` |
| `extras/bin/` → stack de voz (`kokoro-tts`, `whisper-stt`, `whisper-cli`, `hermes-voz`…) | ficheros `.lock`, `.pid`, `.sock` |

El tarball resultante pesa unos pocos MB (frente a los ~3 GB del directorio completo).

---

## Perfiles de Hermes (multiperfil)

Antonio tiene **tres perfiles**, y los dos secundarios son intencionados: **no se borran**.

| Perfil | Home | Modelo | Para qué |
|---|---|---|---|
| `default` (principal) | `~/.hermes/` | `deepseek-v4.1-flash` (proveedor `opencode-go`) | el de uso diario; **es el único que se respalda** |
| `nvidia` | `~/.hermes/profiles/nvidia/` | `nvidia/nemotron-3.5-super-vl-120b-a12b` (proveedor `nvidia`) | usar Hermes con nemotron-super-vl de forma **rápida e independiente** del principal |
| `strata-local` | ~/.hermes/profiles/strata-local/ | `qwen3.8-flash-next-iq3_xxs` (proveedor `custom` → `http://127.0.0.1:8090/v1`) | motor local Strata (17/11/2026) con la compactación al 50 % que pide su fabricante (`compression.threshold_tokens: 66428`) **sin tocar el tope global de 256.000** |

- Se lanza con el atajo **`nvidia`** (`~/.local/bin/nvidia` → `hermes -p nvidia "$@"`) o con
  `hermes -p nvidia <comando>`. `hermes profile list` muestra los tres y su gateway.
- `nvidia` tiene su propio `config.yaml`, `state.db` (conversaciones), `memories/`, `skills/` y `cron/`:
  lo que se haga ahí **no** toca al principal, y al revés. Las memorias empezaron como copia del
  principal (23/10/2026) y a partir de ahí divergen a propósito.
- **No entra en el respaldo canónico.** `sync-hermes.sh` y `backup-hermes.sh` abortan con código 3 si
  `HERMES_HOME` apunta a un perfil (`SYNC_PERMITIR_PERFIL=1` lo salta a propósito). Respaldo de ese
  perfil: copiar `profiles/nvidia/config.yaml` + `memories/` si alguna vez hace falta, nunca el home entero.
- Su `skills/.hub/index-cache/` pesa ~50 MB y es **caché del catálogo**: se puede purgar sin avisar
  (se regenera al buscar skills). El resto del perfil ronda los 13 MB.
- El gateway lo atiende el proceso principal (multiplex): **no** hay un `hermes-gateway` propio del
  perfil, así que no hay que arrancar ni parar nada aparte.
- **`strata-local`** (17/11/2026): atajo **`strata-local`** (`~/.local/bin/strata-local`). Es una copia
  del principal con el modelo del motor local de Strata; sirve para que la compactación caiga al 50 %
  del motor (66.428) como recomienda el fabricante, imposible en la config global por el suelo
  raise-only del compresor (por debajo de 512 K de ventana nunca compacta antes del 75 %). **No se
  llama `strata` a propósito**: `hermes profile create` crea un atajo con el nombre del perfil y
  `strata` ya es el binario del motor. Se le retiraron `google_token.json` y `ms_token.json` que copió
  `--clone-all`: dos copias del mismo token de refresco pueden invalidarse entre sí. Reconstruible con
  `hermes profile create strata-local --clone-all` + los `hermes -p strata-local config set` de la
  skill `strata-hermes-local`. Ojo: `--clone-all` copia también caché y perfil de navegador (el perfil
  ocupa ~9,7 GB). Tiene la misma configuración de Strata que el principal: alias `strata` y
  `strata-compact`, y `providers.strata.models` con los dos modelos.

---

## Credenciales y claves de API

- Las claves viven en `~/.hermes/.env` y los tokens OAuth de proveedores en `~/.hermes/auth.json`. `~/.hermes/shared/nous_auth.json` guarda el token del Portal Nous (access + refresh).
- Las de **Google** son tres ficheros sueltos en la raíz del perfil y viajan a `credenciales/` con 0600: `google_token.json` (sin él no hay Gmail, Calendar, Drive ni Docs), `google_client_secret.json` (sin él no se puede volver a consentir) y, si existe, `gmail-app-password.txt` (contraseña de aplicación del plan B por SMTP; en Linux puede no estar y entonces el plan B simplemente no se activa). `restore.sh` los devuelve a su sitio con 0600.
- **SÍ deben estar** dentro del tarball de `~/Config/hermes/backups/hermes/`: es la copia de restauración y las necesita. Por eso el tarball se crea con `umask 077` + `chmod 600` y su directorio con `chmod 700`.
- **NUNCA** deben estar en `~/Documentos/dotfiles/`. Esa es la frontera real.
- **Ojo con `config.yaml`**: es el único fichero que se copia a dotfiles byte a byte y aun así puede llevar credenciales (p. ej. el bloque `mcp_servers.gmail` con `client_id`/`client_secret`). Desde el 01/12/2026 la sección 13 de `backup-hermes.sh` los **redacta** en la copia publicada (`REDACTADO-EN-DOTFILES`) por nombre de fichero y de clave. La copia de `~/Config/hermes/` sigue intacta: el `cmp -s` de la verificación 14 no se toca.
- `~/scripts/pre-commit-secretos.sh` del repo (enlazado a `.git/hooks/pre-commit`) **bloquea el commit** si lo preparado lleva credenciales. Cualquier `git commit` que se salte ese aviso es un error: primero se sanea, luego se commitea.
- Antes de commitear la copia de dotfiles, verificar:

```bash
cd ~/Documentos/dotfiles
git grep -nIP '(GOCSPX-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{30,}|[0-9]{10,}-[a-z0-9]{25,}\.apps\.googleusercontent\.com|(nvapi-|oc_sk_)[A-Za-z0-9_-]{15,}|(^|[^A-Za-z0-9])sk-[A-Za-z0-9]{25,}|AEMET_API_KEY=[A-Za-z0-9]{15,}|NVIDIA_API_KEY=[A-Za-z0-9_-]{15,}|OPENCODE_GO_API_KEY=[A-Za-z0-9_-]{15,}|"refresh_token"[[:space:]]*:)' -- ':(exclude)*.md'
```

Si devuelve algo, NO hacer commit/push y sanear el fichero.

**Incidente del 01/12/2026 (para que no se repita)**: GitHub Push Protection rechazó un push porque `hermes/sesion-hermes/config.yaml` llevaba el `client_secret` del MCP de Gmail; el filtro de entonces no buscaba `GOCSPX-`. Y desde el 25/09/2026 había un `refresh_token` de Google Drive (acceso completo) en la historia pública de `rclone/`. Se purgó con `git filter-repo` (rama `main` reescrita, 42 commits) y la refuerza el hook. Lección: **un secreto que llegó a un repo público se considera comprometido**; se revoca, no se confía en borrarlo.

---

## Procedimientos

### Backup manual
```bash
bash ~/Config/hermes/backup-hermes.sh
```
Antes de copiar nada ejecuta `check-setup-completo.sh`; si el esquema no está correcto, el backup se **aborta** para no guardar un setup defectuoso.

### Sincronización + backup (lo normal)
```bash
bash ~/Config/hermes/sync-hermes.sh          # con salida
bash ~/Config/hermes/sync-hermes.sh --quiet  # vía systemd
```
El respaldo es **siempre** del perfil principal `~/.hermes`. Si `HERMES_HOME` apunta a un perfil secundario (`~/.hermes/profiles/<perfil>`), `sync-hermes.sh` y `backup-hermes.sh` salen con código 3 y no tocan nada; para respaldar un perfil a propósito, `SYNC_PERMITIR_PERFIL=1`. Motivo: un respaldo lanzado desde una sesión de un perfil (24/10/2026) dejó `sesion-hermes/` y el tarball con la configuración de ese perfil.

**Una pasada de `backup-hermes.sh` (y por tanto de `sync-hermes.sh`) hace TODO esto, en orden, y solo termina en verde si todo pasa** (17/11/2026):

| Paso | Qué comprueba |
|---|---|
| 0 | `check-setup-completo.sh`: sintaxis, shellcheck, instalador, ficheros origen, permisos y herramientas del esquema. Si falla, no se archiva nada |
| 1–13 | Refresca `sesion-hermes/`, `documentos/`, `dual-boot/`, `parches/` y `units/`; archiva `~/.hermes` (whitelist de datos, nunca binarios) con credenciales 600; genera `restore.sh`; tarball 600; retención y poda; copia saneada en `dotfiles/hermes/` |
| 14 | **Verificación dura del tarball contra la config viva**: permisos 600, tamaño, nº de entradas, `config.yaml` y `AGENTS.md` byte a byte iguales a los vivos (sha256), `.env`/`auth.json` con 600, `profiles/` ausente, `sesion-hermes/config.yaml` igual al vivo y copia de dotfiles sin claves de API |
| 15 | **Auditoría sin el vault** (`hermes-auditoria-manual.sh --sin-espejo`): manual ↔ configuración viva ↔ copias. Debe dar 0 desfases; si no, el paso 16 no se ejecuta |
| 16 | **Espejo del vault de Obsidian** (`espejo-vault.sh`), **solo si el paso 15 dio verde**: primero se valida, después se publica (13/12/2026) |
| 17 | **Auditoría final completa**, ya con el vault refrescado: comprueba que las notas publicadas son fieles al origen. Sin ella no hay verde |

Códigos de salida: `0` conforme · `1` fallo del backup/`check-setup` · `3` perfil secundario · `4` documentación desfasada (el backup se hizo, pero el manual miente: corregir y repetir) · `5` espejo de Obsidian fallido (típico: MEGA sin montar) · `6` tarball no conforme a la config viva. Detalle completo de la última pasada en `~/Config/hermes/logs/backup-ultimo.log`; resumen en `~/Config/hermes/sync.log`. El timer `hermes-sync.timer` pasa `--quiet` cada 30 min, así que un código distinto de 0 solo se ve en esos dos logs.

### Instalación desde limpio
```bash
bash ~/Config/hermes/setup-hermes-completo.sh                 # completo (voz + LM Studio + dock)
bash ~/Config/hermes/setup-hermes-completo.sh --con-modelos    # además baja los ~21 GB de modelos
bash ~/Config/hermes/setup-hermes-completo.sh --sin-externos   # solo config, datos y esquema
```
Instala Hermes si falta, restaura el último tarball (o `sesion-hermes/`), recoloca los scripts de voz y verifica `config.yaml`, `.env`, `auth.json`, `SOUL.md`, `memories/` y `skills/`. Repone además lo que no cabe en el tarball: el stack de voz (PASO 5c), LM Studio con su ajuste de contexto y la entrada ancla del dock (PASO 5d) — ver [Requisitos externos](#requisitos-externos-no-viajan-en-el-tarball). Los modelos de LM Studio solo se descargan con `--con-modelos` o confirmándolo por teclado; `--sin-externos` omite los PASOS 5c y 5d (útil sin NVIDIA, sin red o para pruebas).

### Al modificar la configuración de Hermes
1. Los cambios se hacen en `~/.hermes/` (activo) con `hermes config set` (nunca a mano en `config.yaml`).
2. Ejecutar `bash ~/Config/hermes/sync-hermes.sh` → refresca `sesion-hermes/` y regenera el tarball.
3. Si el cambio afecta a la restauración, actualizar `sesion-hermes/setup-hermes-completo.sh`.
4. Si el cambio toca el esquema (un fichero, una unidad, un alias, una skill), actualizar este documento y pasar `hermes-auditoria-manual` hasta que salga **sin desfases**.

---

## Restauración

Desde un tarball:
```bash
mkdir -p /tmp/restore-hermes
tar -xzf ~/Config/hermes/backups/hermes/hermes-backup-AAAAmmdd-HHMMSS.tar.gz -C /tmp/restore-hermes
bash /tmp/restore-hermes/hermes-backup-*-restore.sh
hermes doctor
```

El `restore.sh` restaura la configuración y los datos en `~/.hermes/`, devuelve `.env` y `auth.json` a su sitio con permisos 600 y repone los scripts de voz en `~/.local/bin/`. El tarball incluye bajo `esquema/` el propio instalador, el parche del CLI, las unidades systemd (incluidas las del dual boot) y el esquema de dual boot.

---

## Requisitos externos (no viajan en el tarball)

El tarball pesa ~1 MB: lleva configuración, datos y scripts, pero **no** las dependencias pesadas ni los paquetes del sistema. Para que una instalación desde limpio quede igual que este equipo hay que reponerlas aparte. El instalador ya lo hace (PASOS 1, 5c y 5d).

| Pieza | Dónde vive | Cómo se repone |
|---|---|---|
| Paquetes del sistema | pacman | `sudo pacman -S --needed python313 cmake cuda ffmpeg sox nodejs` |
| Stack de voz: venv de Kokoro + modelos y whisper.cpp con CUDA + modelo | `~/.local/share/tts-local/`, `~/.local/share/kokoro/`, `~/.local/share/whisper-cpp/` | `bash ~/Config/hermes/instalar-stack-voz.sh` (~1,5 GB; whisper lo delega en `~/Config/opencode/bootstrap-ocv.sh`) |
| LM Studio (app) | `/usr/bin/lm-studio` (paquete AUR `lmstudio-bin`) | El setup lo instala solo con `yay`/`paru` (`-S --noconfirm --needed lmstudio-bin`; pedirá sudo). A mano: `yay -S lmstudio-bin` |
| Modelos de LM Studio (alias `local`, `local-qwen35`, `local-gemma`) | `~/.lmstudio/models/` (~20 GB) | `lms get qwen3.8-9b@q6_k`, `lms get qwen3.5-9b@q6_k`, `lms get google/gemma-4-e4b@q4_k_m` — o `setup-hermes-completo.sh --con-modelos` (sin preguntar) |
| `defaultContextLength` de LM Studio ≥ 65536 | `~/.lmstudio/settings.json` | El setup lo ajusta a 81920 (con copia `.bak`); sin él Hermes rechaza el modelo local como principal |
| Entrada ancla del dock de GNOME en XWayland | `~/.local/share/applications/hermes.desktop` | La crea el PASO 5d (temporal, hasta que entre el PR upstream #129373) |
| Gateway de mensajería | unidad `hermes-gateway.service` | `hermes gateway start` (el CLI crea y habilita la unidad) |

Comprobar sin instalar nada:
```bash
bash ~/Config/hermes/instalar-stack-voz.sh --comprobar
bash ~/Config/hermes/check-setup-completo.sh   # su sección 8 avisa de lo que falte
```

⚠️ Al probar el instalador con un HOME aislado (`HOME=/tmp/x bash setup-hermes-completo.sh`), si se invoca el CLI real con ese HOME, **se reescriben los shims del runtime real** (`~/.hermes/hermes-agent/.hermes/bin/hermes` y `hermes-acp`) apuntando al python del HOME de prueba, y `hermes` deja de arrancar. En pruebas: pon un `hermes` simulado en el `PATH` o revisa `head -2` de esos shims después y restaura la ruta real (`~/.hermes/tools/python-*/bin/python3`).

---

## Automatización (systemd)

Unidades de usuario del esquema (copia en `~/Config/hermes/units/`; las del dual boot, en `dual-boot/systemd-user/`):

| Unidad | Qué hace |
|---|---|
| `hermes-sync.service` + `.timer` | sincroniza `sesion-hermes/`, la copia saneada de dotfiles y regenera el tarball cada 30 minutos (`OnBootSec=5min`, `OnUnitActiveSec=30min`) |
| `hermes-conversaciones-backup.service` + `hermes-conversaciones-backup.timer` | respalda el **histórico de conversaciones** (`state.db`, ~200 MB), que no entra en el tarball ni viaja en el dual boot: copia consistente con `sqlite3 .backup` (incluye el WAL), `integrity_check` = ok, zstd -19 (197 MB → 44 MB), sha256, retención de 7 y copia externa en `Backups-Hermes/conversaciones/` del Seagate (fuera de `HermesSync`). Diario 21:30, `Persistent=true`. Script: `backup-conversaciones.sh` (`--forzar` salta el atajo de la hora; sale 3 si `HERMES_HOME` es un perfil secundario) |
| `lm-studio-app.service` | LM Studio en **modo servicio (sin ventana)**, sirviendo el API local en el 1234 |
| `lm-studio-gui.service` | LM Studio **con ventana**, a demanda con el atajo `lm-studio-gui` (no se habilita) |
| `lm-studio-watchdog.service` + `.timer` | vigila el «servidor mudo» de LM Studio cada 5 min |
| `hermes-nvidia-aliases.path` + `.service` | recompone los alias NVIDIA cuando cambia el whitelist de OpenCode |
| `hermes-ready-notify.service` | aviso por Telegram cuando el gateway está listo (sección propia más abajo) |
| `hermes-cierre-notify.service` | vigilante: avisa por Telegram cuando el gateway se cierra (sección «Aviso de cierre del gateway») |
| `hermes-cierre-apagado.service` | aviso por Telegram al apagar, reiniciar o cerrar sesión (misma sección) |
| `hermes-auto-update.service` + `.timer` | actualiza Hermes solo los domingos de madrugada: comprueba release, actualiza con snapshot previo, re-niega la telemetría y avisa por Telegram (sección propia más abajo) |
| `hermes-dual-sync-{import,export,apagado}.service` + `.timer` | estado compartido con Windows (ver «Dual boot») |
| `hermes-renumerar.service` + `hermes-renumerar.timer` | renumera el orden de las sesiones cada minuto (`display_order`) para que la app no «corte» la conversación (ver «Dual boot») |
| `hermes-alternar-modelos.{service,timer}` | cada 10 min sondea `deepseek-v4.1-flash` y `mimo-v2.6-flash` (2 de 3 intentos para darlo por viable) y deja como primario al que responda, con prioridad fija para deepseek; si ninguno va, no toca nada. Script: `~/.hermes/scripts/alternar-modelos.py` (entra en el tarball como `scripts/`), log en `~/.hermes/logs/alternar-modelos.log`. Por eso `model.default` puede aparecer en `mimo-v2.6-flash` aunque el preferido sea deepseek: es el relevo automático, no un cambio a mano |
| `hermes-gateway.service` | **del propio Hermes**, no del esquema: la recrea `hermes gateway install` |

```bash
systemctl --user status hermes-sync.timer
systemctl --user list-timers hermes-sync.timer
systemctl --user list-timers hermes-conversaciones-backup.timer
tail -20 ~/Config/hermes/logs/conversaciones.log   # histórico de conversaciones (state.db)
tail -20 ~/Config/hermes/sync.log
```

Retención: `LOG_RETENTION_DAYS` (por defecto 30 días) y poda diaria (se conserva el último tarball de cada día).

---

## Arranque del gateway y la red

El gateway arranca en `default.target`, antes de que el wifi tenga ruta y DNS. `After=network-online.target` **no basta**: en systemd de usuario ese target no espera a la red real. Sin más, los primeros 8 intentos contra Telegram fallaban con `Temporary failure in name resolution` —también contra las IPs literales, porque aún no había ruta— y cada arranque dejaba ~12 WARNING en `errors.log` (766 acumulados entre el 28/09 y el 18/10/2026, sin pérdida real de mensajes: el polling solo empieza al conectar).

- Drop-in `~/.config/systemd/user/hermes-gateway.service.d/10-esperar-red.conf` (copia canónica en `units/hermes-gateway.service.d/`): `ExecStartPre` que espera hasta 60 s a que haya ruta IPv4 por defecto **y** el DNS resuelva. Sale **siempre 0**, para no impedir el arranque si la red no llegase.
- Drop-in `~/.config/systemd/user/hermes-gateway.service.d/20-cua-wayland.conf` + `~/.config/environment.d/60-cua-wayland.conf` (copias en `units/hermes-gateway.service.d/` y `dual-boot/systemd-user/`): ponen `CUA_DRIVER_RS_ENABLE_WAYLAND=1` para que el control de escritorio (`computer_use`) funcione en la sesión Wayland pura. Hacen falta **las dos**: el drop-in para el gateway y `environment.d` para el `serve` que lanza la app de escritorio (hereda el entorno de la sesión gráfica, no el de systemd). Se aplica al reiniciar el gateway y al cerrar/abrir sesión, respectivamente; `daemon-reload` basta para que el user manager lo vea (`systemctl --user show-environment`). Con la variable se obtiene **captura por portal XDG** (un consentimiento por sesión) y árbol AT-SPI; el input global sigue bloqueado en GNOME hasta instalar el helper `wayland-helper/winrects@cua` del propio driver (en GNOME 51 su `metadata.json` declara hasta 50, así que hay que añadir la versión y reiniciar sesión). Además hace falta `ELECTRON_ENABLE_ACCESSIBILITY=1` (también en los dos ficheros de entorno): sin ella Electron expone solo el marco, `get_window_state` devuelve 1 elemento y no hay nada que pulsar. WinRects se instala copiando `wayland-helper/winrects@cua` a `~/.local/share/gnome-shell/extensions/` y añadiéndolo a `org.gnome.shell enabled-extensions` con `gsettings` (`gnome-extensions enable` no la ve hasta que el shell la escanea en el siguiente inicio de sesión); en este equipo (GNOME 51.1) hubo que añadir `"51"` a su `metadata.json`, que declaraba hasta 50, y **ya está instalada y activa**. Límite conocido del driver en este equipo: **no tiene mapeada la tecla de la coma**, así que `Ctrl+,` no se puede enviar por `computer_use` (`no evdev keycode mapping for key 'comma'`), aunque `Ctrl+K`, los clics por coordenadas y `type_text` sí funcionan. Sin la variable, `computer_use` devuelve «window discovery returned no windows» y la captura falla con X11 `GetImage`.
- El bloque de `units/` de `setup-hermes-completo.sh` copia el drop-in aparte (el `cp` de unidades no entra en subdirectorios).
- Comprobado el 18/10/2026: arranque limpio, conexión al primer intento y **0 WARNING**.

## Aviso de arranque del gateway

Antonio quiere saber cuándo queda disponible Hermes al encender o reiniciar el PC.

- Script: `~/.local/bin/hermes-ready-notify.sh` (viaja en `extras/bin/` del tarball y de `sesion-hermes/`).
- Unidad: `hermes-ready-notify.service` (`oneshot`, `After=hermes-gateway.service`, `WantedBy=default.target`; copia en `units/`).
- Flujo: espera hasta `HERMES_READY_TIMEOUT` (180 s por defecto) a que el servicio del gateway esté `active` **y** el log muestre la conexión de Telegram posterior al arranque; entonces envía el mensaje por la API de Telegram al `TELEGRAM_HOME_CHANNEL` del `.env`. El token nunca va en `argv` (se pasa a `curl` por stdin) para que no aparezca en `ps` ni en los logs.
- **El mensaje escueto del gateway está desactivado**: `platforms.telegram.gateway_restart_notification: false` en `~/.hermes/config.yaml`. Ese «Gateway online» corto (`gateway.startup.online`) lo manda el propio gateway al arrancar si queda marcador de reinicio planificado (`~/.hermes/.restart_pending.json` / `.restart_notify.json`) y, cuando salía, **sustituía** al aviso completo (el script callaba para no duplicar). Con la clave en `false` el script avisa siempre que arranca el equipo. Si algún día se vuelve a poner a `true`, hay que devolver al script el antiguo `exit 0` cuando exista marcador, o llegarán dos mensajes.
- Prueba real: `systemctl --user start hermes-ready-notify.service` (envía el mensaje) o `DRY_RUN=1 ~/.local/bin/hermes-ready-notify.sh` (lo imprime sin enviarlo). Para componerlo sin esperar a que el gateway se conecte (p. ej. con el marcador de reinicio nativo presente) hay `HERMES_READY_FORZAR=1`, el equivalente a `HERMES_READY_FORZAR` del aviso de Windows. **Nunca reiniciar `hermes-gateway` desde una sesión propia del gateway**: el drain espera al turno en curso y acaba en SIGTERM a los 70 s.
- **El aviso lleva además el mantenimiento del arranque** (por eso se revisa siempre al empezar a trabajar y no hay que preguntarlo):
  - `🔄 Update`: resultado de `hermes update --check` (solo lectura: un `git fetch`, no toca nada). «al día (canal stable)» o «⬆️ HAY ACTUALIZACIÓN — N commits behind…». **Quien instala es `hermes-auto-update.timer`** los domingos a las 04:30 (sección «Actualización automática de Hermes»); este aviso sirve para saber que hay release nueva antes de esa fecha.
  - `🤝 Dual boot`: última importación (`~/.hermes/.dual-sync/estado.json`), si `HermesSync/NOTA-PARA-LINUX.md` ha crecido desde el arranque anterior (marca en `~/.hermes/state/arranque-nota.size`; la nota se acepta como vista al avisarla) y cuántos encargos de `HermesSync/linux/encargos/` siguen sin estar en `~/.hermes/state/encargos-hechos.json`.
  - `🛠️ Parche del CLI`: **solo aparece si NO está aplicado** (el resto de arranques callan). El parche local Ctrl+Q/Ctrl+C vive fuera de git: tras un `hermes update` el autostash puede dejarlo aparcado y las teclas dejan de cortar la locución. Se comprueba con `hermes-parche-ctrlq estado` (exit 0 = aplicado) y, si falla, el aviso lo dice con el comando para revisarlo.
  - `🔄/⚠️ Import de arranque`: si el estado que publicó Windows se **integró** en este arranque. Lo resuelve `~/Config/hermes/dual-boot/verificar-import-arranque.sh` (equivalente Linux de `windows/verificar-import-arranque.ps1`; también como `hermes-verificar-import-arranque`): lee `HermesSync/logs/cachyos.log` desde `uptime -s` y reconoce el `📥 Importando estado de '<equipo>'…` + `✅ Importado`, `Sin novedades de…`, «lo publicó este mismo equipo», `No he podido integrar…` y los avisos de «sin integrar». Códigos 0 (integrado o sin novedades), 1 (pendiente o import sin terminar), 2 (no consta importación desde el arranque), 3 (no se pudo comprobar). El import lo hace `hermes-dual-sync-import.service`, que es `Before=hermes-gateway.service`; aun así el verificador reintenta 30 s por si aún está en curso.
  - Queda registrado en `~/Config/hermes/logs/arranque-linux.log`, que es lo primero que se mira al empezar sesión. Es registro local: `logs/` no viaja en el tarball.
- Detalle completo: skill `hermes-gateway-startup-alert`.

## Aviso de cierre del gateway

El mismo aviso de cierre que Antonio ya tenía en Windows (09/12/2026): cuando el gateway se cierra
llega un mensaje a Telegram, y también al apagar o reiniciar el equipo. Hermes **no tiene evento de
cierre** (`gateway/hooks.py` solo ofrece `gateway:startup`, `session:*` y `agent:*`), así que se
observa desde fuera con dos piezas:

- `hermes-cierre-notify.sh` + `hermes-cierre-notify.service` (`simple`, `Restart=always`): vigilante.
  Mira **presencia** (`pgrep -f 'gateway run'` sin filtrar por nombre de ejecutable, más el estado
  del servicio) y, cuando el gateway desaparece, espera 30 s; si no vuelve, avisa «Hermes se ha
  cerrado en Linux». Si vuelve, era un reinicio (`hermes update`, `/restart`) y calla. Al terminar se
  rearma solo, así que no hace falta lanzador en el arranque. Log común: `~/.hermes/logs/cierre-notify.log`.
- `hermes-cierre-apagado.sh` + `hermes-cierre-apagado.service`: aviso de apagado/reinicio/cierre de
  sesión. La unidad está activa toda la sesión (`oneshot` + `RemainAfterExit=yes` + `ExecStart=/bin/true`)
  y su **`ExecStop`** es el que envía; `Before=shutdown.target hermes-gateway.service`, para que salga
  antes de que paren el gateway. Equivale a la ventana `WM_QUERYENDSESSION` del vigilante de Windows.
  - **`WantedBy=shutdown.target` NO se ejecuta en el user manager.** Comprobado en el apagado del
    09/12/2026 a las 08:35: `shutdown.target` se alcanzó y la unidad que colgaba de él
    (`hermes-dual-sync-apagado.service`) no llegó a arrancar. Por eso el aviso va por el `ExecStop` de
    una unidad ya activa, que systemd para como a todas.
  - **Guardas**: marca con el `boot_id` (un mensaje por arranque), y solo avisa si en la cola hay un
    `shutdown.target` (`systemctl --user list-jobs`); sin él es una parada a mano y calla. Deja
    `~/.hermes/state/cierre-aviso.ts` para que el vigilante no mande un segundo «se ha cerrado».
  - Presupuesto corto a propósito (2 intentos, `--max-time 5`, `TimeoutStopSec=20`): no puede
    retrasar el apagado.
- **Probar sin apagar**: `touch ~/.hermes/state/cierre-prueba` + `systemctl --user stop
  hermes-cierre-apagado.service` (el mensaje sale etiquetado «PRUEBA (no es un apagado real)» y **no**
  consume la marca del arranque; borrar el fichero después). Para el vigilante, `DRY_RUN=1` y
  `CIERRE_PATRON`/`CIERRE_UNIDAD` apuntando a un `sleep` con argv falso. Toda prueba va etiquetada:
  un mensaje que llega no demuestra nada si no se cruzan hora, `message_id` y log.
- Límite real, sin adornos: un apagón seco (botón mantenido, corte de luz) no avisa; hibernar tampoco,
  y es correcto. Detalle completo y trampas: skill `hermes-gateway-startup-alert`.

## Actualización automática de Hermes

Hasta el 23/10/2026 cada update era una decisión de Antonio; desde entonces lo aplica solo el timer y el aviso de arranque queda como información previa.

- Script: `hermes-auto-update.sh` (vivo en `~/Config/hermes/`, copia en `sesion-hermes/`). Admite `--dry-run`, que hace el `--check` y no instala.
- Unidades: `hermes-auto-update.service` (`oneshot`) + `hermes-auto-update.timer` (copia en `units/`): `OnCalendar=Sun *-*-* 04:30:00`, `Persistent=true` (si el equipo estaba apagado se hace en el arranque siguiente) y `RandomizedDelaySec=15m`.
- Flujo: `hermes update --check` → si no hay release nueva **termina sin tocar el gateway** (no se reinicia por rutina); si la hay, `hermes update --yes` (snapshot `quick`, autostash y restauración del parche Ctrl+Q, reinicio del fleet con drain-first), vuelve a poner `telemetry.shared_metrics.{send,enabled}` en `false` —una migración de config podría reactivarla—, **comprueba los parches de voz y teclas** con `verificar-voz-teclas.sh` (Ctrl+C y Ctrl+Q cortan la locución, un corte no repite el audio; si el update dejó el árbol limpio reaplica `parches/ctrl-q-corta-audio.patch` y recompila el escritorio) y avisa por Telegram con la versión antes/después, el estado de esos parches o el fallo y la ruta del log.
- La unidad es **hermana** del gateway, no hija: así sobrevive al reinicio que ella misma provoca. Un update lanzado desde dentro del gateway (cron o terminal del agente) muere con el `KillMode` del cgroup y necesita `--no-gateway-restart`.
- Log: `~/Config/hermes/logs/auto-update.log` (además de `journalctl --user -u hermes-auto-update`).
- A mano sigue valiendo lo de siempre: `hermes update --plan` antes de lanzarlo, y no cerrar la sesión del agente para «aplicar» el código.

## Versión instalada y software del entorno

Estado comprobado el 14/12/2026. Es lo que contrasta el bloque 11 de `hermes-auditoria-manual`; hasta el 13/12 la auditoría **no** miraba la versión y podía dar «SIN DESFASES» con este manual en una release anterior.

| Qué | Valor vivo |
|---|---|
| Hermes | v1.0.4 (2026.9.24) · stable · local 3158e0779add |
| Clon de hermes-agent (`git describe`) | 3158e0779a · etiqueta `v1.0.4` |
| Parche del CLI archivado | parches/ctrl-q-3158e0779a.patch, idéntico a la copia viva `parches/ctrl-q-corta-audio.patch` |

- **Tras cada `hermes update` hay que actualizar esta tabla.** La auditoría exige que la etiqueta (`v1.0.4`) y el commit (`3158e0779a`) aparezcan **literalmente** aquí y que el commit coincida con el clon (`git -C ~/.hermes/hermes-agent rev-parse --short=10 HEAD`); si no, el backup sale 4 en vez de verde.
- El parche se archiva con el commit en el nombre (`parches/ctrl-q-<commit>.patch`) y `parches/ctrl-q-corta-audio.patch` es la copia que aplica `hermes-parche-ctrlq`; la auditoría comprueba que existe el del commit vivo y que las dos son **idénticas** byte a byte.
- **Python del instalador y Node** no se documentan aquí sino en el inventario del equipo (`SISTEMA-CACHYOS.md`, sección 2), que es donde la auditoría los busca: `3.14.9` y `v22.24.0` a 16/12/2026.

---

## Voz local (Kokoro TTS + whisper STT)

Todo local y en CUDA, sin nube (skill `hermes-voz-local-gpu`):

- **TTS**: proveedor de tipo comando en `tts.providers.kokoro` de `~/.hermes/config.yaml` → `~/.local/bin/kokoro-tts --text-file {input_path} --out {output_path} --voice {voice}`, voz `ef_dora` (española), salida WAV y `tts.provider: kokoro`.
- **STT**: `~/.local/bin/whisper-stt` (envuelve el build CUDA de whisper.cpp, modelo `ggml-large-v3-turbo-q5_0.bin`, idioma `es` por defecto) declarado como proveedor STT de tipo comando. `hermes-voz` arranca el CLI e inyecta `/voice on`.
- Los scripts (`kokoro-tts`, `whisper-stt`, `whisper-cli`, `hermes-voz` y, si están, `speak-kokoro*`) viajan en `extras/bin/` del tarball y de `sesion-hermes/`. **El modelo y el binario de whisper.cpp no** (viven en `~/.local/share/whisper-cpp/`): una instalación desde limpio repone los scripts, pero hay que volver a descargar el modelo.
- **Ruta del modelo de whisper**: `whisper-stt` busca `~/.local/share/whisper-cpp/models/ggml-large-v3-turbo-q5_0.bin`; el bootstrap de OpenCode (`~/.config/opencode/bootstrap-ocv.sh`) lo descarga en la **raíz** de `whisper-cpp/`. El wrapper acepta las dos rutas (fallback a la raíz si no está en `models/`) y aquí hay un enlace duro en `models/` para que también lo vea `check-setup-completo.sh`. Si el STT dice `whisper-stt: falta el modelo …`, es esto: comprobar con `bash ~/Config/hermes/instalar-stack-voz.sh --comprobar`.
- La locución se corta con `ctrl+q` (solo calla la voz) o `ctrl+c` (corta e interrumpe el turno): ver «Parches locales del CLI».
- **Locución automática en la app de escritorio** (verificado el 22/10/2026): el interruptor **no** es `voice.auto_tts` (eso es del gateway de mensajería); es un ajuste **local de la app**, `hermes.desktop.autoSpeakReplies`, guardado en su `localStorage` (`~/.config/Hermes/Local Storage/leveldb`). Viene en `false` y la app solo lo siembra desde `voice.auto_tts` si **nunca** se ha tocado (`readKey(KEY) !== null`). Se activa en **Ajustes → Voz → Texto a voz → «Leer respuestas en voz alta»**. Si la UI no responde a los clics sintéticos, la vía fiable es escribir la clave en el perfil con la app **cerrada**: copia del LevelDB, `put` de `_file://\x00\x01hermes.desktop.autoSpeakReplies` con el valor `\x01` + `true` (lector/escritor con `classic-level` de Node) y reabrir. **Verificación objetiva**: leer la clave del perfil (ver el interruptor en pantalla no basta, puede no haberse guardado) y comprobar que `agent.log` registra `tools.tts_tool: TTS audio saved …` al responder.
- **Salida de audio del escritorio**: el sink por defecto es `alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink` (62 %, sin mute); la locución sale por ahí y Antonio la oye. Si el stream está activo (`pactl list short sink-inputs`) y no se oye, el problema está aguas abajo (entrada SPDIF del amplificador), no en Hermes.
- **Visión (imágenes adjuntas)** (22/10/2026): `auxiliary.vision` fijado a `opencode-go / deepseek-v4.1-flash` con `timeout: 240`. Antes estaba en `provider: auto` con modelo vacío y **cada captura se colgaba 120 s** (`Auxiliary vision … timed out after 120.0s … fallbacks exhausted`) y acababa en `APITimeoutError`; ese timeout era del cliente auxiliar, no del modelo principal. DeepSeek lee imágenes, así que no hace falta un modelo aparte; el registro para diagnosticarlo es `~/.hermes/logs/errors.log`.

---

**Aviso de cierre (22/10/2026, v2)**: Hermes no tiene evento de cierre (`gateway/hooks.py` solo define `gateway:startup`, `session:*` y `agent:*`), así que el aviso se da **desde fuera**: `windows/hermes-cierre-notify.ps1` vigila si hay proceso de gateway y manda un Telegram cuando desaparece (`🔌 Hermes se ha cerrado en Windows (hora HH:mm)…`). Si en **30 s** vuelve a aparecer otro gateway (un `restart` o un update) **no avisa**: distingue cierre de reinicio. El lanzador `Hermes_CierreNotify.vbs` va en Inicio y los encargos `windows/encargos/23-aviso-cierre-gateway.ps1` y `24-aviso-cierre-v2.ps1` lo instalan y lo relanzan. ⚠️ **La v1 solo miraba procesos `python.exe` y no dejaba rastro de su arranque**: si el gateway corre con otro nombre nunca lo veía, y sin log no había forma de saber si se había ejecutado. La v2 mira la línea de comandos de **todos** los procesos, espera hasta 6 h y escribe `vigilante iniciado (pid …)` en `logs\cierre-notify.log` al arrancar: esa línea es la prueba de que corre. Limitaciones reales: un apagón seco o un cierre de sesión matan el vigilante con todo lo demás, así que esos casos **no se pueden avisar desde dentro**.

## Comprobar qué modelos son viables como agente

`hermes-modelos-viables` (`hermes-modelos-viables.sh` + `hermes-modelos-viables.py`, atajo en `~/.local/bin`) aplica la misma metodología que el `check-nvidia-whitelist.sh` de su esquema (`~/.config/opencode/check-nvidia-whitelist.sh`): un modelo sólo sirve como agente si responde con HTTP 200 real, genera a ≥ 10 tok/s (configurable) y emite **tool calling** de verdad.

```bash
hermes-modelos-viables              # locales de LM Studio + whitelist de NVIDIA
hermes-modelos-viables --local      # solo LM Studio
hermes-modelos-viables --nvidia     # solo NVIDIA
hermes-modelos-viables --modelo qwen3.8-9b --json
```

- Los locales se descubren por **sondeo en vivo** (`http://127.0.0.1:1234/v1/models`), igual que el selector de Hermes: si el servidor de LM Studio no está arrancado (`lms server start`), el proveedor `lmstudio` se queda sin modelos y no aparece utilizable.
- El whitelist de NVIDIA se lee de `~/.config/opencode/opencode.json` (una sola fuente de verdad); las claves salen de `~/.hermes/.env` (`NVIDIA_API_KEY`; `LM_API_KEY` es opcional en LM Studio).
- Log en `~/Config/hermes/logs/modelos-viables.log` (la carpeta `logs/` queda excluida de la copia de dotfiles).

### Modelos en uso

Los modelos se alternan con `/model <alias>`. Los alias viven en `model.aliases` de `~/.hermes/config.yaml` y replican el repertorio de OpenCode (`~/.config/opencode/opencode.json`: whitelist NVIDIA + proveedor `local` + `opencode-go`). En Hermes los alias se consultan **antes** que el catálogo de models.dev, de modo que los modelos NVIDIA retirados no aparecen:

| Alias | Modelo en Hermes | Equivalente en OpenCode |
|---|---|---|
| `local` | `lmstudio/qwen3.8-9b` | proveedor `local` (agentes `local`, `title`) |
| `nvidia` | `nvidia/nvidia/nemotron-3-ultra-550b-a55b` | agente `nvidia` |
| `lightning` | `nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` | whitelist |
| `local-qwen35` | `lmstudio/qwen3.5-9b` | descargado en LM Studio |
| `local-gemma` | `lmstudio/google/gemma-4-e4b` | descargado en LM Studio (único con visión) |
| `multimodal` | `opencode-go/mimo-v2.6-flash` | agente `multimodal` |
| `nemotron-super-vl` | `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` | whitelist |
| `bolt` | `nvidia/nvidia/nemotron-3.5-bolt-e4b` | whitelist |
| `vision` | `nvidia/nvidia/nemotron-3.5-super-vl-120b-a12b` | — (alias propio de Hermes, 07/11/2026) |
| `qwen4-35b-a3b` | `nvidia/qwen/qwen4-35b-a3b` | whitelist |
| `inkling-2-mini` | `nvidia/thinkingmachines/inkling-2-mini` | whitelist |

El alias `glimmer` (`nvidia/meta/muse-glimmer-30b`) se retiró del whitelist y de `model.aliases`; la auditoría del 01/12/2026 lo detectó aún citado en esta tabla y se quitó. El alias `mistral-large-4` (`nvidia/mistralai/mistral-large-4-1t-a52b`) se retiró igual el 16/12/2026: el chequeo quincenal del whitelist lo dio por HTTP 410 Gone y `hermes-nvidia-aliases` lo quitó de `model.aliases` (el whitelist bajó de 5 a 4). Esa misma tarde entraron en el whitelist los dos candidatos que dejó el chequeo —`qwen/qwen4-35b-a3b` (alias `qwen4-35b-a3b`) y `thinkingmachines/inkling-2-mini` (alias `inkling-2-mini`)— tras revisarlos con la metodología (3 pasadas; medianas de 82,6 y 107,2 tok/s; tool calling 3/3 en ambos): whitelist de 6 y 11 alias simples. Ninguno de los retirados se vuelve a añadir sin que vuelva a estar en `opencode.json`.

> **Los tres alias de valor objeto viven fuera de esta tabla** (no los lee el script de auditoría ni viajan en el export a Windows): `flashnext` → `qwen3.8-flash-next` en `:1919` (llama.cpp); `strata` → `qwen3.8-flash-next-iq3_xxs` y `strata-compact` → `qwen4-35b-a3b-compact`, los dos en `:8090` (motor Strata). **`vision` (restaurado el 07/11/2026 a petición de Antonio) apunta al mismo modelo que `nemotron-super-vl`**, porque el histórico `meta/llama-3.2-11b-vision-instruct` ya no existe en el catálogo de NVIDIA y su sucesor `meta/llama-3.2-90b-vision-instruct` está en catálogo pero devuelve 504/timeout con imagen (probado con un PNG 256×256). El `120b-a12b` contesta a la imagen en ~1,4 s y acierta; Hermes lo marca `supports_vision = True`. No lo retira `hermes-nvidia-aliases` (no está en su estado `state/nvidia-aliases.json`, que gestiona solo los del whitelist, hoy 6).

**Strata (`:8090`, proveedor `strata`, 16/12/2026)**: el motor local tiene **dos modelos instalados** que no caben a la vez: `qwen3.8-flash-next-iq3_xxs` (alias `strata`, preset `iq3xxs-128k`, 1 slot) y `qwen4-35b-a3b-compact` (alias `strata-compact`, preset `compact-128k`, 3 slots). Se cambia con `strata-switch status|iq3xxs|compact` (`~/.local/bin/strata-switch`) y el motor está **apagado** por defecto (ningún motor local arranca solo). En `config.yaml`, `providers.strata` lleva `context_length: 131072`, `discover_models: true`, `request_timeout_seconds: 900`, `stale_timeout_seconds: 600`, `capabilities: {vision: true, tools: true}` y `models` con los dos ids y `supports_vision: true`; `agent.reasoning_overrides` los deja en `low`. Trampa: `:8090/v1` acepta cualquier `model` y responde con el que esté cargado, así que tras `strata-switch` hay que mirar `strata-switch status` y no fiarse del alias elegido. Hermes no tiene equivalente al `limit.output: 32768` de OpenCode: no fija `max_tokens` por modelo en un proveedor `custom`. Detalle y cifras: nota `strata-modelos-y-cambio` de la memoria compartida y skill `strata-hermes-local`.

Requisito que vive **fuera** del backup de Hermes (es config de LM Studio, no de Hermes): `defaultContextLength` en `~/.lmstudio/settings.json` debe ser ≥ 65536; aquí está en 81920 (valor con el que los tres locales caben juntos en 16 GB: gemma-4-e4b 6,7 GB, qwen3.8-9b 11,5 GB). Hermes exige 64 000 tokens de ventana; con el valor de fábrica (8192) rechaza el local como modelo principal y deja inservible el escalón `lmstudio` de la cadena de respaldo (cae al escalón anterior).

📋 **Inventario del directorio de modelos (10/10/2026)**: `~/.lmstudio/models/` ocupa ~20 GB con los tres modelos en uso: `Qwen/Qwen3.8-9B-Q6_K` (7,1 GB), `Qwen/Qwen3.5-9B-Q6_K` (7,0 GB) y `lmstudio-community/gemma-4-E4B-it-GGUF` (5,0 GB + `mmproj` 946 MB, el único con visión). El 10/10/2026 se **retiró** un cuarto fichero de prueba (`Qwen2.5-Coder-14B-Instruct-Q4_K_M.gguf`, 8,4 GB) que no estaba registrado en el índice de LM Studio ni tenía alias en Hermes. Si vuelve a aparecer un `.gguf` sin registro ni alias, es resto inerte: no entra en el backup (los modelos no viajan en el tarball) y conviene proponer su retirada.

**Regla al cargar un modelo en LM Studio**: primero VRAM limpia (`lms unload --all`, y comprobar que no queda un `llama-server` huérfano con `nvidia-smi --query-compute-apps=pid,used_memory --format=csv`). Con otro modelo residente, una carga que cabe de sobra falla con `cudaMalloc failed: out of memory` — y ese error es engañoso: no significa que la ventana pedida no quepa. Procedimiento y trampas: skill `hermes-cambio-de-modelo`.

### El selector sigue el whitelist de NVIDIA (plugin) y los alias se recompensan solos

`hermes model` y `/model` mostraban los 82 modelos NVIDIA del catálogo. Ahora la lista sale del whitelist de OpenCode, por dos piezas que se mantienen solas:

| Pieza | Qué hace |
|---|---|
| `~/.hermes/plugins/model-providers/nvidia/` | Perfil de proveedor que sustituye al de serie y filtra el catálogo con `providers.nvidia.whitelist` de `~/.config/opencode/opencode.json`. El whitelist se **relee en cada consulta**: si el timer quincenal retira un modelo, la lista de Hermes cambia sola. También alinea la lista curada del repo (`_PROVIDER_MODELS`) para que no se cuelen modelos retirados. |
| `hermes-nvidia-aliases` (`~/Config/hermes/hermes-nvidia-aliases.{py,sh}`, atajo en `~/.local/bin`) | Recompone los alias cortos (`nvidia`, `bolt`, `lightning`…) desde el whitelist: añade los nuevos (nombre derivado, avisado en el log), retira los que salen y nunca toca alias ajenos (`local`, `multimodal`…). Estado en `state/nvidia-aliases.json`, log en `logs/nvidia-aliases.log`. |

- Disparador: la unidad de usuario **`hermes-nvidia-aliases.path`** vigila `~/.config/opencode/opencode.json`: cuando `check-nvidia-whitelist.sh` (días 1 y 16, vía `check-nvidia-whitelist.timer`) reescribe el whitelist, el servicio `hermes-nvidia-aliases.service` recompone los alias al momento. No se ha tocado ninguna unidad de OpenCode.
- A mano: `hermes-nvidia-aliases` (o `--dry-run` para ver qué haría, `--json` para máquinas).
- Las dos unidades tienen copia en `~/Config/hermes/units/` para una reinstalación desde limpio: `cp ~/Config/hermes/units/hermes-nvidia-aliases.* ~/.config/systemd/user/ && systemctl --user daemon-reload && systemctl --user enable --now hermes-nvidia-aliases.path`.
- Si algún día la caché de catálogos está vacía, la primera apertura de `/model` puede mostrar la lista curada del repo hasta que el refresco en segundo plano llega; `/model --refresh` lo fuerza.

### Plugins instalados

En `~/.hermes/plugins/` *(instantánea 13/12/2026)*: 6 carpetas; `plugins.enabled` lista 4 y `plugins.disabled` deja fuera `homeassistant`. `model-providers` no es un plugin de registro, es la carpeta del proveedor propio. El bloque 11 de la auditoría exige que **cada carpeta** esté citada aquí:

| Plugin | Estado | Qué aporta |
|---|---|---|
| `model-providers/nvidia` | activo | sustituye el perfil del proveedor NVIDIA y filtra su catálogo con el whitelist de OpenCode (ver arriba) |
| `google` | activo (v1.0.2) | proveedor de modelos de Google Gemini (plan Google AI Ultra y clave de la API): es lo que pone la fila de Google en `/model` |
| `hermes-mobile-app-connector` | activo (v2.0.2) | «Hermes Mobile»: adaptador de plataforma del gateway y las herramientas `mobile_devices`, `mobile_request_result`, `mobile_calendar_events`, `mobile_calendar_create` y `mobile_reminders_list` |
| `qqbot` | activo (v2.0.0) | adaptador de QQ Bot (API v2): DMs, grupos y guilds, con entrega de cron por canal. Vino del núcleo de Hermes. Sin canal configurado aquí |
| `weixin` | activo (v2.0.0) | adaptador de Weixin / WeChat personal sobre el protocolo de Tencent. Sin canal configurado aquí |
| `homeassistant` | **deshabilitado** (10/10/2026) | del catálogo oficial (v2.0.3): adaptador de plataforma del gateway (eventos de HA por WebSocket; `cron deliver=homeassistant`) y el toolset `homeassistant` (`ha_list_entities`, `ha_get_state`, `ha_list_services`, `ha_call_service`) |

- Las seis entran en el tarball (`plugins/` está en la lista de respaldados).
- `homeassistant` quedó **deshabilitado el 10/10/2026** (`hermes plugins disable homeassistant`; `plugins.disabled: [homeassistant]` y las otras cuatro en `plugins.enabled`). Estaba instalado y habilitado pero **sin credenciales** (`HASS_TOKEN` no estaba en el `.env`) y sin ninguna instancia de HA en la red (`homeassistant.local:8123` no responde). **No se ha desinstalado**: sigue en `plugins/` para cuando se monte Home Assistant. Para reactivarlo: crear un token de larga duración en HA, ponerlo en `~/.hermes/.env` (`HASS_TOKEN`, y `HASS_URL` si no es `http://homeassistant.local:8123`) y `hermes plugins enable homeassistant`. El cambio entra **al reiniciar la sesión**.

### LM Studio: la app y el servicio headless no caben a la vez

`lms server start` levanta un LM Studio **headless** que se queda con el perfil de la app (`~/.config/LM Studio/SingletonLock -> cachyos-<pid>`). Con ese candado vivo, al abrir la ventana de LM Studio su lista de modelos aparece **vacía**, aunque los ficheros, el índice (`model-index-cache.json`), `lms ls` y la API sigan viendo los 4 modelos. Diagnóstico rápido: `ls -la ~/.config/"LM Studio"/SingletonLock` y comparar con `pgrep -af "lm-studio"`.

Receta — ya automatizada, no hay que hacerla a mano: el arranque de sesión usa el **modo servicio** (subsección siguiente) y, para ver la interfaz, el atajo `lm-studio-gui` para ese modo y abre la ventana; al cerrarla vuelve el modo servicio. Tampoco hace falta `lms server start` ni `lms daemon up`: la unidad de arranque ya deja el API sirviendo, y el candado lo gestiona el atajo.

#### La app, bajo systemd de usuario: `lm-studio-app.service` (modo servicio, SIN ventana)

- **Antonio pidió (30/09/2026) que al iniciar sesión no se abra la ventana.** El arranque es ahora `ExecStart=/usr/bin/lm-studio --run-as-service`: el modo servicio oficial («Desktop app in headless mode», doc `developer/core/headless`), el mismo que usa `lms server start` por dentro. El journal lo confirma: `Running in headless mode.`
- Unidad: `~/.config/systemd/user/lm-studio-app.service` (copia en `~/Config/hermes/units/`), con `TMPDIR=/tmp`, `Restart=on-failure` y `WantedBy=default.target` (ya no depende de `graphical-session.target`). **Por qué no se lanza a mano**: desde una sesión de agente hereda el `TMPDIR` de la caché de Hermes, monta la AppImage dentro de `~/.hermes/cache/scratch` y deja el proceso atado a esa sesión (así se llegó al zombi del 29/09/2026).
- **LM Studio ignora SIGTERM, también en modo servicio**: sin `KillSignal=SIGKILL` + `SuccessExitStatus=SIGKILL 137` systemd agotaba el `TimeoutStopSec` (20 s) y la unidad quedaba en «failed (timeout)» cada vez que se paraba o al abrir la ventana.
- Estado y reinicio: `systemctl --user status|restart lm-studio-app.service` · log: `journalctl --user -u lm-studio-app`.
- Comprobado el 30/09/2026 que sin ventana no se pierde nada: `curl http://127.0.0.1:1234/v1/models` → HTTP 200 con los 4 modelos y el selector `/model` de Hermes mostrando *LM Studio (3 models)*.
- Alternativa oficial para máquinas sin GUI: el daemon `llmster` (`lms daemon up`, doc `developer/core/headless_llmster`). Aquí no hace falta: la app ya tiene unidad y vigilante.

#### Abrir la ventana cuando haga falta: atajo `lm-studio-gui`

La interfaz sigue haciendo falta para gestionar modelos, así que hay un segundo modo **a demanda**:

| Pieza | Qué hace |
|---|---|
| `lm-studio-gui` (atajo; script `lm-studio-gui.sh` en `~/Config/hermes/`, symlink en `~/.local/bin`) | `lm-studio-gui [abrir\|parar\|estado]`: abre la ventana, la cierra o dice qué modo está activo |
| `lm-studio-gui.service` (copia en `units/`) | la app **con** ventana: `Conflicts=lm-studio-app.service` para antes el modo servicio y `ExecStopPost` lo vuelve a arrancar al cerrarla. **No se habilita**: se arranca solo con el atajo |
| `lm-studio-gui-run.sh` | `ExecStart` de esa unidad: limpia los `Singleton*` huérfanos (los que apuntan a un PID muerto) antes de lanzar la app |

- **Por qué `Conflicts`**: con el modo servicio vivo, abrir la ventana desde el menú choca con su `SingletonLock` («Another instance of the app is already running») o, con un candado huérfano, la app muestra la **lista de modelos vacía**. El atajo resuelve las dos cosas.
- Ciclo verificado el 30/09/2026: `abrir` deja `lm-studio-gui` activa y `lm-studio-app` inactive (result `success`), la API responde 200 durante todo el ciclo y `parar` devuelve el modo servicio solo, sin dejar ninguna unidad en «failed».
- Mientras la ventana está abierta, el API lo sirve la propia app (`enableLocalService: true`), así que Hermes no se queda sin el modelo local en ningún momento.
- **Validado por Antonio el 30/09/2026 tras reiniciar la sesión**: al entrar no aparece ninguna ventana, LM Studio arranca solo y **deja su icono en la bandeja del sistema** (señal de que está vivo), y `/model` ofrece sus *3 models*. El icono, además, es la vía cómoda de abrir la ventana: si se abre desde ahí, comprobar que la lista de modelos **no** salga vacía; si sale vacía es el choque de candado, y entonces `lm-studio-gui parar` y `lm-studio-gui`. Cerrar la ventana la minimiza a la bandeja y el servidor sigue; para volver del todo al modo servicio, `lm-studio-gui parar`.
- **Pitfall (sigue vigente)**: el servidor puede quedarse **mudo** (acepta conexiones en el 1234 pero no contesta: `curl` se cuelga, `lms ls` no lista) y la interfaz muestra la lista de modelos vacía, porque la saca de ese mismo servidor. En `~/.lmstudio/server-logs/AAAA-MM/` se ve la última petición sin responder. Arreglo: `systemctl --user restart lm-studio-app.service` (o esperar al vigilante, que lo hace solo).

#### Vigilante del «servidor mudo»: `lm-studio-watchdog`

`Restart=on-failure` no cubre el caso que más duele (proceso vivo, servidor sin contestar), así que hay un vigilante propio:

- `~/Config/hermes/lm-studio-watchdog.sh` (atajo en `~/.local/bin/lm-studio-watchdog`), disparado por `lm-studio-watchdog.timer` **cada 5 min** (unidades copiadas en `~/Config/hermes/units/`).
- Qué hace: `curl -m 5` a `http://127.0.0.1:1234/v1/models`. Si no responde 200 durante **2 pasadas seguidas**, reinicia `lm-studio-app.service`. Si la unidad no está activa, **no toca nada** (así no pelea si Antonio la ha parado para usar `llmster`).
- Log: `~/Config/hermes/logs/lm-studio-watchdog.log` (solo escribe fallos, reinicios y recuperaciones). Estado de fallos: `~/.hermes/state/lm-studio-watchdog.fallos` (efímero, fuera del backup).
- Probado el 29/09/2026 con un agujero negro local (socket que acepta y nunca contesta): detecta, reinicia la unidad y la API vuelve sola. Coste medido por pasada: **~5 ms de CPU y 15 MB de RSS durante milisegundos**, sin VRAM ni carga de modelos (el sondeo solo lista `/v1/models`).
- Comprobar a mano sin esperar al temporizador: `systemctl --user start lm-studio-watchdog.service` (silencioso = todo bien).



### LM Studio en el selector: `LM_API_KEY`

Hermes **no autodetecta** LM Studio (su disponibilidad no se deduce de una clave), así que el proveedor no aparecía en `/model` aunque el servidor estuviera levantado. Con `LM_API_KEY=lm-studio` en `~/.hermes/.env` (el servidor sin auth lo ignora) ya sale la fila *LM Studio (3 models)* con sus modelos en vivo. Es la misma clave que exporta el `.zshrc` para OpenCode.

### Al probar cambios de configuración de Hermes

**Nunca lanzar `hermes` con un `HERMES_HOME` temporal y vacío**: el lanzador trata ese home como instalación nueva, se pone a reconstruir (TUI, web, escritorio, `agent-browser`, `cua-driver`) y **reescribe `~/.hermes/hermes-agent/.hermes/bin/{hermes,hermes-acp}` con las rutas del home temporal**, dejando el lanzador real roto. Ocurrió el 29/09/2026 y se reparó sustituyendo el prefijo `/tmp/wl-hermes` → `/home/antonio/.hermes` en esos dos ficheros. Para probar cambios de config sin tocar nada, usar un doble del binario (`HERMES_BIN=<script que simula `config get/set/unset`>`) o una copia completa del home.

### Parches locales del CLI (Ctrl+Q corta el audio; Ctrl+C lo corta e interrumpe)

El CLI de serie no cortaba la locución al pulsar `ctrl+q` ni `ctrl+c` (solo la grabación o el barge-in llamaban a `stop_playback()`), así que el audio seguía sonando. Se arregla con un parche **local**, no con configuración:

- `hermes_cli/cli_tui_mixin.py` → nuevo helper `CLITuiMixin._tui_cut_tts(motivo)`, invocado desde los manejadores de `ctrl+q` y `ctrl+c`. Solo actúa si hay audio sonando (`is_audio_output_active()` o la tubería de TTS sin terminar).
- `tools/voice_mode.py` → flag `_playback_interrupted`: tras un corte deliberado, la cadena de reproductores **ya no prueba el siguiente candidato**. Sin esto, matar `ffplay` hacía arrancar `aplay` con la MISMA frase desde el principio (chasquido + reinicio): parecía que la tecla no callaba nada y había que pulsar **dos veces** (la segunda mataba `aplay`; después quedaba el aviso `No audio player available for …ogg` en `errors.log` como firma del corte completo). El flag se activa en `stop_playback()` y cuando un reproductor muere por señal (`rc < 0`), y se limpia al empezar cada reproducción.
- **Reparto de teclas pedido por Antonio (29/09/2026)**: `ctrl+q` **solo** calla la locución y no hace nada más — no interrumpe el turno ni cierra selectores. Interrumpir el turno (con su salida forzada por doble pulsación y su cadena de prioridades) sigue siendo `ctrl+c`, que además corta el audio. Antes de esto, `ctrl+q` conservaba la interrupción de serie y Antonio se encontraba con el turno cancelado cuando solo quería silenciar la voz.
- El diff vive en `~/Config/hermes/parches/ctrl-q-corta-audio.patch` y se aplica/revierte con `hermes-parche-ctrlq [estado|aplicar|revertir]` (atajo en `~/.local/bin`; log en `~/Config/hermes/logs/parches.log`). Es idempotente y sale con 0/1/2 según esté aplicado, sin aplicar o en conflicto. En `parches/` se conservan además las versiones históricas: la anterior al re-porte (`ctrl-q-corta-audio-6590f13.patch`) y el resto del autostash del update del 07/10/2026 (`ctrl-q-corta-audio-autostash-20261007.patch`), que se descartó de git por estar ya superado.
- **El cambio no entra en una sesión ya abierta**: el módulo está importado en el proceso en marcha. Hay que reiniciar Hermes para que la tecla se comporte así.
- Prueba funcional del reparto de teclas: `scripts/test-ctrlq-solo-tts.py` de la skill `hermes-voz-local-gpu` (interpreta el módulo real y comprueba que Ctrl+Q no interrumpe el turno).
- Corte reproducible sin tocar la tecla: `scripts/test-corte-reproductor.py` de la misma skill (pipeline real + `stop_event`/`stop_playback()`; exit 0 = corte limpio, 1 = algún reproductor reintentó, 2 = no llegó a sonar).
- **Después de cada `hermes update`**: el actualizador autostashea los cambios locales y los restaura, pero un conflicto puede dejarlos aparcados. Comprobar con `hermes-parche-ctrlq estado`.
- **Re-porte tras un salto grande de versión**: el parche guardado puede dejar de aplicar en `cli_tui_mixin.py` (lo rompen los refactors de esa zona; `voice_mode.py` aplica con desplazamiento). Hay dos re-portes documentados:
  - **07/10/2026** (salto a `main 0e219331`, refactor `from agent.interrupt_compat import request_hard_interrupt`): el válido lo portó Windows, `HermesSync/windows/parches/ctrl-q-80309111b4.patch` (sha256 `8994c93c…`); el anterior quedó como `parches/ctrl-q-corta-audio-6590f13.patch`.
  - **14/10/2026** (tras el update a 0.22.2): el vigente pasó a ser `parches/ctrl-q-corta-audio.patch` (sha256 `5303bfcb…`), con copia histórica en `parches/ctrl-q-corta-audio-e06df9c.patch`. Se publicó a Windows como `HermesSync/windows/parches/ctrl-q-d923a5eb48.patch` (mismo sha; `commit-parche.txt` = `d923a5eb48`). Comprobar antes en un `git worktree` de prueba.
  - **22/10/2026** (tras el update a v0.22.4, commit `4d04303818`): el vigente pasó a `parches/ctrl-q-corta-audio.patch` (sha256 `3bf6052b389f…`), **re-portado a mano** porque v0.22.4 cambió el docstring y el cuerpo de `_tui_handle_ctrl_c` (el autostash del update chocó y el actualizador dejó el árbol limpio: «stashed 2 local modification(s) and did NOT restore them»). El anterior quedó como `parches/ctrl-q-d923a5eb48.patch` y el autostash, como `parches/ctrl-q-corta-audio-autostash-20261022.patch`. Se publicó a Windows como `HermesSync/windows/parches/ctrl-q-4d04303818.patch` (mismo sha; `commit-parche.txt` = `4d04303818`). Sigue cuadrando en 52/15 líneas.
- Si algún día el arreglo entra aguas arriba, se revierte el parche y este apartado se borra.
- **Arreglo propuesto aguas arriba**: PR **abierto** en `NousResearch/hermes-agent` (#128385, rama `fix/cli-interrupt-cuts-tts`), que corta la locución en Ctrl+C y Ctrl+Q y hace que un corte deliberado no reintente la cadena de reproductores. Mantiene la semántica de serie de las teclas. Los worktrees de trabajo (`~/pr-hermes-ctrlq`, `~/pr-hermes-x11-desktop`) ya no existen en disco: quedan como entradas «prunable» (limpiar con `git -C ~/.hermes/hermes-agent worktree prune`). Si lo aceptan: revertir el parche local (queda solo la preferencia de que Ctrl+Q no interrumpa el turno, que seguiría siendo local).

## Fallos de la GPU (Xid 79 / WATCHDOG)

El equipo arrastra cuelgues del subsistema gráfico desde junio de 2025: **103 volcados `WATCHDOG*`** en
Windows (`LiveKernelReports`) y, en Linux, caídas duras del driver NVIDIA. **No es un problema de un solo
sistema**, que es el dato más útil del expediente. Procedimiento completo: skill `diagnostico-fallos-gpu`.

**Fallo del 22/10/2026 (17:44:16, Linux).** Ocho minutos después del arranque y con la GPU **en reposo**
(44 °C, 11 W, P8, sin modelos cargados):

```
NVRM: Xid (PCI:0000:01:00): 79, GPU has fallen off the bus.
NVRM: Xid (PCI:0000:01:00): 154, GPU recovery action changed 0x0 -> 0x2 (OS Reboot)
NVRM: kgmmuInvalidateTlb_GM107: TLB invalidation failed (status=0x0f)   x396
systemd-coredump: Process 6001 (Xwayland) dumped core
```

Consecuencia colateral que se repite con cada caída: el sistema muere sin desmontar, el NTFS del disco
compartido queda **sucio** y Linux no lo monta al volver (`volume is dirty and "force" flag is not set`).
Se resuelve con `ntfsfix --clear-dirty /dev/sdd1` y `systemctl restart mnt-seagate.mount`.

**Descartado con medidas**, no por intuición: VRAM (memtest_vulkan: 3.341 iteraciones, 0 errores),
temperatura, BIOS desactualizada (1.A93, AGESA PI-1.3.0.1d), suspensión (cayó en plena sesión), errores
de enlace PCIe (contadores AER a cero) e inicio rápido de Windows (ya desactivado).

**Estado (22/10/2026, decisión de Antonio):** revisado el hardware —tarjeta, alimentación y conexiones—
sin anomalías apreciables. **No se aplica ninguna medida**: ni fases A (GPU y puerto raíz en D0, ASPM L1
desactivado, `nvidia-smi -pm 1`) ni C (reasentar la tarjeta y revisar el 12VHPWR en ambos extremos). La
política es **seguir observando con la fase B, que ya está en marcha** (el vigía de abajo). Solo se
reabre si aparece un Xid nuevo con datos del vigía que apunten a otra causa. **No volver a proponer el
plan en fases ni reinicios para esto.**

**Vigía activo desde el 22/10/2026 — `hermes-vigia-gpu.service`.** Unidad de usuario
(`~/.config/systemd/user/`, copia en `units/hermes-vigia-gpu.service`) que ejecuta
`~/.local/bin/hermes-vigia-gpu.py` (copia en `sesion-hermes/extras/bin/`). Registra **una muestra por
segundo** en `~/.local/state/hermes-gpu/gpu-AAAAMMDD.csv`: temperatura, potencia, uso, VRAM, relojes,
`pstate`, velocidad y ancho del enlace PCIe, ASPM L1, contadores AER y **cuántos `NVRM: Xid` nuevos**
aparecieron en el kernel. Vuelca cada línea al disco y hace `fsync` cada minuto, así que un cuelgue
conserva hasta el último segundo. Retención de 10 días, una sola instancia (`flock`) y 0,1 % de CPU.

```bash
hermes-vigia-gpu.py --estado                  # resumen de las muestras de hoy
hermes-vigia-gpu.py --una                     # una muestra suelta, sin servicio
systemctl --user status hermes-vigia-gpu     # estado del vigía
```

**Rescate automático (desde el 09/12/2026) — `hermes-rescate-gpu`.** Espejo del que ya corre en el lado
Windows. `hermes-rescate-gpu.py` (atajo `~/.local/bin/hermes-rescate-gpu`) corre **como root** cada
minuto desde `hermes-rescate-gpu.timer` —unidades `units/hermes-rescate-gpu.service` y
`units/hermes-rescate-gpu.timer`, instaladas en `/etc/systemd/system` por `instalar-rescate-gpu.sh`—
y solo actúa tras **3 fallos consecutivos de `nvidia-smi`** (tope 12 s) **y** confirmación (dispositivo
`0000:01:00.0` ausente del árbol PCI, AER en `ffffffff`, `NVRM: Xid` en los últimos 10 min, o
`MINUTOS_PARA_CONFIRMAR` —5 min— seguidos sin responder aunque el PCI siga enumerado: un driver atontado
se recupera en segundos, cinco minutos no). Secuencia:
`nvidia-smi -r` → `remove` + `rescan` del bus → `systemctl reboot` ordenado, con
`systemd-run --on-active=120 systemctl reboot -f` como red de seguridad si el cierre se atasca. Freno
antibucle de 3 reinicios por hora; avisos a Telegram en los cuatro momentos (caída, recuperación sin
reiniciar, reinicio, bucle). Estado en `/var/lib/hermes-rescate-gpu/`, log en
`/var/log/hermes-rescate-gpu.log` (solo escribe cuando hay algo que contar: GPU sana = silencio; la
prueba de vida es el latido).

```bash
hermes-rescate-gpu --modo observar    # qué haría, sin tocar nada
hermes-rescate-gpu --modo aviso       # prueba de Telegram
hermes-rescate-gpu --simular --forzar-fallo --dir-estado /tmp/prueba --log /tmp/prueba/r.log
```

Para las pruebas, `--forzar-fallo` simula **solo** que `nvidia-smi` no responde y `--forzar-pci` simula
además dispositivo ausente + Xid: con el primero se ejercita el camino «PCI OK, sin Xid» (el que decide
por tiempo); con los dos, la caída completa. El 10/12/2026 la GPU se cayó en Windows con el PnP en `OK` y
sin evento del driver, y la salvaguarda de entonces —solo PnP/eventos— se abstuvo 31 veces seguidas
hasta tener que apagar con el botón: de ahí el criterio de tiempo.

Sin root el script no puede hacer su trabajo: lo instala `instalar-rescate-gpu.sh` con `sudo` (pkexec sin
nadie delante se queda esperando el diálogo y no ejecuta nada).

Lección que dejó esta caída: **cualquier crash deja escrituras a medias en el disco compartido** (se
perdió una nota escrita minutos antes). Ya está corregido en el motor: hace `sync -f` sobre el disco
compartido tras publicar y comprueba notas y `MANIFEST.json` antes de dar la publicación por buena
(§ *Lo que cambió el 22/10/2026*).

## Dual boot Linux ↔ Windows

Los dos sistemas comparten **un mismo estado de Hermes** (conversaciones, memoria, skills, cron, notas y kanban) a través de la carpeta `HermesSync/` del disco SEAGATE (`/mnt/seagate/HermesSync` en Linux, `D:\HermesSync` en Windows — la letra puede cambiar entre sesiones: **identificar el volumen por su marca `SEAGATE`**). Nunca están encendidos a la vez, así que la regla es **el último que publica manda**, con historial y copia previa.

- **Definición original del encargo**: `definicion-encargo-dual-boot.html` (la pega de Antonio del 13/10/2026, con los tres objetivos: saber en qué sistema se está antes de leer nada, no perder conversaciones al reiniciar y que cada Hermes toque solo su propio sistema).

| Pieza | Linux | Windows |
|---|---|---|
| Directorio activo | `~/.hermes` | `%LOCALAPPDATA%\hermes` |
| Motor | `~/Config/hermes/dual-boot/hermes-dual-sync.sh` (atajo `hermes-dual-sync`) | `D:\HermesSync\windows\hermes-dual-sync.ps1` |
| Publica | hooks `on_session_end` y `on_session_finalize` + timer cada 10 min + al apagar | tarea `HermesSync-Publicar` cada 5 min + hooks `on_session_end` y `on_session_finalize` (encargo 11, se aplica al arrancar) |
| Importa | unidad de usuario al arrancar (antes del gateway) | lanzador de la carpeta Inicio (`Inicio\Hermes_Gateway.vbs` → `dual-boot\arranque-hermes.vbs`), antes del gateway — **no** hay tarea programada de import |
| Config | `~/.config/hermes-dual-sync.conf` | parámetro `-Comun` / autodetección |

- Montaje del disco compartido: `/etc/fstab` → `UUID=A472BB2A72BB005A /mnt/seagate ntfs3 …nofail,x-systemd.automount` (instalado con `pkexec bash ~/Config/hermes/dual-boot/instalar-montaje.sh`).
- Unidades: `~/.config/systemd/user/hermes-dual-sync-{import,export,apagado}.service` y `hermes-dual-sync.timer`. El timer lleva `Unit=hermes-dual-sync-export.service` porque el servicio no comparte nombre base con él.
- El hook vive en `~/.hermes/agent-hooks/dual-sync-publicar.sh` y está declarado en `~/.hermes/config.yaml` en **dos** eventos: `hooks.on_session_end` (al terminar cada turno) y `hooks.on_session_finalize` (**al cerrar la sesión**: app de escritorio, TUI o CLI — añadido el 10/10/2026, tras perderse una conversación de Windows por apagar antes de que publicara la tarea de 5 min). Los dos pares están aprobados en `~/.hermes/shell-hooks-allowlist.json`: si se edita el script hay que volver a aprobarlos (la aprobación guarda su `mtime`). El script publica con `--solo-si-cambia`, así que un disparo de más no cuesta nada.
- Documento de usuario para Windows: `HermesSync/LEEME.md`.
- **Nota de traspaso al Hermes de Windows**: `HermesSync/PARA-WINDOWS-backup.md` (copia en `windows/`) le encarga montar su propio esquema de backup con destino en el disco compartido: respaldo canónico en `X:\Linux\Config\Hermes-Win\` y copia saneada sin claves en `X:\Linux\Documentos\dotfiles\hermes-win\`. Al terminar debe dejar constancia en `HermesSync/NOTA-PARA-LINUX.md`.
- **Ajustes locales de Linux → Windows**: `windows/PARA-WINDOWS-ajustes-linux.md` + `windows/aplicar-ajustes-linux.ps1` (con `parches/ctrl-q-corta-audio.patch`, `alias-modelos.json` y `plugins/model-providers/nvidia/`). Reproducen en el Hermes de Windows el parche Ctrl+Q (corta la locución **sin** interrumpir el turno) y los agentes/modelos: los 11 alias de modelo de valor simple, el plugin `nvidia` y el whitelist NVIDIA dentro del `opencode.json` de Windows. El script es idempotente y admite `-SoloEstado`; **tras cada `hermes update` en Windows hay que repetirlo** (el actualizador puede dejar el parche aparcado). El `alias-modelos.json` que alimenta ese paso se genera con `dual-boot/windows/exportar-alias-modelos.py` (`/usr/bin/python3`, sanea las `api_key`): lleva en `aliases` **solo los de valor simple** —los que Windows puede aplicar con `config set`—, en `aliases_locales_linux` los de valor objeto (`flashnext`, `strata`, `strata-compact`, que apuntan a `127.0.0.1` y allí no existen) y la `whitelist_nvidia` leída de `opencode.json`, que es de donde la lee el plugin. `aplicar-ajustes-linux.ps1` salta cualquier alias que no sea cadena (17/11/2026: antes los habría stringificado como basura).
- **Windows ejecuta su COPIA LOCAL del motor del dual boot, no la distribuida**: `%LOCALAPPDATA%\hermes\dual-boot\hermes-dual-sync.ps1` (decisión del 28/09: así una republicación desde Linux no revierte arreglos hechos en Windows). Publicar el motor en `HermesSync/windows/` **no** lo cambia en Windows: hay que pasarlo con `windows\actualizar-motor-local.ps1` (copia + `.bak-<fecha>`, verifica sha256 y comprueba que el lanzador de la carpeta Inicio sigue importando antes del gateway; `aplicar-ajustes-linux.ps1` avisa del desfase en su paso 3d).
- **Import con Hermes en marcha (05/10/2026)**: el motor de Windows ya no descarta la importación cuando Hermes está abierto — fusiona las sesiones que falten (`copiar-state.py --fusionar`, sin sustituir `state.db`) y copia los árboles, dejando `kanban.db` para el primer import con Hermes cerrado (`estado.json` lo marca como parcial y no repite trabajo mientras espera). Antes se quedaba en bucle: no importaba con Hermes vivo y, con estado ajeno sin integrar, tampoco publicaba (`-SinImport`) — 10 intentos seguidos el 05/10 de 12:36 a 12:56, y ninguna publicación de Windows desde el 29/09.
- **Recuentos del manifiesto tomados de la copia publicada (10/10/2026)**: el export contaba `sessions`/`messages` de la base **viva**, que puede llevar alguna sesión más que la copia (una oculta y sin mensajes creada entre la copia y el recuento), y entonces el import del otro equipo abortaba con «state.db remota tiene N sesiones pero el manifiesto declara M: copia incompleta». Ahora los recuentos se toman de **la copia publicada** y el desajuste pasa a ser un **aviso** que no interrumpe el import: la garantía de integridad sigue siendo el **sha256** del manifiesto, que se comprueba aparte.

- **`notas/` viaja desde el 17/11/2026**: la memoria de Hermes son solo dos ficheros con tope (`memories/MEMORY.md` 5000 chars y `memories/USER.md` 2200, según `memory.memory_char_limit` y `memory.user_char_limit` de `config.yaml`; el bloque 11 de la auditoría cita esos dos números y comprueba que no se desbordan), y los hechos de consulta largos viven en `~/.hermes/notas/` (p. ej. `familia.md`, con los móviles de la familia). Ese árbol **no viajaba**: un puntero de memoria habría llegado al otro sistema apuntando al vacío. Añadido en cuatro puntos del motor (`ARBOLES`, el `find` de `--solo-si-cambia`, `contenido.arboles` del manifiesto y el respaldo local previo al import) y al backup (`backup-hermes.sh`). **En Windows está pendiente** (pedido en `NOTA-PARA-WINDOWS.md`): mientras su motor no publique `notas`, **no editar notas en Windows**, porque el `rsync --delete` del import restauraría la versión publicada desde Linux y la edición desaparecería sin aviso.

Comandos: `hermes-dual-sync estado|import|export|listar-historico|restaurar <equipo> <epoch>` (`--quiet`, `--forzar`, `--reiniciar-gateway`, `--solo-si-cambia`, `--comun <ruta>`).

Pitfalls que ya han mordido:

- **Nunca `exec … 2>/dev/null` en el motor**: redirige el stderr del shell para el resto de la ejecución y los mensajes de error desaparecen (parecía que el script "moría sin decir nada").
- **Windows con "inicio rápido"** deja las particiones NTFS marcadas: Linux las monta en solo lectura y la publicación se omite con aviso. Desactivar el inicio rápido.
- **El disco compartido tarda en montarse y el import de arranque lo pillaba sin montar**: está en fstab con `x-systemd.automount`, así que el NTFS sólo se monta cuando alguien toca `/mnt/seagate`. Caso real del 29/09/2026: arranque 10:44:13 → import 10:44:26 → montaje real 10:47:43; el import no hizo nada y, con `--quiet`, salió con éxito en silencio (indistinguible de un import correcto: `estado` decía "Última importación: nunca"). Arreglado por dos vías: el motor fuerza el acceso al punto de montaje y espera hasta 12 s (`ls` dispara el automount), y la unidad de import lleva `RequiresMountsFor=/mnt/seagate`. Además el aviso de "disco no montado" ahora se escribe siempre en stderr, aunque vaya con `--quiet`, para que quede en el journal.
- **Comprobar que el import de arranque hizo su trabajo**: `journalctl --user -u hermes-dual-sync-import.service` sólo dice "Starting/Finished" (el script calla con `--quiet`); la prueba de verdad es `hermes-dual-sync estado` → "Última importación" y `~/.hermes/.dual-sync/estado.json`. Si dicen "nunca" tras cambiar de sistema, el estado del otro equipo está sólo en `historial/<equipo>/`.
- **No sustituir `state.db` con Hermes en marcha** — ni el gateway ni una sesión abierta (CLI, escritorio). El caso real del 28/09/2026: la importación de arranque coincidió con el arranque de Hermes, la base se sustituyó con la aplicación viva y quedó ilegible (`database disk image is malformed`); hubo que restaurar la publicación del historial y copiar aparte las sesiones del otro sistema. Los motores ya lo detectan (Linux: `lsof`; Windows: `Test-HermesVivo`, que pregunta por CIM a cualquier proceso de Hermes, con una segunda comprobación justo antes de copiar y verificación de integridad después). Si aun así pasa: parar Hermes, restaurar la publicación buena del historial (`hermes-dual-sync restaurar <equipo> <epoch>`) y fusionar las sesiones del otro sistema desde su copia, nunca al revés.
- **La semilla lleva claves en claro** (`.env`, `auth.json`): se genera **solo a petición** (`hermes-dual-sync semilla` en Linux, `-Accion semilla` en Windows) y se aplica una única vez en el otro sistema (`%LOCALAPPDATA%\hermes\.dual-sync\semilla-aplicada.json`). Antes se recreaba sola cuando faltaba, así que borrarla no servía de nada: reaparecía con las claves en pocos minutos. Borrarla cuando ya esté aplicada.
- **Los scripts de Windows no se ejecutan desde la carpeta común**: Windows usa su copia en `%LOCALAPPDATA%\hermes\dual-boot\`. La carpeta común es distribución/referencia, así que una publicación desde Linux no revierte los arreglos hechos en Windows — pero conviene mantener la copia de `~/Config/hermes/dual-boot/windows/` igual que la común (el `rsync -au` del export solo actualiza lo que es más nuevo en origen).
- **Update automático del lado Windows** (10/10/2026, encargo 12): al iniciar sesión, el lanzador `Hermes_Update.vbs` de la carpeta Inicio ejecuta `%LOCALAPPDATA%\hermes\dual-boot\update-hermes-arranque.ps1`, que actualiza Hermes **solo** (CLI y app de escritorio) cuando hay algo nuevo o quedó un update a medias, espera a que la app de escritorio se cierre (hasta 1 h) y deja el informe en `NOTA-PARA-LINUX.md` y un aviso por Telegram. Las piezas las monta el encargo `windows/encargos/12-update-hermes-arranque.ps1`, que además lanza la primera pasada con una tarea de una sola pasada (el propio trabajador la borra al terminar). El detalle completo está en `AGENTS-WIN.md`, del lado Windows.
- **Parche Ctrl+Q en Windows sin intervención** (22/10/2026, encargo 21): `windows/encargos/21-aplicar-parche-ctrlq.ps1` se ejecuta al arrancar el gateway de Windows y, si el parche no está aplicado en su árbol, lo aplica desde el canal (`windows/parches/ctrl-q-corta-audio.patch`, el vivo) y verifica el resultado con `--reverse-check`. Es idempotente (si ya está, sale 0 sin tocar) y **no fuerza nada**: si el parche no aplica limpio (es de otro commit) sale con 1, deja el aviso en el log del canal y se reintenta al siguiente arranque, cuando se haya dejado el re-porte. El efecto se nota en el arranque siguiente: el parche se escribe cuando el gateway ya cargó sus módulos. Escrito en ASCII puro, UTF-8 con BOM y CRLF (PowerShell 5.1 lee sin BOM como ANSI), y validado con el parser de `pwsh` más un banco de pruebas con `git` simulado (aplicar / ya aplicado / no aplica limpio / sin carpeta compartida).
- **Aviso de arranque con la misma información que en Linux** (22/10/2026, encargo 22): el aviso de Windows (`gateway-service\hermes-ready-notify.ps1`, lanzado por `arranque-ready-notify.vbs` desde la carpeta Inicio) llevaba solo «Hermes activo + import»; ahora compone las mismas líneas que `hermes-ready-notify.sh`: **Update** (`hermes update --check` en un job con tope de 150 s y todos los veredictos reconocidos, `Selected release available` incluido), **Dual boot** (última importación de `.dual-sync\estado.json`, nota nueva de `NOTA-PARA-WINDOWS.md` con marca en `state\arranque-nota-win.size`, y encargos `windows/encargos/*.ps1` sin ejecutar), **veredicto** (`orientar.py --veredicto`, silencio cuando es OK) y **parche** (solo si el reverse-check falla); más el import de arranque que ya tenía. El encargo `windows/encargos/22-aviso-arranque-completo.ps1` lo instala en el esquema con `.bak-<fecha>`, lo valida con el parser de **PowerShell 5.1** y restaura el anterior si no compila. **Ojo con las dos rutas**: el esquema (`D:\Linux\Config\Hermes-Win\gateway-service\`) es solo la fuente; el lanzador del Inicio (`Hermes_ReadyNotify.vbs`) ejecuta `%LOCALAPPDATA%\hermes\gateway-service\hermes-ready-notify.ps1`, así que el encargo debe copiar a **las dos** y validar ambas (22/10/2026: copiaba solo al esquema y Windows arrancó una vez más con la copia local del 5 de octubre). Diferencias deliberadas con el de Linux: usa la nota y los encargos de su lado, y el parche se comprueba con `git apply --reverse --check` (allí no existe `hermes-parche-ctrlq`).

---

### Lo que cambió el 14/10/2026

Cuatro fallos con la misma forma —«se creía que estaba bien y nadie lo veía»—, corregidos en los dos motores y con prueba en `dual-boot/pruebas/` (montan laboratorios en scratch y ejecutan el motor real):

- **El import ya no sustituye `state.db`, lo integra**: fusiona con `scripts/fusionar-mensajes.py --aplicar`, así que lo escrito aquí que aún no había viajado se conserva. Antes copiaba la base en bloque y lo local se perdía en silencio (el fusionador del arranque solo puede traer lo del otro; nunca devuelve lo borrado). Prueba: `prueba-import.sh`.
- **El `SOUL.md` del otro ya no se pisa**: si difiere (comparando sin contar CRLF/LF) se archiva como `SOUL.md.de-<equipo>` en el backup previo del import y se avisa. Norma: en `SOUL.md` solo reglas comunes y neutras; lo local, fuera de ahí. Sigue viajando porque es el único fichero que Hermes carga en **cada** sesión.
- **La publicación ya no sale corta en silencio**: si la copia de `state.db` lleva menos mensajes que la base viva se reintenta y, si sigue corta, el motor **aborta** (antes publicaba igual con un aviso). Así viajó una vez un estado 2 mensajes corto: el `MANIFEST` se calcula sobre la propia copia, de modo que cuadraba consigo mismo. Prueba: `prueba-copia-corta.sh`.
- **Veredicto automático**: `orientar.py --veredicto` (código 0/1) sobre disco compartido, estado del otro sin integrar, motor propio sin publicar desde hace más de 30 min y salud del perfil. El aviso de arranque solo escribe la línea en Telegram **cuando hay algo mal** (y siempre en `logs/arranque-linux.log`).

### Lo que cambió el 22/10/2026

- **El canal se vacía a disco y se comprueba antes de darlo por bueno**: tras publicar, `sincronizar_canal` hace `sync -f` (syncfs del disco compartido) y `comprobar_canal` verifica que las `NOTA-PARA-*.md` y `AVISOS-dual-boot.md` no estén vacías ni cortadas a mitad (deben acabar en salto de línea) y que `estado/MANIFEST.json` se pueda leer. El import ejecuta la misma comprobación antes de fiarse del canal (solo avisa: la base se valida aparte con sha256 + `integrity_check`). Motivo: el cuelgue de GPU del 22/10 a las 17:44 (Xid 79, «fallen off the bus») tumbó el equipo con escrituras en la caché y la entrada de las 17:22 de la nota se quedó a medias sin que nadie lo viera.
- **Una conversación importada del otro sistema necesita recibo local para poder reanudarse**: el trasvase copia `sessions` y `messages` pero no `state_meta`, así que la app de escritorio responde «No se pudo reanudar: `storage_unavailable`». El recibo no se puede copiar (el id es `local-` + sha256 del perfil, principal y petición, y el perfil es una ruta distinta en cada sistema): se da de alta con `scripts/alta-recibo-local.py` y la fila `gateway.local_legacy.v1:`. Detalle en la skill `hermes-dual-boot-sync`.

### Poda del historial del dual boot

`historial/<equipo>/` guarda la publicación del otro sistema antes de cada importación; cada publicación son varios ficheros del mismo instante (`<epoch>-state.db`, `-state.db.gz`, `-resto.zip`, `-resto.tar.gz`).

**Regla (13/10/2026, idéntica en los dos motores):** se conservan **15 publicaciones** por equipo (`RETENCION=15`) y **nunca se borra nada con menos de 7 días** (`DIAS_MIN_PODA=7`); se borra la publicación **completa** (media copia no restaura) y la **última nunca se toca**. Se aplica en cada publicación del motor, y a mano con `podar-historico.sh` (admite `--simular`).

Tres fallos corregidos el 14/10/2026 (el mecanismo se creía correcto en los tres casos):

- `~/.config/hermes-dual-sync.conf` (de septiembre) traía **`RETENCION=5`** y **sobrescribía** el 15 del script: la poda conservaba 5 publicaciones, no 15. El `.conf` manda: mirarlo antes que el script.
- El motor de Windows no aplicaba esta regla (borraba patrón a patrón con `-Skip 5` y sin mínimo de días) y dejaba **medias publicaciones**; ahora aplica la misma regla que Linux.
- `rm -f` **no borra directorios** (un `resto` descomprimido sobrevive siempre) y Windows ni los veía: ahora `rm -rf` y `Remove-Item -Recurse -Force`.

Prueba: `dual-boot/pruebas/prueba-poda.sh` (historial sintético de 21 publicaciones) → 21 → 15, nada de menos de 7 días tocado, la última intacta y el directorio borrado. Y lo que **no** hay que «arreglar»: las publicaciones que siguen en `historial/` no están por un formato que la poda no entienda (borra por prefijo de epoch, mire la extensión) sino porque cumplen la regla de los 7 días.

### Fusión de conversaciones del dual boot (13/10/2026)

Antonio lo pidió así: «siempre que se inicie Hermes comprueba que todas las conversaciones estén al día». Lo hace un **hook propio** (`~/.hermes/hooks/fusionar-mensajes/`, evento `gateway:startup`), **no** un encargo: los encargos se ejecutan una sola vez (quedan en `encargos-hechos.json`) y esto tiene que correr en cada arranque. El hook lanza, **en un hilo aparte**, el fusionador (`/mnt/seagate/HermesSync/scripts/fusionar-mensajes.py --aplicar`): el arranque nunca se bloquea.

Qué hace, por sesión: **crea las sesiones que falten** enteras · añade los mensajes que falten **comparando por contenido** (rol + texto, 1 s de tolerancia: así es imposible duplicar) · borra las **copias repetidas** (mismo rol, texto e instante) · renumera el orden por fecha. Copia previa, `integrity_check` y *rollback* si falla; idempotente (si está al día, no toca nada).

- **El renumerado corre también cada minuto**, no solo al arrancar: `hermes-renumerar.service` + `hermes-renumerar.timer` (`OnBootSec=1min`, `OnUnitActiveSec=1min`, copia en `dual-boot/systemd-user/`) ejecutan el fusionador con `--aplicar --sin-orientacion`. Sin esto el descuadre se rehace con cada mensaje nuevo y la conversación vuelve a verse cortada en la app a los pocos minutos.
- **Comprobar SIEMPRE en qué sistema se está corriendo** antes de usar rutas o lanzar comandos (`uname -s`, `$HOME`). Antonio lo señaló el 13/10/2026: asumirlo rompe justo lo que pide — «no leer la información que deja la contraparte» — y pasó en las dos sesiones (un `powershell.exe` desde Linux y rutas `/mnt/...` desde Windows). El import automático sí funciona: el log del motor dice el host y la hora (`Importando estado de 'PC-ANTONIO' publicado el ...` → `✅ Importado`); si algo no se ha leído, mirar ahí antes de sospechar del otro sistema.
- **Primer paso de cada sesión**: `python /mnt/seagate/HermesSync/scripts/orientar.py` (en Windows: `python D:\HermesSync\scripts\orientar.py`). Imprime en un tirón el sistema, las rutas válidas de este lado, quién publicó y cuándo, la última importación y el último resultado del hook de conversaciones. Es lo que evita trabajar con las rutas del sistema equivocado.
- Por qué existe: el import trae sesiones que falten, pero **no** los mensajes nuevos de una sesión que ya existe en los dos lados, y las filas insertadas a mano volvían al otro sistema como copias (**456 copias en 8 sesiones** desde el 28/09, que Antonio veía como «faltan cosas de las conversaciones»). Comparar por (instante, rol) no basta.
- ⚠️ Al escribir desde Windows en la partición de Linux (`F:\@home\...`), los ficheros quedan con dueño `nobody` y hay que devolverlos a `antonio` con `pkexec chown` antes de que Linux los lea.
- Log: `~/Config/hermes/logs/fusionar-mensajes.log`. A mano: `/mnt/seagate/HermesSync/scripts/fusionar-mensajes.py` (simulación) o `--aplicar`.
- Detalle completo: `HermesSync/NOTA-FUSION-CONVERSACIONES.md`.

## Herramientas propias: parche del CLI, unidades systemd y atajos

Todo lo que se montó a mano vive en la raíz de `~/Config/hermes/` y entra en los dos destinos (`sesion-hermes/` y el tarball, este último bajo `esquema/`):

| Pieza | En `~/Config/hermes/` | Atajo en `~/.local/bin` |
|---|---|---|
| Parche del CLI (Ctrl+Q corta la locución) | `parches/ctrl-q-corta-audio.patch` + `hermes-parche-ctrlq.sh` | `hermes-parche-ctrlq` |
| Comprobación tras update (Ctrl+C, Ctrl+Q y audio sin repetir) | `verificar-voz-teclas.sh` | — |
| Unidades systemd de usuario | `units/*.{service,timer,path}` | — |
| Vigilante de LM Studio | `lm-studio-watchdog.sh` | `lm-studio-watchdog` |
| Ventana de LM Studio (modo a demanda) | `lm-studio-gui.sh` + `lm-studio-gui-run.sh` | `lm-studio-gui`, `lm-studio-gui-run` |
| Alias NVIDIA | `hermes-nvidia-aliases.{sh,py}` | `hermes-nvidia-aliases` |
| Modelos viables | `hermes-modelos-viables.{sh,py}` | `hermes-modelos-viables` |
| Auditoría del manual | `hermes-auditoria-manual.{sh,py}` | `hermes-auditoria-manual` |
| Dual boot | `dual-boot/*.sh` | `hermes-dual-sync` |
| Stack de voz (Kokoro/whisper) | `sesion-hermes/extras/bin/` (y `extras/bin/` del tarball) | `kokoro-tts`, `whisper-stt`, `whisper-cli`, `hermes-voz` |
| Aviso de arranque | `units/hermes-ready-notify.service` | `hermes-ready-notify.sh` |
| Espejo del vault (Obsidian) | `espejo-vault.{sh,py}` | `espejo-vault` |

- El instalador desde limpio (`setup-hermes-completo.sh`, PASO 5b) repone los atajos, copia las unidades, habilita los servicios (`hermes-sync.timer`, `hermes-ready-notify.service`, `lm-studio-app.service`, `lm-studio-watchdog.timer`, `hermes-nvidia-aliases.path`, `hermes-espejo-vault.path`) y aplica el parche del CLI. El `restore.sh` del tarball hace lo mismo a partir de `esquema/`.
- `check-setup-completo.sh` comprueba que existan los ficheros, las unidades y los atajos, y **avisa** (sin abortar el backup) si el parche del CLI está pendiente de aplicar.
- Tras cada `hermes update`: `hermes-parche-ctrlq estado` (0 = aplicado, 1 = sin aplicar, 2 = conflicto); si no está, `hermes-parche-ctrlq aplicar` y reiniciar Hermes.

### Auditoría del manual: `hermes-auditoria-manual`

`hermes-auditoria-manual` (`hermes-auditoria-manual.sh` + `.py`, atajo en `~/.local/bin`) contrasta **este documento y sus copias con el sistema vivo** y responde a la pregunta «¿está al día el manual?» sin releerlo a ojo. Devuelve **0** si todo cuadra y **1** si hay desfases (los enumera); `--json` para máquinas y `--sin-espejo` para saltarse el vault (equipos sin MEGA).

Qué comprueba (11 bloques, ~166 comprobaciones):

| Bloque | Contraste |
|---|---|
| Inventario | cada fichero de `~/Config/hermes/` está citado en el árbol del manual |
| Unidades | las de `units/` y `dual-boot/systemd-user/` y las instaladas en `systemctl --user` |
| Alias | `model.aliases` de `config.yaml` ↔ tabla del manual ↔ `alias-modelos.json` de Windows |
| Skills | las `hermes-*` + `modelos-locales-dimensionado` presentes y citadas |
| Modelos | `~/.lmstudio/models` (ficheros documentados y tamaño declarado, ±2 GB) |
| Whitelist | `opencode.json` ↔ export de Windows |
| Esquema | parche Ctrl+Q aplicado y con el sha256 esperado, `defaultContextLength`, python313 |
| Espejo | las 15 notas del vault fieles a su origen y 0 enlaces rotos en el índice |
| Copias | `sesion-hermes/AGENTS.md` y `dotfiles/hermes/AGENTS.md` idénticas |
| Frescura | el último tarball **no** es anterior a la última edición del manual |
| Versión y software | versión y commit instalados frente a este manual, commit del clon frente al parche archivado, Python y Node frente a `SISTEMA-CACHYOS.md`, kernel vivo, cron (recuento y nombres), plugins instalados y límites de memoria |

Se ejecuta a mano antes de dar por bueno un cambio del esquema (y después de tocar el manual). En equipos sin el vault ni LM Studio avisa y sigue, en vez de fallar: sirve también tras una restauración desde limpio.

## Skills propias

Las skills viven en `~/.hermes/skills/` (entran en el backup). Las de autoría local, todas en `autonomous-ai-agents/`: `hermes-agent`, `hermes-backup-restore`, `hermes-cambio-de-modelo`, `hermes-modelos-proveedores`, `hermes-modelos-viables`, `hermes-dual-boot-sync`, `hermes-voz-local-gpu`, `hermes-gateway-startup-alert`, `hermes-auditoria-sesiones`, `hermes-event-hooks` (hooks de evento y arranque), `hermes-diagnostico-arranque` (errores y avisos al arrancar Hermes), `hermes-actualizaciones` (actualizar Hermes y depurar su arranque), `hermes-aviso-apagado-windows` (cuando no llega el aviso de apagado de Hermes en Windows), `hermes-perfil-real-navegador` (cuando una web pide sesión en el navegador real), `hermes-verificar-canales` (verificar acceso a correo, SMS y WhatsApp) y `modelos-locales-dimensionado`; fuera del prefijo `hermes-`, `strata-hermes-local` (conectar el motor local de Strata a Hermes: proveedor `custom`, alias, perfil `strata-local` y sus trampas). Son la memoria operativa del esquema: ante una tarea de Hermes se carga la skill correspondiente antes de improvisar. El import del dual boot trae además las skills propias del lado Windows —hoy `hermes-voz-kokoro-windows` (voz de Hermes en Windows: «Falló la lectura en voz alta», servidor Kokoro, cambio de voz) y `hermes-backup-windows` (backup y restauración de Hermes en Windows), ambas con `platforms: [windows]`, así que solo aplican allí—; viven aquí porque el estado viaja, pero no deben cargarse en este equipo. Retiradas: `hermes-local-surfaces` y `hermes-upstream-pr` (ya no existen en `skills/`).

---

## Reglas que NO se deben romper

1. El instalador desde limpio vive **solo** en `sesion-hermes/` (más el enlace simbólico en la raíz).
2. Nunca copiar `.env`, `auth.json`, `credenciales/` ni `*.tar.gz` a `~/Documentos/dotfiles/`.
3. Usar `rsync --delete --delete-excluded` en la copia de dotfiles: con solo `--delete`, lo excluido se acumula en el destino.
4. El tarball se crea siempre con `umask 077` y se deja en 600.
5. No meter en el backup `state.db`, `sessions/`, `tools/`, `installs/` ni `hermes-agent/`.
6. El parche del CLI, las unidades de `units/` y los atajos viajan SIEMPRE en el tarball (bajo `esquema/`), en `sesion-hermes/` y en la copia saneada: sin ellos, una instalación desde limpio no llega al estado actual.
7. El material para Windows (`dual-boot/windows/`) se publica con `hermes-dual-sync export`; no se edita directamente en la carpeta común (el export lo sobrescribe).
8. Los scripts que viven fuera de `~/.hermes` (stack de voz y `hermes-ready-notify.sh`) viajan SIEMPRE en `extras/bin/` del tarball y de `sesion-hermes/`: sin ellos la instalación desde limpio se queda muda y sin aviso de arranque.
9. Al cambiar una pieza del esquema, actualizar a la vez este documento y la skill que la documenta (`hermes-*`), que es lo que se carga en las sesiones.
10. **Los commits y el push los hace Antonio, nunca el agente** (regla suya, 22/10/2026). No se ejecuta `git add`, `git commit`, `git push` ni `git tag` en **ningún** repo suyo (`~/Documentos/dotfiles`, `~/.hermes/hermes-agent`, …). El agente deja la copia saneada, actualizada y sin claves y ahí termina: si hace falta, se le dice qué ha cambiado y qué queda listo para commitear. El motivo es que dotfiles es **público** y un commit con una clave o un dato personal no se deshace con un `rm`. Los parches locales del clon de Hermes se quedan sin commitear a propósito.
11. **Tope de contexto en `~/.hermes/config.yaml`**: `compression.threshold_tokens: 256000`, `protect_last_n: 20`, `min_tail_user_messages: 2` y `context_timeout_seconds: 300` (09/12/2026). Sin tope se usa el 50 % de la ventana del modelo, y con uno de 1 M eso son peticiones de ~500.000 tokens: el primer trozo tarda 60-140 s, sale el aviso «waiting for the first stream chunk» y cada compactación resume medio millón de tokens. El tope anterior de 100.000 compactaba al 10 % de lo que admite el modelo: medido en `state.db`, de 226 sesiones vivas 25 pasaban de 100K, 12 de 150K y solo 1 de 256K (pico 301K), y el log registró tres compactaciones en veinte minutos. Con 256K el suelo real es el rabo protegido (~25.000-40.000 con 20 mensajes) más el resumen (~9.000). El perfil `strata-local` conserva su 66.428 propio.
12. **Límites de trabajo, razonamiento y voz** (09/12/2026): `agent.max_turns: 200` con `tool_loop_guardrails.hard_stop_enabled: true` (el corte por bucle lo da el guardrail —5 fallos iguales u 8 de la misma herramienta—, no el número de turnos); `agent.reasoning_effort: high`, porque opencode-go solo publica `low/high/max` para `deepseek-v4.1-flash` y un `medium` llegaba redondeado a `low` (los modelos locales conservan su override `low`); `voice.silence_duration: 30` s, que antes valía 86 400 y equivalía a no auto-parar nunca; y `auxiliary.compression.reasoning_effort: low` con `auxiliary.vision.reasoning_effort: none` para no gastar razonamiento en tareas mecánicas.

## Tareas programadas (cron)

**5 tareas programadas (4 activas)**, en `~/.hermes/cron/jobs.json` (13/12/2026). El bloque 11 de la auditoría exige que ese recuento aparezca así y que el nombre de cada tarea esté citado, deshabilitadas incluidas: una tarea nueva sin documentar sale como desfase.

| ID | Nombre | Cuándo | Estado |
|---|---|---|---|
| 6e92f0fa9876 | Espejo Obsidian al dia (Hermes/OpenCode/MiMoCode) | lunes 9:00 | activa |
| 0c01455a0900 | Mensajes semanales (Alicia WhatsApp + Maria SMS) | cada hora, 10:00-21:00 | activa |
| 0c8f1d7ad175 | Seguimiento entrega RCS a María | diario 9:30 | activa |
| a16a732a662e | Centinela mensajes semanales (ultima hora) | diario 20:45 | activa |
| 3d76ce6da69b | Aviso vuelta GPU tras reinicio | cada 5 min | **deshabilitada** |

- Gestión: `hermes cron list`, `hermes cron pause|resume <id>`. El detalle de cada una está en su sección (mensajes semanales, seguimiento RCS, espejo del vault) y en la skill correspondiente.
- La deshabilitada (`Aviso vuelta GPU tras reinicio`) está apagada a propósito mientras la política de la GPU sea solo vigilancia (`hermes-vigia-gpu`): no es un olvido, no reactivarla sin hablar con Antonio.

## Encargos automáticos del dual boot (gateway:startup)

El otro sistema (normalmente Windows) puede dejar **encargos** para el Hermes de Linux en la carpeta compartida: `<común>/linux/encargos/*.sh` (aquí, `/mnt/seagate/HermesSync/linux/encargos/`). Se ejecutan solos al arrancar el gateway y cada uno **una sola vez**.

- **Disparador**: hook de gateway `~/.hermes/hooks/encargos-linux/` (`HOOK.yaml` + `handler.py`, evento `gateway:startup`). Se carga por *trusted-by-placement*: bastan los dos ficheros, sin allowlist ni tocar `config.yaml`.
- **Qué hace**: al arrancar el gateway ejecuta los `*.sh` de `linux/encargos/` que aún no estén hechos (timeout de 120 s cada uno); los que salen con 0 se registran por nombre en `~/.hermes/state/encargos-hechos.json` y no se repiten; los que fallan se reintentan en el siguiente arranque.
- **Log**: `~/Config/hermes/logs/encargos-linux.log`.
- **Añadir un encargo**: dejar el script en `<común>/linux/encargos/NN-nombre.sh` (idempotente y con `exit 0` si va bien). Se ejecutará al próximo arranque.
- **Reejecutar uno ya hecho**: quitar su nombre de `encargos-hechos.json`, o renombrar el fichero.
- **Propietario**: los ficheros creados desde Windows en el disco compartido heredan su propietario; si el gateway no puede leerlos/ejecutarlos, `chown -R antonio:antonio ~/.hermes/hooks/encargos-linux`.

## Inventario del equipo (SISTEMA-CACHYOS.md)

`~/Config/hermes/SISTEMA-CACHYOS.md` es el **inventario completo del equipo**: hardware y sistema (cpu, RAM, GPU, monitores, discos con SMART, btrfs, red, audio, sensores), el dual boot, las incidencias detectadas y las recomendaciones. Cada valor dinámico va marcado como *(instantánea)* con la fecha de captura en la cabecera.

- **Captura vigente: 10/10/2026**, revisada el 16/12/2026 (kernel vivo `7.3.9-1-cachyos` y software al día; el paquete `linux-cachyos` 7.3.9-2 se instaló el 16/12/2026 a las 17:42 y entra al reiniciar). El bloque 11 de la auditoría exige que el kernel vivo aparezca **literalmente** en `SISTEMA-CACHYOS.md`: si el equipo cambia de kernel y no se anota, el backup sale 4. Se regenera con los comandos de su anexo 14; los que necesitan privilegios (`smartctl`, `dmidecode`, `efibootmgr`) van con `pkexec` y conviene lanzarlos desde la terminal de Antonio: desde una sesión de agente `pkexec` puede quedarse esperando la autorización de polkit hasta agotar el tiempo de espera.
- **No viaja en el tarball**: `backup-hermes.sh` empaqueta bajo `esquema/` una lista explícita (parche del CLI, unidades, utilidades, `dual-boot/` y este manual). Es documentación de referencia del equipo, no una pieza de la restauración.
- Actualizarlo cuando cambie el hardware (discos, RAM, GPU) o se resuelva alguna de las incidencias que recoge, dejando constancia de la nueva fecha de captura.

## Documentación de configuración (documentos/)

`~/Config/hermes/documentos/` guarda una **copia de respaldo** de los markdown de configuración de Hermes: `AGENTS.md`, `SISTEMA-CACHYOS.md`, `SOUL.md` (tomado del activo `~/.hermes/SOUL.md`) y los manuales del dual boot (`dual-boot/*.md`).

- **Es copia, no original**: el original de cada documento sigue en su ruta de siempre (`AGENTS.md` y `SISTEMA-CACHYOS.md` en la raíz, `SOUL.md` en `~/.hermes/`, los del dual boot en `dual-boot/windows/`). Ningún script depende de `documentos/`.
- La regenera `backup-hermes.sh` en cada pasada (y por tanto `sync-hermes.sh`, cada 30 min): no hay que copiar nada a mano. Nunca se edita ahí.
- **Sí viaja a la copia saneada de dotfiles** (como el resto del árbol); **no** va en el tarball.
- `SISTEMA-CACHYOS.md` queda **excluido** de la copia de dotfiles (también en `documentos/`): lleva números de serie, UUID y Machine ID del equipo y ese repositorio es público. Vive en local y en el espejo de Obsidian.
- Lectura cómoda: el espejo del vault (skill `obsidian-espejo-config`).

---

## Espejo en Obsidian (automático)

Los markdown de configuración se leen cómodamente en el vault (`~/MEGA/Obsidian/armarui74/`): `Hermes/` para este equipo y `Hermes-win/` para el esquema de Windows. **Se refresca solo**: no hay que acordarse de copiarlos.

| Pieza | Qué es |
|---|---|
| `espejo-vault.py` (+ `.sh`) | Espeja 15 notas: `AGENTS.md`, `SISTEMA-CACHYOS.md`, `SOUL.md`, los 5 markdown del dual boot (`dual-boot/windows/*.md`), `NOTA-FUSION-CONVERSACIONES.md` (mapa, 13/10/2026), los 4 añadidos el 18/10/2026 (`dual-boot/PLAN-convivencia-dual-boot.md`, `dual-boot/windows/PARA-WINDOWS-tareas-ntfs.md`, `dual-boot/windows/whatsapp/LEEME.md` y `dual-boot/windows/messages/LEEME.md`) y los 2 del esquema de Windows (`~/Config/Hermes-Win/*.md`) |
| `reflow-md.py` | Reflowa manuales: **un párrafo = una línea** (une las líneas partidas a mano que Obsidian muestra cortadas). Verifica que el texto no cambia; no toca copias (`documentos/`, `sesion-hermes/`) |
| `units/hermes-espejo-vault.path` | Vigila esos 15 orígenes (y sus carpetas, para altas y bajas) |
| `units/hermes-espejo-vault.service` | Dispara el espejado al detectar un cambio |
| `~/.local/bin/espejo-vault` | Atajo para lanzarlo a mano |
| `logs/espejo-vault.log` | Qué refrescó y cuándo (solo escribe cuando algo cambia) |

- La nota es el origen **verbatim** con una línea en blanco delante; el mapa origen → nota es explícito en el script (nunca se inventan nombres ni se publica un fichero sin nota).
- Antes de escribir, el script busca claves de API (`sk-…`, `nvapi-…`, `oc_sk_…`, `API_KEY=…`): si aparece algo, se salta ese fichero y lo anota en el log.
- OpenCode y MiMoCode **no** pasan por aquí: su espejo necesita reescritura de enlaces y lo cubren el cron semanal «Espejo Obsidian al dia» y sus `check-setup` (skill `obsidian-espejo-config`).
- Comprobarlo vivo: `systemctl --user list-units 'hermes-espejo*'` y `espejo-vault` (dice «todas al dia» cuando no hay nada que refrescar).

---

> 📁 `~/.hermes/` · `~/Config/hermes/` · `~/Documentos/dotfiles/hermes/`


---

## Traspaso de información entre Linux y Windows (dual boot)

Los dos sistemas comparten la carpeta `HermesSync/` del disco SEAGATE (letra variable; se localiza por la marca `.hermes-sync`). El estado de Hermes viaja solo por `estado/` (memorias, skills, conversaciones, kanban). Para lo que hay que **hacer** o **leer** hay dos canales explícitos, y los dos son automáticos:

| Dirección | Tareas de una sola vez | Notas | Quién las ejecuta |
|---|---|---|---|
| Windows → Linux | `HermesSync/linux/encargos/*.sh` | `HermesSync/NOTA-PARA-LINUX.md` | hook `encargos-linux` (evento `gateway:startup`) |
| Linux → Windows | `HermesSync/windows/encargos/*.ps1` | `HermesSync/NOTA-PARA-WINDOWS.md` | hook `encargos-windows` (evento `gateway:startup`) |

Reglas de un encargo: se ejecuta **una sola vez** (su nombre queda en `~/.hermes/state/encargos-hechos.json`), **sin argumentos** y **sin interacción**, y si falla (salida ≠ 0) se reintenta en el siguiente arranque. Debe ser **idempotente** y **sin secretos** (el disco es compartido y no cifra).

Dónde queda la salida:

- Linux: `~/Config/hermes/logs/encargos-linux.log`
- Windows: `HermesSync/logs/encargos-windows.log` (y `%LOCALAPPDATA%\hermes\logs\encargos-windows.log`)

Comprobación rápida y lanzado a mano, sin reiniciar el gateway:

```bash
tail -20 /mnt/seagate/HermesSync/logs/encargos-linux.log
bash /mnt/seagate/HermesSync/linux/encargos/<nombre>.sh   # (no lo marca como hecho)
```

Para dejar algo dicho al otro lado **siempre** vale la nota correspondiente: el canal de encargos es para lo que se puede automatizar; la nota, para lo que hay que leer.
