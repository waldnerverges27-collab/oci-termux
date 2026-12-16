# Uso

`oci` abre el menú: instalar o actualizar, reparar, abrir opencode, **modos de trabajo**,
**mantenimiento**, estado, diagnóstico, ajustes, informe, desinstalar.

Las operaciones largas (`--install`, `--update`, `--repair`, `--install-warp` y las mismas
desde el menú) muestran spinner, barra de descarga con velocidad y tiempo restante, y mensajes
`✔`/`✗`. Sin terminal o con `OCI_NO_ANIM=1` se degrada a texto plano; `OCUI_COLOR=off` quita el
color y `OCI_ASCII=1` evita unicode.

## Al agotarse el cupo

1. El vigilante clasifica la línea del log.
2. Cupo → cierra opencode, rota la IP, valida la ruta.
3. Prueba en sesión temporal, la borra.
4. Si responde, reanuda; si no, rota otra vez.

`429` pregunta, salvo en `--auto`.

## Rutas

`AUTO` (por defecto) prueba `WARP`, `TOR`, `PROXY` y cae a `NONE`; `ASK` pregunta en cada
sesión. Cada ruta que levanta guarda su tiempo en `~/.config/opencode-infinite/method_<RUTA>.ms`
y, desde 2.5.0, `AUTO` empieza la cadena por **la ruta más rápida medida** (`auto_pick`, tomado
del lanzador Linux) y sigue con las demás en orden `WARP`, `TOR`, `PROXY`, `NONE`. Sin medidas
todavía, el orden es el de siempre. `WARP` (IP limpia por registro), `TOR` (salidas compartidas, casi siempre gastadas),
`PROXY` (caduca), `NONE` (no rota). Tras 6 proxies quemados pasa solo a WARP.

## Protecciones

`ROTATE_STOP_COUNT` rotaciones en `WATCH_STOP_MIN` minutos paran el ciclo. IP repetida:
reintenta y se rinde. TLS roto: descarta. `auth.json`: copia y restaura. Caída: 2 reintentos
(después se rinde). Actualización fallida: rollback del binario y de la versión.

Si una rotación falla, el mensaje incluye el motivo: error de `warp-plus` (429, `context
deadline exceeded`, `connection test failed`), caída de TOR (`tor se cerro`, `tor sin
bootstrap en Ns`), puente privoxy, trace sin `warp=on`, gateway, o lista de proxies vacía /
sin respuesta. Un `429` de Cloudflare y un TOR que no arranca cortan la ronda al primer
intento (espera ~15 min en el 429); WARP que no completa el túnel avisa al final de que la red
puede bloquear UDP.

Cuando `AUTO` prueba rutas al abrir sesión (`Probando ruta …`), PROXY muestra el avance
(`probando proxies: 5/25`) y, si la lista no da nada, el sondeo se limita a ~30 s y no repite
ronda: pasa de inmediato a la siguiente ruta. Si ninguna ruta con túnel levanta, se avisa y
se sigue con conexión directa (`NONE`).

## Ajustes útiles

`PROBE` (gasta cupo), `TARGET_COUNTRY`, `AUTO_ROTATE`, `ROTATE_STOP_COUNT`, `WATCH`.

Del lanzador Linux (`linux-0.4.9`), portados en 2.5.0 con lo que sí existe en Termux:

- `WARP_EXTRA`: opciones extra para `warp-plus`. Se aceptan `--scan` (escanea endpoints),
  `--gool` (WARP dentro de WARP) y `--cfon --country XX` (salida por Psiphon en ese país).
  Cualquier otra cosa se ignora.
- `WARP_WAIT`: segundos esperando el puerto SOCKS de `warp-plus` (20 por defecto).
- `PROXY_LIST_MIN_BYTES`: rechaza listas descargadas más cortas que eso (20 bytes; 0 = no).
- `PROXY_API_CHECK` / `PROXY_API_CHECK_URL`: el proxy debe alcanzar también la API de
  opencode (`https://api.opencode.ai/`) antes de aceptarlo.
