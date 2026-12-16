# oci — OpenCode Infinite para Termux, con Debian

`oci` es un controlador de sesiones y rutas de salida para OpenCode. Termux aloja el CLI y
`proot-distro`; OpenCode, WARP, Tor, proxies y las herramientas de desarrollo se ejecutan
únicamente dentro de un guest Debian. No requiere root ni parchea binarios ELF de Android.

Al agotarse el cupo, el vigilante puede cambiar la ruta, comprobarla y reanudar la misma
conversación. Las funciones de modos, copias de seguridad y mantenimiento siguen disponibles.

## Debian es opcional

El instalador pregunta antes de descargar el contenedor. La respuesta predeterminada es no.
También puedes decidir explícitamente:

```bash
OCI_DISTRO=1 bash install.sh   # aceptar la instalación de Debian
OCI_DISTRO=0 bash install.sh   # omitirla; se puede instalar después
oci --install-distro           # instalar o reparar Debian cuando tú lo decidas
```

Sin `OCI_DISTRO`, `install.sh` pide confirmación en una terminal. Si no hay terminal, omite
Debian y deja el comando para instalarla más tarde. OpenCode y las herramientas no se instalan
en Termux de forma nativa.

## Arquitectura

- **Host Termux:** `oci`, `proot`, `proot-distro`, configuración y datos del usuario.
- **Guest Debian:** OpenCode, Node.js/npm, WARP, Tor/Privoxy, proxies y herramientas de
  desarrollo. `proot-distro` ejecuta Debian sin root de Android.
- **Sesiones:** el home compartido permite reutilizar configuración compatible; la carpeta
  actual del proyecto se monta en el guest. Las claves de proveedor y opciones necesarias se
  envían mediante una lista allowlist.

El runtime ya no contiene el constructor ELF nativo, el parche `PT_INTERP`, el shim seccomp
ni un entorno glibc para ejecutar OpenCode desde Bionic.

## Instalación

Un solo comando, sin clonar el repositorio:

```bash
curl -fsSL https://raw.githubusercontent.com/waldnerverges27-collab/oci-termux/main/install.sh | bash
```

O desde una copia local:

```bash
bash install.sh
```

El instalador configura las dependencias de Termux, instala los archivos y pregunta si deseas
instalar Debian. `OCI_DISTRO=1` acepta y `OCI_DISTRO=0` la omite. La preparación de Debian
puede descargar varios cientos de MB; consulta `docs/INSTALL.md`.

## Comandos principales

```text
oci                         menú interactivo
oci --install-distro        instalar/reparar Debian y el runtime guest
oci --distro shell          abrir una shell Debian
oci --distro run -- CMD     ejecutar un comando de desarrollo en Debian
oci --distro tools          instalar el perfil completo de herramientas
oci --distro status         ver el estado de Debian y sus componentes
oci --auto                  abrir sesión; pide confirmación si falta Debian
oci --run [args]            ejecutar OpenCode dentro de Debian
oci --preset WARP|TOR|PROXY|NONE
oci --install-warp          instalar WARP dentro de Debian
oci --install-usque         instalar el motor MASQUE de WARP en Debian
oci --backup / --restore    guardar/restaurar configuración y datos de oci
oci --uninstall [--yes]     quitar oci/OpenCode, conservando Debian y datos
```

`oci --distro reset` y `oci --distro remove` son destructivos: piden confirmación; `--yes`
permite automatizarlos explícitamente. `remove` borra todo el rootfs Debian, incluidos paquetes,
proyectos y archivos que solo existan dentro del guest. La desinstalación normal de oci no
elimina el contenedor.

## Rutas de salida

`AUTO` prueba WARP, Tor y proxies, y cae a conexión directa (`NONE`) si no hay un túnel usable.
`ASK` permite elegir. OpenCode permanece dentro de Debian también en modo directo.

- **WARP:** el runtime guest intenta el cliente disponible y puede usar `warp-plus` o `usque`
  como motores alternativos. `usque` ofrece MASQUE sobre HTTP/2/TCP cuando UDP está bloqueado.
- **TOR:** Tor y su puente Privoxy se ejecutan dentro de Debian.
- **PROXY:** la lista se descarga y prueba desde el guest.

Los puertos son locales al guest. Las variables de configuración del controlador se pasan a
las sesiones Debian. Consulta `docs/USAGE.md` y `docs/TROUBLESHOOTING.md` para ajustes y
solución de problemas.

## Modos y mantenimiento

`oci --modes` instala y administra nueve agentes de trabajo (hacker, pentest, jailbreak,
reversing, debug, devops, review, docs y teacher). Los archivos ajenos a oci no se sobrescriben
ni se borran.

`oci --backup`, `oci --restore`, `oci --clean` y `oci --log` gestionan las copias y los
registros. La desinstalación conserva `config.env`, patrones, informes, copias, credenciales,
el home compartido y el rootfs Debian. Los symlinks ajenos o modificados se dejan intactos.

## Licencia

MIT. Ver `LICENSE` y `NOTICE`.
