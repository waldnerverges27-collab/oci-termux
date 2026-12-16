#!/usr/bin/env bash
# ocb - constructor de opencode nativo para Termux. Parte de oci. MIT.
# Parche ELF de PT_INTERP. NO usar patchelf: es ET_EXEC, patchelf -> SIGSEGV.
PREFIX="${PREFIX:-}"
GLIBC_PREFIX="$PREFIX/glibc"
GLIBC_LIB="$GLIBC_PREFIX/lib"
OC_HOME="$HOME/.opencode"
REAL_BIN="$OC_HOME/libexec/opencode"
WRAP="$PREFIX/bin/opencode"
WRAP2="$PREFIX/bin/opencode2"
INST="$OC_HOME/install-termux.sh"
VER_FILE="$OC_HOME/version"
VER_URL="https://opencode.ai/update/api/latest/cli/npm"
REGISTRY="https://registry.npmjs.org"
SHIM="$GLIBC_LIB/sigsys-shim-arm64.so"
SHIM_URL="https://raw.githubusercontent.com/0xScodyx/opencode-termux/main/sigsys-shim-arm64.so"
SHIM_SHA256="cbb48c6a1bec2323a25fc01723d056b2d2153e01037c2a1db13953a65ddf9a6b"
TMP="${TMPDIR:-$PREFIX/tmp}"
case "$(uname -m)" in
  aarch64|arm64) ARCH_TAG="linux-arm64"; LOADER="ld-linux-aarch64.so.1";;
  x86_64|amd64)  ARCH_TAG="linux-x64";   LOADER="ld-linux-x86-64.so.2";;
  *) ARCH_TAG=""; LOADER="";;
esac
# interfaz de progreso (opcional: si no esta, se degrada a texto)
OB_UI=0
for _u in "${BASH_SOURCE[0]%/*}/ui.sh" "$HOME/.local/share/oci/ui.sh" "${STATE_DIR:+$STATE_DIR/ui.sh}" "$PREFIX/share/oci/ui.sh"; do
  [ -n "$_u" ] && [ -f "$_u" ] && { . "$_u"; OB_UI=1; break; }
done
unset _u
ob_say(){ if [ "$OB_UI" = 1 ] && [ -t 1 ]; then printf '     %s\n' "$*"; else printf '%s\n' "$*"; fi; }
ob_raw(){ printf '%s\n' "$*"; }
ob_die(){ if [ "$OB_UI" = 1 ] && [ -t 1 ]; then printf '     %s%s%s %s\n' "$UI_RD" "$UI_NO" "$UI_RST" "$*" >&2; else printf '\033[31m%s\033[0m\n' "$*" >&2; fi; return 1; }
# ejecuta un binario glibc SIN pasar LD_LIBRARY_PATH a utilidades de bionic (timeout, env, sh):
# en Termux el linker de Android encuentra el libc.so (script de enlace) de glibc y falla con
# "bad ELF magic" (codigo 1). Por eso LD_LIBRARY_PATH viaja DENTRO del env solo al binario final.
ob_exec_bin(){ local bin=$1; shift
  local -a envs=("TMPDIR=${TMP:-/tmp}")
  [ -f "$SHIM" ] && envs+=("LD_PRELOAD=$SHIM")
  env -u LD_LIBRARY_PATH -u LD_PRELOAD timeout 90 env -u LD_PRELOAD "${envs[@]}" LD_LIBRARY_PATH="$GLIBC_LIB" "$bin" "$@"; }