- `PROXY_ROT_MAX`: proxies quemados en una cacería antes de ofrecer pasar a `TOR` (pregunta;
  en `--auto` no pregunta y, si hay WARP, pasa a WARP como siempre).
- `OC_OTHER_WINDOW`: si otra ventana de `oci` tiene opencode abierto: `OPEN` (abrir igual),
  `CLOSE` (cerrar la de la otra ventana) o `ASK` (preguntar; en `--auto` abre igual). El
  candado es `~/.config/opencode-infinite/session.lock` (`pid` + hora de arranque).
- La prueba por IP (`probe_ip`) usa `--standalone` si tu build de opencode lo acepta, para que
  el servidor compartido no ignore el proxy.
- Tras abrir sesión, `oci` crea los accesos directos `opencode-warp`, `opencode-tor` y
  `opencode-proxy` en `$PREFIX/bin`: abren opencode aquí mismo con esa ruta fija
  (equivalente a `oci --preset WARP|TOR|PROXY`).

`warp-cli`, `warp-svc`, `systemctl` y `sudo` del script Linux **no existen en Termux** y no se
portaron: WARP corre en espacio de usuario, sin root, con dos motores intercambiables (2.6.0):

- `warp-plus` (WireGuard/UDP): el de siempre. `oci --install-warp`.
- `usque` (Cloudflare MASQUE, MIT, `github.com/Diniboy1123/usque`): `oci --install-usque`
  (resuelve el asset exacto `usque_<versión>_<plataforma>.zip` desde la API de GitHub; si no,
  usa la versión fijada y luego la URL corta).
  Expone WARP como proxy HTTP en `WARP_PORT`. Con `USQUE_HTTP2=1` (por defecto) va por
  **TCP 443** (`http-proxy --http2`), así que funciona cuando la red bloquea UDP y
  `warp-plus` no completa el túnel. Con `USQUE_HTTP2=0` usa QUIC/UDP; `USQUE_MODE=l4-http-proxy`
  es la variante ligera (solo TCP, también UDP).
- `WARP_MODE=auto` (por defecto): intenta `warp-plus` y, si falla, prueba `usque`; `warp-plus`
  o `usque` fuerzan uno solo. Rotar con `usque` borra `~/.config/opencode-infinite/usque.json`
  (nuevo registro MASQUE).

Patrones en `~/.config/opencode-infinite/patterns.conf`: `rotate=`, `ask=`, `noop=`, `tls=`.
Si un patrón no compila, se usa el de defecto y se anota en el log.

Fuera de una terminal interactiva, el menú no se abre: usa `--auto`, `--run`, `--new-ip` o `--preset`.

## Modos de trabajo

opencode trae dos agentes primarios: `build` y `plan`. `oci` añade nueve agentes propios
que aparecen en la TUI, seleccionables con **Shift+Tab** (o `Ctrl+X` y luego `a`):

| modo | para qué | permisos |
| --- | --- | --- |
| `hacker` | auditoría ofensiva de tu código y tu dispositivo: hallazgos, PoC y arreglo | shell allow, edit ask |
| `pentest` | pentesting y retos CTF en laboratorios autorizados, con writeup | shell allow, edit ask |
| `jailbreak` | jailbreak y modding de Android: bootloader, Magisk, ADB, ROMs, recuperación | shell allow, edit ask |
| `reversing` | ingeniería inversa de ELF, firmware y protocolos | shell allow, edit ask |
| `debug` | depuración metódica: reproducir, causa raíz, arreglo mínimo y prueba | shell allow, edit allow |
| `devops` | sysadmin y scripts de shell para Termux y Linux ligero | shell allow, edit allow |
| `review` | revisión de código en solo lectura, hallazgos por gravedad | shell ask, edit deny |
| `docs` | README, guías y ejemplos verificables | shell ask, edit allow |
| `teacher` | explicaciones paso a paso con preguntas de comprobación | shell ask, edit deny |

