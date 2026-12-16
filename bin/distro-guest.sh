#!/usr/bin/env bash
# Runtime and installer executed only inside the Debian proot-distro guest.
set -u
OCI_GUEST_ROOT="${OCI_GUEST_ROOT:-/}"
OCI_ROOT="${OCI_ROOT:-$OCI_GUEST_ROOT/opt/oci}"
OCI_STATE="${OCI_STATE:-$OCI_ROOT/state}"
OCI_BIN="$OCI_ROOT/bin"
GUEST_LOG="$OCI_STATE/guest.log"

_guest_path(){
  case "$1" in
    /*) printf '%s%s' "${OCI_GUEST_ROOT%/}" "$1" ;;
    *) printf '%s/%s' "${OCI_GUEST_ROOT%/}" "$1" ;;
  esac
}
_guest_msg(){ printf '%s\n' "$*" >&2; }
_guest_init(){ mkdir -p "$OCI_STATE" "$OCI_BIN"; }
_guest_apt(){
  command -v apt-get >/dev/null 2>&1 || { _guest_msg 'apt-get no está disponible dentro de Debian'; return 1; }
  DEBIAN_FRONTEND=noninteractive apt-get update -y >>"$GUEST_LOG" 2>&1 || return 1
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$@" >>"$GUEST_LOG" 2>&1
}
_guest_node_major(){
  local ver
  ver=$(node --version 2>/dev/null | sed 's/^v//;s/\..*//')
  [[ $ver =~ ^[0-9]+$ ]] && printf '%s' "$ver"
}
_guest_install_node(){
  local major arch
  if command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1; then
    major=$(_guest_node_major)
    [ "${major:-0}" -ge 20 ] && return 0
  fi
  _guest_apt ca-certificates curl gnupg >/dev/null 2>&1 || true
  mkdir -p /etc/apt/keyrings || return 1
  if command -v gpg >/dev/null 2>&1 && curl -fsSL --retry 2 https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key 2>>"$GUEST_LOG" | gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg 2>>"$GUEST_LOG"; then
    arch=$(dpkg --print-architecture 2>/dev/null || echo arm64)
    printf 'deb [arch=%s signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main\n' "$arch" > /etc/apt/sources.list.d/nodesource.list
    DEBIAN_FRONTEND=noninteractive apt-get update -y >>"$GUEST_LOG" 2>&1 || true
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends nodejs >>"$GUEST_LOG" 2>&1 || true
  fi
  if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1 || [ "${_guest_node_major:-$(_guest_node_major)}" = 0 ]; then
    _guest_msg 'Node.js/npm no quedaron instalados (se requiere Node 20 o posterior)'
    return 1
  fi
  major=$(_guest_node_major)
  [ "${major:-0}" -ge 20 ] || { _guest_msg "Node.js $major es demasiado antiguo (se requiere 20+)"; return 1; }
}
_guest_install_opencode(){
  local target=${1:-latest} package=opencode-ai
  _guest_install_node || return 1
  case "$target" in latest|'') ;; *[!A-Za-z0-9._+-]*) _guest_msg 'versión OpenCode inválida'; return 2;; *) package="opencode-ai@$target";; esac
  mkdir -p "$OCI_BIN" "$OCI_ROOT/lib" || return 1
  npm install --global --prefix "$OCI_ROOT" --no-audit --no-fund "$package" >>"$GUEST_LOG" 2>&1 || {
    _guest_msg "npm no pudo instalar $package (detalle: $GUEST_LOG)"; return 1;
  }
  [ -x "$OCI_BIN/opencode" ] || { _guest_msg 'npm no creó /opt/oci/bin/opencode'; return 1; }
  "$OCI_BIN/opencode" --version >/dev/null 2>&1 || { _guest_msg 'OpenCode guest no pudo iniciar'; return 1; }
}
_guest_install_base(){
  local profile=${1:-full} target=${2:-latest}
  _guest_init
  _guest_apt ca-certificates curl wget git jq python3 python3-venv unzip xz-utils tar gzip procps netcat-openbsd tor privoxy || {
    _guest_msg "no se pudieron instalar paquetes Debian (detalle: $GUEST_LOG)"; return 1;
  }
  _guest_install_opencode "$target" || return 1
  if [ "$profile" = full ]; then
    _guest_apt build-essential cmake pkg-config ripgrep fd-find bat fzf tmux htop sqlite3 openssl >/dev/null 2>&1 || _guest_msg 'AVISO: algunas herramientas de desarrollo no se instalaron'
  fi
  if ! _guest_install_warp; then _guest_msg 'AVISO: WARP no disponible; Tor y proxies siguen disponibles'; fi
  : > "$OCI_ROOT/.oci-managed"
}
_guest_install_tools(){
  _guest_init
  _guest_apt ca-certificates curl wget git jq python3 python3-venv unzip xz-utils tar gzip procps netcat-openbsd tor privoxy build-essential cmake pkg-config ripgrep fd-find bat fzf tmux htop sqlite3 openssl || return 1
  _guest_install_node
}
_guest_repo_asset(){
  local repo=$1 pattern=$2 api
  api="https://api.github.com/repos/$repo/releases/latest"
  curl -fsSL --retry 2 --connect-timeout 15 "$api" 2>>"$GUEST_LOG" | python3 -c 'import json,re,sys
try: data=json.load(sys.stdin)
except Exception: raise SystemExit(1)
pat=re.compile(sys.argv[1],re.I)
for asset in data.get("assets",[]):
 name=asset.get("name","")
 if pat.search(name):
  print(asset.get("browser_download_url", "")); break
' "$pattern"
}
_guest_install_release_bin(){
  local repo=$1 pattern=$2 binary=$3 url zip entry tmp
  url=$(_guest_repo_asset "$repo" "$pattern") || url=
  [ -n "$url" ] || { _guest_msg "no se encontró el asset $binary en $repo"; return 1; }
  tmp="$OCI_STATE/.download.$$"
  mkdir -p "$tmp" || return 1
  zip="$tmp/release.zip"
  if ! curl -fL --retry 2 --connect-timeout 15 --max-time 300 "$url" -o "$zip" >>"$GUEST_LOG" 2>&1; then
    _guest_msg "descarga fallida: $url"; rm -rf "$tmp"; return 1
  fi
  entry=$(unzip -Z1 "$zip" 2>/dev/null | grep -E "(^|/)${binary}$" | head -n1)
  if [ -z "$entry" ]; then
    entry=$(unzip -Z1 "$zip" 2>/dev/null | grep -E "(^|/)${binary}([._-]|$)" | head -n1)
  fi
  [ -n "$entry" ] || { _guest_msg "zip sin el binario $binary"; rm -rf "$tmp"; return 1; }
  unzip -p "$zip" "$entry" > "$OCI_BIN/$binary.tmp" 2>>"$GUEST_LOG" || { rm -rf "$tmp"; rm -f "$OCI_BIN/$binary.tmp"; return 1; }
  chmod 755 "$OCI_BIN/$binary.tmp" && mv -f "$OCI_BIN/$binary.tmp" "$OCI_BIN/$binary"
  rm -rf "$tmp"
}
_guest_install_warp_cli(){
  local codename arch key=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg source=/etc/apt/sources.list.d/cloudflare-client.list
  command -v warp-cli >/dev/null 2>&1 && command -v warp-svc >/dev/null 2>&1 && return 0
  if [ -f "$source" ] && grep -qF 'pkg.cloudflareclient.com' "$source"; then rm -f "$source"; fi
  . /etc/os-release
  codename=${VERSION_CODENAME:-bookworm}
  arch=$(dpkg --print-architecture 2>/dev/null || echo arm64)
  case "$arch" in amd64|arm64) ;; *) return 1;; esac
  mkdir -p /usr/share/keyrings || return 1
  curl -fsSL --retry 2 https://pkg.cloudflareclient.com/pubkey.gpg -o "$key" >>"$GUEST_LOG" 2>&1 || return 1
  printf 'deb [arch=%s signed-by=%s] https://pkg.cloudflareclient.com/ %s main\n' "$arch" "$key" "$codename" > "$source"
  if ! DEBIAN_FRONTEND=noninteractive apt-get update -y >>"$GUEST_LOG" 2>&1 || ! DEBIAN_FRONTEND=noninteractive apt-get install -y cloudflare-warp >>"$GUEST_LOG" 2>&1; then
    rm -f "$source" "$key"
    return 1
  fi
  command -v warp-cli >/dev/null 2>&1 && command -v warp-svc >/dev/null 2>&1
}
_guest_usque_asset_pattern(){
  local kind=${1:-arm64|aarch64}
  printf 'usque.*(linux.*(%s)|(%s).*linux).*\\.zip' "$kind" "$kind"
}
_guest_install_warp(){
  local arch kind pattern r=1 mode=${WARP_ENGINE:-${WARP_MODE:-auto}}
  _guest_init
  case "$mode" in
    warp-cli) _guest_install_warp_cli; return $? ;;
    warp-plus|usque) ;;
    *)
      _guest_install_warp_cli && r=0
      mode=auto
      ;;
  esac
  case "$(dpkg --print-architecture 2>/dev/null || uname -m)" in
    arm64|aarch64) arch='linux[-_](arm64|aarch64)'; kind='arm64|aarch64' ;;
    amd64|x86_64) arch='linux[-_](amd64|x86_64)'; kind='amd64|x86_64' ;;
    *) arch='linux'; kind='arm64|aarch64|amd64|x86_64' ;;
  esac
  if [ "$mode" = warp-plus ] || [ "$mode" = auto ]; then
    if _guest_install_release_bin bepass-org/warp-plus "warp-plus.*${arch}.*\\.zip" warp-plus; then r=0; fi
    [ "$mode" = warp-plus ] && { [ "$r" = 0 ] || _guest_msg 'no se pudo instalar el motor warp-plus'; return "$r"; }
  fi
  if [ "$mode" = usque ] || [ "$mode" = auto ]; then
    pattern=$(_guest_usque_asset_pattern "$kind")
    if _guest_install_release_bin Diniboy1123/usque "$pattern" usque; then r=0; fi
    [ "$mode" = usque ] && { [ "$r" = 0 ] || _guest_msg 'no se pudo instalar el motor usque'; return "$r"; }
  fi
  [ "$r" = 0 ] || _guest_msg 'WARP no disponible: el repo apt y los motores de respaldo fallaron'
  return "$r"
}
_guest_has_tool(){
  case "${1^^}" in
    WARP) { command -v warp-cli >/dev/null 2>&1 && command -v warp-svc >/dev/null 2>&1; } || [ -x "$OCI_BIN/warp-plus" ] || [ -x "$OCI_BIN/usque" ] ;;
    WARP-PLUS) [ -x "$OCI_BIN/warp-plus" ] || command -v warp-plus >/dev/null 2>&1 ;;
    USQUE) [ -x "$OCI_BIN/usque" ] || command -v usque >/dev/null 2>&1 ;;
    TOR) command -v tor >/dev/null 2>&1 && command -v privoxy >/dev/null 2>&1 ;;
    OPENCODE) [ -x "$OCI_BIN/opencode" ] ;;
    *) command -v "$1" >/dev/null 2>&1 ;;
  esac
}
_guest_port_open(){
  python3 - "$1" <<'PY'
import socket,sys
s=socket.socket(); s.settimeout(.25)
try: s.connect(('127.0.0.1',int(sys.argv[1])))
except OSError: raise SystemExit(1)
finally: s.close()
PY
}
_guest_wait_port(){
  local port=$1 wanted=$2 seconds=${3:-10} i
  for ((i=0;i<seconds;i++)); do
    if _guest_port_open "$port"; then [ "$wanted" = up ] && return 0; else [ "$wanted" = down ] && return 0; fi
    sleep 1
  done
  return 1
}
_guest_stop_pid(){
  local pidfile=$1 match=$2 pid cmd
  [ -r "$pidfile" ] || return 0
  read -r pid < "$pidfile" || true
  if [[ ${pid:-} =~ ^[0-9]+$ ]] && [ "$pid" -gt 1 ] && [ -r "/proc/$pid/cmdline" ]; then
    cmd=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
    if [[ $cmd == *"$match"* ]]; then kill "$pid" 2>/dev/null || true; fi
  fi
  rm -f "$pidfile"
}
_guest_proxy_clear(){ unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy; export NO_PROXY='localhost,127.0.0.1,::1' no_proxy='localhost,127.0.0.1,::1'; }
_guest_trace(){
  local proxy=${1:-} args=()
  [ -n "$proxy" ] && args=(-x "$proxy")
  _guest_proxy_clear
  curl -fsS -m 20 "${args[@]}" https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null
}
_guest_gateway_ok(){
  local proxy=${1:-} code args=()
  [ -n "$proxy" ] && args=(-x "$proxy")
  _guest_proxy_clear
  code=$(curl -s -o /dev/null -m 15 -w '%{http_code}' "${args[@]}" https://opencode.ai/ 2>/dev/null)
  case "$code" in 2*|3*|401|403|404) return 0;; *) return 1;; esac
}
_guest_run_bg(){
  local logfile=$1 pidfile=$2; shift 2
  mkdir -p "${logfile%/*}" || return 1
  nohup "$@" >>"$logfile" 2>&1 </dev/null &
  printf '%s\n' "$!" > "$pidfile"
  disown 2>/dev/null || true
}
_guest_privoxy_start(){
  local socks=$1 http=$2 tag=$3 cfg="$OCI_STATE/privoxy-$tag.conf" pid="$OCI_STATE/privoxy-$tag.pid"
  printf 'listen-address 127.0.0.1:%s\nforward-socks5t / 127.0.0.1:%s .\n' "$http" "$socks" > "$cfg"
  if ! _guest_port_open "$http"; then
    _guest_run_bg "$OCI_STATE/privoxy-$tag.log" "$pid" privoxy --no-daemon "$cfg" || return 1
    _guest_wait_port "$http" up 10 || return 1
  fi
}
_guest_tor_stop(){
  _guest_stop_pid "$OCI_STATE/tor.pid" "DataDirectory $OCI_STATE/tor"
  _guest_stop_pid "$OCI_STATE/privoxy-tor.pid" "privoxy-tor.conf"
}
_guest_warp_stop(){
  local engine
  engine=$(cat "$OCI_STATE/warp.engine" 2>/dev/null || true)
  case "$engine" in
    warp-cli)
      warp-cli disconnect >/dev/null 2>&1 || true
      _guest_stop_pid "$OCI_STATE/warp-svc.pid" warp-svc
      ;;
    warp-plus) _guest_stop_pid "$OCI_STATE/warp.pid" warp-plus ;;
    usque) _guest_stop_pid "$OCI_STATE/warp.pid" usque ;;
    *)
      _guest_stop_pid "$OCI_STATE/warp.pid" warp-plus
      _guest_stop_pid "$OCI_STATE/warp.pid" usque
      _guest_stop_pid "$OCI_STATE/warp-svc.pid" warp-svc
      ;;
  esac
  _guest_stop_pid "$OCI_STATE/privoxy-warp.pid" privoxy-warp.conf
  rm -f "$OCI_STATE/warp.engine"
}
_guest_tor_start(){
  local socks=${TOR_SOCKS_PORT:-9050} http=${TOR_HTTP_PORT:-8118} pid="$OCI_STATE/tor.pid" i
  command -v tor >/dev/null 2>&1 && command -v privoxy >/dev/null 2>&1 || { _guest_msg 'faltan tor/privoxy en Debian'; return 1; }
  mkdir -p "$OCI_STATE/tor" || return 1
  if ! _guest_port_open "$socks"; then
    _guest_run_bg "$OCI_STATE/tor.log" "$pid" tor --SocksPort "127.0.0.1:$socks" --DataDirectory "$OCI_STATE/tor" --Log "notice file $OCI_STATE/tor.log" || return 1
    for ((i=0;i<${TOR_BOOTSTRAP_WAIT:-120};i++)); do
      grep -q 'Bootstrapped 100%' "$OCI_STATE/tor.log" 2>/dev/null && break
      kill -0 "$(cat "$pid" 2>/dev/null)" 2>/dev/null || { _guest_msg 'tor se cerró'; return 1; }
      sleep 1
    done
    grep -q 'Bootstrapped 100%' "$OCI_STATE/tor.log" 2>/dev/null || { _guest_msg 'tor no completó bootstrap'; return 1; }
  fi
  _guest_privoxy_start "$socks" "$http" tor || { _guest_msg 'privoxy no disponible para Tor'; return 1; }
  local proxy="http://127.0.0.1:$http"
  _guest_trace "$proxy" | grep -q '^ip=' || { _guest_msg 'Tor no responde al trace'; return 1; }
  printf '%s\n' "$proxy"
}
_guest_warp_cli_start(){
  local socks=${WARP_SOCKS_PORT:-${WARP_PORT:-8086}} http=${WARP_HTTP_PORT:-8119}
  local pid="$OCI_STATE/warp-svc.pid" i engine
  command -v warp-cli >/dev/null 2>&1 && command -v warp-svc >/dev/null 2>&1 || return 1
  engine=$(cat "$OCI_STATE/warp.engine" 2>/dev/null || true)
  [ -z "$engine" ] || [ "$engine" = warp-cli ] || _guest_warp_stop
  if ! _guest_port_open "$socks"; then
    if ! kill -0 "$(cat "$pid" 2>/dev/null || echo 0)" 2>/dev/null; then
      _guest_run_bg "$OCI_STATE/warp-svc.log" "$pid" warp-svc --accept-tos || return 1
      sleep 2
    fi
    warp-cli --accept-tos registration show >/dev/null 2>&1 || warp-cli --accept-tos registration new >>"$GUEST_LOG" 2>&1 || return 1
    warp-cli --accept-tos mode proxy >/dev/null 2>&1 || true
    warp-cli --accept-tos proxy port "$socks" >/dev/null 2>&1 || true
    warp-cli --accept-tos connect >>"$GUEST_LOG" 2>&1 || return 1
    for ((i=0;i<15;i++)); do _guest_port_open "$socks" && break; sleep 1; done
  fi
  _guest_port_open "$socks" || return 1
  printf 'warp-cli\n' > "$OCI_STATE/warp.engine"
  _guest_privoxy_start "$socks" "$http" warp || { _guest_warp_stop; return 1; }
  printf 'http://127.0.0.1:%s\n' "$http"
}
_guest_warp_extra_args(){
  GUEST_WEXTRA=()
  local tok i n; local -a words=()
  [ -n "${WARP_EXTRA:-}" ] || return 0
  read -r -a words <<< "$WARP_EXTRA"
  n=${#words[@]}
  for ((i=0;i<n;i++)); do
    tok=${words[i]}
    case "$tok" in
      --scan|--gool|--cfon) GUEST_WEXTRA+=("$tok");;
      --country)
        if [ -n "${words[i+1]:-}" ] && [[ ${words[i+1]} =~ ^[A-Za-z]{2}$ ]]; then
          GUEST_WEXTRA+=(--country "${words[i+1]^^}")
          i=$((i+1))
        fi ;;
    esac
  done
}
_guest_warp_plus_start(){
  local socks=${WARP_SOCKS_PORT:-${WARP_PORT:-8086}} http=${WARP_HTTP_PORT:-8119} pid="$OCI_STATE/warp.pid" i
  [ -x "$OCI_BIN/warp-plus" ] || command -v warp-plus >/dev/null 2>&1 || return 1
  local bin="$OCI_BIN/warp-plus"; [ -x "$bin" ] || bin=$(command -v warp-plus)
  _guest_warp_stop
  _guest_warp_extra_args
  _guest_run_bg "$OCI_STATE/warp.log" "$pid" "$bin" -b "127.0.0.1:$socks" -4 "${GUEST_WEXTRA[@]}" || return 1
  for ((i=0;i<${WARP_WAIT:-20};i++)); do _guest_port_open "$socks" && break; kill -0 "$(cat "$pid" 2>/dev/null)" 2>/dev/null || break; sleep 1; done
  _guest_port_open "$socks" || { _guest_msg 'warp-plus no abrió el puerto SOCKS'; return 1; }
  _guest_privoxy_start "$socks" "$http" warp || return 1
  printf 'warp-plus\n' > "$OCI_STATE/warp.engine"
  printf 'http://127.0.0.1:%s\n' "$http"
}
_guest_usque_start(){
  local http=${WARP_HTTP_PORT:-8119} pid="$OCI_STATE/warp.pid" i cfg="$OCI_STATE/usque.json"
  [ -x "$OCI_BIN/usque" ] || command -v usque >/dev/null 2>&1 || return 1
  local bin="$OCI_BIN/usque"; [ -x "$bin" ] || bin=$(command -v usque)
  _guest_warp_stop
  if [ ! -s "$cfg" ]; then
    (cd "$OCI_STATE" && timeout 90 "$bin" -c "$cfg" register) >>"$OCI_STATE/usque.log" 2>&1 || return 1
    [ -s "$cfg" ] || return 1
  fi
  local mode=${USQUE_MODE:-http-proxy} args=()
  case "$mode" in http-proxy|l4-http-proxy) ;; *) mode=http-proxy;; esac
  # usque only exposes --http2 on http-proxy; l4-http-proxy is HTTP over QUIC.
  [ "$mode" = http-proxy ] && [ "${USQUE_HTTP2:-1}" = 1 ] && args=(--http2)
  _guest_run_bg "$OCI_STATE/usque.log" "$pid" "$bin" -c "$cfg" "$mode" -b 127.0.0.1 -p "$http" "${args[@]}" || return 1
  for ((i=0;i<${WARP_WAIT:-20};i++)); do _guest_port_open "$http" && break; kill -0 "$(cat "$pid" 2>/dev/null)" 2>/dev/null || break; sleep 1; done
  _guest_port_open "$http" || { _guest_msg 'usque no abrió el puerto HTTP'; return 1; }
  printf 'usque\n' > "$OCI_STATE/warp.engine"
  printf 'http://127.0.0.1:%s\n' "$http"
}
_guest_warp_try(){
  local out rc
  if [ "${OCI_SERVICE_DETACHED:-0}" = 1 ]; then out=$("$@"); rc=$?
  else out=$("$@" 2>/dev/null); rc=$?; fi
  [ "$rc" = 0 ] || return "$rc"
  printf '%s\n' "$out"
}
_guest_warp_start(){
  local mode=${WARP_ENGINE:-${WARP_MODE:-auto}} out
  case "$mode" in
    warp-cli) out=$(_guest_warp_cli_start) && { printf '%s\n' "$out"; return 0; } ;;
    warp-plus) out=$(_guest_warp_plus_start) && { printf '%s\n' "$out"; return 0; } ;;
    usque) out=$(_guest_usque_start) && { printf '%s\n' "$out"; return 0; } ;;
    *)
      out=$(_guest_warp_try _guest_warp_cli_start) && { printf '%s\n' "$out"; return 0; }
      out=$(_guest_warp_try _guest_warp_plus_start) && { printf '%s\n' "$out"; return 0; }
      out=$(_guest_warp_try _guest_usque_start) && { printf '%s\n' "$out"; return 0; }
      ;;
  esac
  _guest_msg 'ningún motor WARP pudo iniciar'; return 1
}
_guest_proxy_pick(){
  local url=${PROXY_LIST_URL:-} raw p list tries=0 max=${PROXY_TRY_MAX:-25} timeout_s=${PROXY_PROBE_TIMEOUT:-8} code
  [ -n "$url" ] || { _guest_msg 'sin fuente de proxies'; return 1; }
  _guest_proxy_clear
  if [ -f "$url" ]; then raw=$(head -c 1048576 "$url" 2>/dev/null); else raw=$(curl -fsS -m 25 --max-filesize 1048576 "$url" 2>/dev/null | head -c 1048576); fi
  [ -n "$raw" ] || { _guest_msg 'sin lista de proxies'; return 1; }
  if [ "${PROXY_LIST_MIN_BYTES:-20}" -gt 0 ] && [ "$(printf '%s' "$raw" | wc -c)" -lt "$PROXY_LIST_MIN_BYTES" ]; then _guest_msg 'lista de proxies demasiado corta'; return 1; fi
  list=$(printf '%s' "$raw" | grep -oE '[0-9]{1,3}(\.[0-9]{1,3}){3}:[0-9]{2,5}' | sort -u | shuf | head -n 200)
  [ -n "$list" ] || { _guest_msg 'lista de proxies sin ip:puerto'; return 1; }
  while IFS= read -r p; do
    tries=$((tries+1)); [ "$tries" -le "$max" ] || break
    curl -fsS -m "$timeout_s" -x "http://$p" https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null | grep -q '^ip=' || continue
    if [ "${PROXY_API_CHECK:-0}" = 1 ] && [ -n "${PROXY_API_CHECK_URL:-}" ]; then
      code=$(curl -s -o /dev/null -w '%{http_code}' -m "$timeout_s" -x "http://$p" "$PROXY_API_CHECK_URL" 2>/dev/null)
      case "$code" in 2*|3*|401|403|404) ;; *) continue;; esac
    fi
    printf 'http://%s\n' "$p"
    return 0
  done <<< "$list"
  _guest_msg "ningún proxy respondió ($tries probados)"
  return 1
}
_guest_egress_up(){
  local method=${1^^} proxy
  case "$method" in
    WARP)
      proxy=$(_guest_warp_start) || return 1
      _guest_trace "$proxy" | grep -Eq '^warp=(on|plus)' || { _guest_warp_stop; _guest_msg 'la ruta no sale por WARP'; return 1; }
      _guest_gateway_ok "$proxy" || { _guest_warp_stop; _guest_msg 'gateway OpenCode no responde por WARP'; return 1; }
      printf '%s\n' "$proxy" ;;
    TOR)
      proxy=$(_guest_tor_start) || return 1
      _guest_gateway_ok "$proxy" || { _guest_tor_stop; _guest_msg 'gateway OpenCode no responde por Tor'; return 1; }
      printf '%s\n' "$proxy" ;;
    PROXY)
      proxy=$(_guest_proxy_pick) || return 1
      _guest_trace "$proxy" | grep -q '^ip=' || { _guest_msg 'el proxy no responde al trace'; return 1; }
      _guest_gateway_ok "$proxy" || { _guest_msg 'gateway OpenCode no responde por el proxy'; return 1; }
      printf '%s\n' "$proxy" ;;
    NONE) printf '\n' ;;
    *) _guest_msg "ruta desconocida: $method"; return 2 ;;
  esac
}
_guest_egress_check(){
  local method=${1^^} engine proxy port
  case "$method" in
    WARP)
      engine=$(cat "$OCI_STATE/warp.engine" 2>/dev/null || true)
      case "$engine" in
        warp-cli|warp-plus|usque) port=${WARP_HTTP_PORT:-8119} ;;
        *) _guest_msg 'no hay un motor WARP guest activo'; return 1 ;;
      esac
      proxy="http://127.0.0.1:$port"
      _guest_port_open "$port" || { _guest_msg 'el proxy WARP guest aún no está listo'; return 1; }
      _guest_trace "$proxy" | grep -Eq '^warp=(on|plus)' || { _guest_msg 'la ruta guest no confirma WARP'; return 1; }
      ;;
    TOR)
      port=${TOR_HTTP_PORT:-8118}
      proxy="http://127.0.0.1:$port"
      _guest_port_open "$port" || { _guest_msg 'el proxy Tor guest aún no está listo'; return 1; }
      _guest_trace "$proxy" | grep -q '^ip=' || { _guest_msg 'Tor guest no responde al trace'; return 1; }
      ;;
    *) _guest_msg "no se puede comprobar un servicio guest para $method"; return 2 ;;
  esac
  _guest_gateway_ok "$proxy" || { _guest_msg "gateway OpenCode no responde por $method"; return 1; }
  printf '%s\n' "$proxy"
}
_guest_egress_log(){
  local method=${1^^} file
  case "$method" in WARP|TOR) ;; *) return 2;; esac
  file="$OCI_STATE/egress-${method,,}.log"
  [ -r "$file" ] && tail -n 30 "$file"
}
_guest_egress_down(){
  local method=${1:-all}
  case "${method^^}" in
    WARP) _guest_warp_stop ;;
    TOR) _guest_tor_stop ;;
    ALL)
      _guest_warp_stop; _guest_tor_stop
      ;;
    *) : ;;
  esac
}
_guest_egress_rotate(){
  local method=${1^^}
  case "$method" in
    WARP)
      local engine; engine=$(cat "$OCI_STATE/warp.engine" 2>/dev/null || true)
      _guest_warp_stop
      case "$engine" in usque) rm -f "$OCI_STATE/usque.json";; warp-cli) warp-cli --accept-tos registration delete >/dev/null 2>&1 || true;; esac
      rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/warp-plus" "$HOME/.cache/warp-plus"
      _guest_egress_up WARP ;;
    TOR) _guest_tor_stop; _guest_egress_up TOR ;;
    PROXY) _guest_proxy_pick ;;
    *) return 1 ;;
  esac
}
_guest_status(){
  printf 'OpenCode: %s\n' "$([ -x "$OCI_BIN/opencode" ] && "$OCI_BIN/opencode" --version 2>/dev/null | head -n1 || echo ausente)"
  if command -v warp-cli >/dev/null 2>&1 && command -v warp-svc >/dev/null 2>&1; then printf 'WARP: warp-cli/warp-svc\n'
  elif [ -x "$OCI_BIN/warp-plus" ]; then printf 'WARP: warp-plus\n'
  elif [ -x "$OCI_BIN/usque" ]; then printf 'WARP: usque\n'
  else printf 'WARP: ausente\n'; fi
  printf 'Tor: %s\n' "$(command -v tor >/dev/null 2>&1 && echo disponible || echo ausente)"
  printf 'Privoxy: %s\n' "$(command -v privoxy >/dev/null 2>&1 && echo disponible || echo ausente)"
}
_guest_doctor(){
  local rc=0
  command -v node >/dev/null 2>&1 && printf 'Node: %s\n' "$(node --version)" || { printf 'Node: ausente\n'; rc=1; }
  [ -x "$OCI_BIN/opencode" ] && printf 'OpenCode: %s\n' "$($OCI_BIN/opencode --version 2>/dev/null | head -n1)" || { printf 'OpenCode: ausente\n'; rc=1; }
  _guest_has_tool WARP && printf 'WARP: instalado\n' || printf 'WARP: no instalado (opcional)\n'
  command -v tor >/dev/null 2>&1 && printf 'Tor: instalado\n' || printf 'Tor: ausente\n'
  command -v privoxy >/dev/null 2>&1 && printf 'Privoxy: instalado\n' || printf 'Privoxy: ausente\n'
  return "$rc"
}
_guest_exec(){
  local cmd=$1; shift
  [ -n "$cmd" ] || return 2
  if [ "$cmd" = opencode ]; then
    [ -x "$OCI_BIN/opencode" ] || { _guest_msg 'OpenCode no instalado; ejecuta oci --install-distro'; return 127; }
    exec "$OCI_BIN/opencode" "$@"
  fi
  command -v "$cmd" >/dev/null 2>&1 || { _guest_msg "comando no disponible en Debian: $cmd"; return 127; }
  exec "$cmd" "$@"
}

