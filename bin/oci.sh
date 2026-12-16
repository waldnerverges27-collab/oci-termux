#!/usr/bin/env bash
# oci - OpenCode Infinite para Termux, nativo. MIT.
# Motor: gitlab.com/jekooo/opencode-infinite (jeko). Receta ELF: github.com/0xScodyx.
set -u
umask 022
VERSION="2.6.2"
if [ -z "${PREFIX:-}" ]; then
  if [ -d /data/data/com.termux/files/usr ]; then PREFIX=/data/data/com.termux/files/usr
  elif [ -d "$HOME/.termux/usr" ]; then PREFIX="$HOME/.termux/usr"
  else PREFIX=""; fi
fi
TERMUX=0; case "${PREFIX:-}" in *com.termux*) TERMUX=1 ;; esac
STATE_DIR="${OCI_STATE:-$HOME/.config/opencode-infinite}"
CONF="$STATE_DIR/config.env"; LOG="$STATE_DIR/launcher.log"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/opencode"
LIMIT_FLAG="$STATE_DIR/limit.flag"; ASK_FLAG="$STATE_DIR/ask.flag"; ASK_LAST="$STATE_DIR/ask.last"
ROT_LOG="$STATE_DIR/rotations.log"; OC_PIDS="$STATE_DIR/oc.pids"; PATTERNS="$STATE_DIR/patterns.conf"
LAST_FOLDER="$STATE_DIR/last_folder"; AUTH_SNAP="$STATE_DIR/auth_snapshot/auth.json"
WARP_BIN="${PREFIX:+$PREFIX/bin/}warp-plus"; USQUE_BIN="${PREFIX:+$PREFIX/bin/}usque"
DRY="${OCI_DRY:-0}"; FORCE="${FORCE:-0}"; SKIP_SUM="${SKIP_SUM:-0}"; ESC=$'\e'
SELF="$(readlink -f "$0" 2>/dev/null || true)"; OCI_SELF="$SELF"
OCB_LIB=""
for _cand in "${BASH_SOURCE[0]%/*}/ocb.sh" "${SELF:+${SELF%/*}/ocb.sh}" "${BASH_SOURCE[0]%/*}/../bin/ocb.sh" "$HOME/.opencode/ocb.sh"; do
  [ -n "$_cand" ] && [ -f "$_cand" ] && { OCB_LIB="$_cand"; break; }
done
unset _cand
[ -n "$OCB_LIB" ] && . "$OCB_LIB"
MODES_LIB=""
for _cand in "${BASH_SOURCE[0]%/*}/modes.sh" "${SELF:+${SELF%/*}/modes.sh}" "${BASH_SOURCE[0]%/*}/../bin/modes.sh" "$STATE_DIR/modes.sh" "$HOME/.opencode/modes.sh"; do
  [ -n "$_cand" ] && [ -f "$_cand" ] && { MODES_LIB="$_cand"; break; }
done
unset _cand
[ -n "$MODES_LIB" ] && . "$MODES_LIB"
have_modes(){ declare -F md_count >/dev/null 2>&1; }
MAINT_LIB=""
for _cand in "${BASH_SOURCE[0]%/*}/maint.sh" "${SELF:+${SELF%/*}/maint.sh}" "${BASH_SOURCE[0]%/*}/../bin/maint.sh" "$STATE_DIR/maint.sh" "$HOME/.opencode/maint.sh"; do
  [ -n "$_cand" ] && [ -f "$_cand" ] && { MAINT_LIB="$_cand"; break; }
done
unset _cand
[ -n "$MAINT_LIB" ] && . "$MAINT_LIB"
have_maint(){ declare -F backup_create >/dev/null 2>&1; }
ROUTE_OWNED=0; EGRESS_ERR=""; PROBE_MODE=0; PROXY_URL=""; LOCK="$STATE_DIR/session.lock"; LOCKED=0; OC_OTHER_WINDOW="ASK"; CRASH_STREAK=0; CRASH_LAST=0
PAT_ROTATE_DEF='usage limit|out of usage|insufficient credits|payment required|free_limit|free-limit|free usage|ip (is )?blocked|blocked ip|403.*region|region.*403'
PAT_ASK_DEF='rate limit|rate_limit_exceeded|too many requests|status(Code)?[=: ]*429|HTTP 429'
PAT_NOOP_DEF='compaction|context length exceeded|context_length_exceeded|maximum context|model not found|invalid model|ProviderModelNotFound|content filter|content policy|content_policy'
PAT_TLS_DEF='ssl handshake failed|ssl error code|net_error -[0-9]+|cert_authority_invalid|err_cert|tlsv1 alert|unable to get local issuer|certificate verify failed|self signed certificate|unexpected eof while reading'
OC_PAT="level=ERROR.*($PAT_ROTATE_DEF)"
SK=(); SG=(); ST=(); SD=(); SL=(); SH=(); SO=()
add_set(){ SK+=("$1"); SG+=("$2"); ST+=("$3"); SD+=("$4"); SL+=("$5"); SH+=("$6"); SO+=("${7:-}"); }
add_set OC_EGRESS_DEFAULT Conexion enum AUTO Egress 'AUTO = ruta mas rapida medida y cae a las demas. ASK pregunta.' AUTO,ASK,WARP,TOR,PROXY,NONE
add_set OC_OTHER_WINDOW Conexion enum OPEN 'Si ya hay opencode' 'Otra ventana de oci con sesion: OPEN, CLOSE o ASK.' OPEN,CLOSE,ASK
add_set WARP_PORT Warp num 8086 'Puerto SOCKS de WARP' 'SOCKS local de warp-plus.' 1:65535
add_set WARP_HTTP_PORT Warp num 8119 'Puerto HTTP de WARP' 'Puente HTTP para opencode.' 1:65535
add_set WARP_EXTRA Warp text '' 'Opciones de warp-plus' 'Extra: --scan, --cfon --country US, --gool.' ''
add_set WARP_WAIT Warp num 20 'Espera WARP (s)' 'Maximo esperando el puerto SOCKS.' 5:120
add_set WARP_MODE Warp enum auto 'Motor de WARP' 'auto = warp-plus (WireGuard); usque = MASQUE/HTTP2 si UDP bloqueado.' auto,warp-plus,usque
add_set USQUE_MODE Warp enum http-proxy 'Modo de usque' 'http-proxy (HTTP CONNECT) o l4-http-proxy (mas ligero).' http-proxy,l4-http-proxy
add_set USQUE_HTTP2 Warp bool 1 'usque por HTTP/2' 'http-proxy por TCP 443 en vez de QUIC/UDP.' ''
add_set TOR_SOCKS_PORT Tor num 9050 'Puerto SOCKS de Tor' 'SOCKS del Tor que arranca oci.' 1:65535
add_set TOR_HTTP_PORT Tor num 8118 'Puerto HTTP del puente' 'Debe estar libre.' 1:65535
add_set TOR_BOOTSTRAP_WAIT Tor num 120 'Espera bootstrap (s)' 'Maximo esperando circuito Tor.' 30:900
add_set PROXY_LIST_URL Proxies text 'https://api.proxyscrape.com/v4/free-proxy-list/get?request=display_proxies&protocol=http&proxy_format=protocolipport&format=text' 'Fuente de lista' 'URL o archivo. Se extraen ip:puerto.' ''
add_set PROXY_TRY_MAX Proxies num 25 'Proxies por busqueda' 'Pruebas antes de rendirse.' 1:500
add_set PROXY_PROBE_TIMEOUT Proxies num 8 'Timeout por proxy (s)' 'Segundos por prueba.' 1:120
add_set PROXY_LIST_MIN_BYTES Proxies num 20 'Lista minima (bytes)' 'Lista descargada menor = se rechaza. 0 = no.' 0:1000000
add_set PROXY_API_CHECK Proxies bool 0 'Probar API de opencode' 'El proxy debe alcanzar opencode.ai.' ''
add_set PROXY_API_CHECK_URL Proxies text 'https://api.opencode.ai/' 'URL de la API' '' ''
add_set PROXY_ROT_MAX Proxies num 10 'Proxies quemados' 'Antes de ofrecer Tor (manual).' 1:200
add_set AUTO_ROTATE Rotacion bool 1 'Rotacion automatica' 'Rotar y reanudar al detectar limite.' ''
add_set ROTATE_TRIES_MAX Rotacion num 4 'Intentos por ronda' 'Rotaciones por ronda.' 1:20
add_set ROTATE_COOLDOWN Rotacion num 10 'Espera entre intentos (s)' 'Cloudflare limita registros rapidos.' 0:300
add_set ROTATE_STOP_COUNT Rotacion num 5 'Rotaciones antes de parar' 'Tope de la puerta anti-bucle.' 1:50
add_set IP_FIND_MAX Rotacion num 0 'IPs quemadas permitidas' '0 = sin limite.' 0:10000
add_set TARGET_COUNTRY Rotacion text '' 'Pais objetivo' 'Ej. DE. Vacio = cualquiera.' ''
add_set TARGET_PREFIX Rotacion text '' 'Prefijo de IP' 'Ej. 104.28. Vacio = no usar.' ''
add_set TARGET_TRIES Rotacion num 1 'Intentos por caceria' 'IPs pedidas por caceria.' 1:100
add_set TARGET_MINUTES Rotacion num 15 'Minutos por caceria' 'Corta la caceria.' 1:240
add_set TARGET_INTERVAL Rotacion num 15 'Segundos entre intentos' 'Pausa entre intentos.' 0:300
add_set WATCH Vigilante bool 1 'Vigilar el log' 'Rotar ante error fatal.' ''
add_set RESUME_MSG Vigilante text continue 'Mensaje de reanudacion' 'Se envia tras rotar.' ''
add_set RESUME_AUTO Vigilante bool 1 'Reanudar sin preguntar' 'run --auto.' ''
add_set RESUME_TIMEOUT Vigilante num 90 'Timeout de reanudacion (s)' 'Sin respuesta = IP muerta.' 10:900
add_set RESUME_MODE Vigilante enum continue 'Modo de reanudacion' 'continue o custom.' continue,custom
add_set RESUME_TEXT Vigilante text '' 'Texto propio' 'Si el modo es custom.' ''
add_set PROBE Prueba bool 1 'Probar cada IP' 'Mensaje barato por IP. Gasta cupo.' ''
add_set PROBE_MODEL Prueba text '' 'Modelo de prueba' 'Vacio = el del chat.' ''
add_set PROBE_BROKEN_MAX Prueba num 3 'Fallos tolerados' 'Antes de declarar prueba rota.' 1:50
add_set WATCH_STOP_MIN Rotacion num 30 'Minutos de la ventana' 'Ventana de ROTATE_STOP_COUNT.' 5:240
add_set LOG_ENABLED Logs bool 1 'Log' 'Registrar actividad.' ''
add_set LOG_MAX_KB Logs num 1024 'Tamano maximo (KB)' 'Se recorta.' 64:10240
add_set LOG_MASK_IP Logs bool 1 'Ocultar IPs' 'En informes.' ''
add_set OCUI_COLOR Apariencia enum auto 'Color' 'auto/on/off.' auto,on,off
add_set OC_MODE Modos text '' 'Modo por defecto' 'Agente con el que abre opencode.' ''
add_set BACKUP_KEEP Mantenimiento num 5 'Copias a conservar' 'Rotacion de copias.' 1:50
cfg_get(){ if grep -q "^$1=" "$CONF" 2>/dev/null; then sed -n "s/^$1=//p" "$CONF" | tail -n1; else printf '%s' "$2"; fi; }
cfg_set(){ mkdir -p "$STATE_DIR"; touch "$CONF"; { grep -v "^$1=" "$CONF"; printf '%s=%s\n' "$1" "$2"; } > "$CONF.tmp" && mv "$CONF.tmp" "$CONF"; return 0; }
load_cfg(){ local i k v
  mkdir -p "$STATE_DIR" 2>/dev/null; chmod 700 "$STATE_DIR" 2>/dev/null || true
  for i in "${!SK[@]}"; do k=${SK[i]}; v=$(cfg_get "$k" "${SD[i]}")
    if [ "${ST[i]}" = num ] || [ "${ST[i]}" = bool ]; then [[ $v =~ ^[0-9]+$ ]] || v=${SD[i]}; fi
    printf -v "$k" '%s' "$v"; done
  case $OC_EGRESS_DEFAULT in AUTO|ASK|WARP|TOR|PROXY|NONE) ;; *) OC_EGRESS_DEFAULT=AUTO ;; esac
  case ${OC_OTHER_WINDOW:-OPEN} in OPEN|CLOSE|ASK) ;; *) OC_OTHER_WINDOW=OPEN ;; esac
  EGRESS=$OC_EGRESS_DEFAULT
  SETUP_DONE=$(cfg_get SETUP_DONE 0); load_patterns
  COLOR=1; [ -n "${NO_COLOR:-}" ] && COLOR=0; case $OCUI_COLOR in on) COLOR=1 ;; off) COLOR=0 ;; esac; [ -t 1 ] || COLOR=0
  [ "${OB_UI:-0}" = 1 ] && declare -F ui_apply_colors >/dev/null && ui_apply_colors
  declare -F modes_fix_active >/dev/null 2>&1 && modes_fix_active; }
