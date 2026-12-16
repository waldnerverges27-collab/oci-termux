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
