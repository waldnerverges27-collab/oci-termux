# Instalación

## Requisitos

- Termux de F-Droid o GitHub, con `pkg` funcional.
- Arquitectura Android arm64 o x86_64.
- Espacio libre suficiente para el rootfs Debian, Node.js/OpenCode y las herramientas. El
  perfil completo requiere bastante más que los paquetes mínimos de Termux; revisa el espacio
  disponible antes de aceptar la descarga.
- Acceso a los repositorios de Termux, Debian, npm y a las fuentes de los motores opcionales.

El host instala `curl`, `proot`, `proot-distro`, `tar`, `coreutils` y `gzip` cuando hace falta.
OpenCode, WARP, Tor, proxies y las herramientas de desarrollo se preparan dentro de Debian;
no se descarga un ejecutable OpenCode para Bionic ni se modifica ningún ELF.

## Comando único

```bash
curl -fsSL https://raw.githubusercontent.com/waldnerverges27-collab/oci-termux/main/install.sh | bash
```

Si ya tienes el repositorio:

```bash
bash install.sh
```

El flujo configura Termux, instala los archivos, solicita una decisión para Debian, copia la
documentación y ejecuta las autopruebas. Debian es opcional: si la omites, el resto del
controlador queda instalado y puedes instalar el guest más tarde.

## Elegir si instalar Debian

Sin variable, el instalador pregunta en una terminal y la respuesta predeterminada es no. En
una ejecución sin terminal, omite la instalación:

```bash
OCI_DISTRO=1 bash install.sh   # aceptar Debian sin volver a preguntar
OCI_DISTRO=0 bash install.sh   # omitir Debian explícitamente
oci --install-distro           # instalarla después, bajo tu decisión
```

`OCI_DISTRO` solo acepta `1` o `0`; cualquier otro valor detiene el instalador. El contenedor
se crea como Debian con `proot-distro`. El perfil `full` es el predeterminado; puede cambiarse
desde los ajustes del CLI. El perfil `minimal` reduce las herramientas adicionales y se puede
completar más tarde con `oci --distro tools`. La preparación del guest instala Node.js 20 o
posterior y OpenCode desde npm. WARP es opcional; si no queda disponible, Tor y proxies siguen
siendo rutas posibles.

Si la instalación opcional falla, se conserva el rootfs parcial para reparación. Revisa el
registro indicado por el instalador y ejecuta `oci --install-distro` o `oci --repair` cuando
la red o el espacio estén disponibles.

## Variables del instalador

| Variable | Para qué | Defecto |
| --- | --- | --- |
| `OCI_REF` | rama, etiqueta o commit (inicio remoto) | `main` |
| `OCI_REPO` | repositorio `owner/repo` alternativo | `waldnerverges27-collab/oci-termux` |
| `OCI_TARGET` | versión de OpenCode que se instalará en Debian | `latest` |
| `OCI_FORCE=1` | solicita reinstalar/actualizar OpenCode en el guest | `0` |
| `OCI_DISTRO=1\|0` | aceptar u omitir la instalación de Debian | pregunta |
| `OCI_ALLOW_NONTERMUX=1` | permite pruebas fuera de Termux; no es el entorno soportado | `0` |
| `OCUI_COLOR` | `auto`, `on` u `off` | `auto` |
| `OCI_ASCII=1` | usa solo ASCII | `0` |
| `OCI_NO_ANIM=1` | desactiva spinners y animación | `0` |

Ejemplos:

```bash
# elegir rama y aceptar la distro
OCI_REF=main OCI_DISTRO=1 bash install.sh

# instalar el controlador pero dejar Debian para más tarde
OCI_DISTRO=0 bash install.sh

# fijar una versión de OpenCode y aceptar Debian
OCI_TARGET=1.2.3 OCI_DISTRO=1 bash install.sh

# sin animación
OCI_NO_ANIM=1 OCUI_COLOR=off bash install.sh

# ayuda
bash install.sh --help
```

`install.sh` usa el árbol local si está junto al repositorio. En modo remoto descarga el
archivo fuente y valida que incluya los módulos del host y guest de Debian.

## Después de instalar

Si Debian quedó instalada, abre `oci` y elige una carpeta; el proyecto se monta dentro del
guest. También puedes abrir una shell con `oci --distro shell`. Si la omitiste:

```bash
oci --install-distro
oci --distro status
```

Para habilitar las herramientas completas después de instalar un perfil mínimo:

```bash
oci --distro tools
```

## Desinstalar

La desinstalación normal quita oci y OpenCode, pero conserva Debian y los datos del usuario:

```bash
oci --uninstall             # pide confirmación en una terminal
oci --uninstall --yes       # confirmación explícita para automatización
bash uninstall.sh           # también pregunta
bash uninstall.sh --yes     # automatizar conscientemente
```

Para borrar el rootfs completo —incluidos los archivos que solo existan dentro de Debian— usa
`oci --distro remove`; también pide confirmación y acepta `--yes`. `oci --uninstall` no borra el
contenedor.

## Si algo falla

- **Falta `proot-distro`:** ejecuta `pkg install proot proot-distro` y vuelve a probar.
- **No se instaló Debian:** usa `OCI_DISTRO=1 bash install.sh` o `oci --install-distro`.
- **Falla `apt-get`, Node.js o npm:** comprueba conectividad y espacio; consulta el registro
del guest indicado por `oci --distro status` o `oci --doctor`.
- **OpenCode no inicia:** ejecuta `oci --repair`; no hace falta instalar glibc, parchear ELF ni
  usar `patchelf`.
- **No hay espacio:** libera almacenamiento desde Android/Termux y vuelve a ejecutar la
  instalación. No borres `var/lib/proot-distro` manualmente si quieres conservar el guest.
- **Diagnóstico:** `oci --doctor`, `oci --distro status` y `oci --log`.
