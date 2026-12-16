# Contexto del entorno (breve)

- Sistema: CachyOS (Arch) · usuario `antonio` · shell ZSH · fecha dd/mm/aaaa y hora 24 h.
- Config activa: `~/.config/opencode/` · respaldo canónico en `~/Config/opencode/sesion-opencode/`.
- Perfiles: `opencode.json` es la base y **la que aplica el servicio compartido** (`opencode-serve`, :49374).
  `opencode-local.json` y `opencode-cloud.json` solo tienen efecto con `--standalone` o `--server`.
- Motores locales bajo petición: Strata (:8090; dos modelos, uno a la vez: Qwen4-35B-A3B Compact
  y Qwen3.8-Flash-Next IQ3_XXS, 131 072 de contexto; cambio con `strata-switch compact|iq3xxs|status`)
  y LM Studio (:4001, Qwen3.8-9B, 81 920). Ninguno arranca solo.
- Git: el agente nunca ejecuta `git commit` ni `git push`; los hace Antonio a mano.
- Elevación: el agente usa `pkexec`, nunca `sudo`.
- Idioma: español de España, con emojis en pantalla; decimales con coma y sistema métrico.
