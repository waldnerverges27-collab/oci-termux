#!/usr/bin/env bash
# oci - instalador automatico para Termux. MIT.
#
# Local:   bash install.sh
# Remoto:  curl -fsSL https://raw.githubusercontent.com/waldnerverges27-collab/oci-termux/main/install.sh | bash
#
# Variables:
#   OCI_REF=main             rama, etiqueta o commit (solo arranque remoto)
#   OCI_REPO=owner/repo      repositorio alternativo
#   OCI_TARGET=x.y.z         version concreta de opencode
#   OCI_FORCE=1              reinstala opencode aunque ya exista
#   OCI_ALLOW_NONTERMUX=1    permite probar fuera de Termux
#   OCUI_COLOR=auto|on|off   color (auto: solo en terminal)
#   OCI_ASCII=1              sin unicode
#   OCI_NO_ANIM=1            sin spinner ni barra animada
set -u
OCI_REPO="${OCI_REPO:-waldnerverges27-collab/oci-termux}"
OCI_REF="${OCI_REF:-main}"
OCI_TMP=""

case "${1:-}" in -h|--help)
  cat <<'EOF'
Instalador automatico de oci para Termux.

  bash install.sh
  curl -fsSL https://raw.githubusercontent.com/waldnerverges27-collab/oci-termux/main/install.sh | bash

Pasos: entorno, paquetes, archivos, opencode + WARP, docs y autoprueba.

Variables:
  OCI_REF=main            rama, etiqueta o commit (arranque remoto)
  OCI_REPO=owner/repo     repositorio alternativo
  OCI_TARGET=x.y.z        version concreta de opencode
  OCI_FORCE=1             reinstala opencode aunque ya exista
  OCI_ALLOW_NONTERMUX=1   permite probar fuera de Termux
  OCUI_COLOR=auto|on|off  color en terminal
  OCI_ASCII=1             sin unicode
  OCI_NO_ANIM=1           sin spinner ni barra animada

Ejemplos:
  OCI_REF=arena/484acb56-oci-termux bash install.sh
  curl -fsSL .../install.sh | OCI_REF=main bash
EOF
  exit 0 ;; esac

# ---------- arranque: si no hay arbol junto al script, bajar la fuente ----------
self_dir=""
_bs="${BASH_SOURCE[0]:-}"
if [ -n "$_bs" ] && [ -f "$_bs" ]; then
  _bd=$(cd "$(dirname -- "$_bs")" 2>/dev/null && pwd) || _bd=""
  if [ -n "$_bd" ] && [ -f "$_bd/bin/oci.sh" ]; then self_dir="$_bd"; fi
