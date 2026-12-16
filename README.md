# oci — OpenCode Infinite para Termux (nativo)

Puerto del método de [opencode-infinite](https://gitlab.com/jekooo/opencode-infinite) para
Termux, con opencode v2 nativo: sin proot, sin Debian, sin root.

Al agotarse el cupo gratuito, `oci` cambia la IP de salida, valida la ruta en una sesión
desechable y reanuda la misma conversación, sin `continue` visible.

## Cómo corre opencode sin proot

1. `glibc-repo` + `glibc-runner` aportan `$PREFIX/glibc` con `ld-linux-aarch64.so.1`.
2. Se descarga `@opencode/cli-linux-arm64` de npm y se verifica su sha512.
3. Se reescribe **`PT_INTERP` byte a byte** sobre `.interp` + `.note`, sin mover offsets ni
   cambiar el tamaño.
4. El lanzador suelta `LD_PRELOAD` de bionic, apunta `LD_LIBRARY_PATH` a glibc y fija `TMPDIR`.

**No se usa `patchelf`**: el binario es `ET_EXEC` no-PIE y patchelf desplaza la base de imagen
→ SIGSEGV. Si Android bloquea syscalls, se instala un shim que las vuelve `-ENOSYS`.

## Egress

`AUTO` (por defecto) prueba `WARP`, luego `TOR`, luego `PROXY`, y cae a `NONE` si nada
funciona; `ASK` pregunta la ruta al abrir sesión. Cada ruta guarda su tiempo medido y `AUTO`
empieza por la más rápida. WARP usa `warp-plus`: WireGuard en espacio de usuario, sin TUN ni
root (no `warp-cli`/`warp-svc`, que no existen en Termux). Rotar es borrar la identidad y
rearrancar. Con `WARP_EXTRA` se le pasan `--scan`, `--gool` o `--cfon --country XX`. Si la red
bloquea UDP, `oci --install-usque` añade WARP por MASQUE (Cloudflare) sobre TCP 443; `AUTO`
prueba `warp-plus` y cae a `usque`.

## Comandos

```
oci              menu
oci --install    instala opencode y WARP
oci --update     actualiza con rollback
oci --repair     repara parche, shim y lanzador
oci --auto       instala si falta y abre sesión
oci --new-ip     rota la IP y sale
oci --run [args] ejecuta opencode aquí
oci --modes      modos de trabajo de opencode (hacker, pentest, jailbreak, ...)
oci --backup     copia config, modos y sesion
oci --restore    restaura la ultima copia
oci --clean      limpia temporales e informes viejos
oci --log [N]    ultimas lineas del registro
```

## Mantenimiento

Copia y restaura la configuración y la sesión antes de tocar nada, limpia temporales y
revisa el registro con `oci --backup`, `oci --restore`, `oci --clean` y `oci --log`; o desde
el menú → **Mantenimiento**. Detalle en `docs/USAGE.md`.

## Modos de trabajo

Además de `build` y `plan`, `oci` instala nueve agentes primarios que se cambian en la TUI
con **Shift+Tab**: `hacker`, `pentest`, `jailbreak`, `reversing`, `debug`, `devops`,
`review`, `docs` y `teacher`. Se gestionan con `oci --modes` o desde el menú y se pueden
fijar como agente por defecto (`oci --modes use hacker`). Detalle en `docs/USAGE.md`.

## Instalación

Un solo comando, sin clonar nada:

```bash
curl -fsSL https://raw.githubusercontent.com/waldnerverges27-collab/oci-termux/main/install.sh | bash
```

O desde el repositorio descargado:

```bash
bash install.sh
```

El instalador hace todo solo: paquetes, glibc, opencode parcheado, WARP, lanzador, docs y
autoprueba, con pasos numerados `[1/6]`, spinner, barra de descarga real y resumen final.
Sin terminal (o con `OCI_NO_ANIM=1`) cae a texto plano legible en registros.

Variables útiles: `OCI_REF` (rama, etiqueta o commit), `OCI_TARGET` (versión de opencode),
`OCI_FORCE=1` (reinstala), `OCUI_COLOR=on|off`, `OCI_ASCII=1`, `OCI_NO_ANIM=1`.
Detalle en `docs/INSTALL.md`.

## Licencia

MIT. Ver `LICENSE` y `NOTICE`.