ob_tools(){ local m miss=()
  for m in curl tar dd od wc gzip; do command -v "$m" >/dev/null || miss+=("$m"); done
  [ ${#miss[@]} -eq 0 ] || { ob_die "faltan herramientas: ${miss[*]}"; return 1; }; }
find_loader(){ local p
  for p in "$GLIBC_LIB/$LOADER" "$GLIBC_PREFIX/lib64/$LOADER" "$GLIBC_PREFIX/lib/aarch64-linux-gnu/$LOADER" "$GLIBC_PREFIX/bin/ld.so"; do
    [ -f "$p" ] && { printf '%s' "$p"; return 0; }; done
  return 1; }
ensure_glibc(){ [ -n "$LOADER" ] || { ob_die "arch no soportada: $(uname -m)"; return 1; }
  find_loader >/dev/null && return 0
  ob_say 'Instalando runtime glibc...'
  pkg install -y glibc-repo >/dev/null 2>&1 || true
  pkg install -y glibc-runner >/dev/null 2>&1 || true
  find_loader >/dev/null || { ob_die 'no se pudo instalar el loader glibc'; return 1; }; }
write8(){ local v=$1 i o=()
  for i in 0 1 2 3 4 5 6 7; do o+=("$(printf '\\%03o' $(( (v >> (8*i)) & 255 )))"); done
  printf '%b' "${o[@]}" | dd of="$2" bs=1 seek="$3" conv=notrunc 2>/dev/null; }
elf_interp(){ local f=$1 phoff ent num i off t po pf
  phoff=$(od -An -tu8 -j 32 -N 8 "$f" | tr -d ' ')
  ent=$(od -An -tu2 -j 54 -N 2 "$f" | tr -d ' ')
  num=$(od -An -tu2 -j 56 -N 2 "$f" | tr -d ' ')
  [[ $ent =~ ^[0-9]+$ ]] && [ "$ent" -ge 56 ] || return 1
  [[ $num =~ ^[0-9]+$ ]] && [ "$num" -le 64 ] || return 1
  for ((i=0;i<num;i++)); do
    off=$(( phoff + i * ent ))
    t=$(od -An -tu4 -j "$off" -N 4 "$f" | tr -d ' ')
    [ "$t" = 3 ] || continue
    po=$(od -An -tu8 -j $((off+8)) -N 8 "$f" | tr -d ' ')
    pf=$(od -An -tu8 -j $((off+32)) -N 8 "$f" | tr -d ' ')
    dd if="$f" bs=1 skip="$po" count="$pf" 2>/dev/null | tr -d '\0'
    return 0
  done
  return 1; }
elf_set_interp(){ local f=$1 new=$2 magic cls dat phoff ent num i off t p_off p_fs iphdr=-1 avail need room s0 s1
  local -a notes=()
  magic=$(od -An -tx1 -N 4 "$f" | tr -d ' \n')
  [ "$magic" = 7f454c46 ] || { ob_die 'no es un ELF'; return 1; }
  cls=$(od -An -tu1 -j 4 -N 1 "$f" | tr -d ' '); dat=$(od -An -tu1 -j 5 -N 1 "$f" | tr -d ' ')
  [ "$cls" = 2 ] || { ob_die 'no es ELF64'; return 1; }
  [ "$dat" = 1 ] || { ob_die 'no es little-endian'; return 1; }
  phoff=$(od -An -tu8 -j 32 -N 8 "$f" | tr -d ' ')
  ent=$(od -An -tu2 -j 54 -N 2 "$f" | tr -d ' ')
  num=$(od -An -tu2 -j 56 -N 2 "$f" | tr -d ' ')
  [[ $ent =~ ^[0-9]+$ ]] && [ "$ent" -ge 56 ] || { ob_die 'phentsize invalido'; return 1; }
  [[ $num =~ ^[0-9]+$ ]] && [ "$num" -ge 1 ] && [ "$num" -le 64 ] || { ob_die 'phnum invalido'; return 1; }
  for ((i=0;i<num;i++)); do
    off=$(( phoff + i * ent ))
    t=$(od -An -tu4 -j "$off" -N 4 "$f" | tr -d ' ')
    if [ "$t" = 3 ]; then
      p_off=$(od -An -tu8 -j $((off+8)) -N 8 "$f" | tr -d ' ')
      p_fs=$(od -An -tu8 -j $((off+32)) -N 8 "$f" | tr -d ' ')
      iphdr=$off; break
    fi
  done
  [ "$iphdr" -ge 0 ] || { ob_die 'sin PT_INTERP'; return 1; }
  avail=$(( p_off + p_fs ))
  for ((i=0;i<num;i++)); do
    off=$(( phoff + i * ent ))
    t=$(od -An -tu4 -j "$off" -N 4 "$f" | tr -d ' ')
    [ "$t" = 4 ] || continue
    local no nf
    no=$(od -An -tu8 -j $((off+8)) -N 8 "$f" | tr -d ' ')
    nf=$(od -An -tu8 -j $((off+32)) -N 8 "$f" | tr -d ' ')
    [[ $no =~ ^[0-9]+$ ]] || continue
    if [ "$no" -ge "$avail" ]; then avail=$(( no + nf )); notes+=("$off"); fi
  done
  need=$(( ${#new} + 1 )); room=$(( avail - p_off ))
  [ "$need" -le "$room" ] || { ob_die "interprete no cabe: $need > $room"; return 1; }
  s0=$(stat -c%s "$f")
  { printf '%s' "$new"; dd if=/dev/zero bs=1 count=$(( room - need + 1 )) 2>/dev/null; } | dd of="$f" bs=1 seek="$p_off" conv=notrunc 2>/dev/null
  write8 "$need" "$f" $(( iphdr + 32 )); write8 "$need" "$f" $(( iphdr + 40 ))
  for off in "${notes[@]}"; do write8 0 "$f" $(( off + 32 )); write8 0 "$f" $(( off + 40 )); done
  s1=$(stat -c%s "$f")
  [ "$s0" = "$s1" ] || { ob_die 'el tamano cambio'; return 1; }; }
resolve_version(){ local v
  v=$(curl -fsSL -m 20 "$VER_URL" 2>/dev/null | grep -o '"version"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 | cut -d'"' -f4)
  [ -n "$v" ] || v=$(curl -fsSL -m 20 "$REGISTRY/@opencode%2fcli-$ARCH_TAG/latest" 2>/dev/null | grep -o '"version":"[^"]*"' | head -n1 | cut -d'"' -f4)
  [ -n "$v" ] && printf '%s' "$v"; }
installed_version(){ cat "$VER_FILE" 2>/dev/null; }
meta_url(){ printf '%s/@opencode%%2fcli-%s/%s' "$REGISTRY" "$ARCH_TAG" "$1"; }
verify_sha(){ local want got
  if [ -n "${2:-}" ]; then
    want=${2#sha512-}
    if command -v openssl >/dev/null; then
      got=$(openssl dgst -sha512 -binary "$1" 2>/dev/null | base64 -w0)
      [ "$want" = "$got" ] && return 0
      ob_die 'sha512 no coincide'; return 1
    fi
  fi
  [ -n "${3:-}" ] || return 0
  got=$(sha1sum "$1" 2>/dev/null | cut -d' ' -f1)
  [ "$got" = "$3" ] && return 0
  ob_die 'sha1 no coincide'; return 1; }
download_binary(){ local ver=$1 meta tarball integ shasum free_mb
  meta=$(curl -fsSL -m 25 "$(meta_url "$ver")" 2>/dev/null) || { ob_die 'registro npm ilegible'; return 1; }
  tarball=$(printf '%s' "$meta" | grep -o '"tarball":"[^"]*"' | head -n1 | cut -d'"' -f4)
  integ=$(printf '%s' "$meta" | grep -o '"integrity":"[^"]*"' | head -n1 | cut -d'"' -f4)
  shasum=$(printf '%s' "$meta" | grep -o '"shasum":"[^"]*"' | head -n1 | cut -d'"' -f4)
  [ -n "$tarball" ] || { ob_die "version $ver no encontrada"; return 1; }
  mkdir -p "$OC_HOME/libexec" "$TMP"
  free_mb=$(df -Pm "$HOME" 2>/dev/null | awk 'NR==2{print $4}')
  [ "${free_mb:-999}" -ge 220 ] || { ob_die "espacio insuficiente: ${free_mb} MB"; return 1; }
  if [ "${free_mb:-999}" -lt 320 ] || [ "${SKIP_SUM:-0}" = 1 ]; then
    ob_say 'streaming sin verificar (poco espacio)'
    curl -fsSL -m 600 "$tarball" | tar -xz -O package/bin/opencode > "$REAL_BIN.tmp" || { ob_die 'descarga fallida'; return 1; }
  else
    if [ "$OB_UI" = 1 ]; then
      ui_download "$tarball" "$TMP/oc.tar.gz" "opencode $ver" || { ob_die 'descarga fallida'; return 1; }
    else
      curl -fsSL -m 600 "$tarball" -o "$TMP/oc.tar.gz" || { ob_die 'descarga fallida'; return 1; }
    fi
    if [ "$OB_UI" = 1 ]; then ui_do "verificando sha512" verify_sha "$TMP/oc.tar.gz" "$integ" "$shasum" || { rm -f "$TMP/oc.tar.gz"; return 1; }
    else verify_sha "$TMP/oc.tar.gz" "$integ" "$shasum" || { rm -f "$TMP/oc.tar.gz"; return 1; }; fi
    if [ "$OB_UI" = 1 ]; then ui_spin_start "extrayendo opencode"; fi
    if tar -xz -O package/bin/opencode -f "$TMP/oc.tar.gz" > "$REAL_BIN.tmp"; then
      [ "$OB_UI" = 1 ] && ui_spin_done
    else
      [ "$OB_UI" = 1 ] && ui_spin_fail; ob_die 'extraccion fallida'; rm -f "$TMP/oc.tar.gz"; return 1
    fi
    rm -f "$TMP/oc.tar.gz"
  fi
  [ -s "$REAL_BIN.tmp" ] || { ob_die 'binario vacio'; return 1; }
  [ "$(stat -c%s "$REAL_BIN.tmp")" -gt 20000000 ] || { ob_die 'binario demasiado pequeno'; return 1; }; }
ensure_shim(){ [ -f "$SHIM" ] && return 0
  mkdir -p "$GLIBC_LIB"
  curl -fsSL -m 60 "$SHIM_URL" -o "$SHIM.tmp" 2>/dev/null || { rm -f "$SHIM.tmp"; return 1; }
  if command -v sha256sum >/dev/null; then
    [ "$(sha256sum "$SHIM.tmp" | cut -d' ' -f1)" = "$SHIM_SHA256" ] || { rm -f "$SHIM.tmp"; ob_die 'shim: sha256 no coincide'; return 1; }
  fi
  mv -f "$SHIM.tmp" "$SHIM"; chmod 644 "$SHIM"; }
write_wrapper(){ mkdir -p "$PREFIX/bin" "$OC_HOME/bin"
  local pre=""; [ -f "$SHIM" ] && pre="export LD_PRELOAD=\"$SHIM\""
  cat > "$WRAP" <<EOF
#!$PREFIX/bin/bash
# opencode nativo para Termux. Generado por oci.
REAL="$REAL_BIN"
INST="$INST"
if [ "\${1:-}" = upgrade ]; then shift; exec bash "\$INST" --update "\$@"; fi
[ -x "\$REAL" ] || { echo "opencode no instalado. Ejecuta: oci --repair" >&2; exit 1; }
export TMPDIR="\${TMPDIR:-$TMP}"
unset LD_PRELOAD
unset LD_LIBRARY_PATH
$pre
run(){ env LD_LIBRARY_PATH="$GLIBC_LIB" TMPDIR="\$TMPDIR" LD_PRELOAD="\${LD_PRELOAD:-}" "\$REAL" "\$@"; }
run "\$@"; rc=\$?
case \$rc in
  159) echo "SIGSYS (seccomp). Instalando shim..." >&2
       bash "\$INST" --fix-seccomp >/dev/null 2>&1
       exec env LD_LIBRARY_PATH="$GLIBC_LIB" TMPDIR="\$TMPDIR" LD_PRELOAD="$SHIM" "\$REAL" "\$@" ;;
  139) echo "SIGSEGV. Repara con: oci --repair" >&2 ;;
  132) echo "SIGILL: arquitectura incompatible." >&2 ;;
esac
exit \$rc
EOF
  chmod 755 "$WRAP"
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$WRAP" > "$WRAP2"; chmod 755 "$WRAP2"
  cp -f "$WRAP" "$OC_HOME/bin/opencode"; chmod 755 "$OC_HOME/bin/opencode"; }
sanity(){ local out rc
  out=$(ob_exec_bin "$REAL_BIN" --version 2>&1); rc=$?
  OB_SANITY_OUT="$out"
  printf '%s' "$out" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+' && return 0
  [ "$rc" = 159 ] && [ ! -f "$SHIM" ] && return 159
  [ "$rc" = 0 ] && return 0
  return $rc; }
ob_sanity_err(){ [ -n "${OB_SANITY_OUT:-}" ] || return 0
  printf '%s\n' "$OB_SANITY_OUT" | head -n 6 | sed 's/^/       /' >&2; }
ob_install(){ local ver=${1:-} cur
  ob_tools || return 1; ensure_glibc || return 1
  [ -n "$ver" ] || ver=$(resolve_version)
  [ -n "$ver" ] || { ob_die 'sin version'; return 1; }
  cur=$(installed_version)
  if [ "$cur" = "$ver" ] && [ "${FORCE:-0}" != 1 ] && [ -x "$REAL_BIN" ]; then ob_say "ya instalado $ver"; return 0; fi
  ob_say "Instalando opencode $ver ($ARCH_TAG)..."
  download_binary "$ver" || return 1
  if [ "$OB_UI" = 1 ]; then ui_do "parcheando PT_INTERP" elf_set_interp "$REAL_BIN.tmp" "$GLIBC_LIB/$LOADER" || { rm -f "$REAL_BIN.tmp"; return 1; }
  else elf_set_interp "$REAL_BIN.tmp" "$GLIBC_LIB/$LOADER" || { rm -f "$REAL_BIN.tmp"; return 1; }; fi
  [ "$(elf_interp "$REAL_BIN.tmp")" = "$GLIBC_LIB/$LOADER" ] || { ob_die 'el parche no se aplico'; return 1; }
  local had_prev=0; [ -x "$REAL_BIN" ] && { cp -f "$REAL_BIN" "$REAL_BIN.prev"; had_prev=1; }
  mv -f "$REAL_BIN.tmp" "$REAL_BIN"; chmod 755 "$REAL_BIN"
  [ -f "${BASH_SOURCE[0]:-$0}" ] && cp -f "${BASH_SOURCE[0]:-$0}" "$INST" 2>/dev/null && chmod 755 "$INST" 2>/dev/null
  write_wrapper
  if [ "$OB_UI" = 1 ]; then ui_spin_start "probando arranque"; fi
  sanity; local r=$?
  if [ "$OB_UI" = 1 ]; then case $r in 0) ui_spin_done;; 159) ui_spin_done 'pide shim'; ;; *) ui_spin_fail "codigo $r";; esac; fi
  if [ "$r" = 159 ]; then ob_say 'SIGSYS: instalando shim...'
    if [ "$OB_UI" = 1 ]; then ui_do "instalando shim (seccomp)" ensure_shim || { r=1; }; else ensure_shim || r=1; fi
    if [ "$r" = 159 ]; then write_wrapper
      if [ "$OB_UI" = 1 ]; then ui_spin_start "probando arranque con shim"; fi
      sanity; r=$?
      if [ "$OB_UI" = 1 ]; then case $r in 0) ui_spin_done;; *) ui_spin_fail "codigo $r";; esac; fi
    fi; fi
  if [ "$r" != 0 ]; then ob_die "no arranca (codigo $r)."; ob_sanity_err
    if [ "$had_prev" = 1 ]; then mv -f "$REAL_BIN.prev" "$REAL_BIN"; ob_say 'restaurada la anterior.'; else rm -f "$REAL_BIN"; fi
    return 1; fi
  printf '%s\n' "$ver" > "$VER_FILE"
  rm -f "$REAL_BIN.prev"; ob_say "opencode $ver listo: $WRAP"; }
