# Problemas

**SIGSYS / 159** — Android bloquea syscalls. El lanzador instala el shim y reintenta.
Manual: `oci --fix-seccomp`.

**SIGSEGV / 139** — parche dañado. `oci --repair`. Nunca uses patchelf.

**SIGILL / 132** — arquitectura incompatible.

**`interprete no cabe`** — `$PREFIX` demasiado largo; usa Termux normal.

**TUI negra** — falta `TMPDIR`; el lanzador lo pone.

**`bad ELF magic`** — exportaste `LD_LIBRARY_PATH`; `unset LD_LIBRARY_PATH`. El lanzador y el
instalador ya lo aíslan: `LD_LIBRARY_PATH` solo se pasa al binario de opencode, nunca a
utilidades de bionic (`timeout`, `env`, `sh`).

**"probando arranque - codigo 1"** (corregido en 2.2.1) — `sanity()` pasaba `LD_LIBRARY_PATH` a
`timeout`; en Termux eso mata `timeout` con `bad ELF magic` antes de ejecutar opencode. Si ves
este error con una versión vieja: reinstala con el instalador actual y luego `oci --doctor`.

**WARP no levanta** — `oci --install-warp`. Un 429 de Cloudflare pide esperar 15 min.

**`rotacion fallida: context deadline exceeded` o `connection test failed`** — `warp-plus`
registra la identidad pero no completa el túnel WireGuard: la red (Wi-Fi público, operador con
CGNAT o firewall) está bloqueando UDP, o los endpoints de WARP no responden. `oci` lo avisa al
final de la ronda; cambia de red o usa `oci --preset TOR`/`NONE`. No es un fallo de la
instalación.

**`rotacion fallida: tor se cerro` / `tor sin bootstrap en Ns`** — Tor no pudo abrir circuito
en esta red (puertos 9001/443/9030 bloqueados o sin salida). `oci` corta la ronda de TOR al
primer intento y pasa a la siguiente ruta (`PROXY`). Si el motivo tiene detalle, sale de
`tor.log`.

**`PROXY sin salida en esta red` / `ningun proxy respondio`** — la lista pública
(`PROXY_LIST_URL`) no tiene proxies vivos desde tu red. El sondeo de ruta se limita a ~30 s y
no repite ronda; tras eso `oci` avisa y usa conexión directa (`NONE`) si está en la lista de
`AUTO`. Pon una lista propia en `PROXY_LIST_URL` o usa `--preset NONE`.

**«rotacion fallida: …»** — desde 2.4.2 la línea dice el motivo real (último `ERROR` de
`warp.log` o el paso que faltó: puente privoxy, `warp=on` en el trace, gateway). Si el motivo
es un `429` de Cloudflare al registrar la identidad nueva, la ronda se corta al primer intento
en vez de reintentar en vano: espera ~15 min (o `oci --new-ip` más tarde). Si no hay motivo,
mira `~/.config/opencode-infinite/warp.log` y `oci --doctor`.

**Misma IP** — sube `ROTATE_COOLDOWN`.

**Se cierra tras N rotaciones** — puerta anti-bucle; `oci --new-ip` o sube el tope.

**Sin espacio** — pico ~280 MB; `pkg clean`, `--skip-checksum`.

**No veo los modos en opencode** — comprueba `oci --modes list` y
`opencode debug agents`. Los archivos van a `${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-~/.config}/opencode}/agents/`;
si cambiaste `XDG_CONFIG_HOME` o `OPENCODE_CONFIG_DIR`, la TUI y `oci` tienen que ver el mismo
directorio. `oci --modes install all` los recrea.

**El modo no es el agente por defecto al abrir** — el modo por defecto se guarda como
`OPENCODE_CONFIG_CONTENT={"default_agent":"<id>"}` en el servicio de opencode. Si ya tenías
esa variable con otro valor, `oci` no la toca: elige el agente con Shift+Tab dentro de la TUI.

**Un modo no cambia de comportamiento** — cierra y abre la sesión o `opencode reload`; opencode
recarga agentes en caliente, pero una sesión ya abierta mantiene el agente con el que empezó.

**Perdí la config o los tokens** — `oci --restore` (pide confirmación) recupera la última
copia de `config.env`, `patterns.conf`, los modos de oci y la sesión `auth.json`. Las copias
se crean solas antes de cada `--install`/`--uninstall`; `oci --backup` las crea a mano.

**Poco espacio** — `oci --clean` libera temporales, informes viejos y copias sobrantes sin
tocar tu configuración ni tus agentes propios. Ver qué haría: `oci --clean --dry-run`.
Si queda un `oci-install.*` en `$TMPDIR` es de una instalación interrumpida: `--clean` lo borra
salvo que sea el directorio actual o que su instalador siga vivo.

**`opencode-warp`, `opencode-tor`, `opencode-proxy`** — accesos directos creados en
`$PREFIX/bin` al abrir sesión (2.5.0). Abren opencode en la carpeta actual con esa ruta fija;
si la ruta no levanta, dicen el motivo y salen con código 1.

**`opencode ya abierto en otra ventana`** — otra ventana de `oci` tiene una sesión viva (candado
`session.lock`). Por defecto `OPEN` abre igual; `OC_OTHER_WINDOW=CLOSE` cierra la otra primero;
`ASK` pregunta. Si el proceso del candado ya murió, no bloquea.

**WARP no arranca en el móvil** — el script Linux usa `warp-cli`/`warp-svc` con `systemctl` y
`sudo`; en Termux eso no existe. Aquí WARP es `warp-plus` sin root (`oci --install-warp`). Si
`warp-plus` tampoco levanta, casi siempre es UDP bloqueado por la red: `oci` lo avisa al final de
la ronda y conviene probar `oci --preset TOR`, otra Wi-Fi/datos, o `WARP_EXTRA="--scan"`.
`--cfon --country US` mete Psiphon detrás de WARP pero usa más tiempo y datos.

**WARP no completa el túnel (UDP bloqueado)** — 2.6.0 añade un segundo motor de WARP que va
por TCP: `oci --install-usque` y `WARP_MODE=usque` (o deja `auto`, que prueba `warp-plus` y
luego `usque`). `USQUE_HTTP2=1` usa HTTP/2 sobre TCP 443; `USQUE_HTTP2=0` usa QUIC/UDP. Su
identidad MASQUE vive en `~/.config/opencode-infinite/usque.json`; rotar la borra y registra
otra. En redes que bloquean UDP, `usque` por HTTP/2 es la ruta WARP más probable que funcione;
si tampoco, `oci --preset TOR` o `PROXY`.

**`Descarga fallida: usque (curl: (22) ... 404)`** — corregido en 2.6.1: los releases de usque
llevan la versión en el nombre (`usque_5.0.0_android_arm64.zip`), no `usque_android_arm64.zip`.
Ahora `oci --install-usque` (y `--install-warp`) leen el nombre exacto de la API de GitHub y
prueban después la versión fijada (`USQUE_PIN`/`WARP_PIN`) y la URL corta. Si todo falla, el
aviso dice el motivo y la URL probada; también puedes pasar `USQUE_URL=...` con un espejo.

**`oci.sh: line N: pfx: unbound variable`** (corregido en 2.6.2) — en bash 5.3 (el de Termux)
`local a="x" b="$a"` evalúa `$a` antes de asignarlo y `set -u` aborta. Se separaron las
asignaciones en `install_warp`/`install_usque`; esa era la causa de que `[4/6]` fallara tras
"Instalando usque (WARP MASQUE)...". Si lo ves con una versión vieja: actualiza con el
instalador o `oci --install-dev`.
