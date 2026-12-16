# Uso

`oci` abre el menú interactivo: instalar/reparar Debian, administrar el guest, abrir OpenCode,
modos, mantenimiento, estado, diagnóstico, ajustes e informes.

## Instalación opcional de Debian

El CLI y sus ajustes viven en Termux. Debian se instala solo cuando lo confirmas durante
`install.sh` o cuando ejecutas explícitamente:

```bash
oci --install-distro
oci --distro install
```

`OCI_DISTRO=1 bash install.sh` acepta la instalación durante el flujo; `OCI_DISTRO=0` la
omite. Sin variable, el instalador pregunta y responde no por defecto. Si después ejecutas
`oci --run` o `oci --auto` sin Debian, en una terminal se solicita confirmación; en una
invocación no interactiva el comando no instala el guest en silencio y muestra cómo hacerlo.

## Ejecutar comandos y administrar Debian

```bash
oci --distro status                 # estado del rootfs, runtime y enlaces
oci --distro shell                  # abrir shell Debian
oci --distro run -- uname -a        # comando dentro del guest
oci --distro run -- python3 --version
oci --distro tools                  # instalar herramientas de desarrollo
oci --repair                        # reparar runtime/OpenCode
oci --update                        # actualizar OpenCode dentro de Debian
```

La carpeta desde la que se ejecuta un comando se monta en el guest. El home compartido de
Termux aparece como `/root`; los proyectos bajo ese home se usan directamente y los proyectos
fuera de él se montan como `/workspace`. OpenCode y cualquier herramienta de desarrollo se
ejecutan dentro de Debian, incluso con la ruta directa `NONE`.

`oci --distro reset` borra y vuelve a crear el guest. `oci --distro remove` elimina por
completo el rootfs. Ambas acciones solicitan confirmación; usa `--yes` solo cuando confirmes
explícitamente la operación:

```bash
oci --distro remove --yes
```

La desinstalación normal de oci no llama a `proot-distro remove` y conserva Debian.

## Abrir OpenCode

```bash
oci --run [argumentos]          # ejecutar OpenCode en la carpeta actual
oci --auto                  # elegir ruta disponible y abrir
oci --preset WARP --run          # fijar WARP para esta sesión
oci --new-ip                     # cambiar ruta y salir
```

`oci --run -- ARGUMENTOS` reenvía argumentos al modo de ejecución. Para el menú se requiere
una terminal; `--run`, `--auto` y `--new-ip` son las alternativas para automatización. Si
Debian no está instalada, usa `oci --install-distro` primero o confirma el aviso interactivo.

## Rutas de salida

`AUTO` (predeterminado) inicia WARP, Tor o proxies en ese orden y, si no queda ningún túnel
usable, usa conexión directa `NONE`. Al abrir la primera sesión no se fuerza una rotación: los
servicios arrancan y validan su ruta; **Nueva IP** sí solicita una rotación. `ASK` permite
elegir la ruta. Las mediciones se guardan en `~/.config/opencode-infinite/method_<RUTA>.ms`.
`NONE` no significa OpenCode nativo: el proceso sigue dentro de Debian.

- **WARP:** el runtime guest busca el cliente Cloudflare o un motor compatible. `warp-plus`
  usa WireGuard/UDP. `usque` expone un proxy HTTP; en el modo `http-proxy` (predeterminado),
  `USQUE_HTTP2=1` usa MASQUE sobre HTTP/2/TCP 443 en vez de HTTP/3/QUIC. El modo
  `l4-http-proxy` también es HTTP, pero usa HTTP/3/QUIC y no admite ese ajuste. `WARP_MODE=auto`
  prueba el cliente Cloudflare, `warp-plus` y `usque` en ese orden cuando están instalados;
  `warp-plus` o `usque` fuerzan una opción. `oci --install-warp` instala el motor seleccionado
  y `oci --install-usque` instala explícitamente el motor MASQUE.
- **TOR:** Tor y Privoxy corren dentro de Debian. Tor puede tardar en completar el bootstrap.
- **PROXY:** el runtime guest descarga o lee `PROXY_LIST_URL`, selecciona endpoints y los
  prueba desde Debian antes de usarlos.
- **NONE:** conexión directa desde el guest. No instala ni ejecuta un binario en Termux.

El controlador valida trace/gateway desde Debian para que las comprobaciones midan la misma
ruta de red que usa OpenCode. Los puertos de proxy son locales al guest. `warp-cli` y
`warp-plus` exponen SOCKS5 en `WARP_PORT` (por defecto 8086) y Privoxy lo presenta como HTTP
en `WARP_HTTP_PORT` (8119); `usque` ofrece HTTP directamente en `WARP_HTTP_PORT`. Esa URL
HTTP es la que se valida y se entrega a OpenCode.

## Ajustes de conexión

Los ajustes se editan desde **Ajustes** o en `~/.config/opencode-infinite/config.env`.
Los cambios específicos del runtime guest se pasan como variables `--env` allowlisted:

- `WARP_MODE`, `WARP_PORT`, `WARP_HTTP_PORT`, `WARP_WAIT`, `WARP_EXTRA`.
- `USQUE_MODE`, `USQUE_HTTP2`, `WARP_ENGINE`.
- `TOR_SOCKS_PORT`, `TOR_HTTP_PORT`, `TOR_BOOTSTRAP_WAIT`.
- `PROXY_LIST_URL`, `PROXY_LIST_MIN_BYTES`, `PROXY_TRY_MAX`, `PROXY_PROBE_TIMEOUT`,
  `PROXY_API_CHECK` y `PROXY_API_CHECK_URL`.

