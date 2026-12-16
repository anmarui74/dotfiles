# 💥 Incidencia GPU — Xid 79 (GPU caída del bus PCIe)
Registro de las caídas de la GPU NVIDIA del bus PCIe (Xid 79): las del 22/09/2026, 22/10/2026 y 25/10/2026.

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| 🔴 Incidencia reincidente · 3 episodios confirmados + 1 sin confirmar, pendiente revisión de hardware | 22/09/2026 · rev. 16/12/2026 | Antonio |

> El equipo se quedó bloqueado (sesión gráfica muerta) durante una auditoría de
> seguridad. El análisis de los logs demuestra que la causa fue la **GPU
> (Xid 79, "GPU has fallen off the bus")**, no la auditoría ni falta de memoria.
> El **25/10/2026** volvió a ocurrir exactamente lo mismo, ya con driver y firmware nuevos.

---

## 📑 Índice
1. [Resumen](#resumen)
2. [Cronología del incidente](#cronología-del-incidente)
3. [Evidencia en los logs](#evidencia-en-los-logs)
4. [Causa raíz](#causa-raíz)
5. [Qué NO fue (verificación)](#qué-no-fue-verificación)
6. [Segundo episodio — 25/10/2026](#segundo-episodio--25102026)
7. [Recomendaciones](#recomendaciones)
8. [Monitorización y comandos útiles](#monitorización-y-comandos-útiles)
9. [Estado actual](#estado-actual)

---

## Resumen

El **22/09/2026 a las 06:20:52**, mientras se ejecutaba una auditoría de seguridad
(de solo lectura), la GPU **NVIDIA GeForce RTX 4070 Ti SUPER** (PCI `0000:01:00.0`)
se cayó del bus PCIe y el kernel emitió:

```
NVRM: Xid (PCI:0000:01:00): 79, pid=5344, name=gnome-shell, GPU has fallen off the bus.
NVRM: GPU 0000:01:00.0: GPU has fallen off the bus.
```

Al perderse la GPU, abortaron todos los procesos que usaban `libnvidia-eglcore`
(`gnome-shell`, `Xwayland`, `kitty`) y el TTS `speak-kokoro-gpu` (ONNX Runtime CUDA).
Sin servidor gráfico, la sesión quedó inutilizable → reinicio manual a las 06:21:59.

> 🔁 **Reincidencia:** el **25/10/2026 a las 12:22:47** volvió a caerse el bus con el
> mismo Xid 79 (más el Xid 154, que pide reinicio), esta vez con el driver 615.78.08
> y firmware nuevo. Detalle en [Segundo episodio](#segundo-episodio--25102026).
>
> 🧾 Entre ambos hubo un tercer episodio el **22/10/2026 a las 17:44:16** (Xid 79 + 154,
> 396 `TLB invalidation failed`, volcado de Xwayland, GPU en reposo). El histórico completo
> está en [`14-historico-cortes-gpu.md`](14-historico-cortes-gpu.md).

---

## Cronología del incidente

| Hora | Evento |
|------|--------|
| 06:09:03 | Arranque del sistema (kernel 7.2.6-1-cachyos) |
| 06:10:59 – ~06:15 | 🛡️ Auditoría de seguridad en curso (**solo lectura**, carga de CPU/disco) |
| **06:20:52** | 💥 **Xid 79: la GPU se cae del bus PCIe** |
| 06:20:55 | Aborta `speak-kokoro-gpu` (ONNX Runtime CUDA) — core de 242,6 MB |
| 06:21:04 – 06:21:05 | Abortan `gnome-shell`, `Xwayland` y `kitty` (`libnvidia-eglcore`) |
| 06:21:59 | 🔄 Reinicio manual → sistema operativo de nuevo |
| 06:22:00+ | ✅ Sistema y GPU funcionando con normalidad |

> 📌 En el journal del arranque afectado hay **5904 mensajes NVRM/Xid**, todos en
> cascada del único evento Xid 79 inicial.

---

## Evidencia en los logs

| Comprobación | Resultado |
|--------------|-----------|
| `NVRM: Xid ... 79 ... GPU has fallen off the bus` | ✅ Presente (22/09/2026 06:20:52) |
| Coredumps `SIGABRT` | `speak-kokoro-gpu`, `gnome-shell`, `Xwayland`, `kitty` (06:20:55–06:21:05) |
| OOM / `out of memory` / `hung task` | ❌ Ninguno (61 GB RAM, 7 GB usados) |
| `last` del arranque afectado | `antonio tty2 06:09 - crash (00:12)` |
| Coredumps previos | Solo los 4 de este incidente |

Backtraces relevantes (todos terminan en la biblioteca NVIDIA):

```
speak-kokoro-gpu: ... libonnxruntime_providers_cuda.so ... abort (SIGABRT)
gnome-shell:      ... libnvidia-eglcore.so.615.71.09 ... abort (SIGABRT)
Xwayland:         ... libnvidia-eglcore.so.615.71.09 ... abort (SIGABRT)
kitty:            ... libEGL_nvidia.so.0 / libnvidia-eglcore.so.615.71.09 ... abort
```

---

## Causa raíz

**Xid 79 = "GPU has fallen off the bus"**: error de nivel de bus PCIe / hardware /
firmware. La GPU deja de responder y el driver no puede recuperarla.

> 📅 Los datos de la tabla son los del **primer episodio** (22/09/2026); los del
> segundo están en la comparativa de la sección [Segundo episodio — 25/10/2026](#segundo-episodio--25102026).

| Dato | Valor |
|------|-------|
| GPU | NVIDIA GeForce RTX 4070 Ti SUPER (PCI `01:00.0`, VBIOS 95.03.45.C0.10) |
| Driver | **615.71.09** (open kernel module), instalado el 11/09/2026 |
| Firmware GSP | `linux-firmware-nvidia 1:20260916-1` (actualizado el 19/09/2026) |
| `EnableGpuFirmware` | 18 → GSP activado |
| ASPM PCIe | `default` |
| Límite de potencia | 285 W |
| Episodio previo | `crash` el 16/09/2026 17:15 (logs ya rotados, causa no confirmada) |
| Carga en el momento del fallo | LM Studio (11,4 GB VRAM) + TTS ONNX CUDA + escritorio |

Causas probables, por orden de frecuencia:

1. 🔌 **Alimentación / contacto PCIe** (cable 12VHPWR/PCIe mal asentado, PSU justa ante picos transitorios).
2. 🧩 **Inestabilidad del enlace PCIe** (ASPM agresivo, riser, slot).
3. 🐞 **Bug de driver / firmware GSP**.
4. 🌡️ **Temperatura** o overclock/undervolt inestable.

---

## Qué NO fue (verificación)

| Hipótesis | Veredicto | Motivo |
|-----------|-----------|--------|
| La auditoría de seguridad | ❌ Descartada | Fue 100 % de solo lectura; no usó la GPU ni tocó kernel/servicios/sysctl. Los únicos ficheros creados (`/tmp/opencode/`) los borró el reinicio (`/tmp` es tmpfs). |
| Falta de memoria (OOM) | ❌ Descartada | Sin mensajes OOM; 61 GB de RAM con solo 7 GB usados. |
| Bloqueo por I/O del `find`/`grep` | ❌ Descartada | No hubo `hung task` ni `blocked for more than`; Xid 79 es un fallo de bus, no de disco. |

> ✅ Conclusión: el fallo es de **hardware/driver de la GPU**. La coincidencia
> temporal con la auditoría es casual.

---

## Segundo episodio — 25/10/2026

**Mismo fallo, mismo Xid, sesión gráfica muerta otra vez**, pero con driver y
firmware actualizados: la actualización de software **no lo ha arreglado**.

### 🕐 Cronología

| Hora | Evento |
|------|--------|
| 11:57 | ✅ Strata arranca y sirve el modelo (`qwen3.8-flash-next-iq3_xxs`, 64K) ocupando 14.440 MiB de VRAM |
| 12:22:47 | 💥 `NVRM: Xid (PCI:0000:01:00): 79, pid=5866, name=gnome-shell, GPU has fallen off the bus` |
| 12:22:47 | 💥 `NVRM: Xid ... 154, GPU recovery action changed from 0x0 (None) to 0x2 (OS Reboot)` |
| 12:22:48 | Cascada de **3.170 mensajes NVRM** al desmontar los contextos colgados (`TLB invalidation failed`, `mmuWalkUnmap ... NV_ERR_INVALID_STATE`, `virtmemDestruct_IMPL: memmgrFree failed`) |
| 12:22:48 | Abortan `gnome-shell` (5866), `Xwayland` (6095) y `kitty` (17986) con `SIGABRT`; el `node` de LM Studio (11826) con `SIGBUS` |
| 12:24:00 | 🔄 Reinicio del sistema (el Xid 154 lo pidió; `uptime -s` = 12:24:00). El reloj del firmware marcó 13:24 hasta que NTP lo corrigió, por eso los timestamps del journal salen desordenados |
| 12:27:56 | ⚠️ Hermes escritorio detecta la muerte del proceso GPU y cae a SwiftShader: `NVIDIA EGL fallback enabled (witnessed GPU-process death (driver 615.78.08)); routing ANGLE through SwiftShader` |
| 12:29:16 | Strata vuelve a servir el modelo |
| 12:42 | LM Studio muere con `SIGSEGV` (`Missing X server or $DISPLAY`) al relanzarse sin servidor gráfico |

### 🔍 Comparativa entre los dos episodios

| Dato | 22/09/2026 | 25/10/2026 |
|------|------------|------------|
| Kernel | 7.2.6-1-cachyos | **7.3.0-5-cachyos** |
| Xid | 79 (caída del bus) | 79 + **154** (pide reinicio) |
| Driver | 615.71.09 | **615.78.08** (open, build 23/10) |
| Firmware GSP | `1:20260916-1` | **`1:20261019-1`** |
| Mensajes NVRM en cascada | 5.904 | 3.170 |
| Procesos muertos | gnome-shell, Xwayland, kitty, speak-kokoro-gpu | gnome-shell, Xwayland, kitty, node de LM Studio |
| Carga de VRAM | LM Studio 11,4 GB + TTS CUDA | **Strata 14.440 MiB** de 16.376 (96 %) |
| Enlace PCIe tras el fallo | Sano | **Sano** (Gen4 x16, D0, 0 errores AER) |
| Resultado | Reinicio manual | Reinicio pedido por el driver (Xid 154) |

> 📌 **Conclusión clave:** dos episodios con **versiones distintas** de driver y
> firmware descartan prácticamente la causa software. El peso se desplaza al
> **hardware: alimentación, contacto del slot o integridad del enlace PCIe**.

### 🧠 Contexto de riesgo detectado

No provoca un Xid 79, pero agrava el desastre posterior y hay que corregirlo:

- Con Strata en pie la VRAM queda al **96 %** (15.720 de 16.376 MiB).
- LM Studio intentó cargar un modelo igualmente y registró a las 12:30:28:
  `GPU 0: Used: 17,09 GB, Total: 17,17 GB, Free: 86,38 MB`.
- `qwen-model-load.service` está en `failed` porque
  `/home/antonio/.lmstudio/bin/lms` responde *«El fichero de texto está ocupado»*
  (`ETXTBSY`: LM Studio está reescribiendo el binario). Aunque arrancara,
  intentaría meter el 9B con Strata ya ocupando la VRAM.

### 📉 Pérdida de logs

El journal solo conserva **4 arranques** (44 MB en `/var/log/journal`), así que
del 22/09/2026 ya no queda nada consultable: la única fuente es este manual.
Conviene activar retención explícita en `journald.conf` para el próximo episodio.

---

## Recomendaciones

> ⚠️ Tras el segundo episodio, el orden cambia: **el hardware pasa a ser la
> prioridad absoluta** y los paliativos de software solo reducen la probabilidad.

### 🔧 Hardware (prioritario)
1. Apagar, **reapretar la GPU** en el slot y **reconectar el cable de alimentación** hasta el clic.
2. Usar **cables PCIe/12VHPWR separados** (evitar daisy-chain y adaptadores).
3. Revisar la **potencia y la edad de la PSU** (una 4070 Ti SUPER con picos + CPU puede rozar el límite).
4. **BIOS**: ASPM del slot en `Disabled` (no `Auto`), forzar **Gen4** en ese slot y comprobar si hay versión más nueva que la instalada (`1.A94`, 27/11/2026; la que había cuando se escribió esta lista era `1.A70`).
5. Medir **temperaturas bajo carga** (Strata + escritorio) con `nvidia-smi dmon`.
6. Si se repite un tercer episodio, **abrir RMA/garantía** con estos dos registros como evidencia.

### 💻 Software (paliativos, reversibles)
| Medida | Comando / cambio |
|--------|------------------|
| Desactivar ASPM PCIe | añadir `pcie_aspm=off` a la línea del kernel |
| Revertir firmware GSP | volver a `linux-firmware-nvidia 1:20260910-1` |
| Limitar potencia GPU | `nvidia-smi -pl 250` (o servicio al arranque) |
| Evitar CUDA concurrente | no usar LM Studio y TTS GPU a la vez (o TTS en CPU) |
| Evitar sobre-suscripción de VRAM | no cargar el 9B de LM Studio con Strata activo |
| Journal persistente | fijar `Storage=persistent` y `SystemMaxUse` en `journald.conf` |
| Vigilante de Xid | script + timer que registre cualquier `Xid`/`NVRM` y avise por Telegram |

---

## Monitorización y comandos útiles

```bash
# Ver Xid/NVRM del arranque actual
journalctl -b -k | grep -iE 'Xid|NVRM|fallen off'

# Ver Xid/NVRM de un arranque anterior (p. ej. el que cascó)
journalctl -b -1 -k | grep -iE 'Xid|NVRM'

# Solo los Xid reales de la GPU (Xid 79 = bus, Xid 154 = pide reinicio)
journalctl -b -1 --no-pager | grep -iE 'NVRM: Xid' | grep -viE 'RTL8126|r8169'

# Coredumps recientes
coredumpctl list
coredumpctl info <PID>

# Estado y potencia de la GPU
nvidia-smi
nvidia-smi -q -d POWER
nvidia-smi dmon            # monitor en vivo (temp, potencia, uso)

# Quién ocupa la VRAM (evitar sobre-suscripción)
nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv

# Enlace PCIe real (debe ser Gen4 x16)
cat /sys/bus/pci/devices/0000:01:00.0/current_link_{speed,width}
cat /sys/bus/pci/devices/0000:01:00.0/aer_dev_correctable

# Versión de driver y firmware
cat /proc/driver/nvidia/version
cat /proc/driver/nvidia/params | grep -iE 'EnableGpuFirmware|PreserveVideoMemory'
```

---

## Estado actual

| Elemento | Estado |
|----------|--------|
| Sistema | ✅ Operativo (último reinicio 16/12/2026, 17:39) |
| GPU | ✅ Funcionando — enlace PCIe Gen4 x16, estado D0, 0 errores AER |
| Driver | ✅ 620.85.02 (open) + `linux-firmware-nvidia 1:20261124-1` |
| Episodios | 🔴 **3 confirmados** (22/09, 22/10 y 25/10/2026) + 1 sin confirmar (16/09/2026) |
| Secuela activa | ⚠️ Hermes escritorio en SwiftShader (sin aceleración) tras el fallo del 25/10 |
| Cambios aplicados | ❌ Ninguno (a la espera de revisar el hardware) |

---

> 📁 Este manual vive en `~/.config/opencode/documentacion/08-incidencia-gpu-xid79.md`
> (activo) y `~/Config/opencode/documentacion/08-incidencia-gpu-xid79.md` (backup).
> Se sincroniza automáticamente con `sync-opencode.sh`.
> 🧾 Histórico completo de cortes (Linux y Windows): [`14-historico-cortes-gpu.md`](14-historico-cortes-gpu.md).