fi
if [ -z "$self_dir" ]; then
  printf '\n  oci - instalador automatico\n  Descargando %s (%s)...\n' "$OCI_REPO" "$OCI_REF"
  have_fetch(){ command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1; }
  if ! have_fetch && command -v pkg >/dev/null 2>&1; then pkg install -y curl >/dev/null 2>&1 || true; sleep 1; fi
  have_fetch || { printf '  fallo: hace falta curl (pkg install curl)\n' >&2; exit 1; }
  command -v tar >/dev/null 2>&1 || { printf '  fallo: hace falta tar\n' >&2; exit 1; }
  OCI_TMP="${TMPDIR:-/tmp}/oci-install.$$"
  rm -rf "$OCI_TMP"; mkdir -p "$OCI_TMP" || { printf '  fallo: sin espacio en %s\n' "${TMPDIR:-/tmp}" >&2; exit 1; }
  # marca de instalador en curso: oci --clean no borra este arbol mientras el pid viva
  printf '%s\n' "$$" > "$OCI_TMP/.oci.pid" 2>/dev/null || true
  fetch_to(){ if command -v curl >/dev/null 2>&1; then curl -fsSL --retry 3 -m 120 -o "$2" "$1" 2>/dev/null
    else wget -q -T 60 -O "$2" "$1" 2>/dev/null; fi; }
  tgz="$OCI_TMP/src.tgz"
  base="https://codeload.github.com/$OCI_REPO/tar.gz"
  got=0
  for u in "$base/refs/heads/$OCI_REF" "$base/refs/tags/$OCI_REF" "$base/$OCI_REF"; do
    if fetch_to "$u" "$tgz"; then got=1; break; fi
  done
  if [ "$got" != 1 ]; then
    rm -rf "$OCI_TMP"; printf '  fallo: no se pudo descargar %s (%s)\n  revisa la red o la rama/etiqueta en OCI_REF\n' "$OCI_REPO" "$OCI_REF" >&2; exit 1
  fi
  mkdir -p "$OCI_TMP/x" && tar -xzf "$tgz" -C "$OCI_TMP/x" 2>/dev/null || { rm -rf "$OCI_TMP"; printf '  fallo: archivo descargado ilegible\n' >&2; exit 1; }
  rm -f "$tgz"
  self_dir=$(find "$OCI_TMP/x" -maxdepth 1 -mindepth 1 -type d | head -n1)
  if [ -z "$self_dir" ] || [ ! -f "$self_dir/bin/oci.sh" ]; then
    rm -rf "$OCI_TMP"; printf '  fallo: la descarga no contiene el instalador\n' >&2; exit 1
  fi
  if [ ! -f "$self_dir/bin/ui.sh" ] || [ ! -f "$self_dir/bin/modes.sh" ] || [ ! -f "$self_dir/bin/maint.sh" ]; then
    rm -rf "$OCI_TMP"
    printf '  fallo: "%s" (%s) es anterior a esta version del instalador (falta bin/ui.sh, bin/modes.sh o bin/maint.sh).\n  usa OCI_REF con una rama o etiqueta reciente.\n' "$OCI_REPO" "$OCI_REF" >&2
    exit 1
  fi
  printf '  Fuente lista.\n'
  # stdin es el propio script (curl | bash): soltarlo y continuar desde archivo
  OCI_SRC_TMP="$OCI_TMP" exec bash "$self_dir/install.sh" "$@" </dev/null
fi
cd "$self_dir" || exit 1
[ -f ./bin/oci.sh ] || { printf 'falta bin/oci.sh junto a install.sh\n' >&2; exit 1; }
[ -f ./bin/ui.sh ] || { printf 'falta bin/ui.sh junto a install.sh; el arbol del repositorio esta incompleto\n' >&2; exit 1; }
[ -f ./bin/modes.sh ] || { printf 'falta bin/modes.sh junto a install.sh; el arbol del repositorio esta incompleto\n' >&2; exit 1; }
[ -f ./bin/maint.sh ] || { printf 'falta bin/maint.sh junto a install.sh; el arbol del repositorio esta incompleto\n' >&2; exit 1; }

. ./bin/ui.sh

STEP_TOTAL=6
FAILS=()
WARNS=()
T0=$(date +%s)
VERSION_LOCAL=$(cat VERSION 2>/dev/null || echo '?')
OCI_COLOR_KEEP="${OCUI_COLOR:-auto}"

