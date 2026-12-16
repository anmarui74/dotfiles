#!/usr/bin/env python3
"""Regenera alias-modelos.json (export para el Hermes de Windows) desde el config vivo.

Ejecutar con /usr/bin/python3 (es el que tiene PyYAML). Sanea cualquier api_key:
en el export solo viajan nombres de modelo, nunca credenciales.
"""
import datetime
import json
import pathlib
import sys

CONFIG = pathlib.Path.home() / ".hermes" / "config.yaml"
DESTINO = pathlib.Path(__file__).with_name("alias-modelos.json")


def sanear(v):
    if isinstance(v, dict):
        return {k: ("***" if k == "api_key" and v[k] else sanear(v[k])) for k in v}
    if isinstance(v, list):
        return [sanear(x) for x in v]
    return v


def whitelist_nvidia(cfg):
    """Whitelist de NVIDIA tal como lo lee el plugin: de opencode.json (fuente de verdad)."""
    oc = pathlib.Path.home() / ".config" / "opencode" / "opencode.json"
    if oc.is_file():
        try:
            datos = json.loads(oc.read_text(encoding="utf-8"))
            w = ((datos.get("providers") or {}).get("nvidia") or {}).get("whitelist")
            if isinstance(w, list) and w:
                return w
        except Exception:
            pass
    return ((cfg.get("providers") or {}).get("nvidia") or {}).get("whitelist") or []


def main():
    import yaml  # noqa: PLC0415
    cfg = yaml.safe_load(CONFIG.read_text(encoding="utf-8"))
    modelo = cfg.get("model") or {}
    aliases_crudos = sanear(modelo.get("aliases") or {})
    # Solo los alias de valor simple: son los que Windows aplica con `config set`.
    # Los de valor objeto (flashnext, strata, strata-compact) son locales de Linux (127.0.0.1) y en Windows
    # no sirven; viajan aparte como referencia para que no se stringifiquen como basura.
    simples = {k: v for k, v in aliases_crudos.items() if isinstance(v, str)}
    locales = {k: v for k, v in aliases_crudos.items() if isinstance(v, dict)}
    datos = {
        "_comentario": "Exportado desde el Hermes de Linux (cachyos) para el Hermes de Windows. "
                       "Solo nombres de modelos: NINGUNA clave de API.",
        "generado": datetime.datetime.now().strftime("%d/%m/%Y %H:%M"),
        "origen": "linux-cachyos",
        "agente_por_defecto": {
            "modelo": modelo.get("default"),
            "proveedor": modelo.get("provider"),
        },
        "aliases": simples,
        "aliases_locales_linux": locales,
        "whitelist_nvidia": whitelist_nvidia(cfg),
        "notas": [
            "aliases -> hermes config set model.aliases.<nombre> <modelo> --force",
            "alias con objeto (flashnext, strata, strata-compact) -> son locales de Linux (127.0.0.1): en Windows no sirven, no crearlos",
            "agente_por_defecto -> hermes config set model.default <modelo> + model.provider <proveedor>; "
            "ademas limpia model.base_url/model.api_mode si quedaron puestos por otro proveedor",
            "whitelist_nvidia -> providers.nvidia.whitelist en %USERPROFILE%\\.config\\opencode\\opencode.json "
            "(lo lee el plugin nvidia)",
            "Es una foto del config de Linux: regenerar con /usr/bin/python3 exportar-alias-modelos.py "
            "cuando cambien los alias o el modelo por defecto",
        ],
    }
    DESTINO.write_text(json.dumps(datos, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{DESTINO} <- {len(datos['aliases'])} alias, defecto {datos['agente_por_defecto']}")


if __name__ == "__main__":
    sys.exit(main())
