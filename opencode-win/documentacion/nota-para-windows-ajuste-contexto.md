
# 📨 Nota para el OpenCode de Windows — ajuste de contexto del modelo de IA
Ajuste de `compaction` y `tool_output` aplicado en Linux el 07/11/2026 y ya replicado en Windows el 02/12/2026

| ⚙️ Estado | 📅 Fecha | 👤 Usuario |
|-----------|----------|------------|
| ✅ aplicada en Windows | 07/11/2026 · rev. 15/12/2026 | Antonio |

> 📌 Esto **no** es una nota de Hermes ni viaja por `HermesSync`: es un ajuste de **OpenCode**.
> `opencode.jsonc` es local de cada equipo. En Windows ya está aplicado desde el 02/12/2026 (revisado el 15/12/2026).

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

Bloque vigente en Windows (valores aplicados el 02/12/2026; en el objeto raíz):

```jsonc
  "compaction": { "auto": true, "background": true, "keep": { "tokens": 15000 }, "buffer": "20%" },
  "tool_output": { "max_lines": 1500, "max_bytes": 32768 }
```

> ✅ Comprobado el 15/12/2026 contra el `opencode.jsonc` vivo: ya contiene esos valores. La versión
> inicial de esta nota (07/11/2026) proponía `buffer: "40%"`, `tool_output` 400/8192 y
> `experimental.background_compaction: true`; desde OpenCode 2.4.3 esa última clave ya no existe en el
> esquema y se sustituyó por `compaction.background: true`. El 02/12/2026 se bajó el buffer del 20 % y
> se amplió `tool_output` a 1500/32768.

---

## Por qué esos valores

Mediciones reales de Linux sobre **3.657 turnos** con `deepseek-v4.1-flash`. El síntoma era la
TUI con **el spinner girando sin texto**: esperas hasta el primer token que crecían con el
tamaño de la sesión.

| Contexto del turno | Espera p95 |
|---|---|
| Menos de 100k tokens | **17,0 s** |
| 100k - 300k | 28,7 s |
| 300k - 600k | 29,3 s |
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
| `compaction.buffer: "20%"` | Deja libre el 20 % de la ventana antes de compactar (se bajó del 40 % el 02/12/2026 para perder menos detalle; con 1M compacta hacia los 800k). Es el cambio que elimina las esperas de 100-208 s |
| `compaction.keep.tokens: 15000` | Conserva la conversación reciente junto al resumen |
| `tool_output.max_lines: 1500` / `max_bytes: 32768` | Acota la salida de las herramientas sin truncar de más (se subió de 400/8192 el 02/12/2026, que obligaba a releer). La salida completa se guarda en disco y el modelo puede releerla |
| `compaction.background: true` | Con la compactación más frecuente, el resumen se escribe **en segundo plano** y no pausa la sesión |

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

Debe aparecer `"buffer": "20%"`, `"background": true`, `"tokens": 15000`, `"max_lines": 1500`
y `"max_bytes": 32768`. Si el resultado no cambia, reinicia la app/TUI: la configuración se
recarga sola, pero una petición ya en curso mantiene los valores con los que empezó.

---

## Si hay que revertir

1. **Echa en falta detalle** de turnos antiguos en sesiones largas → añadir
   `"compaction": { "auto": true, "background": true, "keep": { "tokens": 15000 }, "buffer": "20%" }`
   para conservar literales los turnos recientes (subir `keep.tokens` si hace falta).
2. **Le molesta el recorte** de salidas → subir a `"max_lines": 2500, "max_bytes": 65536`
   (cubre casi todas las salidas sin recortar nada).
3. **Volver atrás del todo** → borrar los dos bloques (`compaction` y `tool_output`). Sin más.

---

## Qué NO viaja

- La configuración activa del modelo sigue siendo **local de cada equipo**: no se copia
  entre Linux y Windows.
- Los cambios de esta nota **no** tocan Hermes (`config.yaml`), ni el modelo, ni los agentes,
  ni los permisos, ni los MCPs.
- En Linux el archivo equivalente es `~/.config/opencode/opencode.json` (sin la `c`).

> 📁 Linux: `~/.config/opencode/documentacion/nota-para-windows-ajuste-contexto.md`
> · Windows: `D:\Linux\Config\opencode-win\documentacion\nota-para-windows-ajuste-contexto.md`