cleanup_all(){ ui_kill_bg; [ -n "${OCI_TMP:-}" ] && rm -rf "$OCI_TMP"; [ -n "${OCI_SRC_TMP:-}" ] && rm -rf "$OCI_SRC_TMP"; [ -t 1 ] && printf '%s' "$UI_RST"; return 0; }
finish_summary(){
  local el=$(( $(date +%s) - T0 )) i
  ui_kill_bg
  printf '\n  %s%s%s\n' "$UI_DIM" "$UI_RULE" "$UI_RST"
  if [ ${#FAILS[@]} -eq 0 ] && [ ${#WARNS[@]} -eq 0 ]; then
    printf '\n  %s%s%s %sInstalacion completa%s %s(%s)%s\n' "$UI_GR" "$UI_OK" "$UI_RST" "$UI_B" "$UI_RST" "$UI_DIM" "$(ui_time "$el")" "$UI_RST"
    printf '\n  %s%s%s\n' "$UI_DIM" "$UI_RULE" "$UI_RST"
  elif [ ${#FAILS[@]} -eq 0 ]; then
    printf '\n  %s%s%s %sInstalacion completa con avisos%s %s(%s)%s\n' "$UI_YL" "$UI_WARN" "$UI_RST" "$UI_B" "$UI_RST" "$UI_DIM" "$(ui_time "$el")" "$UI_RST"
    for i in "${!WARNS[@]}"; do printf '     %s%s%s %s\n' "$UI_YL" "$UI_WARN" "$UI_RST" "${WARNS[$i]}"; done
    printf '\n  %s%s%s\n' "$UI_DIM" "$UI_RULE" "$UI_RST"
  else
    printf '\n  %s%s%s %sInstalacion con fallos%s %s(%s)%s\n' "$UI_RD" "$UI_NO" "$UI_RST" "$UI_B" "$UI_RST" "$UI_DIM" "$(ui_time "$el")" "$UI_RST"
    for i in "${!FAILS[@]}"; do printf '     %s%s%s %s\n' "$UI_RD" "$UI_NO" "$UI_RST" "${FAILS[$i]}"; done
    if [ ${#WARNS[@]} -gt 0 ]; then
      printf '\n     avisos:\n'
      for i in "${!WARNS[@]}"; do printf '     %s%s%s %s\n' "$UI_YL" "$UI_WARN" "$UI_RST" "${WARNS[$i]}"; done
    fi
    printf '\n  %s%s%s\n' "$UI_DIM" "$UI_RULE" "$UI_RST"
  fi
  local bin_dir="${BIN_DIR:-${PREFIX:+$PREFIX/bin}}"
  printf '\n  %sSiguiente paso%s\n' "$UI_B" "$UI_RST"
  if [ -n "${PREFIX:-}" ] && [ -n "${bin_dir:-}" ] && printf '%s' ":$PATH:" | grep -qF ":$bin_dir:"; then
    printf '    %soci%s              abre el menu\n' "$UI_CY" "$UI_RST"
  else
    printf '    %soci%s              abre el menu (reabre Termux o: export PATH="%s:$PATH")\n' "$UI_CY" "$UI_RST" "${bin_dir:-$HOME/.termux/bin}"
  fi
  printf '    %soci --doctor%s     diagnostico completo\n' "$UI_CY" "$UI_RST"
  printf '    %soci --auto%s       instala si falta y abre sesion\n' "$UI_CY" "$UI_RST"
  printf '    %soci --help%s       todos los comandos\n\n' "$UI_CY" "$UI_RST"; }
die_step(){ # die_step mensaje
  UI_STEP_CD=1; FAILS+=("$1"); ui_step_fail "$1"; finish_summary; exit 1; }
trap 'cleanup_all' EXIT
trap 'ui_abort' INT TERM HUP

ui_banner "oci $VERSION_LOCAL - instalador" "automatico para Termux: paquetes, glibc, opencode, WARP, docs y autoprueba"

# ============================ 1. entorno ============================
ui_step_begin 1 $STEP_TOTAL "Entorno"
if [ -z "${HOME:-}" ] || [ ! -w "$HOME" ] 2>/dev/null; then die_step "HOME no escribible"; fi
if [ -n "${PREFIX:-}" ] && [ -w "${PREFIX%/}/bin" ] 2>/dev/null; then BIN_DIR="$PREFIX/bin"
elif [ -d /data/data/com.termux/files/usr ] && [ -w /data/data/com.termux/files/usr/bin ] 2>/dev/null; then PREFIX=/data/data/com.termux/files/usr; BIN_DIR="$PREFIX/bin"; export PREFIX
else BIN_DIR="$HOME/.termux/bin"; fi
TERMUX=0; case "${PREFIX:-}" in *com.termux*) TERMUX=1 ;; esac
if [ "$TERMUX" != 1 ]; then
  if [ "${OCI_ALLOW_NONTERMUX:-0}" = 1 ]; then
    ui_warn "sin Termux; modo de pruebas (OCI_ALLOW_NONTERMUX=1)"
    WARNS+=("entorno de pruebas sin Termux")
  else
    ui_bad "esto no parece Termux (PREFIX=${PREFIX:-vacio})"
    ui_sub "instala Termux de F-Droid o GitHub, abre Termux y vuelve a ejecutar el instalador"
    die_step "entorno no compatible"
  fi
else
  export PREFIX
  ui_ok "Termux en $PREFIX"
fi
ARCH=$(uname -m)
case "$ARCH" in aarch64|arm64|x86_64) ui_ok "arquitectura $ARCH" ;; *) die_step "arquitectura no soportada: $ARCH" ;; esac
FREE_MB=$(df -Pm "$HOME" 2>/dev/null | awk 'NR==2{print $4}'); case "${FREE_MB:-}" in ''|*[!0-9]*) FREE_MB=999 ;; esac
if [ "$FREE_MB" -lt 220 ]; then
  ui_bad "espacio libre: ${FREE_MB} MB (minimo 220 MB; recomendado 300 MB)"
  die_step "espacio insuficiente (${FREE_MB} MB)"
elif [ "$FREE_MB" -lt 320 ]; then
  ui_warn "espacio justo: ${FREE_MB} MB (descarga en streaming, sin verificar sha512)"
  WARNS+=("poco espacio (${FREE_MB} MB)")
else
  ui_ok "espacio libre: ${FREE_MB} MB"
fi
if command -v curl >/dev/null 2>&1; then
  if curl -fsSL -m 15 -o /dev/null "https://registry.npmjs.org/@opencode%2fcli-linux-arm64/latest" 2>/dev/null || curl -fsSL -m 15 -o /dev/null "https://registry.npmjs.org/@opencode%2fcli-linux-x64/latest" 2>/dev/null; then
    ui_ok "red: registry.npmjs.org accesible"
  else
    ui_warn "no se pudo comprobar registry.npmjs.org; la descarga de opencode puede fallar"
    WARNS+=("sin comprobar conectividad")
  fi
fi
ui_step_end

# ============================ 2. paquetes ============================
ui_step_begin 2 $STEP_TOTAL "Paquetes del sistema"
HAVE_PKG=0; [ "$TERMUX" = 1 ] && command -v pkg >/dev/null 2>&1 && HAVE_PKG=1
PKGF_LOG="${TMPDIR:-/tmp}/oci-pkg.$$.log"
if [ "$HAVE_PKG" = 1 ]; then
  if ui_do "actualizando indice (pkg update)" bash -c "pkg update -y >>'$PKGF_LOG' 2>&1"; then
    :
  else
    ui_warn "pkg update fallo; continuo con lo instalado"
    WARNS+=("pkg update fallo")
  fi
  pkg_bin(){ case "$1" in openssl-tool) printf openssl ;; coreutils) printf stat ;; *) printf '%s' "$1" ;; esac; }
  missing=""
  for p in curl tor tar coreutils gzip openssl-tool unzip; do
    b=$(pkg_bin "$p"); command -v "$b" >/dev/null 2>&1 || missing="$missing $p"
  done
  if [ -n "$missing" ]; then
    ui_spin_start "instalando:$missing"
    # shellcheck disable=SC2086
    if pkg install -y $missing >>"$PKGF_LOG" 2>&1; then
      ui_spin_done
    else
      ui_spin_fail "algun paquete fallo"
      ui_sub "detalle en $PKGF_LOG; reintenta: pkg install -y$missing"
    fi
  else
    ui_sub "todos los paquetes base ya estaban presentes"
  fi
  if ! command -v privoxy >/dev/null 2>&1; then
    ui_spin_start "activando tur-repo e instalando privoxy"
    if pkg install -y tur-repo >>"$PKGF_LOG" 2>&1 && pkg install -y privoxy >>"$PKGF_LOG" 2>&1 && command -v privoxy >/dev/null 2>&1; then
      ui_spin_done
    else
      ui_spin_fail "privoxy no disponible"
      ui_warn "privoxy falta: Tor y el puente HTTP de WARP no funcionaran"
      WARNS+=("privoxy ausente")
    fi
  fi
  if [ ! -d "$HOME/storage" ]; then termux-setup-storage </dev/null >/dev/null 2>&1 || true; sleep 1; fi
  for p in curl tor tar coreutils gzip openssl-tool unzip privoxy; do
    b=$(pkg_bin "$p"); label=$p; [ "$b" != "$p" ] && label="$p ($b)"
    command -v "$b" >/dev/null 2>&1 && ui_ok "$label" || ui_warn "$label ausente"
  done
