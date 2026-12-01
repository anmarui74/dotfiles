# 📨 Nota para el OpenCode de Windows — ajuste de contexto del modelo de IA
Ajuste de `compaction`/`tool_output` aplicado en Linux y ya replicado en Windows

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ aplicada en Windows (30/11/2026) | 07/11/2026 · rev. 01/12/2026 | Antonio |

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

**Archivo:** `C:\Users\anmarui74\.config\opencode\opencode.jsonc` (es JSONC: admite comentarios y comas finales).

Al final del objeto raíz, antes de la última llave:

```jsonc
  "compaction":  { "auto": true, "keep": { "tokens": 8000 }, "buffer": "20%" },
  "tool_output": { "max_lines": 1000, "max_bytes": 32768 }
```

> ⚠️ **Corrección del 17/11/2026 (Linux):** `experimental.background_compaction` **no existe** en
> el esquema de OpenCode (2.3.0 y 2.4.3) — es inerte y se ha quitado del `opencode.json` de Linux. Si
> quieres desactivar la compactación en segundo plano, la clave canónica es `compaction.background`
> (por defecto `true`). En Linux no se declara: se deja el valor por defecto.
> En ventanas pequeñas el 20 % deja menos margen; el perfil local usa `buffer: "15%"` y
> `keep.tokens: 8000`. Desde el 17/11/2026 Strata tiene **128K** (antes 64k).

> ✅ **Estado en Windows (30/11/2026):** ya replicado. Windows migró a 2.4.3 y dejó
> `compaction.background: true` (eliminando `experimental.background_compaction`), con
> `opencode-go/deepseek-v4.1-flash` como modelo. Esta nota queda como referencia de los valores
> vigentes en Linux (**20 %, 1000, 32768**), que son los que ha documentado también el manual 04.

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
| `compaction.buffer: "20%"` | Deja libre el 20 % de la ventana (con 1M, ~200k → compacta hacia **800k**). Se probó `"40%"` del 07/11 al 24/11 para compactar hacia 600k y evitar las esperas de 100–208 s; hoy el valor vivo es 20 % |
| `tool_output.max_lines: 1000` / `max_bytes: 32768` | Frena el crecimiento del contexto. Solo afecta al **1,8 %** de las salidas (mediana 269 B; solo 1 de 4.617 llegó al tope viejo de 51 kB) y **no se pierde nada**: la salida completa se guarda en disco y el modelo puede releerla |
| `compaction.background: true` | Con la compactación más frecuente, el resumen se escribe **en segundo plano** y no pausa la sesión (Windows lo declara; Linux deja el default) |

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
opencode debug config | Select-String 'compaction|tool_output|background'
```

Debe aparecer `"buffer": "20%"`, `"max_lines": 1000`, `"max_bytes": 32768` y `background: true`.
Si el resultado no cambia, reinicia la app/TUI: la configuración se recarga sola, pero una
petición ya en curso mantiene los valores con los que empezó.

---

## Si hay que revertir

1. **Echa en falta detalle** de turnos antiguos en sesiones largas → añadir
   `"compaction": { "auto": true, "buffer": "40%", "keep": { "tokens": 15000 } }`
   para conservar literales los turnos recientes.
2. **Le molesta el recorte** de salidas → subir a `"max_lines": 2000, "max_bytes": 51200`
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
