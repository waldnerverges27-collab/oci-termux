# Problemas y diagnóstico

## Debian y proot-distro

**`proot-distro` no está instalado** — en Termux ejecuta `pkg install proot proot-distro` y
luego `oci --install-distro` o `oci --repair`.

**Debian no está instalada** — la distro es opcional. Instálala cuando quieras con
`oci --install-distro`. `OCI_DISTRO=0 bash install.sh` la omite; `OCI_DISTRO=1 bash install.sh`
acepta instalarla durante la instalación del controlador. Las ejecuciones no interactivas no
instalan Debian en silencio.

**Falla la descarga o `apt-get` dentro del guest** — verifica la red y el espacio libre. El
instalador puede dejar un rootfs parcial para reparar. Reintenta con `oci --repair` o
`oci --install-distro`. Consulta `oci --distro status`, `oci --doctor` y el registro de Debian
indicado por el controlador.

**OpenCode está ausente o no inicia** — `oci --repair` vuelve a preparar el runtime y OpenCode
dentro de Debian. No instales glibc en Termux, no uses `patchelf` y no intentes parchear
`PT_INTERP`: el runtime nativo fue retirado.

**El comando de desarrollo no se encuentra** — los comandos se ejecutan en Debian, no en
Termux. Usa `oci --distro shell` para comprobarlo y `oci --distro tools` para instalar el perfil
completo de desarrollo. Ejecuta `oci --distro run -- CMD` para un comando concreto.

**El proyecto no es accesible en Debian** — oci monta la carpeta actual del proyecto como
`/workspace` o la ubica bajo `/root` si ya está en el home compartido. Ejecuta oci desde la
carpeta deseada y comprueba que Termux pueda leerla. Para almacenamiento Android, habilita
`termux-setup-storage` y concede permisos desde Android.

## WARP, Tor y proxies

**WARP o Tor no llega a iniciar** — el inicio automático ahora arranca cada ruta una vez; no
rota la IP hasta que eliges **Nueva IP**. Si un servicio aún falla, revisa los registros de
inicio: `tail -n 60 ~/.config/opencode-infinite/egress-warp.log` o
`tail -n 60 ~/.config/opencode-infinite/egress-tor.log`. Adjunta el registro correspondiente
junto con `oci --distro status` para diagnosticarlo; no compartas `config.env` ni claves.

**WARP no está disponible** — ejecuta `oci --install-warp`. El instalador guest intenta el
cliente compatible y motores alternativos. Si WARP no queda instalado, Tor y proxies siguen
siendo opciones. El registro guest contiene los detalles de apt o descarga.

**WARP no completa el túnel o la red bloquea UDP** — usa `oci --install-usque` y configura
`WARP_MODE=usque` o deja `auto` para probar los motores disponibles. `usque` con
`USQUE_MODE=http-proxy` (predeterminado) y `USQUE_HTTP2=1` usa HTTP/2 sobre TCP 443, que puede
funcionar cuando UDP está filtrado. El modo `l4-http-proxy` usa HTTP/3/QUIC y no aplica ese
ajuste.

**Tor no completa el bootstrap** — comprueba conectividad y espera el inicio del circuito. Tor
y Privoxy se ejecutan dentro de Debian. `oci --distro status` muestra si están instalados.

**La ruta PROXY no encuentra salida** — la lista (`PROXY_LIST_URL`) se obtiene y se prueba
desde Debian. Prueba una lista accesible desde el guest o configura `OC_EGRESS_DEFAULT=NONE`
para usar conexión directa. Aunque la salida sea directa, OpenCode sigue ejecutándose en el
guest.

**Un proxy local no responde desde Termux** — los puertos SOCKS/HTTP de WARP y Tor pertenecen
al entorno guest. El controlador pasa la URL a OpenCode dentro de ese mismo entorno; no es un
servicio que deba exponerse a otras aplicaciones Android.

## Datos, enlaces y permisos

**No se ve la configuración de OpenCode** — el guest usa `--shared-home`; el home de Termux se
monta en `/root`. Comprueba `XDG_CONFIG_HOME` y `OPENCODE_CONFIG_DIR` en Termux. Variables de
proveedor y proxy se pasan a las sesiones Debian mediante una lista allowlist.

**`oci --doctor` informa de enlaces ausentes** — ejecuta `oci --repair`. OCI registra sus
symlinks guest y repara solo los que aún apuntan al destino administrado. Si un enlace fue
modificado o ya pertenecía al usuario, se conserva y se avisa en lugar de sobrescribirlo.

**Poco espacio** — el rootfs Debian, Node.js y OpenCode necesitan más almacenamiento que el
CLI de Termux. Libera espacio desde Android/Termux y vuelve a ejecutar `oci --repair`. No
borres `$PREFIX/var/lib/proot-distro` a mano si quieres conservar el contenedor.

**La desinstalación no elimina Debian** — es el comportamiento intencional. `oci --uninstall`
conserva el contenedor y los datos; `oci --distro remove` elimina el rootfs completo y pide
confirmación. No uses `remove` si guardas proyectos o paquetes solo dentro de Debian.

**`oci --uninstall` se cancela sin terminal** — añade `--yes` únicamente cuando confirmas
explícitamente la operación. El mismo criterio se aplica a `bash uninstall.sh --yes`.

## Sesiones y rutas

**Se agota un cupo o hay errores de límite** — revisa `OC_EGRESS_DEFAULT`, `AUTO_ROTATE`,
`ROTATE_TRIES_MAX` y `ROTATE_STOP_COUNT` en Ajustes. El vigilante puede cerrar OpenCode,
validar otra ruta y reanudar la sesión. `NONE` evita la rotación y usa la conexión directa.

**La sesión se detiene tras varias rotaciones** — la puerta anti-bucle limita las rotaciones
por ventana de tiempo. Espera o ajusta `ROTATE_STOP_COUNT` y `WATCH_STOP_MIN`.

**OpenCode ya está abierto en otra ventana** — `OC_OTHER_WINDOW` controla si oci abre otra
sesión, cierra la anterior o pregunta. El candado está en `~/.config/opencode-infinite`.

## Preservación de datos

`oci --uninstall` y `bash uninstall.sh` conservan `config.env`, patrones, logs, informes,
credenciales, copias de seguridad, agentes no generados por oci, el home y el rootfs Debian.
Los symlinks ajenos o modificados no se eliminan. `oci --distro remove` es la única operación
documentada para borrar intencionalmente el contenedor completo.