else
  ui_warn "pkg no disponible: se omiten los paquetes"
  WARNS+=("paquetes no verificados (sin pkg)")
  for p in curl tar gzip; do
    command -v "$p" >/dev/null 2>&1 && ui_ok "$p" || ui_warn "$p ausente"
  done
fi
for req in curl tar gzip; do
  command -v "$req" >/dev/null 2>&1 || die_step "falta $req (pkg install $req)"
done
ui_step_end

# ============================ 3. archivos ============================
ui_step_begin 3 $STEP_TOTAL "Archivos de oci"
STATE_DIR="${OCI_STATE:-$HOME/.config/opencode-infinite}"
mkdir -p "$STATE_DIR" "$HOME/.opencode" "$BIN_DIR" "$HOME/.local/share/oci" 2>/dev/null || die_step "no se pudieron crear directorios"
chmod 700 "$STATE_DIR" 2>/dev/null || true
putf(){ local mode=$1 src=$2 dst=$3
  if command -v install >/dev/null 2>&1; then install -m "$mode" "$src" "$dst"
  else cp -f "$src" "$dst" && chmod "$mode" "$dst"; fi; }
putf 755 bin/oci.sh "$STATE_DIR/oci.sh" || die_step "no se pudo copiar oci.sh"
ui_ok "motor: $STATE_DIR/oci.sh"
putf 644 bin/ocb.sh "$HOME/.opencode/ocb.sh" || die_step "no se pudo copiar ocb.sh"
ui_ok "constructor: $HOME/.opencode/ocb.sh"
putf 644 bin/ui.sh "$HOME/.opencode/ui.sh" || die_step "no se pudo copiar ui.sh"
putf 644 bin/ui.sh "$HOME/.local/share/oci/ui.sh" || true
ui_ok "interfaz: $HOME/.opencode/ui.sh"
putf 644 bin/modes.sh "$STATE_DIR/modes.sh" || die_step "no se pudo copiar modes.sh"
putf 644 bin/modes.sh "$HOME/.opencode/modes.sh" || true
ui_ok "modos de trabajo: $STATE_DIR/modes.sh"
putf 644 bin/maint.sh "$STATE_DIR/maint.sh" || die_step "no se pudo copiar maint.sh"
putf 644 bin/maint.sh "$HOME/.opencode/maint.sh" || true
ui_ok "mantenimiento: $STATE_DIR/maint.sh"
printf '#!/usr/bin/env bash\nexec bash "%s" "$@"\n' "$STATE_DIR/oci.sh" > "$BIN_DIR/oci" || die_step "no se pudo escribir el lanzador"
chmod 755 "$BIN_DIR/oci"
ui_ok "comando: $BIN_DIR/oci"
case ":$PATH:" in
  *":$BIN_DIR:"*) ui_ok "PATH incluye $BIN_DIR" ;;
  *) ui_warn "$BIN_DIR no esta en PATH; reabre Termux o: export PATH=\"$BIN_DIR:\$PATH\""; WARNS+=("$BIN_DIR fuera del PATH") ;;
