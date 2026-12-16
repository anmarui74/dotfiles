# 🖥️ Hardware del equipo de Antonio
Información completa del hardware del sistema (índice `data/hardware/index.json`).

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Activo | 16/08/2026 · rev. 16/12/2026 | Antonio |

> 🕐 **Re-verificado el 11/10/2026** con volcado privilegiado completo (`pkexec`): CPU, RAM, placa, GPU, discos/SMART, red y sensores. El índice `data/hardware/index.json` está actualizado al **11/10/2026**. El **kernel** y el **driver NVIDIA** se refrescan a mano cuando cambian de versión (última vez, 16/12/2026). Volcado completo: `hardware-query.py scan` (pide `pkexec`).

| 🖥️ Sistema | 🐧 Kernel | 📐 Arquitectura |
|------------|----------|-----------------|
| CachyOS (Arch rolling) | 7.3.9-1-cachyos | x86_64 |

| 🖥️ Escritorio | 🐚 Shell | 🌍 Locale / Zona |
|---------------|----------|------------------|
| GNOME 51.2 (Wayland, GDM) | zsh | es_ES.UTF-8 · Europe/Madrid |

> 📊 **Información actualizada:** 11/10/2026 (kernel, 16/12/2026) · Verificada con volcado privilegiado `pkexec` (`inxi`, `dmidecode`, `smartctl`, `nvidia-smi`, `btrfs`, `sensors`)

---

