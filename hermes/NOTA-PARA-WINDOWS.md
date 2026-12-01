# NOTA-PARA-WINDOWS — Linux → Windows

Generada: 24/10/2026 · Desde: CachyOS (Linux)

## ⚠️ 01/12/2026 — la rama `main` de dotfiles se ha REESCRITO

GitHub rechazó el push del 01/12 porque `hermes/sesion-hermes/config.yaml` llevaba el `client_secret` del MCP de Gmail. Revisando eso apareció algo peor: desde el 25/09/2026 había un **`refresh_token` de Google Drive con acceso completo** publicado en `rclone/rclone.conf` (repo público). Se ha purgado toda la historia con `git filter-repo`: los 42 commits tienen **SHA nuevos** y `rclone/credenciales.txt` ya no existe en ninguna versión.

Cuando Linux haga el force push, tu clon de Windows quedará divergente. **No hagas `git pull` ni `git merge`**: reinicia la rama dura.

```bash
cd <carpeta-del-repo-en-windows>
git fetch origin
git reset --hard origin/main      # deja main exactamente como el remoto
```

Si tienes cambios sin commitear que quieras conservar, guárdalos antes (`git stash -u`, copia de ficheros, etc.). Ojo: `git reset --hard` **no** borra los ficheros que Windows no puede escribir por permisos heredados de NTFS; si aparece «unable to unlink», es que el fichero es de otro dueño y hay que resolverlo desde Windows.

### Qué NO debe volver a subirse

- `rclone/credenciales.txt` y `rclone/rclone.conf.*` → ya están en `.gitignore`.
- Cualquier `GOCSPX-…`, `…apps.googleusercontent.com` o `"refresh_token"` dentro de un fichero versionado.

### Hook anti-secretos

El repo trae `scripts/pre-commit-secretos.sh`, que aborta el commit si detecta credenciales. Actívalo también en Windows (git-bash):

```bash
cp scripts/pre-commit-secretos.sh .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
```

### Credenciales de rclone

Solo viven en `%USERPROFILE%\.config\rclone\rclone.conf` (y la copia en `C:\...\Config\rclone\`), nunca en el repo. Si en Windows también hay un `credenciales.txt` versionado, bórralo del árbol y del índice (`git rm --cached`).

---

## Qué se actualizó en el disco compartido (Linux → Windows)

`~/Config/hermes/dual-boot/windows/alias-modelos.json` se sincronizó con los alias y el whitelist NVIDIA vivos de Linux. Windows debe aplicar estos cambios en su propio Hermes:

### 1. Alias de modelo en opencode.json de Windows

Aplicar cada alias con `hermes config set model.aliases.<nombre> <modelo> --force`:

| Alias | Modelo |
|---|---|
| `local` | `lmstudio/qwen3.8-9b` |
| `nvidia` | `nvidia/nvidia/nemotron-3-ultra-550b-a55b` |
| `glimmer` | `nvidia/meta/muse-glimmer-30b` |
| `lightning` | `nvidia/nvidia/nemotron-3.5-lightning-30b-a3b` |
| `vision` | `nvidia/meta/llama-3.2-11b-vision-instruct` |
| `local-qwen35` | `lmstudio/qwen3.5-9b` |
| `local-gemma` | `lmstudio/google/gemma-4-e4b` |
| `multimodal` | `opencode-go/mimo-v2.5` |

Alias **retirados** del export (ya no existen en Linux): `nemotron-super`, `gpt-oss`, `nano-omni`. Si en Windows todavía existen, bórralos.

### 2. Whitelist NVIDIA en opencode.json de Windows

Reemplazar `providers.nvidia.whitelist` por esta lista (orden indiferente):

- `nvidia/nemotron-3.5-super-vl-120b-a12b`
- `nvidia/nemotron-3.5-lightning-30b-a3b`
- `nvidia/nemotron-3.5-bolt-e4b`
- `meta/llama-3.2-11b-vision-instruct`
- `nvidia/nemotron-3-ultra-550b-a55b`
- `meta/muse-glimmer-30b`

Eliminar de la whitelist de Windows (ya no están en Linux): `openai/gpt-oss-20b`, `nvidia/nemotron-3-super-120b-a12b`, `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning`.

### 3. Alias complejos no replicados en Windows

`nemotron-super-vl` (`nemotron-3.5-super-vl-120b-a12b`), `bolt` (`nemotron-3.5-bolt-e4b`) y `flashnext` no entran en el export simple de Windows. Se gestionan desde Linux con `hermes-nvidia-aliases`; `flashnext` es un modelo local que solo existe en Linux.

### 4. Qué no cambia

- Agente por defecto: sigue siendo `deepseek-v4.1-flash` (opencode-go).
- El export es "una foto del config de Linux": si en Linux cambian los alias o el whitelist, regenerar este archivo y volver a sincronizar.

## Qué hace Hermes en Windows tras aplicar esto

El auditor `hermes-auditoria-manual` (cuando se ejecute desde Windows contra su propia copia) debe dar **SIN DESFASES** en los bloques de alias y whitelist NVIDIA.

---
*Esta nota se deja por escrito en el canal Linux→Windows; la ejecuta el Hermes de Windows, no desde Linux.*