ob_update(){ local cur latest
  cur=$(installed_version); latest=$(resolve_version)
  [ -n "$latest" ] || { ob_die 'sin version remota'; return 1; }
  [ -n "$cur" ] || { ob_die 'no hay instalacion'; return 1; }
  [ "$cur" = "$latest" ] && { ob_say "ya en la ultima ($cur)"; return 0; }
  ob_say "Actualizando $cur -> $latest"; ob_install "$latest"; }
ob_repair(){ local loader ok=0 ver
  ob_tools || return 1
  loader=$(find_loader) || { ensure_glibc || return 1; loader=$(find_loader); }
  [ -n "$loader" ] || { ob_die 'sin loader glibc'; return 1; }
  if [ ! -x "$REAL_BIN" ]; then ob_say 'sin binario: instalando.'; ob_install ""; return $?; fi
  if [ "$(elf_interp "$REAL_BIN")" != "$loader" ]; then
    ob_say 'interprete incorrecto: reparchando'
    elf_set_interp "$REAL_BIN" "$loader" || { ob_install ""; return $?; }
  else ok=$((ok+1)); fi
  ensure_shim && ok=$((ok+1)); write_wrapper; ok=$((ok+1))
  ver=$(installed_version); [ -n "$ver" ] || { ver=$(resolve_version); [ -n "$ver" ] && printf '%s\n' "$ver" > "$VER_FILE"; }
  sanity; local r=$?
  if [ "$r" != 0 ]; then ob_say "sigue sin arrancar ($r): reinstalando"; FORCE=1 ob_install "$ver" || { ob_sanity_err; return 1; }; fi
  ob_say "reparado ($ok correcciones)"; }