pat_get(){ grep -q "^$1=" "$PATTERNS" 2>/dev/null || { printf '%s' "$2"; return 0; }
  local v def=$2; v=$(sed -n "s/^$1=//p" "$PATTERNS" | tail -n1 | tr -d '\r'); v=${v:-$def}
  printf '' | grep -Eq -- "$v" 2>/dev/null; [ $? = 2 ] && { log "patron '$1' invalido en patterns.conf; uso el de defecto"; v=$def; }
  printf '%s' "$v"; }
load_patterns(){ PAT_ROTATE=$(pat_get rotate "$PAT_ROTATE_DEF"); PAT_ASK=$(pat_get ask "$PAT_ASK_DEF")
  PAT_NOOP=$(pat_get noop "$PAT_NOOP_DEF"); PAT_TLS=$(pat_get tls "$PAT_TLS_DEF")
  OC_PAT="level=ERROR.*($PAT_ROTATE)"; }
log(){ [ "${LOG_ENABLED:-1}" = 1 ] || return 0; local max=${LOG_MAX_KB:-1024}; [ "$max" -ge 64 ] 2>/dev/null || max=1024
  mkdir -p "$STATE_DIR"
  printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG"
  if [ "$(stat -c%s "$LOG" 2>/dev/null || echo 0)" -gt $(( max * 1024 )) ]; then tail -c $(( max * 512 )) "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; fi; }
c(){ [ "${COLOR:-0}" = 1 ] && printf '%s' "$ESC[$1m"; return 0; }
r(){ [ "${COLOR:-0}" = 1 ] && printf '%s' "$ESC[0m"; return 0; }
say(){ local k=$1; shift; [ "${OPT_QUIET:-0}" = 1 ] && [ "$k" != err ] && return 0
  case $k in ok) c 32;; warn) c 33;; err) c 31;; *) c 36;; esac; printf '%s' "$*"; r; printf '\n'; }
pause(){ [ "${OPT_QUIET:-0}" = 1 ] && return 0; printf '\nPulsa una tecla...'; IFS= read -rsn1 _ || true; }
confirm(){ local a; printf '\n%s [s/N] ' "$1"; IFS= read -r a || return 1; case "${a,,}" in s|si|sí|y|yes) return 0 ;; esac; return 1; }
ask(){ printf '\n%s [%s]: ' "$1" "$2"; local a; IFS= read -r a || return 1; ANSWER=${a:-$2}; return 0; }
reset_items(){ ML=(); MV=(); MH=(); }
item(){ ML+=("$1"); MV+=("${2:-}"); MH+=("${3:-}"); }
menu(){ local title=$1 foot=${2:-} n i k r num=""; n=${#ML[@]}
  while :; do printf '%s' "$ESC[H$ESC[J"; printf '\n  == %s ==\n\n' "$title"
    for ((i=0;i<n;i++)); do
      if [ "$i" = "$SEL" ]; then c 36; printf '  > %2d) %s' "$((i+1))" "${ML[i]}"; r; printf '  %s\n' "${MV[i]}"
      else printf '    %2d) %s  %s\n' "$((i+1))" "${ML[i]}" "${MV[i]}"; fi; done
    [ -n "${MH[SEL]:-}" ] && { printf '\n  i: '; c 90; printf '%s' "${MH[SEL]}"; r; printf '\n'; }
    printf '\n  flechas o numero+Enter, q = atras%s\n' "${foot:+ | $foot}"
    IFS= read -rsn1 k || { MRES=-1; return 0; }
    if [ "$k" = "$ESC" ]; then IFS= read -rsn2 -t 0.05 r; case $r in '[A') k=up ;; '[B') k=down ;; *) k=q ;; esac; fi
    case $k in up|k) SEL=$(( (SEL - 1 + n) % n ));; down|j) SEL=$(( (SEL + 1) % n ));;
      q|Q) MRES=-1; return 0;; ''|$'\n'|$'\r') MRES=$SEL; return 0;;
      [0-9]) num=$k
        IFS= read -rsn1 -t 0.03 k || k=""
        while [[ $k == [0-9] ]]; do num+=$k; IFS= read -rsn1 -t 0.03 k || k=""; done
        if [ -z "$k" ] || [ "$k" = $'\n' ] || [ "$k" = $'\r' ]; then
          num=$((10#$num)); i=$(( num - 1 ))
          [ "$num" -ge 1 ] && [ "$i" -lt "$n" ] && { MRES=$i; return 0; }
        fi;; esac; done; }
pkg_install(){ [ "$TERMUX" = 1 ] || return 1; command -v pkg >/dev/null || return 1
  mkdir -p "$STATE_DIR" || return 1
  pkg install -y "$@" >>"$STATE_DIR/install.log" 2>&1; }
need_cmd(){ command -v "$1" >/dev/null 2>&1; }
ensure_deps(){ local want=() m
  for m in curl tor privoxy tar unzip gzip; do need_cmd "$m" || want+=("$m"); done
  [ ${#want[@]} -gt 0 ] || return 0
  say warn "Faltan paquetes: ${want[*]}"; need_cmd privoxy || pkg_install tur-repo
  pkg_install "${want[@]}" || say err "algun paquete fallo"; return 0; }
port_open(){ (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
port_wait(){ local i; for ((i=0;i<$3;i++)); do if port_open "$1"; then [ "$2" = up ] && return 0; else [ "$2" = down ] && return 0; fi; sleep 1; done; return 1; }
trace_get(){ local a=(); [ -n "${PROXY_URL:-}" ] && a=(-x "$PROXY_URL"); curl -s -m 15 "${a[@]}" https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null; }
current_ip(){ trace_get | sed -n 's/^ip=//p'; }
gateway_ok(){ local code a=(); [ -n "${PROXY_URL:-}" ] && a=(-x "$PROXY_URL")
  code=$(curl -s -o /dev/null -m 12 -w '%{http_code}' "${a[@]}" https://opencode.ai/ 2>/dev/null)
  case "$code" in 2*|3*|401|403|404) return 0 ;; *) log "gateway: HTTP $code"; return 1 ;; esac; }
export_proxy(){ export NO_PROXY="localhost,127.0.0.1,::1" no_proxy="localhost,127.0.0.1,::1"
  if [ -n "${PROXY_URL:-}" ]; then export HTTP_PROXY="$PROXY_URL" HTTPS_PROXY="$PROXY_URL" ALL_PROXY="$PROXY_URL" http_proxy="$PROXY_URL" https_proxy="$PROXY_URL" all_proxy="$PROXY_URL"
  else unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy; fi; }
warp_installed(){ need_cmd warp-plus; }
# _gh_asset <api_releases_url> <patron>: nombre exacto del asset segun la API de GitHub (los releases de usque llevan la version en el nombre)
_gh_asset(){ local j; j=$(curl -fsSL -m 20 "$1" 2>/dev/null) || return 1
  printf '%s' "$j" | grep -oE '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]+"' | sed -E 's/.*"(https:[^"]+)"$/\1/' | grep -E "$2" | head -n1; }
# _warp_fetch <url> <patron> <destino> [<url2> ...]: prueba cada URL; deja el binario que coincide en <destino>
_warp_fetch(){ local pat=$2 dst=$3 b u msg; shift 3
  need_cmd unzip || pkg_install unzip; WARP_FETCH_ERR=""
  for u in "$@"; do [ -n "$u" ] || continue
    rm -rf "$STATE_DIR/warp.x"; mkdir -p "$STATE_DIR/warp.x"
    if [ "${OB_UI:-0}" = 1 ]; then ui_download "$u" "$STATE_DIR/warp.zip" "${dst##*/}" || { WARP_FETCH_ERR="descarga fallida: $u"; log "descarga fallida: $u"; continue; }
    else msg=$(curl -fsSL -m 300 "$u" -o "$STATE_DIR/warp.zip" 2>&1) || { WARP_FETCH_ERR="${msg:-curl fallo}"; log "descarga fallida: $u ($msg)"; continue; }; fi
    unzip -o -q "$STATE_DIR/warp.zip" -d "$STATE_DIR/warp.x" || { WARP_FETCH_ERR='zip invalido'; continue; }
    b=$(find "$STATE_DIR/warp.x" -maxdepth 1 -type f -name "$pat" | head -n1)
    [ -n "$b" ] || { WARP_FETCH_ERR="zip sin $pat"; continue; }
    mv -f "$b" "$dst"; chmod 755 "$dst"; rm -rf "$STATE_DIR/warp.x" "$STATE_DIR/warp.zip"; WARP_FETCH_ERR=""; return 0; done
  rm -rf "$STATE_DIR/warp.x" "$STATE_DIR/warp.zip"; return 1; }
WARP_PIN="1.2.6"
install_warp(){ [ -n "$PREFIX" ] || { say err 'PREFIX no definido (no es Termux)'; return 1; }
  local name pfx api
  pfx="https://github.com/bepass-org/warp-plus/releases"; api="$pfx/latest"
  case "$(uname -m)" in aarch64|arm64) name=android-arm64;; x86_64|amd64) name=linux-amd64;; *) return 1;; esac
  if [ -n "${WARP_URL:-}" ]; then _warp_fetch "" 'warp-plus*' "$WARP_BIN" "$WARP_URL" || return 1
  else _warp_fetch "" 'warp-plus*' "$WARP_BIN" \
      "$(_gh_asset "$api" "warp-plus_[^\"]*${name}\\.zip")" \
      "$pfx/latest/download/warp-plus_${name}.zip" \
      "$pfx/download/v${WARP_PIN}/warp-plus_${name}.zip" || return 1; fi
  log 'warp-plus instalado'; }
# install_usque: MASQUE de Cloudflare (usque, MIT) como alternativa a warp-plus cuando UDP esta bloqueado.
# Los releases de usque se llaman usque_<version>_<plataforma>.zip, asi que el nombre exacto sale de la API.
USQUE_PIN="5.0.0"
install_usque(){ [ -n "$PREFIX" ] || { say err 'PREFIX no definido (no es Termux)'; return 1; }
  local name pfx api
  pfx="https://github.com/Diniboy1123/usque/releases"; api="$pfx/latest"
  case "$(uname -m)" in aarch64|arm64) name=android_arm64;; x86_64|amd64) name=linux_amd64;; *) return 1;; esac
  if [ -n "${USQUE_URL:-}" ]; then _warp_fetch "" 'usque*' "$USQUE_BIN" "$USQUE_URL" || return 1
  else _warp_fetch "" 'usque*' "$USQUE_BIN" \
      "$(_gh_asset "$api" "usque_[^\"]*_${name}\\.zip")" \
      "$pfx/download/v${USQUE_PIN}/usque_${USQUE_PIN}_${name}.zip" \
      "$pfx/latest/download/usque_${name}.zip" || return 1; fi
  log 'usque instalado'; }