Cada modo es un archivo Markdown en `~/.config/opencode/agents/<modo>.md` (respetando
`XDG_CONFIG_HOME` u `OPENCODE_CONFIG_DIR`) con frontmatter de agente v2 (`description`,
`mode: primary`, `color`, `permissions`) y el rol como cuerpo. `opencode` los carga en
caliente: no hace falta reiniciar nada; al añadir o quitar un archivo la TUI se entera sola.

```bash
oci --modes               # menú interactivo: instalar/quitar/modo por defecto
oci --modes list          # qué modos hay y cuáles están instalados
oci --modes install all   # instala los 9 agentes
oci --modes install hacker pentest
oci --modes remove hacker
oci --modes remove all    # borra solo los agentes generados por oci
oci --modes use hacker    # modo por defecto: opencode abre en hacker
oci --modes use none      # vuelve al agente build
```

`oci --install` instala los modos automáticamente; `oci` → **Modos de trabajo** los gestiona
desde el menú (la línea del menú muestra `instalados/9 [modo por defecto]`). El **modo por
defecto** se guarda en `OC_MODE` y se aplica con
`opencode service set env OPENCODE_CONFIG_CONTENT '{"default_agent":"<modo>"}'`; si esa
variable ya tiene otro valor, `oci` no la toca y el modo queda disponible solo para la TUI.
Un archivo que oci no generó (sin la marca `# oci-mode:`) nunca se sobrescribe ni se borra.
Desde un proyecto también puedes poner agentes propios en `.opencode/agents/<id>.md`.

Los modos son roles legítimos: `hacker`, `pentest` y `jailbreak` trabajan sobre lo tuyo o
sobre laboratorios autorizados y piden confirmación antes de pasos irreversibles.

## Mantenimiento

Copia de seguridad, restauración, limpieza y registro:

```bash
oci --backup            # crea una copia .tgz (config, patrones, agentes y sesión)
oci --restore           # restaura la última copia (pide confirmación)
oci --restore ARCHIVO   # restaura una copia concreta
oci --clean             # borra temporales, banderas viejas, informes y copias sobrantes
oci --clean --dry-run   # muestra qué borraría sin tocar nada
oci --log [N]           # últimas N líneas del registro (40 por defecto)
```

Las copias van a `~/.local/share/oci/backups/oci-backup-AAAA00DD-HHMMSS.tgz` (permisos `600`)
y se conservan las últimas `BACKUP_KEEP` (5 por defecto, ajustable en `Ajustes` o en
`config.env`). Incluyen `config.env`, `patterns.conf`, los agentes de `oci` instalados y la
última copia de `auth.json`; `--restore` valida el archivo (rechaza rutas `..` o archivos que
no sean copias de oci) y no pisa `auth.json` si ha cambiado desde la copia.

`--clean` solo borra cosas de oci: `*.tmp`, `warp.zip`/`warp.x`, `resume.out/err`, banderas,
temporales de `TMPDIR`, informes antiguos (conserva 5) y copias fuera de la rotación; nunca
toca `config.env`, tus agentes propios ni el `auth.json` activo. Tampoco borra el directorio
desde el que se ejecuta (ni sus padres) ni el árbol `oci-install.*` de un instalador que sigue
en marcha (`install.sh` deja un `.oci.pid` dentro).

`--install` hace una copia antes de actualizar y `--uninstall` también. El menú
**Mantenimiento** ofrece lo mismo de forma interactiva.

### Instalar desde el repositorio clonado

Si editas o clonas el repositorio en el teléfono:

```bash
bash bin/oci.sh --install-dev   # copia motor, modos y mantenimiento al estado de oci
```

Guarda el motor anterior como `oci.sh.bak` y aplica el cambio sin tocar opencode ni la config.
