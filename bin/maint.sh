#!/usr/bin/env bash
# maint - copias de seguridad, restauracion, limpieza y registro para oci. MIT.
# Usa las variables de oci.sh: CONF, PATTERNS, MD_DIR, AUTH_SNAP, DATA_DIR, LOG,
# STATE_DIR, VERSION, say, load_cfg, OPT_QUIET, DRY.
# Uso: . bin/maint.sh

backup_dir(){ printf '%s' "${OCI_BACKUP_DIR:-$HOME/.local/share/oci/backups}"; }
backup_keep(){ local k=${BACKUP_KEEP:-5}; [[ $k =~ ^[0-9]+$ ]] && [ "$k" -ge 1 ] || k=5; printf '%s' "$k"; }
mk_tmpdir(){ local d
  d=$(mktemp -d "${1:-${TMPDIR:-/tmp}}/oci.XXXXXX" 2>/dev/null) && { printf '%s' "$d"; return 0; }
  d="${1:-${TMPDIR:-/tmp}}/oci.$$.$RANDOM"; mkdir -p "$d" && printf '%s' "$d"; }

# Crea un .tgz con config, patrones, agentes y la ultima copia de sesion (auth.json).
# Imprime la ruta del archivo. Rota para conservar BACKUP_KEEP copias.
backup_create(){ local bdir st file a
  bdir=$(backup_dir); mkdir -p "$bdir" || return 1; chmod 700 "$bdir" 2>/dev/null || true
  st=$(mk_tmpdir "${TMPDIR:-/tmp}") || return 1
  mkdir -p "$st/agents" "$st/auth_snapshot"
  [ -f "$CONF" ] && cp -f "$CONF" "$st/config.env"
  [ -f "$PATTERNS" ] && cp -f "$PATTERNS" "$st/patterns.conf"
  if [ -n "${MD_DIR:-}" ]; then
    for a in "$MD_DIR"/*.md; do [ -f "$a" ] && cp -f "$a" "$st/agents/"; done; fi
  [ -f "$AUTH_SNAP" ] && (umask 077; cp -f "$AUTH_SNAP" "$st/auth_snapshot/auth.json")
  { printf 'oci=%s\n' "${VERSION:-?}"; printf 'date=%s\n' "$(date -Iseconds 2>/dev/null || date)"
    printf 'mode=%s\n' "${OC_MODE:-}"; } > "$st/manifest.txt"
  file="$bdir/oci-backup-$(date +%Y%m%d-%H%M%S).tgz"
  [ -e "$file" ] && file="${file%.tgz}-$$.tgz"
  if ! (umask 077; tar -czf "$file" -C "$st" .); then rm -rf "$st"; return 1; fi
  chmod 600 "$file" 2>/dev/null || true
  rm -rf "$st"
  backup_rotate
  printf '%s' "$file"; }
backup_rotate(){ local keep bdir f; keep=$(backup_keep); bdir=$(backup_dir)
  ls -1t "$bdir"/oci-backup-*.tgz 2>/dev/null | tail -n +$(( keep + 1 )) | while IFS= read -r f; do rm -f "$f"; done
  return 0; }
backup_latest(){ local bdir f; bdir=$(backup_dir)
  f=$(ls -1t "$bdir"/oci-backup-*.tgz 2>/dev/null | head -n1); [ -n "$f" ] || return 1; printf '%s' "$f"; }
backup_create_quiet(){ declare -F backup_create >/dev/null 2>&1 && declare -F mk_tmpdir >/dev/null 2>&1 || return 0
  local bdir f
  bdir=$(backup_dir); mkdir -p "$bdir" 2>/dev/null || return 0
  for f in "$bdir"/oci-backup-*.tgz; do [ -f "$f" ] && return 0; done
  backup_create >/dev/null 2>&1 || true; return 0; }
backup_list(){ local bdir f n=0; bdir=$(backup_dir)
  for f in "$bdir"/oci-backup-*.tgz; do [ -f "$f" ] || continue; n=$(( n + 1 ))
    printf '  %-46s %8s\n' "${f##*/}" "$(du -h "$f" 2>/dev/null | cut -f1)"; done
  if [ "$n" = 0 ]; then say info 'sin copias de seguridad.'; return 0; fi
  printf '\nCarpeta: %s\nRestaurar: oci --restore [latest|ARCHIVO]\n' "$bdir"; }