esac
ui_step_end

# ============================ 4. opencode + WARP ============================
ui_step_begin 4 $STEP_TOTAL "opencode y WARP"
ui_sub "la descarga de opencode ronda los 130 MB; se muestra una barra de progreso"
OC_ARGS=(--install)
[ "${OCI_FORCE:-0}" = 1 ] && OC_ARGS+=(--force)
[ -n "${OCI_TARGET:-}" ] && OC_ARGS+=(--target "$OCI_TARGET")
OCUI_COLOR="$OCI_COLOR_KEEP" PREFIX="${PREFIX:-}" bash "$STATE_DIR/oci.sh" "${OC_ARGS[@]}"
OC_RC=$?
ui_kill_bg
if [ "$OC_RC" = 0 ] && [ -x "$HOME/.opencode/libexec/opencode" ]; then
  ui_ok "opencode $(cat "$HOME/.opencode/version" 2>/dev/null || echo '?') en $HOME/.opencode/libexec/opencode"
  ui_ok "lanzador de opencode en $BIN_DIR/opencode"
  if command -v warp-plus >/dev/null 2>&1 || [ -x "$BIN_DIR/warp-plus" ]; then
    ui_ok "warp-plus instalado"
  else
    ui_warn "warp-plus ausente; oci usara Tor y proxies"
    WARNS+=("warp-plus ausente")
  fi
  if command -v usque >/dev/null 2>&1 || [ -x "$BIN_DIR/usque" ]; then
    ui_ok "usque instalado (WARP MASQUE por TCP 443)"
  else
    ui_warn "usque ausente; WARP solo por warp-plus (instala con: oci --install-usque)"
  fi
  ui_step_end
