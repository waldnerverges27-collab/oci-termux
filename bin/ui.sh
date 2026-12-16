#!/usr/bin/env bash
# ui - progreso y dibujo para oci. MIT.
# Uso: . ui.sh  (solo necesita coreutils/curl; sin TTY o con OCI_NO_ANIM=1
# o OCI_ASCII=1 degrada a texto plano legible en registros).

UI_TTY=0; [ -t 1 ] && UI_TTY=1
UI_ANIM=0
[ "$UI_TTY" = 1 ] && [ "${TERM:-dumb}" != dumb ] && [ "${OCI_NO_ANIM:-0}" != 1 ] && UI_ANIM=1

UI_UTF=0
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) UI_UTF=1 ;; esac
if [ "$UI_UTF" = 0 ] && [ -z "${LC_ALL:-}${LC_CTYPE:-}${LANG:-}" ] && command -v locale >/dev/null 2>&1; then
  [ "$(locale charmap 2>/dev/null)" = UTF-8 ] && UI_UTF=1
fi
[ "${OCI_ASCII:-0}" = 1 ] && UI_UTF=0

ui_apply_colors(){ UI_C=0
  if [ -z "${NO_COLOR:-}" ]; then
    case "${OCUI_COLOR:-auto}" in
      on) UI_C=1 ;;
      off) UI_C=0 ;;
      *) [ "$UI_TTY" = 1 ] && UI_C=1 ;;
    esac
  fi
  if [ "$UI_C" = 1 ]; then
    UI_RST=$'\e[0m'; UI_B=$'\e[1m'; UI_DIM=$'\e[2m'
    UI_CY=$'\e[36m'; UI_GR=$'\e[32m'; UI_YL=$'\e[33m'; UI_RD=$'\e[31m'
  else
    UI_RST=""; UI_B=""; UI_DIM=""; UI_CY=""; UI_GR=""; UI_YL=""; UI_RD=""
  fi; }
ui_apply_colors

if [ "$UI_UTF" = 1 ]; then
  UI_OK="✔"; UI_NO="✗"; UI_WARN="!"; UI_DOT="▸"
  UI_BAR_F="█"; UI_BAR_E="░"; UI_RULE="────────────────────────────────────────────"
  UI_SPIN=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
else
  UI_OK="ok"; UI_NO="X"; UI_WARN="!"; UI_DOT=">"
  UI_BAR_F="#"; UI_BAR_E="-"; UI_RULE="--------------------------------------------"
  UI_SPIN=( '|' '/' '-' '\' )
fi

UI_TOTAL_T0=$(date +%s)
UI_SPIN_PID=""; UI_SPIN_MSG=""; UI_SPIN_T0=0
UI_DL_PID=""
UI_STEP_NO=0; UI_STEP_TOTAL=0; UI_STEP_TITLE=""; UI_STEP_T0=0
UI_CAPTURE=""

ui_cols(){ local c=${COLUMNS:-}
  case $c in ''|*[!0-9]*) c=0 ;; esac
  [ "$c" = 0 ] && c=$(tput cols 2>/dev/null || true)
  case $c in ''|*[!0-9]*) c=80 ;; esac
  [ "$c" -lt 44 ] && c=44; [ "$c" -gt 110 ] && c=110
  printf '%s' "$c"; }
ui_time(){ local s=${1:-0}; case $s in ''|*[!0-9]*) s=0 ;; esac
  if [ "$s" -ge 60 ]; then printf '%dm%02ds' $(( s / 60 )) $(( s % 60 )); else printf '%ds' "$s"; fi; }
ui_clock(){ local s=${1:-0}; case $s in ''|*[!0-9]*) s=0 ;; esac; printf '%d:%02d' $(( s / 60 )) $(( s % 60 )); }
ui_human(){ local b=${1:-0} i=0 frac=0; local -a u=(B KB MB GB TB)
  case $b in ''|*[!0-9]*) b=0 ;; esac
  while [ "$b" -ge 1024 ] && [ "$i" -lt 4 ]; do
    frac=$(( (b % 1024) * 10 / 1024 )); b=$(( b / 1024 )); i=$(( i + 1 )); done
  if [ "$i" = 0 ]; then printf '%s %s' "$b" "${u[0]}"; else printf '%s.%s %s' "$b" "$frac" "${u[$i]}"; fi; }
ui_bar(){ local pct=${1:-0} w=${2:-20} i fill out=""
  case $pct in ''|*[!0-9]*) pct=0 ;; esac
  [ "$pct" -lt 0 ] && pct=0; [ "$pct" -gt 100 ] && pct=100
  fill=$(( pct * w / 100 ))
  for ((i = 0; i < fill; i++)); do out+="$UI_BAR_F"; done
  for ((i = fill; i < w; i++)); do out+="$UI_BAR_E"; done
  printf '%s' "$out"; }