## 📑 Índice
1. [CPU](#cpu)
2. [RAM](#ram)
3. [Placa base](#placa-base)
4. [GPU](#gpu)
5. [Monitores](#monitores)
6. [Almacenamiento](#almacenamiento)
7. [Red](#red)
8. [Sensores (en reposo)](#sensores-en-reposo)
9. [Cómo consultar el hardware](#cómo-consultar-el-hardware)

---

## 🖥️ CPU

| Campo | Valor |
|---|---|
| Modelo | AMD Ryzen 9 7900 12-Core Processor |
| Arquitectura | Zen 4 (socket AM5) |
| Núcleos / hilos | 12 núcleos físicos / 24 hilos (2 por núcleo) |
| Frecuencia | Máx. 5485 MHz · Mín. 430 MHz |
| Caché | L1d 384 KiB · L1i 384 KiB · L2 12 MiB · L3 64 MiB |
| Microcode | 0xa60120c (familia 25, modelo 97, stepping 2) |
| Virtualización | AMD-V (SVM, avic, vgif, x2avic) |
| ISA | AVX-512 completo, AVX2, FMA3, BMI1/2, AES-NI, SHA-NI, VAES, GFNI, F16C |
| Vulnerabilidades | Casi todas "Not affected"; Spectre v1/v2 mitigadas (Enhanced/Automatic IBRS) |

## 💾 RAM

| Campo | Valor |
|---|---|
| Total | 64 GB (61,9 GiB usables) · 2 DIMMs de 32 GiB |
| Tipo | DDR5 @ 6000 MT/s (3000 MHz) · Dual-rank |
| Módulo | Corsair Vengeance CMK64GX5M2B6000Z30 |
| Slots | DIMMA2 y DIMMB2 ocupados (32 GiB c/u) · DIMMA1 y DIMMB1 vacíos |
| Swap | zram0 de 61,9 GiB (algoritmo zstd) |

## 🔌 Placa base

| Campo | Valor |
|---|---|
| Modelo | MSI MAG X870 TOMAHAWK WIFI (MS-7E51) |
| BIOS | American Megatrends 1.A70 (12/02/2025) · UEFI |
| Chipset | AMD X870 · Socket AM5 · Factor ATX |

## 🎮 GPU

| Campo | Valor |
|---|---|
| GPU dedicada | NVIDIA GeForce RTX 4070 Ti SUPER (Ada Lovelace, AD103) |
| VRAM | 16376 MiB (~16 GB GDDR6X) |
| Driver | nvidia 620.85.02 · CUDA 13.5 · Vulkan 1.4 · PCIe Gen4 x16 |
| iGPU integrada | AMD Radeon 610M (Raphael, RDNA2) · driver amdgpu · bus 71:00.0 |
| Uso CUDA | Strata (`:8090`, Qwen4-35B-A3B o Qwen3.8 IQ3_XXS), llama.cpp (`:1919`), LM Studio (Qwen 3.8-9B) y whisper-cpp (transcripción ~0,85 s) |

> ⚠️ El **22/09/2026** la GPU sufrió un **Xid 79** ("GPU has fallen off the bus") que
> tumbó la sesión gráfica. Detalle en [08-incidencia-gpu-xid79.md](08-incidencia-gpu-xid79.md).

## 🖥️ Monitores

| Conexión | Modelo | Tamaño | Resolución activa | ¿Principal? |
|---|---|---|---|---|
| DP-1 | LG HDR 4K | 27,2" (600×340 mm) | **3840×2160** (4K) · 163 ppp · escala 133% · 60 Hz | No |
| DP-2 | LG HDR 4K | 27,2" (600×340 mm) | **3840×2160** (4K) · 163 ppp · escala 133% · 60 Hz | Sí |

> ⚠️ La resolución **física** es 3840×2160. `xrandr` bajo **Xwayland** reporta 5760×3240 (×1,5), que es un artefacto del servidor X, no la resolución real.

## 💽 Almacenamiento

| Dispositivo | Modelo | Tamaño | Sistema de archivos | Montaje |
|---|---|---|---|---|
| nvme0n1 | Kingston SFYRS1000G | 1 TB | btrfs + vfat | `/`, `/home`, `/var/*` + `/boot/efi` |
| nvme1n1 | Kingston SFYRD4000G | 4 TB | NTFS | particiones Windows (no montadas) |
| sda | Crucial CT1000MX500SSD1 | 1 TB | btrfs | `/run/media/antonio/CRUCIAL` |
| sdb | Toshiba HDWE140 | 3,6 TB | NTFS (disco dinámico) | `/mnt/toshiba` |
| sdc | Toshiba HDWE140 | 3,6 TB | NTFS (disco dinámico) | `/mnt/toshiba` |
| sdd | Seagate ST4000NM0035 | 3,6 TB | NTFS | `/mnt/seagate` |
| zram0 | swap comprimido (zstd) | 61,9 GiB | swap | `[SWAP]` |

> Contenedor Docker activo: **open-webui** (ghcr.io/open-webui/open-webui:main)

## 🌐 Red

### 📡 WiFi

| Campo | Valor |
|---|---|
| Chipset | Qualcomm WCN785x Wi-Fi 7 (802.11be), 320 MHz, 2×2 · FastConnect 7800 |
| Driver | ath12k_wifi7_pci · kernel module ath12k_wifi7 |
| Red conectada | ZIPE (BSSID 64:64:4a:bc:af:70) · canal 36 · 5180 MHz · ancho 160 MHz |
| Velocidades | RX 2161,3 Mbps · TX 1921,5 Mbps (HE-MCS 11, NSS 2) |
| Señal | −35 dBm (excelente) |
| IP | 192.168.31.112/24 · MAC d8:b3:2f:2d:ff:09 · modo managed |

### 🔌 Ethernet y Bluetooth

| Interfaz | Detalle |
|---|---|
| enp8s0 | Realtek RTL8126 5GbE (driver r8169) · caída (se usa WiFi) · MAC 34:5a:60:52:b8:58 |
| Bluetooth | Qualcomm integrado en WCN785x · MAC D8:B3:2F:2D:FF:0A · arriba |

### 🌐 Redes virtuales

| Interfaz | IP | Uso |
|---|---|---|
| vmnet1 | 192.168.123.1/24 | VMware host |
| vmnet8 | 192.168.73.1/24 | VMware NAT |
| docker0 | 172.17.0.1/16 | Docker |

## 🌡️ Sensores (en reposo)

| Sensor | Valor |
|---|---|
| CPU Tctl | ~49–60 °C |
| CPU Tccd1 / Tccd2 | ~47–50 °C / ~45–49 °C |
| RAM SPD (`spd5118`) | ~47–50 °C (aviso 55, crítico 85) |
| GPU NVIDIA | ~45–58 °C · consumo 13–52 W |
| iGPU AMD | ~49–55 °C · consumo 40–50 W |
| NVMe (sistema / datos) | Composite ~44–61 °C · Sensor 2 ~66–73 °C |
| WiFi / Ethernet | ~64 °C / ~52 °C |
| USB4/xhci (`prom21`) | ~67–69 °C |

---

## 🛠️ Cómo consultar el hardware

| Comando | Descripción |
|---|---|
| `source ~/.config/opencode/hardware-query.sh && hw_query status` | Resumen rápido |
| `hw_query cpu` / `hw_query gpu` / `hw_query ram` | Detalle de una sección |
| `python3 ~/.config/opencode/hardware-query.py scan` | Reescaneo completo (actualiza el índice) |
| `hw_query all` | Índice completo en JSON |

> ⚠️ **Regenerar el índice con datos DMI (RAM/placa):** el `scan` usa `dmidecode` vía `pkexec` (ventana de contraseña). Lanzado por el agente, `pkexec` no alcanza el agente polkit (no hereda la sesión gráfica) y RAM/placa quedan incompletas. Exporta antes el entorno de GNOME:
> ```bash
> export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/1000/bus"
> export XDG_RUNTIME_DIR="/run/user/1000"
> python3 ~/.config/opencode/hardware-query.py scan
> ```

> 📝 Procedimiento completo del **informe del sistema** (SMART, btrfs, sensores): [09-informe-sistema.md](09-informe-sistema.md).

---

> 📁 `~/.config/opencode/documentacion/hardware-info.md` · `~/Config/opencode/documentacion/hardware-info.md`
> 🔧 Datos: `~/.config/opencode/data/hardware/index.json` (regenerar con `hardware-query.py scan`; `meta.generated`/`meta.source` dinámicos desde el 22/09/2026)