backup_safe_list(){ local l; while IFS= read -r l; do
    [ -n "$l" ] || continue
    case $l in /*|..|../*|*/..|*/../*) return 1;; esac
  done; return 0; }
backup_restore(){ local file=${1:-latest} tmp a name stamp bdir
  if [ "$file" = latest ]; then
    file=$(backup_latest) || { say err 'no hay copia de seguridad.'; return 1; }
  fi
  if [ ! -f "$file" ]; then
    bdir=$(backup_dir); [ ! -f "$bdir/$file" ] || file="$bdir/$file"
  fi
  if [ ! -f "$file" ]; then say err "no existe la copia: $file"; return 1; fi
  if ! tar -tzf "$file" 2>/dev/null | backup_safe_list; then say err 'copia rechazada: rutas no permitidas.'; return 1; fi
  if [ -t 0 ] && [ "${OPT_QUIET:-0}" != 1 ]; then
    printf '\nRestaurar %s? Sobrescribe config, patrones, agentes y sesion. [s/N] ' "${file##*/}"
    IFS= read -r a || return 1; case "${a,,}" in s|si|sí|y|yes) ;; *) say info cancelado; return 1;; esac
  fi
  tmp=$(mk_tmpdir "${TMPDIR:-/tmp}") || return 1
  if ! tar -xzf "$file" -C "$tmp" 2>/dev/null; then rm -rf "$tmp"; say err 'no se pudo extraer la copia.'; return 1; fi
  if [ ! -f "$tmp/manifest.txt" ] || ! grep -q '^oci=' "$tmp/manifest.txt" 2>/dev/null; then rm -rf "$tmp"; say err 'el archivo no es una copia de oci.'; return 1; fi
  mkdir -p "$STATE_DIR" || { rm -rf "$tmp"; return 1; }
  [ -f "$tmp/config.env" ] && { cp -f "$tmp/config.env" "$CONF"; chmod 600 "$CONF" 2>/dev/null || true; }
  [ -f "$tmp/patterns.conf" ] && cp -f "$tmp/patterns.conf" "$PATTERNS"
  if [ -n "${MD_DIR:-}" ] && [ -d "$tmp/agents" ]; then
    mkdir -p "$MD_DIR"
    for a in "$tmp/agents"/*.md; do [ -f "$a" ] && { name=${a##*/}; cp -f "$a" "$MD_DIR/$name"; }; done; fi
  if [ -f "$tmp/auth_snapshot/auth.json" ]; then
    mkdir -p "$(dirname "$AUTH_SNAP")"; chmod 700 "$(dirname "$AUTH_SNAP")" 2>/dev/null || true
    if [ ! -s "$AUTH_SNAP" ] || [ ! -e "$DATA_DIR/auth.json" ] || cmp -s "$AUTH_SNAP" "$DATA_DIR/auth.json" 2>/dev/null; then
      (umask 077; cp -f "$tmp/auth_snapshot/auth.json" "$AUTH_SNAP"); chmod 600 "$AUTH_SNAP" 2>/dev/null || true
      if [ ! -s "$DATA_DIR/auth.json" ]; then mkdir -p "$DATA_DIR"
        (umask 077; cp -f "$AUTH_SNAP" "$DATA_DIR/auth.json"); chmod 600 "$DATA_DIR/auth.json" 2>/dev/null || true; fi
    fi
  fi
  rm -rf "$tmp"
  declare -F load_cfg >/dev/null 2>&1 && load_cfg
  declare -F modes_apply_default >/dev/null 2>&1 && modes_apply_default >/dev/null 2>&1 || true
  say ok "copia restaurada: ${file##*/}"; return 0; }

