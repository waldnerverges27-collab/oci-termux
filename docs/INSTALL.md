# Instalación

Requiere Termux de F-Droid o GitHub, arm64 preferente, ~300 MB libres y red (el instalador
avisa con menos de 220 MB; entre 220 y 320 MB descarga en streaming sin verificar sha512).

## Comando único

```bash
curl -fsSL https://raw.githubusercontent.com/waldnerverges27-collab/oci-termux/main/install.sh | bash
```

Si ya tienes el repositorio:

```bash
bash install.sh
```

Todo automático: paquetes, glibc, opencode parcheado, WARP, lanzador, docs y autoprueba.
Después: `oci` → carpeta → WARP → login dentro de opencode.

`opencode upgrade` está interceptado; usa `oci --update`.

## Qué se ve en pantalla

```
  oci 2.2.0 - instalador
  automatico para Termux: paquetes, glibc, opencode, WARP, docs y autoprueba
  ────────────────────────────────────────────

  ▸ [4/6] opencode y WARP
     la descarga de opencode ronda los 130 MB; se muestra una barra de progreso
     opencode 2.5.1 [██████████████░░░░░░░░░░]  61%  78.0 MB/127.4 MB  12.1 MB/s  falta 0:04
     ✔ verificando sha512
     ✔ extrayendo opencode
     ✔ parcheando PT_INTERP
     ✔ probando arranque
```

Cada paso lleva contador `[n/6]` y su tiempo. Los pasos 1, 2, 4 y 5 fallan con mensaje claro y
lista de fallos al final; el resumen final separa **fallos** de **avisos** y dice el siguiente paso.
La misma barra y los mismos spinners se usan dentro de `oci --install`, `oci --update` y
`oci --install-warp`.

Sin terminal interactiva (por ejemplo salida a un archivo) usa texto plano: `[1/6]`, `ok`/`FALLA`,
sin colores ni animación.

## Opciones y variables

| Variable | Para qué | Defecto |
| --- | --- | --- |
| `OCI_REF` | rama, etiqueta o commit a instalar (arranque remoto) | `main` |
| `OCI_REPO` | otro repositorio `owner/repo` | `waldnerverges27-collab/oci-termux` |
| `OCI_TARGET` | versión concreta de opencode | la última |
| `OCI_FORCE=1` | reinstala opencode aunque ya exista | `0` |
| `OCI_ALLOW_NONTERMUX=1` | permite probar fuera de Termux | `0` |
| `OCUI_COLOR` | `auto`, `on` u `off` | `auto` |
| `OCI_ASCII=1` | sin unicode (solo ASCII) | `0` |
| `OCI_NO_ANIM=1` | sin spinner ni barra animada | `0` |

Ejemplos:

```bash
# una rama o etiqueta concreta
OCI_REF=arena/484acb56-oci-termux bash install.sh
curl -fsSL https://raw.githubusercontent.com/waldnerverges27-collab/oci-termux/main/install.sh | OCI_REF=v2.2.0 bash

# sin animación (registro limpio)
curl -fsSL .../install.sh | OCI_NO_ANIM=1 OCUI_COLOR=off bash

# reinstalar opencode a una versión concreta
OCI_FORCE=1 OCI_TARGET=2.5.1 bash install.sh

# ayuda
bash install.sh --help
```

`install.sh` también se puede ejecutar **sin red hacia GitHub** si ya tienes el repositorio:
en ese caso usa el árbol local directamente.

## Si algo falla

- El resumen final lista los fallos y los avisos por separado.
- `pkg` sin red: el paso 2 lo dice y sigue; los paquetes que falten se ven al final.
- `opencode` no arranca: `oci --repair` o `OCI_FORCE=1 bash install.sh`.
- Espacio: con menos de 220 MB se detiene antes de descargar; con 220–320 MB usa streaming sin
  verificar sha512.
- Diagnóstico completo: `oci --doctor`.
