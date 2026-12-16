# 📱 Acceso desde el móvil y servicios de arranque
Trabajar con OpenCode V2 desde el móvil (interfaz web) y mantener el servidor disponible sin abrir la TUI.

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Activo (LAN) · remoto desactivado | 25/10/2026 · rev. 01/12/2026 | Antonio |

> La V2 sirve una interfaz web desde el mismo servidor que usa la TUI. Con
> `opencode pair` se obtiene un enlace de un solo uso (5 minutos) y la sesión
> resultante dura 30 días. Desde el 25/10/2026 la unidad `opencode-serve`
> mantiene el servidor disponible al encender el equipo, sin iniciar sesión
> gráfica (`Linger=yes`). **LM Studio, en cambio, no arranca nunca por defecto**:
> solo bajo petición de Antonio.

---

## 📑 Índice
1. [Cómo funciona](#cómo-funciona)
2. [Emparejar el móvil](#emparejar-el-móvil)
3. [Abrir el servidor a la red local](#abrir-el-servidor-a-la-red-local)
4. [Acceso remoto por OpenTunnel](#acceso-remoto-por-opentunnel)
5. [Servicios systemd de arranque](#servicios-systemd-de-arranque)
6. [Comprobaciones y diagnóstico](#comprobaciones-y-diagnóstico)
7. [Cómo revertir](#cómo-revertir)

---

## Cómo funciona

El cliente de la TUI es **solo un cliente**. El servidor (`opencode serve --service`)
corre en segundo plano, reparentado a `systemd --user`, y sirve a la vez la TUI,
la interfaz web y la API. Cerrar la ventana de OpenCode **no** lo detiene.

| 🧩 Componente | Detalle |
|---|---|
| Servidor | `opencode serve --service`, puerto **49374** (Linux) |
| Interfaz web | servida por ese mismo servidor, **protegida por contraseña** |
| Contraseña | generada automáticamente; se cambia con `opencode service set password "..."` |
| Sesión tras emparejar | cookie de **30 días**; cambiarla de contraseña cierra todas las sesiones |
| Enlace de emparejamiento | **1 solo uso**, caduca a los **5 minutos** |

⚠️ En el shell de Antonio, `opencode` resuelve a `~/.local/bin/opencode` (lanzador
que prepara el motor local y abre la TUI, ignorando argumentos). Para los comandos de
servicio y emparejamiento hay que usar la ruta directa **`/usr/bin/opencode`**.

---

## Emparejar el móvil

```bash
# Enlace + QR con la IP de la LAN (lo normal desde el móvil)
/usr/bin/opencode pair --url http://192.168.31.112:49374

# Solo local (útil para probar en el navegador del propio PC)
/usr/bin/opencode pair
```

Salida: una URL `http://<ip>:49374/auth/connect/<token>` y el QR en ASCII.
En el móvil: escanear el QR o pegar el enlace. Después, «Añadir a pantalla de
inicio» deja la web como PWA para no volver a emparejar en 30 días.

---

## Abrir el servidor a la red local

Por defecto el servidor escucha **solo en `127.0.0.1`**, así que un enlace con esa
dirección no lo puede abrir el móvil. Hay que abrirlo a la LAN:

```bash
/usr/bin/opencode service set hostname 0.0.0.0
/usr/bin/opencode service start        # el cambio para el servidor: hay que relanzarlo
```

Y permitir el puerto en el cortafuegos **solo para la red de casa**:

```bash
pkexec ufw allow from 192.168.31.0/24 to any port 49374 proto tcp comment 'OpenCode web (LAN)'
```

| Ajuste | Comando |
|---|---|
| Escuchar en toda la LAN | `service set hostname 0.0.0.0` |
| Volver a solo local | `service set hostname 127.0.0.1` |
| Puerto fijo | `service set port 49374` |
| Contraseña propia | `service set password "..."` |
| Ver configuración | `service get` (vacío `{}` = todo por defecto) |

> 📌 **Estado real en este equipo (01/12/2026):** el servicio escucha en **`0.0.0.0:49374`**
> (`service.json` → `url: http://0.0.0.0:49374`) y el emparejamiento por OpenTunnel está
> desactivado. Comprobación: `ss -ltnp | grep 49374` y `cat ~/.local/state/opencode/service.json`.

> ⚠️ Cualquier `service set` **para** el servidor en segundo plano; hay que
> relanzarlo con `service start` (o `systemctl --user restart opencode-serve`).
> `service set`/`unset` no está soportado por la unidad: esta sigue «active»
> porque es `Type=oneshot` + `RemainAfterExit`.

---

## Acceso remoto por OpenTunnel

Para entrar desde fuera de casa (datos móviles), con cifrado extremo a extremo:

```bash
/usr/bin/opencode pair --remote          # la primera vez pregunta antes de exponerse
/usr/bin/opencode service set remote false   # desactivarlo después
```

Sin terminal interactiva hace falta `--yes`. **La única barrera es la contraseña
del servidor**: quien la tenga ejecuta herramientas en el equipo con los permisos
de Antonio. Estado actual: **desactivado**.

---

## Servicios systemd de arranque

De **OpenCode**, al encender el equipo (con `Linger=yes`, sin login gráfico) arrancan
`opencode-serve`, el proxy de ONLYOFFICE y el espejo de manuales:

| 📦 Unidad | Estado | Qué hace |
|---|---|---|
| `opencode-serve.service` | ✅ `enabled` | `opencode service start` → servidor web/API/TUI siempre disponible |
| `opencode-go-proxy.service` | ✅ `enabled` | proxy `:4002` del plugin IA de ONLYOFFICE |
| `sync-obsidian.path` | ✅ `enabled` | espeja los manuales en el vault al guardarlos |
| `lm-studio-app.service` | ⛔ `disabled` | app/daemon de LM Studio en modo servicio (`--run-as-service`, sin ventana) |
| `lm-studio-gui.service` | ⛔ `static` | abre LM Studio **con ventana** (sirve también el API `:1234`); se lanza a mano |
| `lmstudio-proxy.service` | ⛔ `disabled` | `lmstudio-proxy.py 4001` (métricas de tokens/s del agente local) |
| `qwen-model-load.service` | ⛔ `disabled` | carga `qwen3.8-9b` con 80k de contexto, solo a petición |
| `lm-studio-watchdog.timer` | ⛔ `disabled` | vigilaba que el `:1234` no se quedara «mudo»; sin LM Studio permanente no aplica |
| `strata.service` | ⛔ `disabled` | motor local `:8090` (~52 GB de RAM); solo lo arranca `ocv-local` o `STRATA=1 ocv`. Lanza el preset `iq3xxs-128k` (Qwen3.8 IQ3_XXS); el otro modelo (`compact-128k`, Qwen4-35B-A3B) se cambia con `strata-switch compact\|iq3xxs\|status` |
| `qwen-flash-next.service` | ⛔ `disabled` | llama.cpp `:1919` (~40 GB). Respaldo manual (`qwen-flash`) |

> 🔴 **Política desde el 25/10/2026: LM Studio NO arranca nunca por defecto.**
> Ni al encender el equipo, ni al abrir `ocv`/`opencode`, ni al arrancar el proxy.
> Solo se levanta cuando Antonio lo pide:
> `LMSTUDIO=1 ocv` · `bash ~/.config/opencode/start-lmstudio.sh`.

> 📌 **Strata tiene dos modelos (16/12/2026):** `qwen4-35b-a3b-compact` (preset `compact-128k`)
> y `qwen3.8-flash-next-iq3_xxs` (preset `iq3xxs-128k`); solo uno a la vez. `strata.service`
> arranca con `iq3xxs-128k`, mientras `opencode-local.json` pide `strata/qwen4-35b-a3b-compact`;
> como Strata responde con el modelo cargado sea cual sea el id pedido, con la unidad sirve
> Qwen3.8. Se cambia con `strata-switch compact|iq3xxs|status`. El 16/12/2026 Strata está
> **apagado** (8090 cerrado).

Claves del diseño:

- `Linger=yes` en `loginctl` → el gestor `systemd --user` arranca **al encender**,
  sin login gráfico; de OpenCode arrancan las unidades marcadas `enabled` en la tabla.
- `lmstudio-proxy.service` ya **no lleva `Wants=lm-studio-app.service`**: arrancar
  el proxy no arrastra la app.
- `qwen-model-load.service` ya **no lleva `Requires=lm-studio-app.service`**: sale
  sin hacer nada si LM Studio no responde o si Strata ocupa la VRAM, y reintenta
  ante `ETXTBSY` del binario `lms`. Se relanza a mano:
  `systemctl --user start qwen-model-load`.
- `start-lmstudio.sh` y `start-lmstudio-server.sh` siguen **sin matar ni duplicar**
  el proxy: si la unidad existe, la usan.
- ⚠️ **VRAM:** el 9B y Strata no caben juntos (Strata usa ~15,6 GB de 16 y deja
  ~400 MB). `start-lmstudio.sh` **para Strata automáticamente** para hacerle sitio al
  9B (`LMSTUDIO_KEEP_STRATA=1` para impedirlo).

```bash
systemctl --user status opencode-serve
systemctl --user is-enabled opencode-serve opencode-go-proxy sync-obsidian.path lm-studio-app lmstudio-proxy qwen-model-load lm-studio-watchdog.timer strata qwen-flash-next
systemctl --user enable|disable --now <unidad>
loginctl show-user antonio -p Linger    # debe decir Linger=yes
```

> 📌 `systemctl --user start opencode-serve` **reinicia** el servidor compartido:
> la TUI y las sesiones abiertas se reconectan, pero el momento del reinicio se
> nota (corte breve).

---

## Comprobaciones y diagnóstico

```bash
/usr/bin/opencode service status         # URL del servidor
ss -ltnp | grep 49374                    # 0.0.0.0:49374 = abierto a la LAN
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.31.112:49374/
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:4001/v1/models
pkexec ufw status | grep 49374
```

| 🔴 Síntoma | Causa probable |
|---|---|
| El móvil da «conexión rechazada» | El PC está apagado/reiniciado y el servidor no arrancó, o `hostname` sigue en `127.0.0.1` |
| El enlace abre pero no carga | ufw bloqueando el 49374 (falta la regla de la LAN) |
| El enlace da error/expirado | Caducó (5 min) o ya se usó: generar otro con `pair` |
| Pide emparejar antes de 30 días | Cambio de contraseña, datos del sitio borrados o navegador distinto |
| El agente local no responde | Es lo normal: ningún motor arranca solo. Strata: `ocv-local` o `STRATA=1 ocv`. El 9B: `LMSTUDIO=1 ocv` |

---

## Cómo revertir

```bash
# Cerrar la red (dejar solo local)
/usr/bin/opencode service set hostname 127.0.0.1 && /usr/bin/opencode service start
pkexec ufw delete allow from 192.168.31.0/24 to any port 49374 proto tcp

# Quitar el arranque automático (mantiene el servidor para uso normal)
systemctl --user disable opencode-serve.service

# Volver a habilitar LM Studio al encender (revierte la política del 25/10/2026)
systemctl --user enable --now lm-studio-app.service lmstudio-proxy.service qwen-model-load.service lm-studio-watchdog.timer
```

> 📁 Unidades: `~/.config/systemd/user/opencode-serve.service` · `lmstudio-proxy.service` · `qwen-model-load.service`
> 📁 Embebidas en: `~/Config/opencode/sesion-opencode/setup-opencode-completo.sh` (heredocs `OCSERVEEOF`, `LMPROXYUNITEOF`, `QWENLOADEOF`)
> 📁 Lanzador adaptado: `~/.config/opencode/start-lmstudio.sh`
> 📖 Documentación oficial: https://opencode.ai/v2/docs/cli/web