usque_installed(){ [ -x "$USQUE_BIN" ] || need_cmd usque; }
usque_cfg(){ printf '%s' "$STATE_DIR/usque.json"; }
warp_running(){ port_open "$WARP_PORT"; }
warp_engine(){ cat "$STATE_DIR/warp.engine" 2>/dev/null || printf ''; }
# Lee /proc/PID/cmdline sin ruido: bash aplica las redirecciones de izquierda a derecha,
# asi que 2>/dev/null va ANTES de < para callar el aviso si el pid ya murio.
pid_cmdline(){ local p=${1:-}
  [[ $p =~ ^[0-9]+$ ]] && [ "$p" -gt 1 ] && [ -r "/proc/$p/cmdline" ] || return 1
  tr '\0' ' ' 2>/dev/null < "/proc/$p/cmdline"; }
# Ultimo motivo de error de warp.log, en una linea corta.
warp_why(){ local l
  l=$(grep -E 'level=(ERROR|FATAL)' "$STATE_DIR/warp.log" 2>/dev/null | tail -n1 | sed -E 's/.*msg="?//; s/"[[:space:]]*$//; s/[[:space:]]+$//')
  printf '%s' "${l:0:120}"; }
# Ultima linea util de tor.log, en una linea corta.
tor_why(){ local l
  l=$(grep -E '\[[a-z]+\]' "$STATE_DIR/tor.log" 2>/dev/null | tail -n1 | sed -E 's/^[A-Z][a-z]{2} [0-9]+ [0-9:.]+ //; s/^\[[a-z]+\] //')
  printf '%s' "${l:0:120}"; }
warp_stop(){ local p; p=$(cat "$STATE_DIR/warp.pid" 2>/dev/null)
  [ -n "$p" ] && pid_cmdline "$p" | grep -qaE 'warp-plus|usque' && kill "$p" 2>/dev/null
  rm -f "$STATE_DIR/warp.pid"
  p=$(cat "$STATE_DIR/privoxy-warp.pid" 2>/dev/null)
  [ -n "$p" ] && pid_cmdline "$p" | grep -qaF "privoxy-warp.conf" && kill "$p" 2>/dev/null
  rm -f "$STATE_DIR/privoxy-warp.pid" "$STATE_DIR/warp.engine"; port_wait "$WARP_PORT" down 5 || true; }
# Ultimo motivo de error de usque.log.
usque_why(){ local l
  l=$(grep -Ei 'error|failed|fatal' "$STATE_DIR/usque.log" 2>/dev/null | tail -n1 | sed -E 's/^[0-9]{4}\/[0-9]{2}\/[0-9]{2} [0-9:]+ //' | tr -d '"')
  printf '%s' "${l:0:120}"; }
# usque_start: WARP por MASQUE (Cloudflare). HTTP/2 = TCP 443 (sirve con UDP bloqueado); si no, QUIC/UDP.
usque_start(){ local cfg pid i why t ub=usque
  usque_installed || { log 'usque ausente'; EGRESS_ERR='usque ausente'; return 1; }
  [ -x "$USQUE_BIN" ] && ub=$USQUE_BIN
  cfg=$(usque_cfg)
  ROUTE_OWNED=1
  [ "$DRY" = 1 ] && { PROXY_URL="http://127.0.0.1:$WARP_PORT"; return 0; }
  warp_running && [ "$(warp_engine)" != usque ] && warp_stop
  mkdir -p "$STATE_DIR"; : > "$STATE_DIR/usque.log"
  if [ ! -s "$cfg" ]; then
    log 'usque: registrando identidad MASQUE'
    ( cd "$STATE_DIR" && timeout 90 "$ub" -c "$cfg" register >>"$STATE_DIR/usque.log" 2>&1 </dev/null )
    if [ ! -s "$cfg" ]; then why=$(usque_why); EGRESS_ERR="usque no registro${why:+: $why}"
      log "usque: $EGRESS_ERR"; return 1; fi; fi
  # l4-http-proxy solo habla HTTP/3 (UDP) y no acepta --http2; http-proxy acepta --http2 (TCP 443).
  local sm=${USQUE_MODE:-http-proxy}; case $sm in l4-http-proxy|http-proxy) ;; *) sm=http-proxy;; esac
  local margs=()
  [ "$sm" = http-proxy ] && [ "${USQUE_HTTP2:-1}" = 1 ] && margs=(--http2)
  ( cd "$STATE_DIR" && exec "$ub" -c "$cfg" "$sm" -b 127.0.0.1 -p "$WARP_PORT" "${margs[@]}" ) >>"$STATE_DIR/usque.log" 2>&1 &
  pid=$!; echo "$pid" > "$STATE_DIR/warp.pid"; printf 'usque\n' > "$STATE_DIR/warp.engine"
  local wwait=${WARP_WAIT:-20}; [ "$wwait" -ge 5 ] 2>/dev/null || wwait=20
  for ((i=0;i<wwait;i++)); do port_open "$WARP_PORT" && break; kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  if ! port_open "$WARP_PORT"; then rm -f "$STATE_DIR/warp.pid" "$STATE_DIR/warp.engine"
    why=$(usque_why); EGRESS_ERR="usque no abrio el puerto${why:+: $why}"
    log "usque no abrio puerto: $EGRESS_ERR"; return 1; fi
  PROXY_URL="http://127.0.0.1:$WARP_PORT"; sleep 2
  t=$(trace_get); printf '%s' "$t" | grep -Eq '^warp=(on|plus)' || { EGRESS_ERR='usque no sale por WARP (trace sin warp=on)'; log 'usque no activo'; return 1; }
  gateway_ok || { EGRESS_ERR='gateway sin respuesta'; return 1; }; }
warp_bridge(){ printf 'listen-address 127.0.0.1:%s\nforward-socks5t / 127.0.0.1:%s .\n' "$WARP_HTTP_PORT" "$WARP_PORT" > "$STATE_DIR/privoxy-warp.conf"
  port_open "$WARP_HTTP_PORT" && return 0; need_cmd privoxy || return 1
  privoxy --no-daemon "$STATE_DIR/privoxy-warp.conf" >/dev/null 2>&1 & echo $! > "$STATE_DIR/privoxy-warp.pid"; port_wait "$WARP_HTTP_PORT" up 10; }
# warp_extra_args: solo se aceptan las opciones utiles de warp-plus; el resto se ignora.
warp_extra_args(){ WEXTRA=(); local tok i n; local -a w=()
  [ -n "${WARP_EXTRA:-}" ] || return 0
  read -r -a w <<< "$WARP_EXTRA"; n=${#w[@]}
  for ((i=0;i<n;i++)); do tok=${w[i]}; case $tok in
    --scan|--gool|--cfon) WEXTRA+=("$tok");;
    --country) [ "${w[i+1]:-}" ] && [[ ${w[i+1]} =~ ^[A-Za-z]{2}$ ]] && { WEXTRA+=(--country "${w[i+1]^^}"); i=$((i+1)); };;
  esac; done; return 0; }
warp_start(){ case ${WARP_MODE:-auto} in
    usque) usque_start; return $?;;
    warp-plus) warp_plus_start; return $?;;
    *) if warp_installed; then warp_plus_start && return 0
         usque_installed && { log 'warp: paso a usque (MASQUE)'; usque_start && return 0; }
         [ -n "$EGRESS_ERR" ] || EGRESS_ERR='warp-plus ausente'; log "warp: $EGRESS_ERR"; return 1
       elif usque_installed; then usque_start; return $?
       else log 'warp-plus ausente'; EGRESS_ERR='warp sin motor (oci --install-warp o --install-usque)'; return 1; fi;;
  esac; }