`WARP_EXTRA` acepta las opciones conocidas `--scan`, `--gool`, `--cfon` y `--country XX`; las
opciones desconocidas se ignoran. `WARP_WAIT` regula el tiempo de espera del motor. La
configuración de claves de proveedor (`OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GOOGLE_API_KEY`,
`GEMINI_API_KEY`, `OPENROUTER_API_KEY`, `DEEPSEEK_API_KEY` y `GROQ_API_KEY`) se puede heredar
por sesión; otras variables de entorno no se copian indiscriminadamente.

Los patrones del vigilante están en `~/.config/opencode-infinite/patterns.conf` (`rotate=`,
`ask=`, `noop=` y `tls=`). Si un patrón no compila, se usa el valor predeterminado y se anota
en el log.

## Vigilante, rotación y sesión

Cuando OpenCode informa un límite, el vigilante clasifica el log, detiene la sesión si hace
falta, rota la ruta y prueba el gateway antes de reanudar la conversación. `429` puede pedir
confirmación, excepto en modo automático. `AUTO_ROTATE`, `ROTATE_TRIES_MAX`, `ROTATE_COOLDOWN`,
`ROTATE_STOP_COUNT` y `WATCH_STOP_MIN` controlan los intentos y la protección anti-bucle.

`PROBE` ejecuta una prueba breve de salida antes de reanudar (consume solicitudes del
proveedor). `TARGET_COUNTRY` y `TARGET_PREFIX` limitan la búsqueda de direcciones. TLS roto,
una IP repetida y un gateway inaccesible no se consideran una ruta válida.

`OC_OTHER_WINDOW` controla otra sesión oci abierta: `OPEN`, `CLOSE` o `ASK`. Los accesos
`opencode-warp`, `opencode-tor` y `opencode-proxy`, si no existen ya como archivos o symlinks
ajenos, son atajos host a las rutas respectivas.

## Modos de trabajo

OpenCode incluye agentes `build` y `plan`. oci añade nueve agentes primarios seleccionables
con **Shift+Tab** (o `Ctrl+X` y luego `a`):

| modo | para qué | permisos |
| --- | --- | --- |
| `hacker` | auditoría de código propio, hallazgos y arreglos | shell allow, edit ask |
| `pentest` | laboratorios autorizados y retos CTF | shell allow, edit ask |
| `jailbreak` | análisis de Android, bootloader y recuperación | shell allow, edit ask |
| `reversing` | ingeniería inversa de ELF, firmware y protocolos | shell allow, edit ask |
| `debug` | reproducir, encontrar causa raíz, arreglar y probar | shell allow, edit allow |
| `devops` | administración y scripts de shell | shell allow, edit allow |
| `review` | revisión de código de solo lectura | shell ask, edit deny |
| `docs` | documentación y ejemplos verificables | shell ask, edit allow |
| `teacher` | explicaciones con preguntas de comprobación | shell ask, edit deny |

Cada modo se instala como Markdown en el directorio de agentes de OpenCode y lleva la marca
`# oci-mode:`. Un archivo sin esa marca no se sobrescribe ni se borra.

```bash
oci --modes               # menú de modos
oci --modes list          # catálogo y estado
oci --modes install all   # instala los nueve
oci --modes install hacker pentest
oci --modes remove hacker
oci --modes remove all    # solo elimina los generados por oci
oci --modes use hacker    # agente predeterminado
oci --modes use none      # vuelve a build
```

El modo predeterminado se guarda en `OC_MODE` y se aplica mediante
`OPENCODE_CONFIG_CONTENT`. Si el usuario ya definió esa variable en OpenCode, oci no
sobrescribe una configuración ajena. Los modos son roles para uso legítimo y autorizado.

## Copias y mantenimiento

```bash
oci --backup            # crear copia .tgz
oci --restore           # restaurar la última; pide confirmación
oci --restore ARCHIVO   # restaurar una copia concreta
oci --clean             # limpiar temporales y rotar informes/copias sobrantes
oci --clean --dry-run   # mostrar sin borrar
oci --log [N]           # últimas N líneas (40 por defecto)
```

Las copias se guardan en `~/.local/share/oci/backups/` con permisos `600` y retienen las
últimas `BACKUP_KEEP` (5 por defecto). Incluyen `config.env`, patrones, agentes generados por
oci y la copia de `auth.json`; la restauración valida el manifiesto y las rutas, y no pisa un
`auth.json` que haya cambiado desde la copia.

`--clean` borra solo temporales y datos fuera de la rotación; conserva configuración, agentes
propios, credenciales, el workspace y el rootfs Debian. La desinstalación normal también
conserva las copias y los datos del guest.

## Actualizar desde un repositorio clonado

Si editas o clonas el repositorio en Termux:

```bash
bash bin/oci.sh --install-dev
```

Este comando actualiza el controlador y los módulos desde el árbol del repo y prepara/repara
Debian. El runtime guest es `bin/distro-guest.sh`; el controlador host es `bin/distro.sh`.