ui_banner(){ local title=$1 sub=${2:-}
  printf '\n  %s%s%s\n' "$UI_B" "$title" "$UI_RST"
  [ -n "$sub" ] && printf '  %s%s%s\n' "$UI_DIM" "$sub" "$UI_RST"
  printf '  %s%s%s\n\n' "$UI_DIM" "$UI_RULE" "$UI_RST"; }
ui_finish(){ local msg=$1 el=$(( $(date +%s) - UI_TOTAL_T0 ))
  printf '\n  %s%s%s %s%s%s %s(%s)%s\n' "$UI_GR" "$UI_OK" "$UI_RST" "$UI_B" "$msg" "$UI_RST" "$UI_DIM" "$(ui_time "$el")" "$UI_RST"; }

ui_say(){ printf '  %s\n' "$*"; }
ui_sub(){ printf '     %s\n' "$*"; }
ui_ok(){ printf '     %s%s%s %s\n' "$UI_GR" "$UI_OK" "$UI_RST" "$*"; }
ui_bad(){ printf '     %s%s%s %s\n' "$UI_RD" "$UI_NO" "$UI_RST" "$*" >&2; }
ui_warn(){ printf '     %s%s%s %s\n' "$UI_YL" "$UI_WARN" "$UI_RST" "$*" >&2; }

ui_step_begin(){ UI_STEP_NO=${1:-0}; UI_STEP_TOTAL=${2:-0}; UI_STEP_TITLE=${3:-}; UI_STEP_T0=$(date +%s)
  printf '\n  %s%s [%s/%s] %s%s\n' "$UI_B" "$UI_DOT" "$UI_STEP_NO" "$UI_STEP_TOTAL" "$UI_STEP_TITLE" "$UI_RST"; }
ui_step_end(){ local note=${1:-} el=$(( $(date +%s) - UI_STEP_T0 )) suf=""
  [ -n "$note" ] && suf=" - $note"
  printf '  %s%s%s [%s%s%s/%s] %s%s %s(%s)%s%s\n' "$UI_GR" "$UI_OK" "$UI_RST" "$UI_GR" "$UI_STEP_NO" "$UI_RST" "$UI_STEP_TOTAL" "$UI_B" "$UI_STEP_TITLE" "$UI_DIM" "$(ui_time "$el")" "$UI_RST" "$suf"; }
ui_step_fail(){ local note=${1:-} suf=""
  [ -n "$note" ] && suf=" - $note"
  printf '  %s%s%s [%s%s%s/%s] %s%s%s%s\n' "$UI_RD" "$UI_NO" "$UI_RST" "$UI_RD" "$UI_STEP_NO" "$UI_RST" "$UI_STEP_TOTAL" "$UI_B" "$UI_STEP_TITLE" "$UI_RST" "$suf" >&2; }