warp_plus_start(){ warp_installed || { log 'warp-plus ausente'; EGRESS_ERR='warp-plus ausente'; return 1; }
  ROUTE_OWNED=1
  [ "$DRY" = 1 ] && { PROXY_URL="http://127.0.0.1:$WARP_HTTP_PORT"; return 0; }
  warp_running && [ "$(warp_engine)" = usque ] && warp_stop
  mkdir -p "$STATE_DIR"
  if ! warp_running; then : > "$STATE_DIR/warp.log"; warp_extra_args
    local wwait=${WARP_WAIT:-20}; [ "$wwait" -ge 5 ] 2>/dev/null || wwait=20
    warp-plus -b "127.0.0.1:$WARP_PORT" -4 "${WEXTRA[@]}" >>"$STATE_DIR/warp.log" 2>&1 & local wp=$!; echo "$wp" > "$STATE_DIR/warp.pid"; printf 'warp-plus\n' > "$STATE_DIR/warp.engine"
    local i; for ((i=0;i<wwait;i++)); do port_open "$WARP_PORT" && break; kill -0 "$wp" 2>/dev/null || break; sleep 1; done
    if ! port_open "$WARP_PORT"; then rm -f "$STATE_DIR/warp.pid" "$STATE_DIR/warp.engine"
      EGRESS_ERR=$(warp_why); [ -n "$EGRESS_ERR" ] || EGRESS_ERR='warp-plus no abrio el puerto'
      log "warp no abrio puerto: $EGRESS_ERR"; return 1; fi; fi
  warp_bridge || { EGRESS_ERR='privoxy no disponible'; log 'warp sin puente privoxy'; return 1; }
  PROXY_URL="http://127.0.0.1:$WARP_HTTP_PORT"; sleep 2
  local t; t=$(trace_get); printf '%s' "$t" | grep -Eq '^warp=(on|plus)' || { EGRESS_ERR='la ruta no sale por WARP (trace sin warp=on)'; log 'warp no activo'; return 1; }
  gateway_ok || { EGRESS_ERR='gateway sin respuesta'; return 1; }; }
# warp_rotate: nueva identidad. warp-plus: borra su cache (nuevo registro). usque: borra usque.json (nuevo MASQUE).
warp_rotate(){ EGRESS_ERR=""; local eng; eng=$(warp_engine)
  warp_stop; [ -n "$eng" ] || eng=warp-plus; rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/warp-plus" "$HOME/.cache/warp-plus"
  if [ "$eng" = usque ] || [ "${WARP_MODE:-auto}" = usque ]; then rm -f "$(usque_cfg)"; fi
  sleep 1; warp_start; }
tor_running(){ port_open "$TOR_SOCKS_PORT"; }
tor_start(){ EGRESS_ERR=""; need_cmd tor || { EGRESS_ERR='falta tor'; return 1; }; need_cmd privoxy || { EGRESS_ERR='falta privoxy'; return 1; }
  ROUTE_OWNED=1
  [ "$DRY" = 1 ] && { PROXY_URL="http://127.0.0.1:$TOR_HTTP_PORT"; return 0; }
  if ! tor_running; then mkdir -p "$STATE_DIR/tor"; : > "$STATE_DIR/tor.log"
    tor --SocksPort "127.0.0.1:$TOR_SOCKS_PORT" --DataDirectory "$STATE_DIR/tor" --Log "notice file $STATE_DIR/tor.log" >/dev/null 2>&1 & local tp=$!; echo "$tp" > "$STATE_DIR/tor.pid"
    local i ok=0 died=0; for ((i=0;i<TOR_BOOTSTRAP_WAIT;i++)); do
      grep -q 'Bootstrapped 100%' "$STATE_DIR/tor.log" 2>/dev/null && { ok=1; break; }
      kill -0 "$tp" 2>/dev/null || { died=1; break; }; sleep 1; done
    if [ "$ok" != 1 ] && grep -q 'Bootstrapped 100%' "$STATE_DIR/tor.log" 2>/dev/null; then ok=1; fi
    if [ "$ok" != 1 ]; then local why; why=$(tor_why)
      if [ "$died" = 1 ]; then EGRESS_ERR="tor se cerro${why:+: $why}"
      else EGRESS_ERR="tor sin bootstrap en ${TOR_BOOTSTRAP_WAIT}s${why:+: $why}"; fi
      log "tor no arranco: $EGRESS_ERR"; tor_stop >/dev/null 2>&1 || true; return 1; fi; fi
  printf 'listen-address 127.0.0.1:%s\nforward-socks5t / 127.0.0.1:%s .\n' "$TOR_HTTP_PORT" "$TOR_SOCKS_PORT" > "$STATE_DIR/privoxy.conf"
  if ! port_open "$TOR_HTTP_PORT"; then privoxy --no-daemon "$STATE_DIR/privoxy.conf" >/dev/null 2>&1 & echo $! > "$STATE_DIR/privoxy.pid"
    port_wait "$TOR_HTTP_PORT" up 10 || { EGRESS_ERR='privoxy no disponible'; log 'tor sin puente privoxy'; return 1; }; fi
  PROXY_URL="http://127.0.0.1:$TOR_HTTP_PORT"; ROUTE_OWNED=1
  curl -s -m 30 -x "$PROXY_URL" https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null | grep -q '^ip=' || { EGRESS_ERR='la ruta TOR no responde (trace sin ip)'; log 'tor sin salida'; return 1; }; }
tor_stop(){ local tp pp; tp=$(cat "$STATE_DIR/tor.pid" 2>/dev/null)
  [ -n "$tp" ] && pid_cmdline "$tp" | grep -q "DataDirectory $STATE_DIR/tor" && kill "$tp" 2>/dev/null; rm -f "$STATE_DIR/tor.pid"
  pp=$(cat "$STATE_DIR/privoxy.pid" 2>/dev/null)
  [ -n "$pp" ] && pid_cmdline "$pp" | grep -qF "$STATE_DIR/privoxy.conf" && kill "$pp" 2>/dev/null; rm -f "$STATE_DIR/privoxy.pid"; port_wait "$TOR_SOCKS_PORT" down 5 || true; }
proxy_pick(){ EGRESS_ERR=""; local raw list p tries=0 budget=60 deadline remaining code
  [ "${PROBE_MODE:-0}" = 1 ] && budget=30
  deadline=$((SECONDS + budget))
  if [ -f "$PROXY_LIST_URL" ]; then raw=$(head -c 1048576 "$PROXY_LIST_URL" 2>/dev/null); else raw=$(curl -fsS -m 20 --max-filesize 1048576 "$PROXY_LIST_URL" 2>/dev/null | head -c 1048576); fi
  [ -n "$raw" ] || { EGRESS_ERR='sin lista de proxies'; log 'lista de proxies vacia'; return 1; }
  if [ "${PROXY_LIST_MIN_BYTES:-0}" -gt 0 ] && [ "$(printf '%s' "$raw" | wc -c)" -lt "$PROXY_LIST_MIN_BYTES" ]; then
    EGRESS_ERR="lista de proxies demasiado corta ($(printf '%s' "$raw" | wc -c) < $PROXY_LIST_MIN_BYTES bytes)"; log "proxy_pick: $EGRESS_ERR"; return 1; fi
  list=$(printf '%s' "$raw" | grep -oE '[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}:[0-9]{2,5}' | sort -u | shuf | head -n 200)
  [ -n "$list" ] || { EGRESS_ERR='lista de proxies sin ip:puerto'; log 'lista de proxies sin ip:puerto'; return 1; }
  while IFS= read -r p; do tries=$(( tries + 1 )); [ "$tries" -gt "$PROXY_TRY_MAX" ] && break
    [ "${OPT_QUIET:-0}" = 1 ] || [ $(( tries % 5 )) -ne 0 ] || printf '    probando proxies: %d/%d\n' "$tries" "$PROXY_TRY_MAX"
    remaining=$(( deadline - SECONDS )); [ "$remaining" -gt 0 ] || break
    [ "$remaining" -gt "$PROXY_PROBE_TIMEOUT" ] && remaining=$PROXY_PROBE_TIMEOUT
    [ "$DRY" = 1 ] && { PROXY_URL="http://$p"; return 0; }
    curl -s -m "$remaining" -x "http://$p" https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null | grep -q '^ip=' || continue
    if [ "${PROXY_API_CHECK:-0}" = 1 ] && [ -n "${PROXY_API_CHECK_URL:-}" ]; then
      code=$(curl -s -o /dev/null -w '%{http_code}' -m "$remaining" -x "http://$p" "$PROXY_API_CHECK_URL" 2>/dev/null)
      [ "$code" = 000 ] || [ -z "$code" ] && continue; fi
    PROXY_URL="http://$p"; return 0; done <<< "$list"
  EGRESS_ERR="ningun proxy respondio ($tries probados)"; log "proxy_pick: $EGRESS_ERR"; return 1; }
method_installed(){ case $1 in WARP) case ${WARP_MODE:-auto} in usque) usque_installed;; *) warp_installed || usque_installed;; esac;; TOR) need_cmd tor && need_cmd privoxy;; PROXY) need_cmd curl;; NONE) return 0;; *) return 1;; esac; }
now_ms(){ local t; t=$(date +%s%3N 2>/dev/null); [[ $t =~ ^[0-9]{13,}$ ]] && { printf '%s' "$t"; return 0; }; printf '%s000' "$(date +%s)"; }
method_ms(){ local v; v=$(cat "$STATE_DIR/method_$1.ms" 2>/dev/null); [[ $v =~ ^[0-9]+$ ]] && printf '%s' "$v"; }
# auto_pick: la ruta instalada mas rapida segun la ultima medicion; vacio = ninguna medida aun.
auto_pick(){ local m ms best="" bestms=""
  for m in WARP TOR PROXY; do method_installed "$m" || continue
    ms=$(method_ms "$m"); [ -n "$ms" ] || continue
    if [ -z "$bestms" ] || [ "$ms" -lt "$bestms" ]; then best=$m; bestms=$ms; fi; done
  printf '%s' "$best"; }
egress_up(){ local t0; PROXY_URL=""; EGRESS_ERR=""; t0=$(now_ms)
  case $EGRESS in AUTO|ASK) egress_up_auto;; WARP) warp_start;; TOR) tor_start;; PROXY) proxy_pick;; NONE) return 0;; *) return 1;; esac || return 1
  if [ -n "${PROXY_URL:-}" ] && [ "${DRY:-0}" != 1 ]; then printf '%s' $(( $(now_ms) - t0 )) > "$STATE_DIR/method_$EGRESS.ms"; fi
  return 0; }
egress_up_auto(){ local m; for m in WARP TOR PROXY NONE; do method_installed "$m" || continue; EGRESS=$m
    [ "$m" = NONE ] && { log 'egress: directo'; say warn '  ninguna ruta con tunel levanto; uso conexion directa (NONE).'; return 0; }
    egress_up && { log "egress: $m"; return 0; }; egress_down; done; return 1; }