_guest_uninstall_opencode(){
  if command -v npm >/dev/null 2>&1; then npm uninstall --global --prefix "$OCI_ROOT" opencode-ai >>"$GUEST_LOG" 2>&1 || true; fi
  rm -f "$OCI_BIN/opencode"
  rm -rf "$OCI_ROOT/lib/node_modules/opencode-ai" "$OCI_ROOT/lib/node_modules/@opencode"
}

_guest_main(){
  local action=${1:-help} rc=0 log_method log_file
  shift || true
  _guest_init
  if [ "${OCI_SERVICE_DETACHED:-0}" = 1 ]; then
    case "$action" in
      egress-up|egress-rotate|service-start)
        log_method=${1:-unknown}
        case "${log_method^^}" in WARP|TOR) log_method=${log_method,,};; *) log_method=unknown;; esac
        log_file="$OCI_STATE/egress-$log_method.log"
        printf '\n[%s] start action=%s method=%s pid=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$action" "${1:-unknown}" "$$" >> "$log_file"
        OCI_SERVICE_LOG_PATH=$log_file
        exec >> "$log_file" 2>&1
        ;;
    esac
  fi
  case "$action" in
    install-base) _guest_install_base "${1:-full}" "${2:-latest}" ;;
    install-tools) _guest_install_tools ;;
    install-opencode) _guest_install_opencode "${1:-latest}" ;;
    update-opencode) _guest_install_opencode "${1:-latest}" ;;
    uninstall-opencode) _guest_uninstall_opencode ;;
    install-warp) _guest_install_warp ;;
    install-usque)
      local arch kind pattern
      case "$(dpkg --print-architecture 2>/dev/null || uname -m)" in
        arm64|aarch64) kind='arm64|aarch64' ;;
        amd64|x86_64) kind='amd64|x86_64' ;;
        *) kind='arm64|aarch64|amd64|x86_64' ;;
      esac
      pattern=$(_guest_usque_asset_pattern "$kind")
      _guest_install_release_bin Diniboy1123/usque "$pattern" usque ;;
    has-tool) _guest_has_tool "${1:-}" ;;
    status) _guest_status ;;
    doctor) _guest_doctor ;;
    opencode) _guest_exec opencode "$@" ;;
    exec) _guest_exec "$@" ;;
    trace) _guest_trace "${1:-}" ;;
    gateway-ok) _guest_gateway_ok "${1:-}" ;;
    proxy-pick) _guest_proxy_pick ;;
    egress-up) _guest_egress_up "${1:-}" ;;
    egress-check) _guest_egress_check "${1:-}" ;;
    egress-log) _guest_egress_log "${1:-}" ;;
    egress-rotate) _guest_egress_rotate "${1:-}" ;;
    egress-down) _guest_egress_down "${1:-all}" ;;
    service-start)
      case "${1:-}" in
        TOR) _guest_tor_start >/dev/null ;;
        WARP) _guest_warp_start >/dev/null ;;
        *) _guest_msg 'servicio desconocido'; return 2 ;;
      esac ;;
    service-stop)
      case "${1:-all}" in TOR) _guest_tor_stop;; WARP) _guest_warp_stop;; all|ALL) _guest_egress_down all;; *) return 2;; esac ;;
    ''|help|-h|--help) printf 'Acciones guest: install-base, install-tools, update-opencode, install-warp, status, doctor, egress-up|rotate|down, proxy-pick, exec\n' ;;
    *) _guest_msg "acción guest desconocida: $action"; return 2 ;;
  esac || rc=$?
  if [ -n "${OCI_SERVICE_LOG_PATH:-}" ]; then
    printf '[%s] finish action=%s rc=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$action" "$rc" >> "$OCI_SERVICE_LOG_PATH"
  fi
  return "$rc"
}
if [ "${OCI_GUEST_NO_MAIN:-0}" != 1 ]; then _guest_main "$@"; fi
