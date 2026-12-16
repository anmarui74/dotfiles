# 🧾 Histórico de cortes de GPU y cuelgues del equipo
Recopilación de todos los cortes del subsistema gráfico registrados: qué hay documentado, con qué evidencia y hasta dónde llegan los datos.

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| 🧾 Informe · 3 episodios Linux confirmados + 1 sin confirmar (4 documentados) + más de 100 volcados en Windows | 25/10/2026 · rev. 16/12/2026 | Antonio |

> Este informe **no inventa historial**: separa lo que está documentado con evidencia de lo que
> solo consta como referencia. El registro local de Linux arranca el **24/10/2026** (journal,
> `wtmp` y `pacman.log` empiezan ese día; el 16/12/2026 el journal conserva desde el
> **27/11/2026**: 274,8 MB y 44 arranques); lo anterior solo se puede reconstruir con notas,
> manuales, el vigía de GPU y los datos del lado Windows.

---

## 📑 Índice
1. [Alcance real de los registros](#alcance-real-de-los-registros)
2. [Episodios en Linux](#episodios-en-linux)
3. [Episodios en Windows](#episodios-en-windows)
4. [Lo que registró el vigía (22–25/10/2026)](#lo-que-registró-el-vigía-22252026)
5. [Patrón y cadencia](#patrón-y-cadencia)
6. [Qué está descartado con medidas](#qué-está-descartado-con-medidas)
7. [Lo que NO se puede afirmar](#lo-que-no-se-puede-afirmar)
8. [Cómo completar el expediente](#cómo-completar-el-expediente)
9. [Estado actual](#estado-actual)

---

## Alcance real de los registros

| Fuente | Cobertura | Qué aporta |
|--------|-----------|------------|
| `journalctl` (systemd) | **27/11/2026 → hoy** (44 arranques, 274,8 MB; el 16/12/2026) | Trazas NVRM/Xid de los episodios del 25/10 |
| `wtmp` / `last` | **24/10/2026 → hoy** | Reinicios y apagados (limpios o no) |
| `/var/log/pacman.log` | **24/10/2026 → hoy** | Versiones de driver instaladas |
| `coredumpctl` | 25/10/2026 | Volcados de gnome-shell, Xwayland, kitty, LM Studio |
| Vigía GPU Linux (`hermes-vigia-gpu`) | **22/10/2026 → hoy** (1 muestra/s, CSV por día) | Temperatura, potencia, enlace PCIe, AER y Xid con hora exacta. Retención 10 días |
| Windows `LiveKernelReports` | **desde junio de 2025** (>100 volcados `WATCHDOG`) | La serie más larga que existe, pero **solo se lee desde Windows** |
| Notas del dual boot y manuales | Septiembre–octubre 2026 | Episodios puntuales con su contexto |
| Memoria (grafo) | 2026 | Entidades de incidencia y lecciones |

⚠️ **No hay journal de Linux anterior al 27/11/2026** (el 16/12/2026 ocupa 274,8 MB y guarda
44 arranques; entonces eran 46 MB y 5 arranques). Cualquier corte de Linux anterior a esa
fecha que no esté en una nota **no se puede** reconstruir desde este equipo.

---

## Episodios en Linux

| # | Fecha | Hora | Evidencia | Consecuencia | ¿Confirmado? |
|---|-------|------|-----------|--------------|--------------|
| 1 | 16/09/2026 | 17:15 | Entrada `crash` en `last`; logs ya rotados | Cuelgue del equipo | ⚠️ **No** (causa sin confirmar) |
| 2 | 22/09/2026 | 06:20:52 | `NVRM: Xid 79, GPU has fallen off the bus` (pid gnome-shell) + **5.904** líneas NVRM en cascada | Murieron gnome-shell, Xwayland, kitty y el TTS CUDA; reinicio manual a las 06:21:59 | ✅ Sí |
| 3 | 22/10/2026 | 17:44:16 | `Xid 79` + `Xid 154 (OS Reboot)`, **396** `TLB invalidation failed`, volcado de Xwayland | Cuelgue a los **8 minutos del arranque** y con la GPU **en reposo** (44 °C, 11 W, P8); NTFS compartido sucio; una nota del canal se perdió | ✅ Sí |
| 4 | 25/10/2026 | 12:22:47 | `Xid 79` + `Xid 154`, **3.170** líneas NVRM (aserciones MMU/TLB) | SIGABRT de gnome-shell, Xwayland y kitty; SIGBUS del node de LM Studio; reinicio del sistema a las 12:24 | ✅ Sí |

### 🔎 Detalle del episodio del 25/10 (el mejor documentado)

| Hora | Hecho |
|------|-------|
| 12:22:47 | 🛑 El vigía de GPU registra la **primera muestra con `nvidia-smi` KO** (15 muestras seguidas sin datos) |
| 12:22:47 | 💥 `NVRM: Xid (PCI:0000:01:00): 79 ... GPU has fallen off the bus` + `Xid 154 → OS Reboot` |
| 12:22:48 | Cascada de 3.170 NVRM; abortan gnome-shell, Xwayland, kitty y el node de LM Studio |
| 12:24:00 | 🔄 Reinicio del sistema (lo pidió el propio driver) |
| 12:27:56 | Hermes escritorio detecta la muerte del proceso GPU y cae a SwiftShader |

> 📌 Es el único episodio con **correlación de primera mano**: el vigía vio desaparecer la GPU en el
> mismo segundo que el kernel emitió el Xid.

---

## Episodios en Windows

| Fecha | Qué consta | Evidencia |
|-------|-----------|-----------|
| **Desde junio de 2025** | **103 volcados `WATCHDOG*`** en `C:\Windows\LiveKernelReports` | Timeouts del subsistema gráfico (dxgkrnl); en el peor caso, reinicio no limpio |
| **04/01/2026** | **30 volcados en 20 minutos** en un ciclo de suspender/reanudar | 38 de los 103 están ligados a suspensión |
| **18/10/2026** | Reinicio no limpio | Dejó un `hermes update` a medias |
| **22/10/2026** | Misma familia que el Xid 79 de Linux (mismo equipo, distinto SO) | Conclusión del Hermes de Windows tras revisar sus eventos |

**Lectura clave:** el fallo **no es de un solo sistema operativo**. Aparece como `Xid 79` en Linux y
como volcados `WATCHDOG` en Windows, sobre el **mismo hardware**. Ese es el dato más fuerte del
expediente y el que descarta un driver o un kernel concretos como causa única.

---

## Lo que registró el vigía (22–25/10/2026)

El servicio `hermes-vigia-gpu` toma una muestra por segundo y anota cuántos `Xid` nuevos aparecen.
Resumen de los cuatro CSV que se conservan:

| Día | Muestras | Ventana registrada | Incidencias | Xid detectados |
|-----|----------|--------------------|-------------|----------------|
| 22/10 | 18.203 | 19:02 → 00:42 | Hueco de 35 min (equipo apagado) | 0 (el fallo fue a las 17:44, **antes** de que arrancara el vigía) |
| 23/10 | 54.664 | 06:50 → 23:50 | Hueco de 1 h 47 min | 0 |
| 24/10 | 44.106 | 09:35 → 22:59 | Hueco de 1 h 8 min | 0 |
| 25/10 | 24.631 | 07:25 → 13:22 | Hueco del reinicio (12:23 → 13:24, con el reloj desfasado 1 h) | ✅ **2** (a las 12:23:01) |

En el momento del Xid, el vigía ya no podía leer la tarjeta: temperatura, potencia, VRAM y `pstate`
vacíos y el enlace reportando `Unknown x63`. La GPU había dejado de responder.

---

## Patrón y cadencia

| Intervalo | Días |
|-----------|------|
| 16/09 → 22/09/2026 | 6 días |
| 22/09 → 22/10/2026 | 30 días |
| 22/10 → 25/10/2026 | **3 días** |

- Fechas muy distintas de driver: **615.71.09** en el del 22/09 y **615.78.08** en el del 25/10, con
  firmware GSP distinto en cada uno. Actualizar software **no lo ha evitado**.
- En el episodio del 22/10 la GPU estaba **en reposo** (44 °C, 11 W, sin modelos cargados): no hace
  falta carga para que caiga.
- Siempre deja la misma secuela: procesos gráficos abortados y, si el disco compartido estaba
  escribiendo, el NTFS queda sucio.
- La cadencia **se está acortando** (6 → 30 → 3 días), aunque con tan pocos puntos no es una
  tendencia estadística, solo una observación.

---

## Qué está descartado con medidas

| Hipótesis | Veredicto | Medida que lo descarta |
|-----------|-----------|------------------------|
| VRAM defectuosa | ❌ | `memtest_vulkan`: **3.341 iteraciones, 0 errores** |
| Temperatura | ❌ | Cayó en reposo (44 °C) y a 49–62 °C con carga; nunca en el límite |
| BIOS desactualizada | ❌ | Actualizada el **18/10/2026** (1.A70 → 1.A93, AGESA PI-1.3.0.1d) y volvió a caer el 22/10 y el 25/10 |
| Suspensión como causa única | ❌ | El del 22/10 y el del 25/10 ocurrieron **en plena sesión** |
| Errores del enlace PCIe | ❌ | Contadores AER a cero; enlace Gen4 x16 tras cada caída |
| «Inicio rápido» de Windows | ❌ | Ya estaba desactivado (`HiberbootEnabled = 0`) |
| Flag sucio del NTFS | ❌ (es consecuencia) | El sistema muere sin desmontar; `chkdsk` no encuentra errores |
| Disco Seagate / SMART | ❌ | `PASSED`, 0 sectores reasignados, 157 MB/s sostenidos |
| Auditoría de seguridad del 22/09 | ❌ | Era de solo lectura, sin uso de GPU |

---

## Lo que NO se puede afirmar

1. **No hay lista completa de los 103 volcados `WATCHDOG`** con sus fechas: viven en
   `C:\Windows\LiveKernelReports` y solo se leen desde Windows.
2. **No hay journal de Linux antes del 24/10/2026.** Los episodios de 2025 y principios de 2026, si
   los hubo en Linux, no están registrados aquí.
3. **El corte del 16/09/2026 no está confirmado** como GPU: consta como `crash` y sus logs se
   rotaron.
4. **No se sabe si los 103 volcados de Windows son todos de la misma familia** (gráfico) ni su
   reparto por año: junio 2025 → hoy son ~16 meses, no dos años.
5. Con 4 fechas no se puede hablar de periodicidad; solo de que **se repite y se acorta**.

---

## Cómo completar el expediente

Sin tocar nada del sistema, solo recopilando:

**En Windows** (el lado que tiene la serie larga):

```powershell
# Fechas y tamaños de todos los volcados gráficos
Get-ChildItem C:\Windows\LiveKernelReports\WATCHDOG*.dmp |
  Select-Object LastWriteTime, Length, Name | Sort-Object LastWriteTime

# Eventos de caída y de driver
Get-WinEvent -FilterHashtable @{LogName='System'; Id=41,1001,4101,6008} |
  Select-Object TimeCreated, Id, ProviderName | Sort-Object TimeCreated

# CSVs del vigía de 15 s (retención 10 días)
Get-ChildItem "$env:LOCALAPPDATA\hermes\diagnostico\gpu-*.csv"
```

**En Linux** (para no volver a perder el histórico):

```bash
# Retención actual (16/12/2026): 274,8 MB y 44 arranques
journalctl --disk-usage
journalctl --list-boots --no-pager

# Vigía: CSV por día en ~/.local/state/hermes-gpu/ (retención 10 días)
hermes-vigia-gpu.py --estado
```

> 💡 Si se quiere historial de verdad, hay que subir la retención del journal
> (`Storage=persistent` y un `SystemMaxUse` amplio en `journald.conf`) y ampliar los días del vigía.
> Hoy, cualquier corte de Linux de hace un mes es irrecuperable.

---

## Estado actual

| Elemento | Estado |
|----------|--------|
| GPU | ✅ Funcionando (RTX 4070 Ti SUPER, Gen4 x16, AER a cero) |
| Driver | ✅ 620.85.02 (open) + `linux-firmware-nvidia 1:20261124-1` |
| Vigía de GPU | ✅ Activo desde el 22/10/2026 (1 muestra/s, retención 10 días) |
| Episodios Linux confirmados | 🔴 **3** (22/09, 22/10, 25/10/2026) + 1 sin confirmar (16/09) |
| Volcados Windows | 🔴 **>100** desde junio de 2025 |
| Medidas aplicadas | ❌ Ninguna sobre la GPU (decisión de Antonio: seguir observando) |
| Secuela activa | ⚠️ Hermes escritorio en SwiftShader desde el corte del 25/10 |

---

> 📁 Este informe vive en `~/.config/opencode/documentacion/14-historico-cortes-gpu.md`
> (activo) y `~/Config/opencode/documentacion/14-historico-cortes-gpu.md` (backup).
> Detalle del fallo y recomendaciones: [`08-incidencia-gpu-xid79.md`](08-incidencia-gpu-xid79.md).
> Datos del vigía: `~/.local/state/hermes-gpu/gpu-AAAAMMDD.csv`.
