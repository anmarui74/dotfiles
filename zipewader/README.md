# 🌤️ Zipe Weather
Extensión propia de GNOME Shell que muestra el tiempo actual y el pronóstico de 10 días en la barra superior.

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ Activa (compatible con GNOME Shell 45 – 51) | 10/07/2026 · rev. 23/11/2026 | Antonio |

> 🌤️ Extensión hecha a medida para Pechina (Almería). Los datos se obtienen de la API pública de **Open-Meteo**, sin clave de API.

---

## 📑 Índice

1. [Descripción general](#descripción-general)
2. [Características](#características)
3. [Instalación](#instalación)
4. [Configuración](#configuración)
5. [Estructura del proyecto](#estructura-del-proyecto)
6. [Compatibilidad con GNOME Shell](#compatibilidad-con-gnome-shell)
7. [Datos y API](#datos-y-api)
8. [Historial de cambios](#historial-de-cambios)

---

## Descripción general

**Zipe Weather** (`zipe-weather@antonio`) es una extensión de GNOME Shell escrita en JavaScript (ESM, GNOME 45+). Añade un indicador en la barra superior (lado derecho) con:

- El icono del tiempo y la **temperatura actual**.
- Un **menú desplegable** con el pronóstico de los próximos **10 días**.

El nombre "Zipe" viene del SSID de la red Wi-Fi de casa.

---

## Características

| Función | Detalle |
|---------|---------|
| 🌡️ Temperatura actual | Icono + grados en la barra superior |
| 🎨 Fondo del desplegable | Copia el color real de la barra (lo lee del panel al abrir el menú) |
| 📅 Pronóstico 10 días | Fecha, icono, mín/máx, probabilidad de lluvia y viento |
| 🔄 Actualización automática | Cada **1 hora** (`GLib.timeout_add_seconds`) |
| ♻️ Reintentos | Con espera creciente (15 s → 300 s) si falla la red |
| 📍 Ubicación configurable | Búsqueda de ciudad por nombre en las preferencias |
| 🌐 Sin clave de API | Usa Open-Meteo (forecast + geocoding) |
| 🌍 Códigos WMO | Traducidos a español con iconos simbólicos de GNOME |

---

## Instalación

La extensión vive en tres ubicaciones que deben mantenerse sincronizadas:

| Ruta | Rol |
|------|-----|
| `~/Config/zipewader/` | 📦 Proyecto fuente (aquí se edita) |
| `~/.local/share/gnome-shell/extensions/zipe-weather@antonio/` | ⚙️ Copia instalada (la que carga GNOME) |
| `~/Documentos/dotfiles/zipewader/` | 🔐 Copia de respaldo (repo git) |

Instalación manual desde el proyecto fuente:

```bash
cd ~/Config/zipewader
cp -a extension.js metadata.json prefs.js stylesheet.css schemas \
  ~/.local/share/gnome-shell/extensions/zipe-weather@antonio/
glib-compile-schemas ~/.local/share/gnome-shell/extensions/zipe-weather@antonio/schemas
```

Reiniciar la sesión (o cerrar y volver a iniciar sesión en Wayland) y comprobar el estado:

```bash
gnome-extensions info zipe-weather@antonio | grep -E "Activado|Estado"
```

---

## Configuración

Las preferencias se abren con **Extension Manager** o con:

```bash
gnome-extensions prefs zipe-weather@antonio
```

Permiten **buscar una ciudad** por nombre (geocoding de Open-Meteo) y guardar sus coordenadas. Los ajustes se almacenan en dconf bajo el esquema `org.gnome.shell.extensions.zipe-weather`:

| Clave | Tipo | Por defecto | Descripción |
|-------|------|-------------|-------------|
| `latitude` | `d` (double) | `36.9157` | Latitud de la ubicación |
| `longitude` | `d` (double) | `-2.4411` | Longitud de la ubicación |
| `city-name` | `s` (string) | `Pechina` | Nombre mostrado de la ubicación |
| `panel-box` | `s` (string) | `right` | Zona de la barra donde se coloca el indicador: `left`, `center` o `right` |
| `panel-position` | `i` (int) | `0` | Índice dentro de esa zona (`0` = el más a la izquierda de la zona) |

Leer/editar por terminal:

```bash
GSETTINGS_SCHEMA_DIR=~/.local/share/gnome-shell/extensions/zipe-weather@antonio/schemas \
  gsettings get org.gnome.shell.extensions.zipe-weather city-name
```

---

## Estructura del proyecto

```text
~/Config/zipewader/
├── extension.js                        # Lógica de la extensión (indicador + menú + fetch)
├── prefs.js                            # Ventana de preferencias (GTK4 / Adw)
├── metadata.json                       # Metadatos (uuid, versión, shell-version)
├── stylesheet.css                      # Estilos del indicador y del menú
├── schemas/
│   ├── org.gnome.shell.extensions.zipe-weather.gschema.xml
│   └── gschemas.compiled               # Esquema compilado (generado)
├── README.md                           # Este documento
└── zipe-weather@antonio.shell-extension.tar.gz   # Paquete instalable (generado)
```

Regenerar el paquete `.tar.gz`:

```bash
cd ~/Config/zipewader
tar czf zipe-weather@antonio.shell-extension.tar.gz \
  extension.js metadata.json prefs.js stylesheet.css schemas
```

---

## Compatibilidad con GNOME Shell

`metadata.json` declara soporte para **GNOME Shell 45 – 51**:

```json
"shell-version": ["45", "46", "47", "48", "49", "50", "51"]
```

> 📌 **Nota (07/10/2026):** la extensión se creó para GNOME 50. Al actualizar a **GNOME Shell 51** aparecía como _Out of Date_ porque el metadata solo llegaba a la 50. Se verificó el código contra las fuentes reales de GNOME Shell 51.0 (`js/ui/panelMenu.js`, `js/ui/popupMenu.js`, `js/ui/panel.js`): **ninguna API usada cambió de firma**, así que bastaba con declarar la 51 y limpiar deprecaciones.

APIs usadas y su estado en GNOME 51:

| API | Estado en 51 |
|-----|--------------|
| `PanelMenu.Button._init(menuAlignment, nameText, dontCreateMenu)` | ✅ Sin cambios |
| `PopupMenu.PopupBaseMenuItem` / `PopupMenuItem` / `PopupSeparatorMenuItem` | ✅ Sin cambios |
| `menu.removeAll()` / `addMenuItem()` / `setSourceAlignment()` / `menu.box` | ✅ Sin cambios |
| `Main.panel.addToStatusArea(role, indicator, position, box)` | ✅ Sin cambios |
| `Soup.Session` + `send_and_read_async` (Soup 3) | ✅ Sin cambios |
| `St.BoxLayout` sin propiedad `vertical` | ✅ Correcto (la propiedad se eliminó en 51) |
| `log()` | ⚠️ Deprecado → sustituido por `console.debug()` |

---

## Datos y API

| Servicio | Endpoint | Uso |
|----------|----------|-----|
| Pronóstico | `https://api.open-meteo.com/v1/forecast` | Tiempo actual + 10 días |
| Geocoding | `https://geocoding-api.open-meteo.com/v1/search` | Búsqueda de ciudad en preferencias |

Parámetros del pronóstico: `current=temperature_2m,weathercode` y `daily=temperature_2m_max,temperature_2m_min,weathercode,precipitation_sum,precipitation_probability_max,wind_speed_10m_max`, con `timezone=auto` y `forecast_days=10`.

Los **códigos WMO** se traducen a texto en español (`WMO_DESC`) y a iconos simbólicos de GNOME (`WMO_ICON`).

---

## Historial de cambios

| Versión | Fecha | Cambios |
|---------|-------|---------|
| 6 | 23/11/2026 | 🎨 El fondo del menú se lee **en caliente** del panel (inline de Dash to Panel o color del tema) y se aplica en cada apertura: si cambias la transparencia o el tema, el desplegable se iguala solo. `rgba(0,0,0,0.4)` queda solo como respaldo en el CSS |
| 5 | 23/11/2026 | 📌 Posición del indicador fija y configurable: nuevas claves `panel-box` (`left`/`center`/`right`) y `panel-position` (índice), aplicadas al activar y en caliente; al cambiar una de ellas no se vuelve a pedir el tiempo |
| 4 | 23/11/2026 | 🎨 El fondo del menú de 10 días imita el tono real de la barra superior: `rgba(0, 0, 0, 0.4)` (Dash to Panel, `trans-bg-color #000` + `trans-panel-opacity 0,4`), con borde transparente y radio 14 px (antes `rgba(0,0,0,0.6)`) |
| 3 | 07/10/2026 | ➕ Soporte de GNOME Shell 51 · `log()` → `console.debug()` · guardas de destrucción (respuesta HTTP tardía) · desconexión del handler de ajustes · robustez con datos nulos |
| 2 | 10/07/2026 | Versión inicial: indicador con temperatura y menú de 10 días, preferencias de búsqueda de ciudad |

---

> 📁 Proyecto: `~/Config/zipewader/` · Instalada: `~/.local/share/gnome-shell/extensions/zipe-weather@antonio/` · Respaldo: `~/Documentos/dotfiles/zipewader/`
