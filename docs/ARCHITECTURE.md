# Arquitectura Debian/proot-distro

```text
Termux (host)
├── bin/oci.sh            CLI, configuración, sesiones, modos y mantenimiento
├── bin/distro.sh         controlador proot-distro, bind mounts y enlaces administrados
├── bin/distro-guest.sh   instalación y runtime ejecutados dentro de Debian
└── proot-distro          rootfs Debian aislado a nivel de proceso (sin root Android)
    ├── /opt/oci/bin      OpenCode y motores WARP opcionales
    ├── /opt/oci/state    configuración/runtime montados desde Termux
    ├── Tor + Privoxy     ruta TOR en el guest
    └── herramientas     Node.js, Git, Python, compiladores y utilidades
```

## Instalación y ejecución

`install.sh` instala las dependencias host y el CLI. La creación de Debian es opt-in: solicita
confirmación de forma interactiva, acepta `OCI_DISTRO=1`/`OCI_DISTRO=0` en el instalador o
puede ejecutarse explícitamente con `oci --install-distro`. El host resuelve el rootfs de
`proot-distro`, copia el runtime guest y pasa una lista acotada de variables mediante `--env`.

OpenCode se instala dentro del guest Debian con Node.js/npm. Las sesiones de OpenCode y los
comandos de desarrollo se ejecutan con `proot-distro login`; el home compartido conserva la
configuración de usuario compatible y el proyecto actual se monta como workspace. Las claves de
proveedor solo se exportan a las sesiones a través de una allowlist. Los puertos de WARP,
Privoxy y Tor son loopback del entorno guest.

La instalación inicial crea enlaces de OpenCode, oci y herramientas dentro de Debian. El
controlador guarda los destinos en `opt/oci/state/managed-links`: solo repara o elimina un
enlace si su destino actual coincide con el registrado. Un symlink correcto preexistente no se
reclama; un symlink cambiado o un archivo ajeno se conserva.

## Egress en Debian

El controlador mantiene las decisiones de ruta, mediciones, reintentos y vigilancia de logs.
El runtime guest instala y administra motores WARP, Tor/Privoxy y proxies. WARP puede usar el
cliente Cloudflare, `warp-plus` o `usque`; `usque` permite MASQUE por HTTP/2/TCP. Los trace y
las comprobaciones de gateway se realizan desde Debian para validar la misma red que usa
OpenCode.

`NONE` significa que OpenCode sigue corriendo en Debian pero sale por conexión directa. No
significa ejecutar el binario de forma nativa en Termux.

## Datos y desinstalación

El estado de oci se guarda en `~/.config/opencode-infinite`; el home compartido monta la
configuración y los datos de OpenCode del usuario dentro de `/root`. Las carpetas de proyecto
fuera del home se enlazan durante la sesión sin copiarlas.

`oci --uninstall` elimina los binarios/runtimes de oci que administra y sus enlaces registrados,
pero conserva el rootfs Debian, configuración, credenciales, backups, informes y datos. La
eliminación completa del contenedor es una operación distinta (`oci --distro remove`) y exige
confirmación.

El constructor ELF nativo, el parche de `PT_INTERP`, el shim seccomp y el runtime glibc ya no
forman parte de la arquitectura.