ui_spin_start(){ UI_SPIN_MSG=${1:-trabajando}; UI_SPIN_T0=$(date +%s)
  if [ "$UI_ANIM" != 1 ]; then printf '     %s... ' "$UI_SPIN_MSG"; return 0; fi
  local t0=$UI_SPIN_T0 n=${#UI_SPIN[@]}
  {
    i=0
    while :; do
      el=$(( $(date +%s) - t0 ))
      printf '\r\e[K     %s%s%s %s %s(%s)%s' "$UI_CY" "${UI_SPIN[i]}" "$UI_RST" "$UI_SPIN_MSG" "$UI_DIM" "$(ui_time "$el")" "$UI_RST"
      i=$(( (i + 1) % n )); sleep 0.1
    done
  } &
  UI_SPIN_PID=$!
  disown "$UI_SPIN_PID" 2>/dev/null || true; }
ui_spin_finish(){ local mark=$1 color=$2 note=${3:-} el suf=""
  if [ -n "$UI_SPIN_PID" ]; then
    kill "$UI_SPIN_PID" 2>/dev/null; wait "$UI_SPIN_PID" 2>/dev/null; UI_SPIN_PID=""
    el=$(( $(date +%s) - UI_SPIN_T0 ))
    [ -n "$note" ] && suf=" - $note"
    [ "$el" -ge 2 ] && suf="$suf ($(ui_time "$el"))"
    printf '\r\e[K     %s%s%s %s%s%s\n' "$color" "$mark" "$UI_RST" "$UI_SPIN_MSG" "$UI_DIM" "$suf$UI_RST"
  else
    printf '%s\n' "${note:-ok}"; fi; }
ui_spin_done(){ ui_spin_finish "$UI_OK" "$UI_GR" "${1:-}"; }
ui_spin_fail(){ ui_spin_finish "$UI_NO" "$UI_RD" "${1:-}"; }

ui_kill_bg(){ [ -n "${UI_SPIN_PID:-}" ] && { kill "$UI_SPIN_PID" 2>/dev/null || true; UI_SPIN_PID=""; }
  [ -n "${UI_DL_PID:-}" ] && { kill "$UI_DL_PID" 2>/dev/null || true; UI_DL_PID=""; }
  return 0; }

ui_do(){ local title=$1; shift; local log rc
  ui_spin_start "$title"
  log=$("$@" 2>&1); rc=$?
  if [ "$rc" = 0 ]; then ui_spin_done; else
    ui_spin_fail "codigo $rc"
    [ -n "$log" ] && printf '%s\n' "$log" | tail -n 10 | sed 's/^/       /' >&2
  fi
  return "$rc"; }
ui_capture(){ local title=$1; shift
  ui_spin_start "$title"
  UI_CAPTURE=$("$@" 2>/dev/null); local rc=$?
  if [ "$rc" = 0 ]; then ui_spin_done; else ui_spin_fail "codigo $rc"; fi
  return "$rc"; }

ui_http_size(){ local url=$1 len=""
  len=$(curl -fsSIL -m 15 "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:"{v=$2} END{print v}')
  case $len in ''|*[!0-9]*) len="" ;; esac
  if [ -z "$len" ]; then
    len=$(curl -sL -m 15 -r 0-0 -D - -o /dev/null "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-range:"{n=split($0,a,"/"); v=a[n]} END{print v}')
  fi
  case $len in ''|*[!0-9]*) len=0 ;; esac
  printf '%s' "$len"; }

ui_download(){ local url=$1 out=$2 label=${3:-descarga} total=${4:-0}
  local part="$out.part" errf="$out.err" rc t0 bytes now el speed eta pct cols barw i=0 shown
  case $total in ''|*[!0-9]*) total=0 ;; esac
  if [ "$total" = 0 ]; then total=$(ui_http_size "$url"); fi
  mkdir -p "$(dirname "$out")" 2>/dev/null || true
  rm -f "$part"
  if [ "$UI_ANIM" != 1 ]; then
    ui_sub "Descargando $label..."
    curl -fsSL -m 900 --retry 3 -o "$part" "$url" 2>"$errf"; rc=$?
    if [ "$rc" = 0 ]; then
      mv -f "$part" "$out"; rm -f "$errf"
      ui_ok "Descargado $label ($(ui_human "$(stat -c%s "$out" 2>/dev/null || echo 0)"))"; return 0; fi
    rm -f "$part"; ui_bad "Descarga fallida: $label${errf:+ ($(head -c 120 "$errf" 2>/dev/null | tr '\n' ' '))}"
    rm -f "$errf"; return "$rc"
  fi
  curl -fsSL -m 900 --retry 3 -o "$part" "$url" >/dev/null 2>"$errf" &
  UI_DL_PID=$!
  t0=$(date +%s)
  shown=${label:0:18}
  cols=$(ui_cols); barw=$(( cols - 60 )); [ "$barw" -lt 8 ] && barw=8; [ "$barw" -gt 24 ] && barw=24
  while kill -0 "$UI_DL_PID" 2>/dev/null; do
    bytes=$(stat -c%s "$part" 2>/dev/null || echo 0); case $bytes in ''|*[!0-9]*) bytes=0 ;; esac
    now=$(date +%s); el=$(( now - t0 ))
    speed=0; [ "$el" -gt 0 ] && speed=$(( bytes / el ))
    if [ "$total" -gt 0 ]; then
      pct=$(( bytes * 100 / total )); [ "$pct" -gt 100 ] && pct=100
      eta=""; [ "$speed" -gt 0 ] && [ "$bytes" -lt "$total" ] && eta=$(ui_clock $(( (total - bytes) / speed )))
      printf '\r\e[K     %s %s[%s]%s %3d%%  %s/%s  %s/s%s' "$shown" "$UI_CY" "$(ui_bar "$pct" "$barw")" "$UI_RST" "$pct" "$(ui_human "$bytes")" "$(ui_human "$total")" "$(ui_human "$speed")" "${eta:+  falta $eta}"
    else
      printf '\r\e[K     %s%s%s %s  %s  %s/s' "$UI_CY" "${UI_SPIN[i]}" "$UI_RST" "$shown" "$(ui_human "$bytes")" "$(ui_human "$speed")"
      i=$(( (i + 1) % ${#UI_SPIN[@]} ))
    fi
    sleep 0.2
  done
  wait "$UI_DL_PID"; rc=$?
  UI_DL_PID=""
  if [ "$rc" != 0 ]; then
    printf '\r\e[K'; ui_bad "Descarga fallida: $label${errf:+ ($(head -c 120 "$errf" 2>/dev/null | tr '\n' ' '))}"
    rm -f "$part" "$errf"; return "$rc"
  fi
  mv -f "$part" "$out"; el=$(( $(date +%s) - t0 ))
  bytes=$(stat -c%s "$out" 2>/dev/null || echo 0)
  printf '\r\e[K     %s%s%s %s  %s  en %s\n' "$UI_GR" "$UI_OK" "$UI_RST" "$label" "$(ui_human "$bytes")" "$(ui_time "$el")"
  rm -f "$errf"; return 0; }

ui_abort(){ printf '\r\e[K'; ui_kill_bg
  for p in $(jobs -p 2>/dev/null); do kill "$p" 2>/dev/null || true; done
  printf '\n  %s%sCancelado.%s\n\n' "$UI_YL" "" "$UI_RST"; exit 130; }
