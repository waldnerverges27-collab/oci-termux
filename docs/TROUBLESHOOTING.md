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

**Misma IP** — sube `ROTATE_COOLDOWN`.

**Se cierra tras N rotaciones** — puerta anti-bucle; `oci --new-ip` o sube el tope.

**Sin espacio** — pico ~280 MB; `pkg clean`, `--skip-checksum`.