else
  ui_bad "opencode no quedo instalado (codigo $OC_RC)"
  ui_sub "revisa el detalle de arriba; luego ejecuta: oci --repair"
  FAILS+=("opencode --install fallo (codigo $OC_RC)")
  ui_step_fail
fi

# ============================ 5. docs ============================
ui_step_begin 5 $STEP_TOTAL "Documentacion"
DOCS_DIR="$HOME/.local/share/oci/docs"
mkdir -p "$DOCS_DIR" 2>/dev/null
if cp -f docs/*.md "$DOCS_DIR/" 2>/dev/null && cp -f README.md LICENSE NOTICE VERSION "$HOME/.local/share/oci/" 2>/dev/null; then
  ui_ok "docs: $DOCS_DIR"
  ui_ok "README, LICENSE, NOTICE y VERSION en $HOME/.local/share/oci"
  ui_step_end
else
  ui_warn "no se copiaron los docs"
  WARNS+=("docs sin copiar")
  ui_step_fail
fi

# ============================ 6. autoprueba ============================
ui_step_begin 6 $STEP_TOTAL "Autoprueba"
if [ -f ./selftest.sh ]; then
  ui_spin_start "ejecutando selftest.sh"
  ST_OUT=$(bash ./selftest.sh 2>&1); ST_RC=$?
  ST_LINE=$(printf '%s\n' "$ST_OUT" | grep -E '[0-9]+ pasan, [0-9]+ fallan' | tail -n1)
  if [ "$ST_RC" = 0 ]; then
    ui_spin_done "${ST_LINE:-ok}"
    ui_step_end
  else
    ui_spin_fail "hay fallos: ${ST_LINE:-?}"
    printf '%s\n' "$ST_OUT" | grep -F 'FALLA' | head -n 12 | sed 's/^/       /' >&2
    FAILS+=("autoprueba: ${ST_LINE:-fallo}")
    ui_step_fail
  fi
else
  ui_warn "sin selftest.sh; se omite la autoprueba"
  WARNS+=("sin autoprueba")
  ui_step_fail
fi

finish_summary
[ ${#FAILS[@]} -eq 0 ]
