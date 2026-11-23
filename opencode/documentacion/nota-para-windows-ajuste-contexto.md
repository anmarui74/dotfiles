# 📨 Nota para el OpenCode de Windows — ajuste de contexto del modelo de IA
Configuración aplicada en Linux el 07/11/2026 que Windows debe replicar en su `opencode.jsonc`

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ lista para aplicar en Windows | 07/11/2026 · rev. 07/11/2026 | Antonio |

> 📌 Esto **no** es una nota de Hermes ni viaja por `HermesSync`: es un ajuste de **OpenCode**.
> `opencode.jsonc` es local de cada equipo, así que hay que copiarlo a mano en Windows.

---

## 📑 Índice

1. [Qué hay que añadir](#qué-hay-que-añadir)
2. [Por qué esos valores](#por-qué-esos-valores)
3. [El modelo no se cambia](#el-modelo-no-se-cambia)
4. [Cómo comprobar que ha entrado](#cómo-comprobar-que-ha-entrado)
5. [Si hay que revertir](#si-hay-que-revertir)
6. [Qué NO viaja](#qué-no-viaja)

---

## Qué hay que añadir

**Archivo:** `C:\Users\evo01\.config\opencode\opencode.jsonc` (es JSONC: admite comentarios y comas finales).

Al final del objeto raíz, antes de la última llave:

```jsonc
  "compaction":  { "auto": true, "keep": { "tokens": 8000 }, "buffer": "40%" },
  "tool_output": { "max_lines": 400, "max_bytes": 8192 }
```

> ⚠️ **Corrección del 17/11/2026 (Linux):** `experimental.background_compaction` **no existe** en
> el esquema de OpenCode 2.3.0 — es inerte y se ha quitado del `opencode.json` de Linux. Si quieres
> desactivar la compactación en segundo plano, la clave canónica es `compaction.background`
> (por defecto `true`). En Linux no se declara: se deja el valor por defecto.
> En ventanas pequeñas (64k, como Strata) el 40 % deja muy poco margen; el perfil local usa
> `buffer: "15%"` y `keep.tokens: 4000`.

> ⚠️ Comprobado el 07/11/2026: el `opencode.jsonc` de Windows usa el mismo modelo
> (`opencode-go/deepseek-v4.1-flash`) y **no tiene ninguna de las tres claves**, así que
> ahora mismo corre con los valores por defecto (compactar casi al llenar la ventana,
> salidas de herramientas de 2.000 líneas / 51 kB y compactación en primer plano).

---

## Por qué esos valores

Mediciones reales de Linux sobre **3.657 turnos** con `deepseek-v4.1-flash`. El síntoma era la
TUI con **el spinner girando sin texto**: esperas hasta el primer token que crecían con el
tamaño de la sesión.

| Contexto del turno | Espera p95 |
|---|---|
| Menos de 100k tokens | **17,0 s** |
| 100k – 300k | 28,7 s |
| 300k – 600k | 29,3 s |
| Más de 600k | **100,4 s** (máximo 208,3 s) |

| Dato | Valor |
|---|---|
| Contexto mediano de los turnos | 166.877 tokens |
| p90 | 511.625 tokens |
| p95 | 697.422 tokens |
| Máximo alcanzado | 930.892 de 1.000.000 |
| Turnos por encima de 600k | **7,6 %** |

| Clave | Efecto |
|---|---|
| `compaction.buffer: "40%"` | Deja libre el 40 % de la ventana → compacta hacia **600k** en vez de acercarse a 930k. Es el cambio que elimina las esperas de 100–208 s |
| `tool_output.max_lines: 400` / `max_bytes: 8192` | Frena el crecimiento del contexto. Solo afecta al **1,8 %** de las salidas (mediana 269 B; solo 1 de 4.617 llegó al tope viejo de 51 kB) y **no se pierde nada**: la salida completa se guarda en disco y el modelo puede releerla |
| `experimental.background_compaction: true` | Con la compactación más frecuente, el resumen se escribe **en segundo plano** y no pausa la sesión |

---

## El modelo no se cambia

Comparativa hecha en Linux el 07/11/2026 (30 peticiones, mismas preguntas, mismo agente):

| Métrica | `deepseek-v4.1-flash` | `mimo-v2.6-flash` |
|---|---|---|
| Velocidad pura (mediana) | **1,2 s** | 3,5 s |
| Razonamiento fácil (mediana) | **1,7 s** | 5,5 s |
| Razonamiento difícil (mediana) | **1,6 s** | 3,5 s |
| Aciertos en 12 problemas (matemáticas y lógica) | **12/12** | **12/12** |
| Generación larga (200 palabras) | **24,5 s** | 102,2 s |

Conclusión: **`opencode-go/deepseek-v4.1-flash` sigue siendo el modelo por defecto**. No hay
ningún motivo para cambiarlo a MiMo.

---

## Cómo comprobar que ha entrado

```powershell
opencode debug config | Select-String 'compaction|tool_output|background_compaction'
```

Debe aparecer `"buffer": "40%"`, `"max_lines": 400` y `"background_compaction": true`.
Si el resultado no cambia, reinicia la app/TUI: la configuración se recarga sola, pero una
petición ya en curso mantiene los valores con los que empezó.

---

## Si hay que revertir

1. **Echa en falta detalle** de turnos antiguos en sesiones largas → añadir
   `"compaction": { "auto": true, "buffer": "40%", "keep": { "tokens": 15000 } }`
   para conservar literales los turnos recientes.
2. **Le molesta el recorte** de salidas → subir a `"max_lines": 800, "max_bytes": 16384`
   (cubre el 99 % de las salidas sin recortar nada).
3. **Volver atrás del todo** → borrar los tres bloques. Sin más.

---

## Qué NO viaja

- La configuración activa del modelo sigue siendo **local de cada equipo**: no se copia
  entre Linux y Windows.
- Los cambios de esta nota **no** tocan Hermes (`config.yaml`), ni el modelo, ni los agentes,
  ni los permisos, ni los MCPs.
- En Linux el archivo equivalente es `~/.config/opencode/opencode.json` (sin la `c`).

> 📁 Linux: `~/.config/opencode/documentacion/nota-para-windows-ajuste-contexto.md`
> · Windows: `D:\Linux\Config\opencode\documentacion\nota-para-windows-ajuste-contexto.md`