egress_rotate(){ PROXY_URL=""; EGRESS_ERR=""; case $EGRESS in WARP) warp_rotate;; TOR) tor_stop; tor_start;; PROXY) proxy_pick;; *) return 1;; esac; }
egress_auto(){ local m first="" found=0; local -a order=(); PROBE_MODE=1
  first=$(auto_pick)
  if [ -n "$first" ]; then for m in "$@"; do [ "$m" = "$first" ] && found=1; done; fi
  [ "$found" = 1 ] || first=""
  for m in "$@"; do [ "$m" = "$first" ] && continue; order+=("$m"); done
  [ -n "$first" ] && order=("$first" "${order[@]}")
  [ ${#order[@]} -gt 0 ] || { PROBE_MODE=0; return 1; }
  [ -n "$first" ] && log "auto: ruta mas rapida medida: $first"
  for m in "${order[@]}"; do method_installed "$m" || continue; EGRESS=$m
    [ "$m" = NONE ] && { PROXY_URL=""; PROBE_MODE=0; say warn '  ninguna ruta con tunel levanto; uso conexion directa (NONE).'; return 0; }
    say info "Probando ruta $m..."; egress_new && { PROBE_MODE=0; return 0; }; egress_down; done; PROBE_MODE=0; return 1; }
egress_down(){ case $EGRESS in WARP|AUTO) warp_stop 2>/dev/null || true;; TOR) tor_stop 2>/dev/null || true;; esac; PROXY_URL=""; }
ip_key(){ local ip=${1,,} left right a b n i out=""
  [[ $ip == *:* ]] || { printf '%s' "$ip"; return 0; }; ip=${ip%%\%*}
  if [[ $ip == *::* ]]; then left=${ip%%::*}; right=${ip#*::}
    if [ -n "$left" ]; then IFS=: read -ra a <<< "$left"; else a=(); fi
    if [ -n "$right" ]; then IFS=: read -ra b <<< "$right"; else b=(); fi
    n=$(( 8 - ${#a[@]} - ${#b[@]} )); for ((;n>0;n--)); do a+=("0"); done; a+=("${b[@]}")
  else IFS=: read -ra a <<< "$ip"; fi
  for ((i=${#a[@]};i<8;i++)); do a+=("0"); done
  for i in 0 1 2 3 4 5 6 7; do out+=$(printf '%04x' $(( 16#${a[i]:-0} )) 2>/dev/null); done; printf '%s' "$out"; }
same_ip(){ [ -n "$1" ] && [ -n "$2" ] && [ "$(ip_key "$1")" = "$(ip_key "$2")" ]; }
target_match(){ [ -z "$TARGET_COUNTRY" ] || [ "${2^^}" = "${TARGET_COUNTRY^^}" ] || return 1; [ -z "$TARGET_PREFIX" ] || [[ "$1" == "$TARGET_PREFIX"* ]] || return 1; }
oc_run(){ local folder=$1; shift; export_proxy
  [ "$DRY" = 1 ] && { printf 'DRY: (cd %s && %s %s)\n' "$folder" "$WRAP" "$*"; return 0; }
  ( cd "$folder" && "$WRAP" "$@" ); }
probe_ip(){ [ "$PROBE" = 1 ] || return 0; [ "$DRY" = 1 ] && return 0
  local out rc sid pm=(); [ -n "$PROBE_MODEL" ] && pm=(--model "$PROBE_MODEL")
  # --standalone: el servidor compartido ignora el proxy; sin el, la prueba mediria otra ruta.
  "$WRAP" run --help 2>&1 | grep -q -- --standalone && pm+=(--standalone)
  out=$(oc_run "$HOME" run --format json "${pm[@]}" 'reply with the word ok' 2>&1); rc=$?
  sid=$(printf '%s' "$out" | grep -o 'ses_[A-Za-z0-9]*' | head -n1)
  [ -n "$sid" ] && oc_run "$HOME" session delete "$sid" >/dev/null 2>&1
  printf '%s' "$out" | grep -Eiq "$OC_PAT|usage limit|rate limit|out of usage|insufficient credits|payment required|free usage" && return 1
  [ "$rc" = 0 ] && return 0; return 2; }
hunt_new(){ local tries interval goal=0 i t ip gl burned=0 broken=0 start prev="" seen="" same=0 end
  [ "$EGRESS" = NONE ] && { say warn 'NONE: nada que rotar.'; return 1; }
  case $EGRESS in AUTO|ASK) EGRESS=PROXY;; esac
  if [ -n "$TARGET_COUNTRY$TARGET_PREFIX" ]; then goal=1; tries=$TARGET_TRIES; interval=$TARGET_INTERVAL; else tries=$ROTATE_TRIES_MAX; interval=$ROTATE_COOLDOWN; fi
  start=$(date +%s); [ -n "${PROXY_URL:-}" ] && prev=$(current_ip); seen=$prev
  for ((i=1;i<=tries;i++)); do
    [ "$goal" = 1 ] && [ $(( $(date +%s) - start )) -gt $(( TARGET_MINUTES * 60 )) ] && return 1
    [ "${OPT_QUIET:-0}" = 1 ] || printf '\n  [%d/%d] rotando...\n' "$i" "$tries"
    egress_rotate || { say warn "  rotacion fallida${EGRESS_ERR:+: $EGRESS_ERR}"
      if [[ ${EGRESS_ERR:-} == *429* ]]; then say warn '  Cloudflare 429: espera ~15 min antes de volver a rotar.'; return 1; fi
      if [ "$EGRESS" = TOR ] && [[ ${EGRESS_ERR:-} == "tor se cerro"* || ${EGRESS_ERR:-} == "tor sin bootstrap"* ]]; then
        say warn '  TOR no consigue circuito en esta red; paso a la siguiente ruta.'; return 1; fi
      if [ "$EGRESS" = PROXY ] && [ "${PROBE_MODE:-0}" = 1 ]; then
        say warn '  PROXY sin salida en esta red.'; return 1; fi
      if [ "$EGRESS" = WARP ] && [ "$i" -ge "$tries" ] && [[ ${EGRESS_ERR:-} == *"context deadline exceeded"* || ${EGRESS_ERR:-} == *"connection test failed"* ]]; then
        say warn '  WARP no completa el tunel: la red puede bloquear UDP (prueba otra red).'; fi
      sleep "$interval"; continue; }
    end=$(( SECONDS + 20 ))
    while :; do t=$(trace_get); ip=$(printf '%s' "$t" | sed -n 's/^ip=//p'); gl=$(printf '%s' "$t" | sed -n 's/^loc=//p'); [ -n "$ip" ] && break; [ "$SECONDS" -ge "$end" ] && break; sleep 1; done
    [ -n "$ip" ] || { say warn '  sin respuesta'; sleep "$interval"; continue; }
    gateway_ok || { say warn '  falla TLS'; sleep "$interval"; continue; }
    say ok "  IP $ip (pais $gl)"
    if same_ip "$ip" "$seen"; then same=$(( same + 1 )); say warn "  misma IP ($same/$tries)"
      [ "$same" -ge "$tries" ] && return 1; sleep "$ROTATE_COOLDOWN"; continue; fi
    same=0; seen=$ip; target_match "$ip" "$gl" || { sleep "$interval"; continue; }
    probe_ip; case $? in
      0) return 0 ;;
      1) burned=$(( burned + 1 )); say warn '  IP quemada'
         [ "$IP_FIND_MAX" -gt 0 ] && [ "$burned" -ge "$IP_FIND_MAX" ] && return 1
         if [ "$EGRESS" = PROXY ] && [ "$burned" -ge 6 ] && warp_installed; then say warn 'paso a WARP'; EGRESS=WARP; burned=0
         elif [ "$EGRESS" = PROXY ] && [ "$burned" -ge "${PROXY_ROT_MAX:-10}" ]; then burned=0
           if [ "${OPT_AUTO:-0}" != 1 ] && [ "${OPT_QUIET:-0}" != 1 ] && method_installed TOR && confirm 'Muchos proxies quemados. Paso la caceria a TOR?'; then
             say info '  paso a TOR en esta caceria.'; EGRESS=TOR; fi; fi ;;
      *) broken=$(( broken + 1 )); say err "  prueba rota ($broken/$PROBE_BROKEN_MAX)"; [ "$broken" -ge "$PROBE_BROKEN_MAX" ] && return 1; ;; esac
    sleep "$interval"; done; return 1; }
token_guard(){ local auth="$DATA_DIR/auth.json"
  if [ -e "$auth" ]; then [ "$(stat -c%s "$auth" 2>/dev/null || echo 0)" -ge 3 ] || return 0
    mkdir -p "$(dirname "$AUTH_SNAP")" && chmod 700 "$(dirname "$AUTH_SNAP")" 2>/dev/null || true
    (umask 077; cp -f "$auth" "$AUTH_SNAP" 2>/dev/null) && chmod 600 "$AUTH_SNAP" 2>/dev/null
  elif [ -s "$AUTH_SNAP" ]; then mkdir -p "$DATA_DIR" && cp -f "$AUTH_SNAP" "$auth" && chmod 600 "$auth" 2>/dev/null
    log 'tokens restaurados'; say warn 'auth.json restaurado.'; fi; }
line_class(){ printf '%s' "$1" | grep -Eiq "$PAT_TLS" && { echo rotate; return 0; }
  printf '%s' "$1" | grep -Eiq "$PAT_NOOP" && { echo noop; return 0; }
  printf '%s' "$1" | grep -Eiq "$PAT_ROTATE" && { echo rotate; return 0; }
  printf '%s' "$1" | grep -Eiq "$PAT_ASK" && { echo ask; return 0; }; return 0; }
limit_hit(){ local l c ask=1 now ts; now=$(date +%s)
  while IFS= read -r l; do
    ts=$(printf '%s' "$l" | sed -nE 's/.*timestamp=([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}).*/\1/p')
    [ -n "$ts" ] && [ -n "${LIMIT_T0:-}" ] && [[ $ts < $LIMIT_T0 ]] && continue
    c=$(line_class "$l"); [ -n "$c" ] || continue
    case $c in rotate) log "watch: rotate: ${l:0:150}"; return 0 ;;
      ask) if [ $(( now - $(cat "$ASK_LAST" 2>/dev/null || echo 0) )) -ge 600 ]; then log 'watch: ask'; ask=0; fi ;; esac
  done < <(printf '%s\n' "$1" | grep -Ei 'level=ERROR')
  [ "$ask" = 0 ] && return 2; return 1; }
rot_gate(){ local now t keep=(); now=$(date +%s)
  if [ -f "$ROT_LOG" ]; then while read -r t; do [[ $t =~ ^[0-9]+$ ]] && [ $(( now - t )) -lt $(( WATCH_STOP_MIN * 60 )) ] && keep+=("$t"); done < "$ROT_LOG"; fi
  [ "${#keep[@]}" -ge "$ROTATE_STOP_COUNT" ] && return 1
  keep+=("$now"); printf '%s\n' "${keep[@]}" > "$ROT_LOG"; }
watch_log(){ local start=$1 cur="" pos=0 f size hit; local -A bases=()
  for f in "$DATA_DIR"/log/*.log; do [ -f "$f" ] && bases[$f]=$(stat -c%s "$f" 2>/dev/null || echo 0); done
  LIMIT_T0=$(date -u -d "@$start" +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u +%Y-%m-%dT%H:%M:%S)
  while sleep 2; do f=$(ls -t "$DATA_DIR"/log/*.log 2>/dev/null | head -n1); [ -n "$f" ] || continue
    if [ "$f" != "$cur" ]; then cur=$f; if [ "$(stat -c%Y "$f" 2>/dev/null || echo 0)" -ge "$start" ]; then pos=${bases[$f]:-0}; else pos=$(stat -c%s "$f"); fi; fi
    size=$(stat -c%s "$f"); [ "$size" -gt "$pos" ] || continue
    limit_hit "$(tail -c +$(( pos + 1 )) "$f")"; hit=$?
    if [ "$hit" = 2 ]; then date +%s > "$ASK_LAST"; : > "$ASK_FLAG"; stop_opencode; exit 0
    elif [ "$hit" = 0 ]; then rot_gate || { : > "$STATE_DIR/watch.stopped"; stop_opencode; exit 0; }; : > "$LIMIT_FLAG"; stop_opencode; exit 0; fi
    pos=$size; done; }
kill_tree(){ local p=$1 sig=${2:-TERM} kid k
  while read -r k; do [ -n "$k" ] && [ "$k" != "$p" ] && kill_tree "$k" "$sig"; done < <(cat /proc/$p/task/$p/children 2>/dev/null | tr ' ' '\n')
  kill -s "$sig" "$p" 2>/dev/null; }
stop_opencode(){ local p; [ -s "$OC_PIDS" ] || return 0
  while read -r p; do [[ $p =~ ^[0-9]+$ ]] || continue
    kill_tree "$p" TERM; sleep 1; kill_tree "$p" KILL; done < "$OC_PIDS"; : > "$OC_PIDS"; }
resume_run(){ local folder=$1 msg=$RESUME_MSG a=()
  [ "$RESUME_MODE" = custom ] && [ -n "$RESUME_TEXT" ] && msg=$RESUME_TEXT
  [ "$RESUME_AUTO" = 1 ] && a=(--auto); export_proxy
  timeout -k 5 "$RESUME_TIMEOUT" bash -c 'cd "$1" && shift && exec "$@"' _ "$folder" "$WRAP" run "${a[@]}" -c "$msg" >"$STATE_DIR/resume.out" 2>"$STATE_DIR/resume.err"; local rc=$?
  [ "$rc" = 124 ] && return 124
  grep -Eiq "$OC_PAT|usage limit|out of usage|insufficient credits|payment required" "$STATE_DIR/resume.out" "$STATE_DIR/resume.err" 2>/dev/null && return 2
  return $rc; }
# pid_start <pid>: campo 22 de /proc/PID/stat (hora de arranque); con el pid evita matar un proceso reciclado.
pid_start(){ local s f; read -r s 2>/dev/null < "/proc/$1/stat" || return 1; read -ra f <<< "${s##*) }"; printf '%s' "${f[19]}"; }
other_open(){ local p st; [ -s "$LOCK" ] || return 1; read -r p st < "$LOCK" || return 1
  [[ $p =~ ^[0-9]+$ ]] && [ "$p" != "$$" ] || return 1
  kill -0 "$p" 2>/dev/null || return 1
  [ -z "$st" ] || [ "$(pid_start "$p")" = "$st" ]; }
lock_take(){ local st; st=$(pid_start "$$"); printf '%s %s\n' "$$" "$st" > "$LOCK"; LOCKED=1; }
lock_free(){ local p; if [ "${LOCKED:-0}" = 1 ] && [ -s "$LOCK" ]; then read -r p _ < "$LOCK" || true; [ "$p" = "$$" ] && rm -f "$LOCK"; fi; LOCKED=0; return 0; }
# other_window_check: otra ventana de oci ya tiene opencode abierto. OPEN sigue igual, CLOSE la cierra, ASK pregunta.
other_window_check(){ local c=${OC_OTHER_WINDOW:-OPEN} to
  other_open || return 0
  [ "${OPT_AUTO:-0}" = 1 ] && [ "$c" = ASK ] && c=OPEN
  if [ "$c" = ASK ]; then
    if [ ! -t 0 ] || [ ! -t 1 ]; then c=OPEN; else
      reset_items; item 'Cerrar la otra y seguir' '' 'Detiene el opencode de la otra ventana.'; item 'Abrir igual' '' 'Dos opencode a la vez.'; item 'Salir' '' 'No hacer nada.'
      SEL=0; menu 'opencode ya abierto en otra ventana'; case $MRES in 0) c=CLOSE;; 1) c=OPEN;; *) return 1;; esac; fi; fi
  if [ "$c" = CLOSE ]; then log 'otra ventana: se cierra su opencode (OC_OTHER_WINDOW=CLOSE)'; stop_opencode
  else log 'otra ventana: abro igual'; fi; return 0; }
CRASH_STREAK=0; CRASH_LAST=0
# crash_retry <rc>: 0 = reintentar en la misma ruta, 1 = 3 caidas en 10 min (parar), 2 = NONE (no reintentar)
crash_retry(){ local now wait; now=$(date +%s)
  [ $(( now - CRASH_LAST )) -gt 600 ] && CRASH_STREAK=0
  CRASH_LAST=$now; CRASH_STREAK=$(( CRASH_STREAK + 1 ))
  log "opencode error: codigo $1 racha $CRASH_STREAK egress=$EGRESS"
  if [ "$CRASH_STREAK" -gt 2 ]; then say err "opencode fallo $CRASH_STREAK veces en 10 minutos; no lo reinicio en bucle. Detalle en $LOG."; return 1; fi
  [ "$EGRESS" = NONE ] && return 2
  wait=$(( CRASH_STREAK * 2 ))
  say warn "salida $1; reintento $CRASH_STREAK de 2 en la misma ruta en ${wait}s"; sleep "$wait"; return 0; }
run_session(){ local folder=$1; shift
  other_window_check || return 1
  lock_take; _run_session_inner "$folder" "$@"; local rc=$?; lock_free; return $rc; }
_run_session_inner(){ local folder=$1; shift; local cont="" start rc wpid=0
  [ -d "$folder" ] || { say err "no existe: $folder"; return 1; }
  printf '%s' "$folder" > "$LAST_FOLDER"
  declare -F modes_export >/dev/null 2>&1 && modes_export
  [ "$ROUTE_READY" != 1 ] && ! egress_up && { say err "$EGRESS no levanto${EGRESS_ERR:+: $EGRESS_ERR}."; return 1; }
  while :; do rm -f "$LIMIT_FLAG" "$ASK_FLAG" "$STATE_DIR/watch.stopped"; token_guard; export_proxy; start=$(date +%s); wpid=""
    [ "$WATCH" = 1 ] && { watch_log "$start" & wpid=$!; }
    ( cd "$folder" && echo $BASHPID > "$OC_PIDS" && exec "$WRAP" ${cont:+-c} "$@" ); rc=$?
    : > "$OC_PIDS"; [ -n "$wpid" ] && { kill "$wpid" 2>/dev/null; wait "$wpid" 2>/dev/null; }; log "salida rc=$rc"
    if [ -f "$STATE_DIR/watch.stopped" ]; then rm -f "$STATE_DIR/watch.stopped"; say warn 'tope de rotaciones.'; return 0; fi
    if [ -f "$ASK_FLAG" ]; then rm -f "$ASK_FLAG"
      if [ "${OPT_AUTO:-0}" = 1 ] || ask_rotate; then
        rot_gate || { say warn 'tope de rotaciones.'; return 0; }
        : > "$LIMIT_FLAG"
      else cont=1; continue; fi; fi
    if [ -f "$LIMIT_FLAG" ]; then
      rm -f "$LIMIT_FLAG"; stop_opencode
      [ "$AUTO_ROTATE" != 1 ] && { say warn 'limite: usa Nueva IP.'; return 0; }
      say warn 'limite: rotando y reanudando...'
      egress_new || { say err 'sin ruta nueva.'; return 1; }
      say ok "ruta nueva: $(current_ip)"
      resume_run "$folder"; rc=$?
      [ "$rc" = 2 ] || [ "$rc" = 124 ] && { say warn 'IP nueva tambien limitada.'; cont=1; continue; }
      cont=1; continue; fi
    case $rc in 0|130|143) return 0 ;; esac
    crash_retry "$rc"; case $? in
      1) return 1 ;;
      2) say warn "salida $rc (conexion directa: sin reintento)."; return 0 ;; esac
    resume_run "$folder" >/dev/null 2>&1; rc=$?
    [ "$rc" = 2 ] && { : > "$LIMIT_FLAG"; cont=1; continue; }
    cont=1; done; }
ask_rotate(){ local ans=""; printf '\nLimite de tasa. Rotar? [s/N] '; IFS= read -t 60 -r ans || true
  [[ ${ans,,} == s || ${ans,,} == si || ${ans,,} == sí || ${ans,,} == y || ${ans,,} == yes ]]; }
egress_new(){ hunt_new; }
rotar(){ case $EGRESS in AUTO|ASK) egress_auto WARP TOR PROXY;; *) egress_new;; esac; }
setup_all(){ ensure_deps; declare -F backup_create_quiet >/dev/null 2>&1 && backup_create_quiet
  FORCE="$FORCE" ob_install "${TARGET_VER:-}" || return 1
  warp_installed || { say info 'WARP no instalado: instalando warp-plus...'; install_warp && { log 'warp-plus instalado'; say ok 'WARP (warp-plus) instalado'; } || say warn "warp-plus no instalado (${WARP_FETCH_ERR:-fallo}); seguire con Tor y proxies."; }
  usque_installed || { say info 'Instalando usque (WARP MASQUE)...'; install_usque && { log 'usque instalado'; say ok 'WARP (usque) instalado'; } || say warn "usque no instalado (opcional): ${WARP_FETCH_ERR:-fallo}"; }
  [ -n "$OCI_SELF" ] && [ -f "$OCI_SELF" ] && { cp -f "$OCI_SELF" "$STATE_DIR/oci.sh" 2>/dev/null; chmod 755 "$STATE_DIR/oci.sh" 2>/dev/null; }
  [ -n "$OCB_LIB" ] && [ -f "$OCB_LIB" ] && { mkdir -p "$HOME/.opencode"; cp -f "$OCB_LIB" "$HOME/.opencode/ocb.sh" 2>/dev/null; }
  modes_self_install; maint_self_install
  declare -F md_install_all >/dev/null 2>&1 && { md_install_all >/dev/null 2>&1 || true; modes_apply_default >/dev/null 2>&1 || true; }
  cfg_set SETUP_DONE 1; SETUP_DONE=1; write_cmd; log 'instalacion completa'; }
modes_self_install(){ local src; [ -n "${MODES_LIB:-}" ] && [ -f "$MODES_LIB" ] || return 0
  src=$(readlink -f "$MODES_LIB" 2>/dev/null || printf '%s' "$MODES_LIB")
  mkdir -p "$STATE_DIR" "$HOME/.opencode" 2>/dev/null
  [ "$src" = "$(readlink -f "$STATE_DIR/modes.sh" 2>/dev/null || printf '%s' "$STATE_DIR/modes.sh")" ] || cp -f "$src" "$STATE_DIR/modes.sh" 2>/dev/null
  [ "$src" = "$(readlink -f "$HOME/.opencode/modes.sh" 2>/dev/null || printf '%s' "$HOME/.opencode/modes.sh")" ] || cp -f "$src" "$HOME/.opencode/modes.sh" 2>/dev/null
  return 0; }
maint_self_install(){ local src; [ -n "${MAINT_LIB:-}" ] && [ -f "$MAINT_LIB" ] || return 0
  src=$(readlink -f "$MAINT_LIB" 2>/dev/null || printf '%s' "$MAINT_LIB")
  mkdir -p "$STATE_DIR" "$HOME/.opencode" 2>/dev/null
  [ "$src" = "$(readlink -f "$STATE_DIR/maint.sh" 2>/dev/null || printf '%s' "$STATE_DIR/maint.sh")" ] || cp -f "$src" "$STATE_DIR/maint.sh" 2>/dev/null
  [ "$src" = "$(readlink -f "$HOME/.opencode/maint.sh" 2>/dev/null || printf '%s' "$HOME/.opencode/maint.sh")" ] || cp -f "$src" "$HOME/.opencode/maint.sh" 2>/dev/null
  return 0; }
uninstall_modes(){ declare -F modes_reset_default >/dev/null 2>&1 && modes_reset_default
  declare -F md_remove_all >/dev/null 2>&1 && { md_remove_all >/dev/null 2>&1 || true; }
  modes_set_active '' 2>/dev/null || true; }
dev_pull(){ local s0 s1 st f src
  [ -f "$STATE_DIR/oci.sh" ] && [ -n "${OCI_SELF:-}" ] && [ -f "$OCI_SELF" ] || return 0
  s0=$(readlink -f "$STATE_DIR/oci.sh" 2>/dev/null || printf '%s' "$STATE_DIR/oci.sh")
  s1=$(readlink -f "$OCI_SELF" 2>/dev/null || printf '%s' "$OCI_SELF")
  [ "$s0" != "$s1" ] || return 0
  st=$(mk_tmpdir "${TMPDIR:-/tmp}") || return 1
  cp -f "$OCI_SELF" "$st/oci.sh" || { rm -rf "$st"; return 1; }
  for f in modes.sh maint.sh ocb.sh ui.sh; do
    src="${OCI_SELF%/*}/$f"; [ -f "$src" ] && cp -f "$src" "$st/$f"
  done
  cp -f "$STATE_DIR/oci.sh" "$STATE_DIR/oci.sh.bak" 2>/dev/null
  cp -f "$st/oci.sh" "$STATE_DIR/oci.sh"; chmod 755 "$STATE_DIR/oci.sh" 2>/dev/null
  for f in modes.sh maint.sh; do [ -f "$st/$f" ] && cp -f "$st/$f" "$STATE_DIR/$f"; done
  mkdir -p "$HOME/.opencode" 2>/dev/null
  for f in ocb.sh ui.sh; do [ -f "$st/$f" ] && cp -f "$st/$f" "$HOME/.opencode/$f"; done
  rm -rf "$st"; log 'dev: motor actualizado desde el repo'; return 0; }
write_cmd(){ [ -n "$PREFIX" ] || return 1; mkdir -p "$PREFIX/bin" || return 1
  local p d="$STATE_DIR/oci.sh"
  printf '#!/usr/bin/env bash\nexec bash "%s" "$@"\n' "$d" > "$PREFIX/bin/oci"; chmod 755 "$PREFIX/bin/oci"
  # accesos directos: opencode-tor / opencode-warp / opencode-proxy abren opencode aqui con esa ruta
  for p in warp tor proxy; do
    printf '#!/usr/bin/env bash\nexec bash "%s" --preset %s -- "$@"\n' "$d" "${p^^}" > "$PREFIX/bin/opencode-$p"; chmod 755 "$PREFIX/bin/opencode-$p"; done
  return 0; }
uninstall_all(){ confirm 'Quitar oci y opencode?' || return 0; declare -F backup_create_quiet >/dev/null 2>&1 && backup_create_quiet; uninstall_modes; ob_uninstall; [ -n "$PREFIX" ] && rm -f "$PREFIX/bin/oci" "$PREFIX/bin/opencode-warp" "$PREFIX/bin/opencode-tor" "$PREFIX/bin/opencode-proxy"; rm -rf "$STATE_DIR/auth_snapshot"; cfg_set SETUP_DONE 0; say ok desinstalado; }
status_menu(){ local st
  while :; do reset_items
    st=$([ -x "$REAL_BIN" ] && echo "instalado $(installed_version)" || echo 'no instalado')
    item 'opencode' "$st" 'Binario y parche.'; item 'glibc' "$(find_loader >/dev/null && echo ok || echo ausente)" 'Loader.'
    item 'WARP' "$(warp_engine_desc)" 'Enter para instalar lo que falte.'
    item 'Shim' "$([ -f "$SHIM" ] && echo ok || echo ausente)" 'Seccomp.'
    item 'Lanzador' "$([ -f "$WRAP" ] && echo ok || echo ausente)" "$WRAP"; item 'Volver' '' ''
    SEL=0; menu Estado; [ "$MRES" -lt 0 ] && return 0
    case $MRES in 2) warp_install_missing && say ok 'ya esta' || say err fallo; pause;; 5) return 0;; *) pause;; esac; done; }
warp_engine_desc(){ local d=''; warp_installed && d='warp-plus'; usque_installed && d="${d:+$d + }usque"; printf '%s' "${d:-no}"; }
warp_install_missing(){ local r=0; warp_installed || { install_warp || r=1; }; usque_installed || { install_usque || r=1; }; return $r; }
settings_menu(){ local i idx=()
  while :; do reset_items; idx=()
    for i in "${!SK[@]}"; do [ "${SG[i]}" = Logs ] && continue; item "${SL[i]}" "${!SK[i]}" "${SH[i]}"; idx+=("$i"); done
    item 'Volver' '' ''; SEL=0; menu Ajustes
    [ "$MRES" -lt 0 ] && return 0; [ "$MRES" -ge "${#idx[@]}" ] && return 0
    i=${idx[MRES]}
    case ${ST[i]} in bool) cfg_set "${SK[i]}" $(( 1 - ${!SK[i]} ));;
      enum) local -a o; IFS=, read -ra o <<< "${SO[i]}"; local nx=0 j
        for ((j=0;j<${#o[@]};j++)); do [ "${o[j]}" = "${!SK[i]}" ] && nx=$(( (j+1) % ${#o[@]} )); done; cfg_set "${SK[i]}" "${o[nx]}";;
      *) ask "${SL[i]}" "${!SK[i]}" && { [ "$ANSWER" = - ] && ANSWER=""
           if [ "${SK[i]}" = OC_MODE ] && [ -n "$ANSWER" ] && declare -F md_install >/dev/null 2>&1 && md_valid "$ANSWER"; then md_install "$ANSWER" >/dev/null 2>&1 || true; fi
           cfg_set "${SK[i]}" "$ANSWER"; };; esac
    load_cfg
    if [ "${SK[i]}" = OC_MODE ] && declare -F modes_apply_default >/dev/null 2>&1; then modes_apply_default || true; fi
  done; }
support_report(){ local dir="$STATE_DIR/reports" f; mkdir -p "$dir"; f="$dir/support-$(date +%Y%m%d-%H%M%S).txt"
  { echo "oci $VERSION"; date -Iseconds; uname -a; echo "opencode: $(installed_version)"; echo "interp: $(elf_interp "$REAL_BIN" 2>/dev/null)"
    echo "warp: $(warp_installed && echo si || echo no)"; echo '--- doctor'; doctor; echo '--- config'; grep -v -i 'token\|password' "$CONF" 2>/dev/null
    echo '--- log'; if [ "$LOG_MASK_IP" = 1 ]; then tail -n 200 "$LOG" 2>/dev/null | sed -E 's/([0-9]+\.[0-9]+\.[0-9]+)\.[0-9]+/\1.x/g'; else tail -n 200 "$LOG" 2>/dev/null; fi
  } | sed -E 's#(://)[^/@ ]+@#\1***@#g; s/(Bearer +)[A-Za-z0-9._~+/=-]{12,}/\1<token>/g' > "$f"
  chmod 600 "$f"; say ok "informe: $f"; pause; }
main_menu(){ local folder=$1
  while :; do reset_items
    item 'Nueva IP y abrir' '' 'Rota y abre.'; item 'Abrir opencode' '' 'Ruta actual.'; item 'Cambiar IP' '' 'Solo rota.'; item 'Volver' '' ''
    SEL=0; menu "Sesion - $folder" "egress: $EGRESS"
    case $MRES in 0) ROUTE_READY=0; rotar && { ROUTE_READY=1; run_session "$folder"; } || { say err 'sin ruta.'; pause; };;
      1) ROUTE_READY=0; run_session "$folder";; 2) rotar && say ok "ruta: $(current_ip)" || say err 'sin ruta.'; pause;; *) return 0;; esac; done; }
launch(){ ask 'Carpeta' "$PWD" || return 0
  [ -d "$ANSWER" ] || { say err "no es carpeta: $ANSWER"; pause; return 0; }
  [ -x "$REAL_BIN" ] || { setup_all || { pause; return 0; }; }
  case $EGRESS in
    ASK) reset_items; item WARP '' WARP; item TOR '' Tor; item PROXY '' Proxies; item NONE '' Directo
      SEL=0; menu 'Ruta'; case $MRES in 0) EGRESS=WARP;; 1) EGRESS=TOR;; 2) EGRESS=PROXY;; 3) EGRESS=NONE;; *) return 0;; esac;;
    AUTO) egress_auto WARP TOR PROXY NONE || { say err 'sin ruta.'; pause; return 0; }; ROUTE_READY=1;;
  esac
  main_menu "$ANSWER"; }
home(){ local st mb
  while :; do reset_items; st=$([ -x "$REAL_BIN" ] && installed_version || echo pendiente)
    mb=''; declare -F md_count >/dev/null 2>&1 && mb="$(modes_badge)"
    item 'Instalar o actualizar' "$st" 'Descarga, parchea, instala.'
    item 'Reparar' '' 'Reparcha y regenera.'
    item 'Abrir opencode' '' 'Carpeta y ruta.'
    item 'Modos de trabajo' "$mb" 'Hacker, jailbreak, pentest, devops...'
    item 'Mantenimiento' '' 'Copia, restauracion, limpieza, registro.'
    item 'Estado' '' 'Componentes.'
    item 'Diagnostico' '' 'Comprobaciones.'
    item 'Ajustes' '' 'Opciones.'
    item 'Informe' '' 'Para pedir ayuda.'
    item 'Desinstalar' '' ''
    item 'Salir' '' ''
    SEL=0; menu "OpenCode Infinite $VERSION" "egress: $EGRESS"
    case $MRES in 0) setup_all && { say ok "listo $(installed_version)"; pause; };; 1) ob_repair && { modes_self_install; say ok reparado; pause; };;
      2) launch;; 3) if declare -F modes_menu >/dev/null 2>&1; then modes_menu; else say warn 'modes.sh ausente: reinstala con el instalador'; pause; fi;;
      4) if declare -F maintenance_menu >/dev/null 2>&1; then maintenance_menu; else say warn 'maint.sh ausente: reinstala con el instalador'; pause; fi;;
      5) status_menu;; 6) doctor; pause;; 7) settings_menu;; 8) support_report;; 9) uninstall_all;; *) return 0;; esac
    load_cfg; done; }
doctor(){ local r=0 m; ob_doctor; r=$?
  warp_installed && printf '  ok      warp-plus\n' || printf '  aviso   warp-plus ausente (oci --install-warp)\n'
  usque_installed && printf '  ok      usque (%s)\n' "${USQUE_MODE:-http-proxy}${USQUE_HTTP2:+ http2}" || printf '  aviso   usque ausente (oci --install-usque)\n'
  for m in tor privoxy gzip; do need_cmd "$m" || printf '  aviso   %s ausente\n' "$m"; done
  if declare -F md_count >/dev/null 2>&1; then printf '  ok      modos: %s/%s instalados%s\n' "$(md_installed_count)" "$(md_count)" "${OC_MODE:+ (por defecto: $OC_MODE)}"
  else printf '  aviso   modos: falta bin/modes.sh\n'; fi
  if declare -F backup_latest >/dev/null 2>&1; then local bk; bk=$(backup_latest 2>/dev/null) || bk=''
    if [ -n "$bk" ]; then printf '  ok      copias: %s (%s)\n' "$(ls -1 "$(backup_dir)"/oci-backup-*.tgz 2>/dev/null | wc -l | tr -d ' ')" "${bk##*/}"
    else printf '  aviso   sin copias de seguridad (oci --backup)\n'; fi
  else printf '  aviso   falta bin/maint.sh\n'; fi
  if declare -F clean_targets >/dev/null 2>&1; then local cn; cn=$(clean_targets | grep -c . || true); [ "$cn" -gt 0 ] && printf '  aviso   limpieza pendiente: %s elementos (oci --clean)\n' "$cn"; fi
  return $r; }
print_help(){ cat <<EOF
oci $VERSION - OpenCode Infinite para Termux (nativo)

  oci                menu
  oci --install      instala opencode y WARP
  oci --update       actualiza
  oci --repair       repara
  oci --doctor       diagnostico
  oci --auto         instala si falta y abre sesion
  oci --new-ip       rota y sale
  oci --run [args]   opencode aqui
  oci --modes [SUB]  modos de trabajo: list|install|remove|use|menu
  oci --backup       copia config, modos y sesion (.tgz)
  oci --restore [F]  restaura una copia (por defecto la ultima)
  oci --clean        borra temporales, informes y copias viejas
  oci --log [N]      ultimas N lineas del registro (40)
  oci --install-dev  instala/actualiza desde el repo clonado
  oci --preset NAME  WARP|TOR|PROXY|NONE
  oci --install-warp instala warp-plus
  oci --install-usque instala usque (WARP MASQUE)
  oci --fix-seccomp  instala el shim
  oci --target VER   version concreta
  oci --force        reinstala
  oci --skip-checksum omite la verificacion sha512
  oci --dry-run      simula sin ejecutar
  oci --quiet        salida minima
  oci --status       estado de componentes
  oci --uninstall    quita todo
  oci -V             version
EOF
}
cleanup(){ [ -t 1 ] && printf '%s[?25h%s[0m' "$ESC" "$ESC"; lock_free; [ "${ROUTE_OWNED:-0}" = 1 ] || return 0
  tor_stop 2>/dev/null || true; warp_stop 2>/dev/null || true; }
trap cleanup EXIT
if [ -z "${OCI_NO_MAIN:-}" ]; then
  OPT_QUIET=0; OPT_AUTO=0; PRESET=""; NEWIP=0; RUN=0; RA=(); TARGET_VER=""; ACTION=""; MODES=""; MA=(); RESTORE=""; LOGN=""; DEVMODE=0
  while [ $# -gt 0 ]; do case $1 in
    -h|--help) print_help; exit 0;; -V|--version) echo "$VERSION"; exit 0;;
    --auto) OPT_AUTO=1;; --quiet) OPT_QUIET=1;; --dry-run) DRY=1;; --force) FORCE=1;; --skip-checksum) SKIP_SUM=1;;
    --new-ip) NEWIP=1;; --target) TARGET_VER=${2:-}; shift;;
    --install|--update|--repair|--doctor|--install-warp|--install-usque|--fix-seccomp|--uninstall|--status) ACTION=$1;;
    --modes) shift; MODES=1; while [ $# -gt 0 ]; do case $1 in -*) break;; *) MA+=("$1"); shift;; esac; done; break;;
    --backup) ACTION=--backup;;
    --restore) shift; if [ $# -gt 0 ]; then case $1 in -*) ;; *) RESTORE=$1; shift;; esac; fi; ACTION=--restore;;
    --clean) ACTION=--clean;;
    --log) shift; if [ $# -gt 0 ]; then case $1 in [0-9]*) LOGN=$1; shift;; esac; fi; ACTION=--log;;
    --install-dev) DEVMODE=1; ACTION=--install;;
    --run) RUN=1; shift; RA+=("$@"); break;; --preset) PRESET=${2:-}; shift;;
    --) shift; RA+=("$@"); break;; -*) echo "opcion desconocida: $1" >&2; exit 2;; *) RA+=("$1");; esac; shift; done
  load_cfg
  case $ACTION in
    --install) [ "$DEVMODE" = 1 ] && dev_pull
      setup_all && { say ok listo; exit 0; }; exit 1;;
    --update) ob_update && { cfg_set SETUP_DONE 1; modes_self_install; maint_self_install; write_cmd; exit 0; }; exit 1;;
    --repair) ob_repair && { modes_self_install; maint_self_install; }; exit $?;; --doctor) doctor; exit $?;;
    --backup) have_maint || { say err 'falta bin/maint.sh; reinstala con el instalador'; exit 1; }
      f=$(backup_create) && { say ok "copia: $f"; exit 0; } || { say err 'no se pudo crear la copia'; exit 1; };;
    --restore) have_maint || { say err 'falta bin/maint.sh; reinstala con el instalador'; exit 1; }
      backup_restore "${RESTORE:-latest}"; exit $?;;
    --clean) have_maint || { say err 'falta bin/maint.sh; reinstala con el instalador'; exit 1; }
      clean_cli; exit 0;;
    --log) have_maint || { say err 'falta bin/maint.sh; reinstala con el instalador'; exit 1; }
      log_show "${LOGN:-40}"; exit 0;;
    --install-warp) install_warp && { say ok instalado; exit 0; }; say err "warp-plus no instalado: ${WARP_FETCH_ERR:-fallo}"; exit 1;;
    --install-usque) install_usque && { say ok instalado; exit 0; }; say err "usque no instalado: ${WARP_FETCH_ERR:-fallo}"; exit 1;;
    --fix-seccomp) ensure_shim && { write_wrapper; say ok 'shim instalado'; exit 0; }; exit 1;;
    --uninstall) declare -F backup_create_quiet >/dev/null 2>&1 && backup_create_quiet; uninstall_modes; ob_uninstall; [ -n "$PREFIX" ] && rm -f "$PREFIX/bin/oci" "$PREFIX/bin/opencode-warp" "$PREFIX/bin/opencode-tor" "$PREFIX/bin/opencode-proxy"; rm -rf "$STATE_DIR/auth_snapshot"; cfg_set SETUP_DONE 0; say ok desinstalado; exit 0;;
    --status) status_menu; exit 0;; esac
  if [ -n "$MODES" ]; then have_modes || { say err 'falta bin/modes.sh; reinstala con el instalador'; exit 1; }
    if [ ${#MA[@]} -eq 0 ]; then modes_cli menu; else modes_cli "${MA[@]}"; fi; exit $?; fi
  SEL=0; MRES=0; ROUTE_READY=0
  if [ -n "$PRESET" ]; then EGRESS=${PRESET^^}; case $EGRESS in WARP|TOR|PROXY|NONE) ;; *) exit 2;; esac
    [ -x "$REAL_BIN" ] || setup_all; egress_up || { say err "$EGRESS no levanto${EGRESS_ERR:+: $EGRESS_ERR}."; exit 1; }; ROUTE_READY=1
    run_session "$PWD" "${RA[@]}"; exit $?; fi
  if [ "$RUN" = 1 ]; then [ -x "$REAL_BIN" ] || setup_all
    [ "$NEWIP" = 1 ] && { egress_new || exit 1; ROUTE_READY=1; }
    run_session "$PWD" "${RA[@]}"; exit $?; fi
  if [ "$OPT_AUTO" = 1 ]; then [ -x "$REAL_BIN" ] || setup_all || exit 1
    ROUTE_READY=0; egress_auto WARP TOR PROXY NONE && ROUTE_READY=1
    [ "$ROUTE_READY" = 1 ] || { say err 'sin ruta.'; exit 1; }
    folder=$(cat "$LAST_FOLDER" 2>/dev/null); [ -d "${folder:-}" ] || folder=$HOME
    run_session "$folder"; exit $?; fi
  if [ "$NEWIP" = 1 ]; then
    if [ "$EGRESS" = AUTO ] || [ "$EGRESS" = ASK ]; then egress_auto WARP TOR PROXY || { say err 'ninguna ruta levanto (WARP, TOR, PROXY).'; exit 1; }
    else egress_up || { say err "$EGRESS no levanto${EGRESS_ERR:+: $EGRESS_ERR}."; exit 1; }; egress_new || exit 1; fi
    say ok "ruta: $(current_ip)"; exit 0; fi
  if [ ! -t 0 ] || [ ! -t 1 ]; then say err 'se necesita una terminal interactiva; usa --auto, --run o --new-ip.'; exit 2; fi
  home
fi