ob_uninstall(){ rm -f "$WRAP" "$WRAP2" "$OC_HOME/bin/opencode" "$SHIM" "$VER_FILE" "$REAL_BIN" "$REAL_BIN.prev" "$INST"; rm -rf "$OC_HOME/libexec"; ob_say 'opencode eliminado.'; }
ob_doctor(){ local r=0 p
  ob_raw "oci $VERSION (ocb)"
  [ -n "$ARCH_TAG" ] && ob_raw '  ok      arquitectura' || { ob_raw '  FALLA   arquitectura'; r=1; }
  for p in curl tar dd od wc gzip; do command -v "$p" >/dev/null && ob_raw "  ok      $p" || { ob_raw "  FALTA   $p"; r=1; }; done
  find_loader >/dev/null && ob_raw '  ok      loader glibc' || { ob_raw '  FALTA   loader glibc'; r=1; }
  [ -x "$REAL_BIN" ] && ob_raw '  ok      binario' || { ob_raw '  FALTA   binario'; r=1; }
  [ -f "$SHIM" ] && ob_raw '  ok      shim' || ob_raw '  aviso   shim ausente'
  [ -f "$WRAP" ] && ob_raw '  ok      lanzador' || { ob_raw '  FALTA   lanzador'; r=1; }
  [ -x "$REAL_BIN" ] && { sanity; local c=$?; [ "$c" = 0 ] && ob_raw '  ok      arranca' || { ob_raw "  FALLA   no arranca ($c)"; r=1; }; }
  return $r; }
