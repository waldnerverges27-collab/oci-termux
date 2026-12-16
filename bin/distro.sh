#!/usr/bin/env bash
# Debian/proot-distro host controller. Sourced by bin/oci.sh.
DISTRO_SOURCE_DIR="$(cd "${BASH_SOURCE[0]%/*}" 2>/dev/null && pwd)"
DISTRO_PD_ARGS=()
DISTRO_DIST="${DISTRO_DIST:-debian}"
DISTRO_NAME="${DISTRO_NAME:-oci}"
DISTRO_PROFILE="${DISTRO_PROFILE:-full}"
WRAP="${OCI_WRAP:-$STATE_DIR/opencode-wrapper.sh}"
REAL_BIN="$WRAP"

_distro_msg(){
  if declare -F say >/dev/null 2>&1; then say "$@"; else printf '%s\n' "${*:2}"; fi
}
_distro_runtime_dir(){
  [ -n "${PREFIX:-}" ] || return 1
  printf '%s' "${OCI_PD_RUNTIME_DIR:-$PREFIX/var/lib/proot-distro}"
}
_distro_rootfs(){
  local name=${DISTRO_NAME:-oci} runtime path
  [[ $name =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$ ]] || return 2
  runtime=$(_distro_runtime_dir) || return 1
  for path in "$runtime/containers/$name/rootfs" "$runtime/installed-rootfs/$name" "$runtime/containers/$name"; do
    [ -d "$path/etc" ] && { printf '%s' "$path"; return 0; }
  done
  printf '%s/containers/%s/rootfs' "${runtime%/}" "$name"
}
distro_rootfs(){ _distro_rootfs; }
distro_name_valid(){ [[ ${DISTRO_NAME:-oci} =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$ ]]; }
distro_pd_available(){ command -v proot-distro >/dev/null 2>&1; }
distro_installed(){
  local root id
  root=$(distro_rootfs 2>/dev/null) || return 1
  [ -d "$root/etc" ] || return 1
  if [ -r "$root/etc/os-release" ]; then
    id=$(sed -n 's/^ID=//p' "$root/etc/os-release" | head -n1 | tr -d '\"')
    [ "$id" = debian ]
  else
    [ -f "$root/etc/debian_version" ]
  fi
}
distro_guest_source(){
  local f
  for f in "$DISTRO_SOURCE_DIR/distro-guest.sh" "${SELF%/*}/distro-guest.sh" "$STATE_DIR/distro-guest.sh"; do
    [ -n "$f" ] && [ -f "$f" ] && { printf '%s' "$f"; return 0; }
  done
  return 1
}
distro_host_oci_bin(){
  local p
  if [ -n "${PREFIX:-}" ] && [ -x "$PREFIX/bin/oci" ]; then printf '%s' "$PREFIX/bin/oci"; return 0; fi
  p=$(command -v oci 2>/dev/null || true)
  [ -n "$p" ] && [ -x "$p" ] && { printf '%s' "$p"; return 0; }
  return 1
}
distro_copy_guest(){
  local root src tmp
  root=$(distro_rootfs) || { _distro_msg err 'no se pudo resolver el rootfs de proot-distro'; return 1; }
  src=$(distro_guest_source) || { _distro_msg err 'falta bin/distro-guest.sh; reinstala oci desde una copia completa'; return 1; }
  mkdir -p "$root/opt/oci/libexec" "$root/opt/oci/bin" "$root/opt/oci/state" "$root/host-oci/bin" "$root/usr/local/bin" || return 1
  tmp="$root/opt/oci/libexec/guest.sh.tmp.$$"
  cp -f "$src" "$tmp" && chmod 755 "$tmp" && mv -f "$tmp" "$root/opt/oci/libexec/guest.sh" || { rm -f "$tmp"; return 1; }
  : > "$root/opt/oci/.oci-managed"
}
_distro_link_manifest(){ printf '%s/opt/oci/state/managed-links' "$1"; }
_distro_manifest_target(){
  local manifest=$(_distro_link_manifest "$1") rel=$2
  [ -r "$manifest" ] || return 1
  awk -F '\t' -v key="$rel" '$1 == key { value=$2 } END { if (value != "") print value; else exit 1 }' "$manifest"
}
_distro_manifest_add(){
  local root=$1 rel=$2 target=$3 manifest tmp
  manifest=$(_distro_link_manifest "$root")
  mkdir -p "${manifest%/*}" || return 1
  tmp="$manifest.tmp.$$"
  if [ -r "$manifest" ]; then
    awk -F '\t' -v key="$rel" '$1 != key' "$manifest" > "$tmp" || { rm -f "$tmp"; return 1; }
  else : > "$tmp" || return 1; fi
  printf '%s\t%s\n' "$rel" "$target" >> "$tmp" || { rm -f "$tmp"; return 1; }
  mv -f "$tmp" "$manifest"
}
_distro_link(){
  local root=$1 rel=$2 target=$3 link current prior
  case "/$rel/" in *'/../'*) return 2;; esac
  link="$root/$rel"
  mkdir -p "${link%/*}" || return 1
  prior=$(_distro_manifest_target "$root" "$rel" 2>/dev/null || true)
  if [ -L "$link" ]; then
    current=$(readlink "$link" 2>/dev/null || true)
    if [ "$current" = "$target" ]; then
      if [ -n "$prior" ]; then _distro_manifest_add "$root" "$rel" "$target" || return 1; fi
      return 0
    fi
    if [ -n "$prior" ] && [ "$current" = "$prior" ]; then
      rm -f "$link" || return 1
    else
      _distro_msg warn "no se pisa el enlace ajeno o modificado: /$rel -> $current"
      return 1
    fi
  elif [ -e "$link" ]; then
    _distro_msg warn "no se pisa el archivo ajeno: /$rel"
    return 1
  fi
  ln -s "$target" "$link" || return 1
  _distro_manifest_add "$root" "$rel" "$target" || { [ "$(readlink "$link" 2>/dev/null)" = "$target" ] && rm -f "$link"; return 1; }
}
_distro_remove_link(){
  local root=$1 rel=$2 target=$3 link current
  link="$root/$rel"
  [ -L "$link" ] || return 0
  current=$(readlink "$link" 2>/dev/null || true)
  [ "$current" = "$target" ] || return 0
  rm -f "$link"
}
distro_remove_links(){
  local root manifest rel target
  distro_installed || return 0
  root=$(distro_rootfs) || return 1
  manifest=$(_distro_link_manifest "$root")
  [ -r "$manifest" ] || return 0
  while IFS=$'\t' read -r rel target; do
    [ -n "$rel" ] && [ -n "$target" ] || continue
    _distro_remove_link "$root" "$rel" "$target"
  done < "$manifest"
  rm -f "$manifest"
  return 0
}
distro_create_links(){
  local root hostbin fd bat privoxy r=0 rel target
  distro_installed || { _distro_msg err "Debian no está instalada: ejecuta oci --install-distro"; return 1; }
  root=$(distro_rootfs) || return 1
  distro_copy_guest || return 1
  [ -x "$root/opt/oci/bin/opencode" ] || { _distro_msg err 'falta /opt/oci/bin/opencode; ejecuta oci --repair'; return 1; }
  _distro_link "$root" usr/local/bin/opencode /opt/oci/bin/opencode || r=1
  hostbin=$(distro_host_oci_bin 2>/dev/null || true)
  if [ -n "$hostbin" ]; then
    mkdir -p "$root/host-oci/bin" || return 1
    _distro_link "$root" opt/oci/bin/oci /host-oci/bin/oci || r=1
    _distro_link "$root" usr/local/bin/oci /opt/oci/bin/oci || r=1
  else
    _distro_msg warn 'no se creó el enlace guest oci: falta el lanzador Termux en PREFIX/bin/oci'
  fi
  # Private aliases live under /opt/oci/bin; PATH puts them before Debian utilities.
  for rel in curl jq git python3 node npm tor; do
    [ -x "$root/usr/bin/$rel" ] && _distro_link "$root" "opt/oci/bin/$rel" "/usr/bin/$rel" || true
  done
  [ -x "$root/usr/bin/warp-cli" ] && _distro_link "$root" opt/oci/bin/warp-cli /usr/bin/warp-cli || true
  [ -x "$root/usr/bin/warp-svc" ] && _distro_link "$root" opt/oci/bin/warp-svc /usr/bin/warp-svc || true
  if [ -x "$root/usr/sbin/privoxy" ]; then privoxy=/usr/sbin/privoxy; else privoxy=/usr/bin/privoxy; fi
  [ -x "$root$privoxy" ] && _distro_link "$root" opt/oci/bin/privoxy "$privoxy" || true
  [ -x "$root/usr/bin/rg" ] && _distro_link "$root" opt/oci/bin/rg /usr/bin/rg || true
  if [ -x "$root/usr/bin/fdfind" ]; then fd=/usr/bin/fdfind; else fd=/usr/bin/fd; fi
  [ -x "$root$fd" ] && _distro_link "$root" opt/oci/bin/fd "$fd" || true
  if [ -x "$root/usr/bin/batcat" ]; then bat=/usr/bin/batcat; else bat=/usr/bin/bat; fi
  [ -x "$root$bat" ] && _distro_link "$root" opt/oci/bin/bat "$bat" || true
  [ "$r" = 0 ] || return 1
  distro_write_opencode_wrapper || return 1
  _distro_msg ok 'enlaces OCI regenerados dentro de Debian'
}
distro_write_opencode_wrapper(){
  local hostbin out="$STATE_DIR/opencode-wrapper.sh" qhost
  hostbin=$(distro_host_oci_bin 2>/dev/null) || return 1
  printf -v qhost '%q' "$hostbin"
  mkdir -p "$STATE_DIR" || return 1
  cat > "$out" <<EOF
#!/usr/bin/env bash
exec $qhost --distro run -- opencode "\$@"
EOF
  chmod 700 "$out" || return 1
  WRAP=$out
  REAL_BIN=$out
}
distro_map_home_path(){
  local p=$1
  case "$p" in
    "$HOME") printf '/root' ;;
    "$HOME"/*) printf '/root/%s' "${p#"$HOME"/}" ;;
    *) printf '%s' "$p" ;;
  esac
}
distro_build_login_args(){
  local project=${1:-} mode=${2:-normal} root hostbin src dst v
  local -a env_names=(OPENAI_API_KEY ANTHROPIC_API_KEY GOOGLE_API_KEY GEMINI_API_KEY OPENROUTER_API_KEY DEEPSEEK_API_KEY GROQ_API_KEY OPENAI_BASE_URL ANTHROPIC_BASE_URL OPENCODE_CONFIG_CONTENT WARP_URL USQUE_URL WARP_ENGINE WARP_PORT WARP_SOCKS_PORT WARP_HTTP_PORT WARP_WAIT TOR_SOCKS_PORT TOR_HTTP_PORT TOR_BOOTSTRAP_WAIT PROXY_LIST_URL PROXY_LIST_MIN_BYTES PROXY_TRY_MAX PROXY_PROBE_TIMEOUT PROXY_API_CHECK PROXY_API_CHECK_URL USQUE_MODE USQUE_HTTP2 WARP_MODE WARP_EXTRA)
  DISTRO_PD_ARGS=(login "${DISTRO_NAME:-oci}" --shared-home)
  if [ "$mode" = detach ]; then
    DISTRO_PD_ARGS+=(--detach --no-kill-on-exit -e OCI_SERVICE_DETACHED=1)
  fi
  root=$(distro_rootfs 2>/dev/null || true)
  [ -n "$root" ] && mkdir -p "$root/opt/oci/state" "$root/host-oci/bin" "$root/workspace"
  DISTRO_PD_ARGS+=(-b "$STATE_DIR:/opt/oci/state" -e OCI_STATE=/opt/oci/state -e OCI_GUEST=1 -e "OCI_TARGET=${TARGET_VER:-${OCI_TARGET:-latest}}" -e 'PATH=/opt/oci/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin')
  hostbin=$(distro_host_oci_bin 2>/dev/null || true)
  [ -n "$hostbin" ] && DISTRO_PD_ARGS+=(-b "$hostbin:/host-oci/bin/oci")
  for v in TERM LANG LC_ALL; do [ -n "${!v:-}" ] && DISTRO_PD_ARGS+=(-e "$v=${!v}"); done
  for v in XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME OPENCODE_CONFIG_DIR; do
    [ -n "${!v:-}" ] || continue
    src=${!v}; dst=$(distro_map_home_path "$src")
    if [ "$dst" = "$src" ] && [[ $src = /* ]] && [ -d "$src" ]; then
      [ -n "$root" ] && mkdir -p "$root$dst"
      DISTRO_PD_ARGS+=(-b "$src:$dst")
    fi
    DISTRO_PD_ARGS+=(-e "$v=$dst")
  done
  for v in HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy no_proxy; do
    [ -n "${!v:-}" ] && DISTRO_PD_ARGS+=(-e "$v=${!v}")
  done
  for v in "${env_names[@]}"; do
    [ -n "${!v:-}" ] || continue
    src=${!v}
    if [ "$v" = PROXY_LIST_URL ] && [[ $src = "$HOME"/* ]]; then src=$(distro_map_home_path "$src"); fi
    DISTRO_PD_ARGS+=(-e "$v=$src")
  done
  if [ -n "$project" ]; then
    [[ $project = /* ]] && [ -d "$project" ] || return 2
    dst=$(distro_map_home_path "$project")
    if [ "$dst" = "$project" ]; then
      DISTRO_PD_ARGS+=(-b "$project:/workspace" -w /workspace)
    else
      DISTRO_PD_ARGS+=(-w "$dst")
    fi
  fi
}
distro_login(){
  local project=${1:-}; shift || true
  distro_installed || { _distro_msg err "Debian no está instalada: ejecuta oci --install-distro"; return 1; }
  [ -x "$(distro_rootfs)/opt/oci/libexec/guest.sh" ] || distro_copy_guest || return 1
  distro_build_login_args "$project" normal || { _distro_msg err 'ruta de proyecto inválida'; return 2; }
  proot-distro "${DISTRO_PD_ARGS[@]}" -- "$@"
}
distro_guest_call(){
  distro_installed || { _distro_msg err "Debian no está instalada: ejecuta oci --install-distro"; return 1; }
  [ -x "$(distro_rootfs)/opt/oci/libexec/guest.sh" ] || distro_copy_guest || return 1
  distro_login "$HOME" /usr/bin/env bash /opt/oci/libexec/guest.sh "$@"
}
distro_run_cmd(){
  local project=${PWD:-$HOME}
  distro_installed || { _distro_msg err "Debian no está instalada: ejecuta oci --install-distro"; return 1; }
  [ -x "$(distro_rootfs)/opt/oci/libexec/guest.sh" ] || distro_copy_guest || return 1
  distro_login "$project" /usr/bin/env bash /opt/oci/libexec/guest.sh exec "$@"
}
distro_run_opencode(){ distro_run_cmd opencode "$@"; }
distro_login_detached(){
  local service=$1 action=${2:-service-start}
  distro_installed || return 1
  [ -x "$(distro_rootfs)/opt/oci/libexec/guest.sh" ] || distro_copy_guest || return 1
  distro_build_login_args "$HOME" detach || return 1
  proot-distro "${DISTRO_PD_ARGS[@]}" -- /usr/bin/env bash /opt/oci/libexec/guest.sh "$action" "$service"
}
distro_stop_service(){
  local service=${1:-all}
  distro_installed || return 0
  distro_guest_call service-stop "$service" >/dev/null 2>&1 || true
}
distro_opencode_version(){
  distro_installed || return 1
  distro_guest_call opencode --version 2>/dev/null | head -n1
}
installed_version(){ distro_opencode_version; }
warp_installed(){ distro_tool_installed WARP; }
usque_installed(){ distro_tool_installed USQUE; }
distro_tool_installed(){
  local tool=${1^^}
  distro_installed || return 1
  distro_guest_call has-tool "$tool" >/dev/null 2>&1
}
install_warp(){ distro_install_warp; }
install_usque(){ distro_install_usque; }
distro_install_usque(){
  distro_installed || { _distro_msg err 'instala primero Debian: oci --install-distro'; return 1; }
  distro_copy_guest || return 1
  distro_guest_call install-usque || return 1
  distro_create_links
}
distro_install_warp(){
  distro_installed || { _distro_msg err 'instala primero Debian: oci --install-distro'; return 1; }
  distro_copy_guest || return 1
  distro_guest_call install-warp || return 1
  distro_create_links
}
distro_legacy_cleanup(){
  local f legacy=0
  local -a wrappers=("$HOME/.opencode/bin/opencode")
  [ -n "${PREFIX:-}" ] && wrappers+=("$PREFIX/bin/opencode")
  for f in "$HOME/.opencode/ocb.sh" "$HOME/.opencode/install-termux.sh" "${wrappers[@]}"; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    if grep -Eiq 'opencode nativo para Termux|ensure_glibc|elf_set_interp|GLIBC_LIB|PT_INTERP|sigsys-shim' "$f" 2>/dev/null; then legacy=1; fi
  done
  for f in "${wrappers[@]}"; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    if grep -Eiq 'opencode nativo para Termux|GLIBC_LIB|PT_INTERP|install-termux\.sh|sigsys-shim' "$f" 2>/dev/null; then rm -f "$f"; fi
  done
  if [ -n "${PREFIX:-}" ] && [ -f "$PREFIX/bin/opencode2" ] && [ ! -L "$PREFIX/bin/opencode2" ] && grep -Fq "$PREFIX/bin/opencode" "$PREFIX/bin/opencode2" 2>/dev/null; then rm -f "$PREFIX/bin/opencode2"; fi
  if [ "$legacy" = 1 ] && [ -f "$HOME/.opencode/libexec/opencode" ] && [ ! -L "$HOME/.opencode/libexec/opencode" ]; then
    rm -f "$HOME/.opencode/libexec/opencode"
    [ -L "$HOME/.opencode/version" ] || rm -f "$HOME/.opencode/version"
    rmdir "$HOME/.opencode/libexec" 2>/dev/null || true
  fi
  for f in "$HOME/.opencode/ocb.sh" "$HOME/.opencode/install-termux.sh"; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    if grep -Eiq 'ensure_glibc|elf_set_interp|GLIBC_LIB|PT_INTERP|sigsys-shim' "$f" 2>/dev/null; then rm -f "$f"; fi
  done
}
distro_install(){
  distro_legacy_cleanup
  local name=${DISTRO_NAME:-oci} dist=${DISTRO_DIST:-debian} profile=${DISTRO_PROFILE:-full} root out rc target
  distro_name_valid || { _distro_msg err "nombre de distro inválido: $name"; return 2; }
  case "$dist" in debian) ;; *) _distro_msg err "oci solo admite Debian (DISTRO_DIST=debian)"; return 2;; esac
  if ! distro_pd_available; then
    if [ "${TERMUX:-0}" = 1 ] && command -v pkg >/dev/null 2>&1; then
      pkg_install proot proot-distro || { _distro_msg err 'no se pudo instalar proot/proot-distro'; return 1; }
    fi
  fi
  distro_pd_available || { _distro_msg err 'proot-distro no está instalado (pkg install proot proot-distro)'; return 1; }
  root=$(distro_rootfs) || return 1
  if ! distro_installed; then
    if [ -d "$root/etc" ] && { [ -e "$root/etc/os-release" ] || [ -e "$root/etc/debian_version" ]; }; then
      _distro_msg err "el rootfs existente de '$name' no es Debian; cambia DISTRO_NAME o elimínalo explícitamente con proot-distro remove '$name'"
      return 1
    fi
    _distro_msg info "instalando Debian como '$name' (proot-distro; puede tardar y ocupar espacio)..."
    proot-distro install --name "$name" "$dist" || { _distro_msg err "proot-distro no pudo instalar $dist"; return 1; }
  fi
  distro_copy_guest || return 1
  target=${TARGET_VER:-${OCI_TARGET:-latest}}
  _distro_msg info 'preparando OpenCode, herramientas, WARP/Tor y proxies dentro de Debian...'
  out=$(distro_guest_call install-base "$profile" "$target" 2>&1); rc=$?
  printf '%s\n' "$out" | grep -E '^AVISO:' | while IFS= read -r line; do _distro_msg warn "$line"; done
  if [ "$rc" != 0 ]; then
    _distro_msg err "falló la preparación de Debian: $(printf '%s' "$out" | tail -n1)"
    printf '%s\n' "$out" >> "$STATE_DIR/distro.log"
    return 1
  fi
  distro_create_links || return 1
  distro_write_opencode_wrapper || return 1
  cfg_set SETUP_DONE 1 2>/dev/null || true
  SETUP_DONE=1
  _distro_msg ok "Debian '$name' lista; OpenCode, Tor/Privoxy, WARP, proxies y herramientas corren dentro de proot-distro"
}
distro_repair(){
  if ! distro_installed; then distro_install; return $?; fi
  distro_copy_guest || return 1
  local target=${TARGET_VER:-${OCI_TARGET:-latest}}
  distro_guest_call install-base "${DISTRO_PROFILE:-full}" "$target" || return 1
  distro_create_links
}
distro_update_opencode(){
  distro_installed || { _distro_msg err 'instala primero Debian: oci --install-distro'; return 1; }
  distro_copy_guest || return 1
  distro_guest_call update-opencode "${1:-${TARGET_VER:-latest}}" || return 1
  distro_create_links
}
distro_tools(){
  distro_installed || { _distro_msg err 'instala primero Debian: oci --install-distro'; return 1; }
  distro_copy_guest || return 1
  distro_guest_call install-tools || return 1
  distro_create_links
}
distro_reset(){
  local name=${DISTRO_NAME:-oci}
  distro_installed || { _distro_msg err "no existe la distro '$name'"; return 1; }
  distro_stop_service all
  proot-distro reset "$name" || return 1
  distro_install
}
distro_remove(){
  local name=${DISTRO_NAME:-oci}
  distro_installed || { _distro_msg err "no existe la distro '$name'"; return 1; }
  distro_stop_service all
  distro_remove_links
  proot-distro remove "$name" || return $?
  rm -f "$STATE_DIR/opencode-wrapper.sh" "$STATE_DIR/route.url" "$STATE_DIR/route.method" "$STATE_DIR/warp.engine"
  WRAP="$STATE_DIR/opencode-wrapper.sh"; REAL_BIN=$WRAP
}
distro_app_uninstall(){
  if distro_installed; then
    distro_stop_service all
    distro_guest_call egress-down WARP >/dev/null 2>&1 || true
    distro_guest_call uninstall-opencode >/dev/null 2>&1 || true
    distro_remove_links
    distro_legacy_cleanup
    rm -f "$(distro_rootfs)/opt/oci/libexec/guest.sh" "$(distro_rootfs)/opt/oci/.oci-managed" "$(distro_rootfs)/opt/oci/bin/opencode" "$(distro_rootfs)/opt/oci/bin/warp-plus" "$(distro_rootfs)/opt/oci/bin/usque"
  fi
  rm -f "$STATE_DIR/opencode-wrapper.sh" "$STATE_DIR/route.url" "$STATE_DIR/route.method" "$STATE_DIR/warp.engine"
  WRAP="$STATE_DIR/opencode-wrapper.sh"; REAL_BIN=$WRAP
}
distro_status(){
  local name=${DISTRO_NAME:-oci} root
  root=$(distro_rootfs 2>/dev/null || true)
  printf 'proot-distro: %s\n' "$(command -v proot-distro 2>/dev/null || echo ausente)"
  printf 'contenedor: %s (Debian)\n' "$name"
  if distro_installed; then
    printf 'rootfs: instalado (%s)\n' "$root"
    if [ -x "$root/opt/oci/libexec/guest.sh" ]; then distro_guest_call status 2>/dev/null || true
    else printf 'runtime oci: sin instalar (oci --repair)\n'; fi
    printf 'enlaces administrados presentes: %s\n' "$(distro_link_count)"
  else printf 'rootfs: no instalado (oci --install-distro)\n'; fi
}
distro_link_count(){
  local root manifest n=0 rel target current
  distro_installed || { printf 0; return 0; }
  root=$(distro_rootfs)
  manifest=$(_distro_link_manifest "$root")
  [ -r "$manifest" ] || { printf 0; return 0; }
  while IFS=$'\t' read -r rel target; do
    [ -n "$rel" ] && [ -n "$target" ] && [ -L "$root/$rel" ] || continue
    current=$(readlink "$root/$rel" 2>/dev/null || true)
    [ "$current" = "$target" ] && n=$((n+1))
  done < "$manifest"
  printf '%s' "$n"
}
distro_doctor(){
  local r=0 root
  if distro_pd_available; then printf '  ok      proot-distro\n'; else printf '  FALLA   proot-distro ausente (pkg install proot-distro)\n'; r=1; fi
  if distro_installed; then
    root=$(distro_rootfs)
    printf '  ok      Debian/proot rootfs: %s\n' "$root"
    [ -x "$root/opt/oci/libexec/guest.sh" ] && printf '  ok      runtime guest\n' || { printf '  aviso   falta runtime guest (oci --repair)\n'; r=1; }
    [ -x "$root/opt/oci/bin/opencode" ] && printf '  ok      OpenCode guest\n' || { printf '  FALLA   OpenCode no instalado (oci --repair)\n'; r=1; }
    [ -L "$root/usr/local/bin/opencode" ] && [ "$(readlink "$root/usr/local/bin/opencode" 2>/dev/null)" = /opt/oci/bin/opencode ] && printf '  ok      enlace OpenCode guest\n' || { printf '  aviso   enlace OpenCode ausente (oci --repair)\n'; r=1; }
    distro_guest_call doctor 2>/dev/null | sed 's/^/  guest   /' || true
  else printf '  aviso   Debian no instalada (oci --install-distro)\n'; r=1; fi
  return "$r"
}
distro_confirm(){
  local prompt=$1
  [ "${OPT_YES:-0}" = 1 ] && return 0
  [ -t 0 ] && confirm "$prompt"
}
distro_cli(){
  local sub=${1:-} arg force=${OPT_YES:-0}; shift || true
  local -a rest=()
  case "$sub" in
    reset|remove)
      for arg in "$@"; do
        case "$arg" in --yes|-y) force=1;; *) _distro_msg err "opción no válida para $sub: $arg"; return 2;; esac
      done ;;
    *) rest=("$@") ;;
  esac
  case "$sub" in
    install) distro_install ;;
    shell) distro_login "$HOME" /bin/bash -l ;;
    run)
      [ "${rest[0]:-}" = -- ] && rest=("${rest[@]:1}")
      [ ${#rest[@]} -gt 0 ] || { _distro_msg err 'uso: oci --distro run -- COMANDO [ARGUMENTOS...]'; return 2; }
      distro_run_cmd "${rest[@]}" ;;
    opencode) distro_run_opencode "${rest[@]}" ;;
    tools) distro_tools ;;
    status) distro_status ;;
    reset)
      OPT_YES=$force; distro_confirm "¿Reiniciar Debian '$DISTRO_NAME'? Se borrarán sus paquetes y archivos" || { _distro_msg info cancelado; return 0; }
      distro_reset ;;
    remove)
      OPT_YES=$force; distro_confirm "¿Eliminar Debian '$DISTRO_NAME' y todo su contenido?" || { _distro_msg info cancelado; return 0; }
      distro_remove ;;
    ''|-h|--help|help)
      printf 'Uso: oci --distro install|shell|run CMD|opencode ARGS|tools|status|reset|remove\n'
      printf '  reset/remove necesitan confirmación; usa --yes para automatizar.\n' ;;
    *) _distro_msg err "subcomando de distro desconocido: $sub"; return 2 ;;
  esac
}
distro_menu(){
  while :; do
    reset_items
    item 'Instalar / reparar Debian' '' 'OpenCode, WARP/Tor/proxies y herramientas en proot-distro.'
    item 'Abrir shell Debian' '' 'Shell interactiva dentro del rootfs.'
    item 'Ejecutar comando' '' 'Comando dentro de Debian.'
    item 'Instalar herramientas completas' '' 'Compiladores, Node, utilidades y motores WARP.'
    item 'Estado' '' 'Rootfs, runtime y enlaces administrados.'
    item 'Reiniciar Debian' '' 'Destructivo: borra todos los archivos dentro de la distro.'
    item 'Eliminar Debian' '' 'Destructivo: borra el rootfs completo.'
    item 'Volver' '' ''
    SEL=0; menu 'Distribución Linux (proot-distro)'
    case $MRES in
      0) distro_repair && say ok 'Debian lista' || say err 'falló la instalación/reparación'; pause ;;
      1) distro_login "$HOME" /bin/bash -l ;;
      2) local cmd; ask 'Comando' 'uname -a' && distro_run_cmd bash -lc "$ANSWER" ;;
      3) distro_tools && say ok 'herramientas instaladas' || say err 'no se pudieron instalar las herramientas'; pause ;;
      4) distro_status; pause ;;
      5) distro_confirm "¿Reiniciar Debian '$DISTRO_NAME'?" && distro_reset; pause ;;
      6) distro_confirm "¿Eliminar Debian '$DISTRO_NAME' y todo su contenido?" && distro_remove; pause ;;
      *) return 0 ;;
    esac
  done
}