# Cierto si la ruta es el directorio actual o un ancestro suyo: borrarla romperia el cwd.
_clean_is_cwd_or_parent(){ local rp rc
  rc=$(pwd -P 2>/dev/null || pwd); rp=$(readlink -f -- "$1" 2>/dev/null) || rp=$1
  [ -n "$rp" ] || return 1
  case "$rc" in "$rp"|"$rp"/*) return 0 ;; esac; return 1; }
# Cierto si la ruta es el arbol de un instalador que sigue vivo (.oci.pid de install.sh).
_clean_installer_alive(){ local p=""
  [ -f "$1/.oci.pid" ] || return 1
  read -r p 2>/dev/null < "$1/.oci.pid" || return 1
  [[ $p =~ ^[0-9]+$ ]] && [ "$p" -gt 1 ] || return 1
  kill -0 "$p" 2>/dev/null; }
# Emite el candidato solo si es seguro borrarlo.
_clean_emit(){ _clean_is_cwd_or_parent "$1" && return 0
  _clean_installer_alive "$1" && return 0
  printf '%s\n' "$1"; }
_clean_candidates(){ local f tdir bdir
  for f in "$STATE_DIR"/*.tmp "$STATE_DIR/warp.x" "$STATE_DIR/warp.zip" \
           "$STATE_DIR/resume.out" "$STATE_DIR/resume.err" \
           "$STATE_DIR/limit.flag" "$STATE_DIR/ask.flag" "$STATE_DIR/ask.last" "$STATE_DIR/watch.stopped"; do
    [ -e "$f" ] && printf '%s\n' "$f"; done
  for f in "$STATE_DIR"/bk.* "$STATE_DIR"/rs.*; do [ -e "$f" ] && printf '%s\n' "$f"; done
  if [ -e "$STATE_DIR/oc.pids" ]; then
    local alive=0; while read -r p; do [[ $p =~ ^[0-9]+$ ]] && kill -0 "$p" 2>/dev/null && alive=1; done < "$STATE_DIR/oc.pids"
    [ "$alive" = 0 ] && printf '%s\n' "$STATE_DIR/oc.pids"; fi
  tdir=${TMPDIR:-/tmp}
  for f in "$tdir/oc.tar.gz" "$tdir"/oci-install.* "$tdir"/oci.* "$tdir"/oci-pkg.*.log; do [ -e "$f" ] && printf '%s\n' "$f"; done
  ls -1t "$STATE_DIR/reports"/support-*.txt 2>/dev/null | tail -n +6
  bdir=$(backup_dir); ls -1t "$bdir"/oci-backup-*.tgz 2>/dev/null | tail -n +$(( $(backup_keep) + 1 )); }
# Lista de cosas que limpiar: temporales, banderas viejas, informes y copias sobrantes.
# Nunca incluye el cwd, sus ancestros ni el arbol de un instalador en curso.
clean_targets(){ local f
  _clean_candidates | while IFS= read -r f; do [ -n "$f" ] && _clean_emit "$f"; done; }
clean_cli(){ local f n=0 kb=0 s
  while IFS= read -r f; do [ -n "$f" ] || continue
    s=$(du -sk "$f" 2>/dev/null | awk '{print $1}'); [[ $s =~ ^[0-9]+$ ]] || s=0
    kb=$(( kb + s )); n=$(( n + 1 ))
    if [ "${DRY:-0}" = 1 ]; then printf '  quitaria: %s\n' "$f"
    else rm -rf "$f" 2>/dev/null || true; fi
  done < <(clean_targets)
  if [ "${DRY:-0}" = 1 ]; then say info "limpieza en seco: $n elementos, ${kb} KB"
  else say ok "limpio: $n elementos, ${kb} KB liberados"; fi; return 0; }

log_show(){ local n=${1:-40}; [[ $n =~ ^[0-9]+$ ]] || n=40
  if [ ! -f "$LOG" ]; then say info 'sin registro todavia.'; return 0; fi
  if [ "${LOG_MASK_IP:-1}" = 1 ]; then
    tail -n "$n" "$LOG" | sed -E 's/([0-9]+\.[0-9]+\.[0-9]+)\.[0-9]+/\1.x/g; s/(Bearer +)[A-Za-z0-9._~+\/=-]{12,}/\1<token>/g; s#(/home/|/data/data/com.termux/files/home/)[^ /]+#\1<usuario>#g'
  else tail -n "$n" "$LOG"; fi; }

maintenance_menu(){ local f
  while :; do reset_items
    item 'Copia de seguridad' '' 'Config, modos y sesion en un .tgz'
    f=$(backup_latest); item 'Restaurar ultima copia' "${f:+${f##*/}}" 'Sobrescribe config y agentes.'
    item 'Limpiar' '' 'Temporales, informes y copias viejas.'
    item 'Ver registro' '' "${LOG##*/}"
    item 'Volver' '' ''
    SEL=0; menu Mantenimiento
    case $MRES in
      0) f=$(backup_create) && say ok "copia: $f" || say err 'no se pudo crear la copia'; pause;;
      1) backup_restore latest; pause;;
      2) clean_cli; pause;;
      3) log_show 60; pause;;
      *) return 0;; esac; done; }
