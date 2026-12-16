#!/usr/bin/env bash
set -u
cd "$(dirname "$0")" || exit 1
ROOT=$PWD
PASS=0; FAIL=0
ok(){ PASS=$((PASS+1)); printf '  \033[32mPASA\033[0m %s\n' "$*"; }
no(){ FAIL=$((FAIL+1)); printf '  \033[31mFALLA\033[0m %s\n' "$*"; }
t(){ local name=$1; shift; if "$@"; then ok "$name"; else no "$name"; fi; }
TMPD=$(mktemp -d)
trap 'rm -rf "$TMPD"' EXIT
RROOT=$ROOT
STATE="$TMPD/state"; XQ="$TMPD/xdg"; PFX="$TMPD/prefix"; PDHOME="$TMPD/home"
PDRUNTIME="$TMPD/proot-distro"; PDROOT="$PDRUNTIME/containers/oci/rootfs"
MOCKBIN="$TMPD/mockbin"; PD_LOG="$TMPD/proot.log"; OCI_CALL_LOG="$TMPD/oci-call.log"
PROJECT="$TMPD/project"; GROOT="$TMPD/guest-root"; GSTATE="$TMPD/guest-state"
DELEGATES="$TMPD/delegates.log"; BACKUPS="$TMPD/backups"; WRAP_ARGS="$TMPD/wrap-args"
SESSION_WRAP="$TMPD/session-wrap.sh"; SAFE_PREFIX="$TMPD/safe-prefix"
export RROOT TMPD STATE XQ PFX PDHOME PDRUNTIME PDROOT MOCKBIN PD_LOG OCI_CALL_LOG PROJECT GROOT GSTATE DELEGATES BACKUPS WRAP_ARGS SESSION_WRAP SAFE_PREFIX
mkdir -p "$STATE" "$XQ" "$PFX/bin" "$PDHOME" "$PDROOT/etc" "$PDROOT/opt/oci/bin" "$PDROOT/opt/oci/state" \
  "$PDROOT/usr/bin" "$PDROOT/usr/local/bin" "$PROJECT" "$MOCKBIN" "$GROOT/opt/oci/bin" "$GSTATE" "$TMPD/tmp"
printf 'ID=debian\nVERSION_ID="12"\n' > "$PDROOT/etc/os-release"
printf '#!/bin/sh\necho opencode guest test\n' > "$PDROOT/opt/oci/bin/opencode"; chmod 755 "$PDROOT/opt/oci/bin/opencode"
printf '#!/bin/sh\nexit 0\n' > "$PDROOT/usr/bin/curl"; chmod 755 "$PDROOT/usr/bin/curl"
cat > "$PFX/bin/oci" <<'EOOCI'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "${OCI_CALL_LOG:?}"
EOOCI
chmod 755 "$PFX/bin/oci"
cat > "$MOCKBIN/proot-distro" <<'EOPD'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "${PD_LOG:?}"
case "${1:-}" in
  install)
    name=debian; prev=""
    for arg in "$@"; do
      if [ "$prev" = --name ]; then name=$arg; fi
      prev=$arg
    done
    root="${OCI_PD_RUNTIME_DIR:?}/containers/$name/rootfs"
    mkdir -p "$root/etc" "$root/opt/oci/bin" "$root/usr/local/bin" "$root/usr/bin" "$root/opt/oci/state"
    printf 'ID=debian\nVERSION_ID="12"\n' > "$root/etc/os-release"
    printf '#!/bin/sh\necho opencode mock\n' > "$root/opt/oci/bin/opencode"; chmod 755 "$root/opt/oci/bin/opencode"
    ;;
  login) printf 'mock guest output\n' ;;
  remove|reset) : ;;
esac
EOPD
chmod 755 "$MOCKBIN/proot-distro"
cat > "$MOCKBIN/curl" <<'EOCURL'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${GUEST_CURL_LOG:-/dev/null}"
for arg in "$@"; do
  case "$arg" in
    *cdn-cgi/trace*) printf 'ip=192.0.2.20\nwarp=on\n'; exit 0 ;;
  esac
done
exit 0
EOCURL
chmod 755 "$MOCKBIN/curl"
pd_run(){ env OCI_NO_MAIN=1 OCI_STATE="$STATE" XDG_CONFIG_HOME="$XQ" PREFIX="$PFX" HOME="$PDHOME" OCI_PD_RUNTIME_DIR="$PDRUNTIME" PD_LOG="$PD_LOG" OCI_CALL_LOG="$OCI_CALL_LOG" PATH="$MOCKBIN:$PATH" "$@"; }
pd_eval(){ local code=$1; pd_run bash -c 'source "$RROOT/bin/oci.sh"; load_cfg; eval "$1"' _ "$code"; }
pd_eval_env(){ local code=$1; shift; env OCI_NO_MAIN=1 OCI_STATE="$STATE" XDG_CONFIG_HOME="$XQ" PREFIX="$PFX" HOME="$PDHOME" OCI_PD_RUNTIME_DIR="$PDRUNTIME" PD_LOG="$PD_LOG" OCI_CALL_LOG="$OCI_CALL_LOG" PATH="$MOCKBIN:$PATH" "$@" bash -c 'source "$RROOT/bin/oci.sh"; load_cfg; eval "$1"' _ "$code"; }
pd_cli(){ env OCI_NO_MAIN= OCI_STATE="$STATE" XDG_CONFIG_HOME="$XQ" PREFIX="$PFX" HOME="$PDHOME" OCI_PD_RUNTIME_DIR="$PDRUNTIME" PD_LOG="$PD_LOG" OCI_CALL_LOG="$OCI_CALL_LOG" PATH="$MOCKBIN:$PATH" bash "$RROOT/bin/oci.sh" "$@"; }
guest_eval(){ local code=$1; shift; env OCI_GUEST_NO_MAIN=1 OCI_ROOT="$GROOT/opt/oci" OCI_STATE="$GSTATE" HOME="$PDHOME" PATH="$MOCKBIN:$PATH" "$@" bash -c 'source "$RROOT/bin/distro-guest.sh"; eval "$1"' _ "$code"; }
modes_run(){ env OCI_MODES_DIR="$TMPD/modes" RROOT="$RROOT" bash -c 'source "$RROOT/bin/modes.sh"; eval "$1"' _ "$1"; }
maint_run(){ local code=$1; pd_eval_env "$code" OCI_BACKUP_DIR="$BACKUPS" TMPDIR="$TMPD/tmp"; }
check_pd_login(){
  rm -f "$PD_LOG"
  pd_eval 'distro_login "$PROJECT" /bin/echo hello >/dev/null' || return 1
  grep -qx login "$PD_LOG" && grep -qx -- -- "$PD_LOG" && grep -qx hello "$PD_LOG"
}
check_distro_install(){
  rm -f "$PD_LOG"; rm -rf "$PDRUNTIME/containers/testbox"
  pd_eval 'DISTRO_NAME=testbox; distro_install >/dev/null' || return 1
  grep -qx install "$PD_LOG" && grep -Fq -- --name "$PD_LOG" && \
    [ -x "$PDRUNTIME/containers/testbox/rootfs/opt/oci/libexec/guest.sh" ] && \
    [ -x "$PDRUNTIME/containers/testbox/rootfs/opt/oci/bin/opencode" ]
}
check_create_links(){
  pd_eval 'distro_create_links >/dev/null' || return 1
  [ "$(readlink "$PDROOT/usr/local/bin/opencode")" = /opt/oci/bin/opencode ] &&
    grep -q '^usr/local/bin/opencode' "$PDROOT/opt/oci/state/managed-links"
}
check_remove_links(){ pd_eval distro_remove_links && [ ! -L "$PDROOT/usr/local/bin/opencode" ]; }
check_preexisting_link(){
  ln -s /opt/oci/bin/opencode "$PDROOT/usr/local/bin/opencode"
  pd_eval 'distro_create_links >/dev/null && distro_remove_links' || return 1
  [ -L "$PDROOT/usr/local/bin/opencode" ] &&
    ! grep -q '^usr/local/bin/opencode' "$PDROOT/opt/oci/state/managed-links" 2>/dev/null
}
check_foreign_file(){
  printf user-file > "$PDROOT/usr/local/bin/opencode"
  if pd_eval 'distro_create_links >/dev/null 2>&1'; then return 1; fi
  local value; value=$(cat "$PDROOT/usr/local/bin/opencode")
  pd_eval distro_remove_links >/dev/null 2>&1 || true
  [ "$value" = user-file ]
}
check_changed_link(){
  pd_eval 'distro_create_links >/dev/null' || return 1
  ln -sfn /external/changed "$PDROOT/usr/local/bin/opencode"
  if pd_eval 'distro_create_links >/dev/null 2>&1'; then return 1; fi
  pd_eval distro_remove_links || return 1
  [ "$(readlink "$PDROOT/usr/local/bin/opencode")" = /external/changed ]
}
check_remove_changed_link(){ pd_eval distro_remove_links && [ "$(readlink "$PDROOT/usr/local/bin/opencode")" = /external/changed ]; }
check_wrapper_create(){
  pd_eval distro_write_opencode_wrapper || return 1
  grep -q -- '--distro run -- opencode' "$STATE/opencode-wrapper.sh" && [ -x "$STATE/opencode-wrapper.sh" ]
}
check_wrapper_call(){
  rm -f "$OCI_CALL_LOG"
  OCI_CALL_LOG="$OCI_CALL_LOG" "$STATE/opencode-wrapper.sh" --version || return 1
  grep -qx -- --distro "$OCI_CALL_LOG" && grep -qx run "$OCI_CALL_LOG" &&
    grep -qx opencode "$OCI_CALL_LOG" && grep -qx -- --version "$OCI_CALL_LOG"
}
check_app_uninstall(){
  rm -f "$PD_LOG"
  pd_eval distro_app_uninstall || return 1
  [ -d "$PDROOT/etc" ] && grep -q KEEP=1 "$STATE/config.env" &&
    [ -f "$BACKUPS/keep.tgz" ] && grep -q 'keep guest data' "$PDROOT/root/user-data.txt" &&
    [ ! -e "$PDROOT/opt/oci/libexec/guest.sh" ] && ! grep -qx remove "$PD_LOG" 2>/dev/null
}
check_write_cmd(){
  pd_eval_env write_cmd "PREFIX=$SAFE_PREFIX" || return 1
  [ -x "$SAFE_PREFIX/bin/oci" ] && [ -x "$SAFE_PREFIX/bin/opencode-warp" ] &&
    [ -L "$SAFE_PREFIX/bin/opencode-tor" ] &&
    [ "$(cat "$SAFE_PREFIX/bin/opencode-proxy")" = 'user shortcut' ]
}
check_remove_cmds(){
  pd_eval_env remove_cmds "PREFIX=$SAFE_PREFIX" || return 1
  [ ! -e "$SAFE_PREFIX/bin/oci" ] && [ ! -e "$SAFE_PREFIX/bin/opencode-warp" ] &&
    [ -L "$SAFE_PREFIX/bin/opencode-tor" ] &&
    [ "$(cat "$SAFE_PREFIX/bin/opencode-proxy")" = 'user shortcut' ]
}
check_session_wrap(){
  pd_eval 'export WRAP_ARGS; WRAP="$SESSION_WRAP"; ROUTE_READY=1; WATCH=0; _run_session_inner "$PROJECT" alpha beta >/dev/null' || return 1
  grep -qx alpha "$WRAP_ARGS" && grep -qx beta "$WRAP_ARGS"
}
check_resume_wrap(){
  pd_eval 'export WRAP_ARGS; WRAP="$SESSION_WRAP"; RESUME_TIMEOUT=5; RESUME_AUTO=1; RESUME_MODE=continue; RESUME_MSG=continue; resume_run "$PROJECT" >/dev/null' || return 1
  grep -qx run "$WRAP_ARGS" && grep -qx -- --auto "$WRAP_ARGS" && grep -qx -- -c "$WRAP_ARGS"
}
check_guest_exec(){ local output; output=$(guest_eval '_guest_exec printf guest-ok') || return 1; [ "$output" = guest-ok ]; }
check_guest_egress_proxy(){
  guest_eval '_guest_proxy_pick(){ printf "http://127.0.0.1:3128\n"; }; _guest_trace(){ printf "ip=192.0.2.9\n"; }; _guest_gateway_ok(){ [[ $1 == http://127.0.0.1:3128 ]]; }; result=$(_guest_egress_up PROXY) && [[ $result == http://127.0.0.1:3128 ]]'
}
check_guest_warp_cli_bridge(){
  guest_eval '_guest_trace(){ printf "warp=on\n"; }; _guest_gateway_ok(){ [[ $1 == http://127.0.0.1:8119 ]]; }; WARP_SOCKS_PORT=8086; WARP_HTTP_PORT=8119; warp-cli(){ :; }; warp-svc(){ :; }; _guest_port_open(){ return 0; }; _guest_privoxy_start(){ [[ $1 == 8086 && $2 == 8119 && $3 == warp ]]; }; proxy=$(_guest_warp_cli_start) && [[ $proxy == http://127.0.0.1:8119 ]] && result=$(_guest_egress_check WARP) && [[ $result == http://127.0.0.1:8119 ]]'
}
check_guest_warp_plus_bridge(){
  mkdir -p "$GROOT/opt/oci/bin"
  : > "$GROOT/opt/oci/bin/warp-plus" && chmod 755 "$GROOT/opt/oci/bin/warp-plus"
  guest_eval '_guest_warp_stop(){ :; }; _guest_run_bg(){ local log=$1 pid=$2; shift 2; printf "%s\\n" "$@" > "$WARP_PLUS_ARGS"; : > "$pid"; }; _guest_port_open(){ return 0; }; _guest_privoxy_start(){ [[ $1 == 8086 && $2 == 8119 && $3 == warp ]]; }; WARP_PORT=8086; WARP_HTTP_PORT=8119; WARP_WAIT=1; proxy=$(_guest_warp_plus_start) && [[ $proxy == http://127.0.0.1:8119 ]] && [[ $(cat "$OCI_STATE/warp.engine") == warp-plus ]]' WARP_PLUS_ARGS="$GSTATE/warp-plus.args" || return 1
  grep -qx -- -b "$GSTATE/warp-plus.args" && grep -qx 127.0.0.1:8086 "$GSTATE/warp-plus.args"
}
check_guest_usque_http_proxy(){
  mkdir -p "$GROOT/opt/oci/bin"
  : > "$GROOT/opt/oci/bin/usque" && chmod 755 "$GROOT/opt/oci/bin/usque"
  printf '{}\n' > "$GSTATE/usque.json"
  guest_eval '_guest_warp_stop(){ :; }; _guest_run_bg(){ local log=$1 pid=$2; shift 2; printf "%s\n" "$@" > "$USQUE_ARGS"; : > "$pid"; }; _guest_port_open(){ [[ $1 == 8119 ]]; }; _guest_trace(){ [[ $1 == http://127.0.0.1:8119 ]] && echo warp=on; }; _guest_gateway_ok(){ [[ $1 == http://127.0.0.1:8119 ]]; }; WARP_PORT=8086; WARP_HTTP_PORT=8119; USQUE_HTTP2=1; WARP_WAIT=1; proxy=$(_guest_usque_start) && [[ $proxy == http://127.0.0.1:8119 ]] && cp "$USQUE_ARGS" "$USQUE_ARGS.http-proxy" && USQUE_MODE=l4-http-proxy && proxy=$(_guest_usque_start) && [[ $proxy == http://127.0.0.1:8119 ]] && result=$(_guest_egress_check WARP) && [[ $result == http://127.0.0.1:8119 ]]' USQUE_ARGS="$GSTATE/usque.args" || return 1
  grep -qx 8119 "$GSTATE/usque.args.http-proxy" && grep -qx -- --http2 "$GSTATE/usque.args.http-proxy" &&
    grep -qx http-proxy "$GSTATE/usque.args.http-proxy" && grep -qx 8119 "$GSTATE/usque.args" &&
    ! grep -qx -- --http2 "$GSTATE/usque.args" && grep -qx l4-http-proxy "$GSTATE/usque.args"
}
check_usque_pattern(){
  local pattern
  pattern=$(guest_eval '_guest_usque_asset_pattern "arm64|aarch64"') || return 1
  PATTERN="$pattern" bash -c '[[ usque_5.0.0_linux_arm64.zip =~ $PATTERN ]] && [[ usque_5.0.0_aarch64_linux.zip =~ $PATTERN ]]'
}
check_low_disk_optional(){
  grep -Fq 'Debian es opcional: puedes omitirla' install.sh &&
    ! grep -Fq 'die_step "espacio insuficiente' install.sh
}
check_egress_delegation(){
  pd_eval 'distro_login_detached(){ printf "detached %s %s\n" "$1" "$2" >> "$DELEGATES"; }; distro_guest_call(){ printf "%s %s\n" "$1" "${2:-}" >> "$DELEGATES"; case "$1" in egress-check|egress-up) printf "http://127.0.0.1:8119\n";; trace) printf "ip=192.0.2.3\n";; esac; }; warp_start && [[ $PROXY_URL == http://127.0.0.1:8119 && $ROUTE_OWNED == 1 ]] && tor_start && [[ $PROXY_URL == http://127.0.0.1:8119 && $ROUTE_OWNED == 1 ]] && ROUTE_OWNED=0 && proxy_pick && [[ $PROXY_URL == http://127.0.0.1:8119 && $ROUTE_OWNED == 0 ]] && trace_get | grep -q ip= && grep -q "^detached WARP egress-up$" "$DELEGATES" && grep -q "^detached TOR egress-up$" "$DELEGATES" && grep -q "^egress-check WARP$" "$DELEGATES" && grep -q "^egress-check TOR$" "$DELEGATES" && grep -q "^egress-up PROXY$" "$DELEGATES" && grep -q "^trace http://127.0.0.1:8119$" "$DELEGATES"'
}
check_egress_start_diagnostic(){
  pd_eval 'distro_login_detached(){ :; }; sleep(){ SECONDS=$((SECONDS+40)); }; distro_guest_call(){ case "$1" in egress-check) printf "no hay un motor WARP guest activo\n"; return 1;; egress-log) printf "start action=egress-up\ncausa simulada de fallo\n";; egress-down) :;; esac; }; WARP_WAIT=0; SECONDS=1; warp_start; rc=$?; [[ $rc != 0 && $EGRESS_ERR == *"causa simulada de fallo"* ]]'
}
check_distro_detach_args(){
  pd_eval 'distro_build_login_args "$HOME" detach; printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -qx -- --detach && printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -qx -- --no-kill-on-exit && printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -qx -- --shared-home && printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -qx -- OCI_SERVICE_DETACHED=1'
}
check_launch_auto_uses_start(){
  local log="$TMPD/launch-egress.log"
  rm -f "$log"
  pd_eval_env 'ask(){ ANSWER=$HOME; }; distro_session_ready(){ :; }; egress_up_auto(){ echo start >> "$AUTO_LOG"; return 0; }; egress_auto(){ echo rotate >> "$AUTO_LOG"; return 1; }; main_menu(){ :; }; EGRESS=AUTO; launch' AUTO_LOG="$log" || return 1
  grep -qx start "$log" && ! grep -qx rotate "$log" &&
    grep -Fq 'ROUTE_READY=0; egress_up_auto && ROUTE_READY=1' bin/oci.sh
}
check_distro_run_requires_command(){
  local rc
  pd_cli --distro run >/dev/null 2>&1; rc=$?
  [ "$rc" = 2 ]
}
check_distro_run_preserves_flags(){
  rm -f "$PD_LOG"
  pd_cli --distro run -- /usr/bin/env --yes >/dev/null || return 1
  grep -qx -- /usr/bin/env "$PD_LOG" && grep -qx -- --yes "$PD_LOG"
}
check_guest_detached_egress_log(){
  rm -f "$GSTATE/egress-warp.log"
  guest_eval '_guest_warp_cli_start(){ _guest_msg "mock warp-cli failure"; return 1; }; _guest_warp_plus_start(){ _guest_msg "mock warp-plus failure"; return 1; }; _guest_usque_start(){ _guest_msg "mock usque failure"; return 1; }; WARP_MODE=auto; OCI_SERVICE_DETACHED=1; _guest_main egress-up WARP; rc=$?; [ "$rc" = 1 ]' || return 1
  grep -q 'start action=egress-up method=WARP' "$GSTATE/egress-warp.log" &&
    grep -q 'mock warp-cli failure' "$GSTATE/egress-warp.log" &&
    grep -q 'mock warp-plus failure' "$GSTATE/egress-warp.log" &&
    grep -q 'mock usque failure' "$GSTATE/egress-warp.log" &&
    grep -q 'finish action=egress-up rc=1' "$GSTATE/egress-warp.log" &&
    guest_eval '_guest_egress_log WARP | grep -q "mock usque failure"'
}
check_guest_install_base(){
  guest_eval 'GUEST_INSTALL_LOG="$GSTATE/install-minimal.log"; _guest_apt(){ printf "apt:%s\n" "$*" >> "$GUEST_INSTALL_LOG"; }; _guest_install_opencode(){ printf "opencode:%s\n" "$*" >> "$GUEST_INSTALL_LOG"; }; _guest_install_warp(){ echo warp:guest >> "$GUEST_INSTALL_LOG"; }; _guest_install_base minimal 1.2.3' || return 1
  grep -q apt:ca-certificates "$GSTATE/install-minimal.log" && grep -q opencode:1.2.3 "$GSTATE/install-minimal.log" &&
    grep -q warp:guest "$GSTATE/install-minimal.log" && ! grep -q apt:build-essential "$GSTATE/install-minimal.log"
}
check_guest_install_full(){
  guest_eval 'GUEST_INSTALL_LOG="$GSTATE/install-full.log"; _guest_apt(){ printf "apt:%s\n" "$*" >> "$GUEST_INSTALL_LOG"; }; _guest_install_opencode(){ printf "opencode:%s\n" "$*" >> "$GUEST_INSTALL_LOG"; }; _guest_install_warp(){ echo warp:guest >> "$GUEST_INSTALL_LOG"; }; _guest_install_base full latest' || return 1
  grep -q apt:ca-certificates "$GSTATE/install-full.log" && grep -q opencode:latest "$GSTATE/install-full.log" &&
    grep -q 'apt:build-essential cmake pkg-config ripgrep fd-find bat fzf tmux htop sqlite3 openssl' "$GSTATE/install-full.log" &&
    grep -q warp:guest "$GSTATE/install-full.log"
}
check_guest_install_forced_warp_plus(){
  : > "$GSTATE/guest.log"
  guest_eval '_guest_init(){ :; }; _guest_install_warp_cli(){ echo warp-cli >> "$GUEST_LOG"; return 0; }; _guest_install_release_bin(){ echo "$1 $2 $3" >> "$GUEST_LOG"; }; WARP_MODE=warp-plus; _guest_install_warp' || return 1
  grep -q '^bepass-org/warp-plus .* warp-plus$' "$GSTATE/guest.log" && ! grep -q '^warp-cli$' "$GSTATE/guest.log"
}
check_guest_install_auto_warp_fallbacks(){
  : > "$GSTATE/guest.log"
  guest_eval '_guest_init(){ :; }; _guest_install_warp_cli(){ echo warp-cli >> "$GUEST_LOG"; return 0; }; _guest_install_release_bin(){ echo "$1 $3" >> "$GUEST_LOG"; return 1; }; WARP_MODE=auto; _guest_install_warp' || return 1
  grep -q '^warp-cli$' "$GSTATE/guest.log" && grep -q '^bepass-org/warp-plus warp-plus$' "$GSTATE/guest.log" && grep -q '^Diniboy1123/usque usque$' "$GSTATE/guest.log"
}
check_modes_files(){
  modes_run 'md_install hacker' || return 1
  printf user > "$TMPD/modes/pentest.md"
  modes_run md_remove_all >/dev/null || return 1
  [ ! -e "$TMPD/modes/hacker.md" ] && [ "$(cat "$TMPD/modes/pentest.md")" = user ]
}
check_modes_cli(){
  env OCI_STATE="$STATE" XDG_CONFIG_HOME="$XQ" HOME="$PDHOME" PREFIX="$PFX" PATH="$MOCKBIN:$PATH" bash ./bin/oci.sh --modes install hacker >/dev/null || return 1
  [ -f "$XQ/opencode/agents/hacker.md" ] || return 1
  env OCI_STATE="$STATE" XDG_CONFIG_HOME="$XQ" HOME="$PDHOME" PREFIX="$PFX" PATH="$MOCKBIN:$PATH" bash ./bin/oci.sh --modes use hacker >/dev/null || return 1
  grep -qx OC_MODE=hacker "$STATE/config.env"
}
check_backup(){
  BFILE=$(maint_run backup_create 2>/dev/null) || return 1
  [ -f "$BFILE" ] && [ "$(stat -c%a "$BFILE")" = 600 ] && tar -tzf "$BFILE" | grep -qx ./config.env
}
check_restore(){
  rm -f "$STATE/config.env"
  maint_run 'backup_restore latest >/dev/null' || return 1
  grep -qx A=1 "$STATE/config.env"
}
check_clean(){
  maint_run 'clean_cli >/dev/null' || return 1
  [ ! -e "$TMPD/tmp/oci-install.test" ] && grep -q keep "$STATE/config.env"
}
check_uninstall_script(){
  env HOME="$UHOME" PREFIX="$UPFX" OCI_STATE="$USTATE" OCI_PD_RUNTIME_DIR="$UPFX/var/lib/proot-distro" \
    XDG_CONFIG_HOME="$UHOME/.config" PATH="$MOCKBIN:$PATH" bash ./uninstall.sh --yes >/dev/null 2>&1 || return 1
  grep -q KEEP=1 "$USTATE/config.env" && [ -f "$UHOME/.local/share/oci/backups/keep.tgz" ] &&
    [ -d "$UROOT/etc" ] && grep -q 'keep guest' "$UROOT/root-data" &&
    [ -L "$UPFX/bin/opencode-tor" ] && [ "$(cat "$UPFX/bin/opencode-proxy")" = 'user shortcut' ] &&
    [ -f "$UHOME/.config/opencode/agents/custom.md" ] &&
    [ ! -e "$UHOME/.config/opencode/agents/hacker.md" ]
}
check_ui(){
  OCI_ASCII=1
  source ./bin/ui.sh || return 1
  [ "$(ui_bar 50 10)" = '#####-----' ] && declare -F ui_step_begin >/dev/null
}
export -f pd_run pd_eval pd_eval_env pd_cli guest_eval modes_run maint_run

printf '\nAutopruebas oci — migración Debian/proot-distro\n\n[sintaxis, estructura y decisión opcional]\n'
for f in bin/oci.sh bin/distro.sh bin/distro-guest.sh bin/ui.sh bin/modes.sh bin/maint.sh install.sh uninstall.sh selftest.sh; do t "bash -n $f" bash -n "$f"; done
for f in VERSION LICENSE NOTICE README.md docs/USAGE.md docs/INSTALL.md docs/ARCHITECTURE.md docs/TROUBLESHOOTING.md bin/distro.sh bin/distro-guest.sh; do t "existe $f" test -f "$f"; done
t 'se retiró el constructor ELF nativo' test ! -e bin/ocb.sh
t 'la instalación empaqueta ambos runtime guest/host' grep -q 'bin/distro.sh' install.sh
t 'el instalador remoto rechaza fuentes sin runtime Debian' bash -c 'grep -q "bin/distro-guest.sh" install.sh && grep -q "bin/distro.sh" install.sh'
t 'la instalación permite OCI_DISTRO=1 y 0' bash -c 'bash ./install.sh --help | grep -q "OCI_DISTRO=1" && bash ./install.sh --help | grep -q "OCI_DISTRO=0"'
t 'OCI_DISTRO inválido se rechaza con código 2' bash -c 'OCI_DISTRO=maybe bash ./install.sh >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ]'
t 'poco espacio no bloquea la instalación opcional del controlador' check_low_disk_optional
t 'OpenCode y herramientas se documentan dentro de Debian' bash -c 'grep -qi proot-distro README.md && grep -qi Debian docs/ARCHITECTURE.md && grep -qi Debian docs/INSTALL.md'
t 'no hay runtime glibc/PT_INTERP/shim en CLI e instalador' bash -c '! grep -Eiq "glibc-runner|sigsys-shim|PT_INTERP|patchelf|ensure_glibc|elf_set_interp" bin/oci.sh bin/distro-guest.sh install.sh'
t 'el instalador prepara el paquete npm guest y no comprueba el CLI ELF nativo' bash -c 'grep -q "registry.npmjs.org/opencode-ai/latest" install.sh && ! grep -Eiq "@opencode%2fcli-linux|opencode-linux-arm64" install.sh'

printf '\n[controlador host y proot-distro]\n'
t 'solo se acepta Debian y el alias predeterminado es oci' pd_eval '[[ $DISTRO_DIST == debian && $DISTRO_NAME == oci && $DISTRO_PROFILE == full ]]'
t 'el rootfs moderno de proot-distro se resuelve' pd_eval '[[ $(distro_rootfs) == "$PDROOT" ]]'
t 'Debian instalada se detecta' pd_eval distro_installed
printf 'ID=ubuntu\n' > "$PDROOT/etc/os-release"
t 'un rootfs que no es Debian se rechaza' pd_eval '! distro_installed'
printf 'ID=debian\n' > "$PDROOT/etc/os-release"
t 'el alias se valida contra traversal' pd_eval 'DISTRO_NAME=../bad; ! distro_name_valid'
t 'no se permite instalar otra distro' pd_eval 'DISTRO_DIST=ubuntu; distro_install >/dev/null 2>&1; rc=$?; [[ $rc == 2 ]]'
t 'login monta estado, home y workspace con argumentos separados' pd_eval 'distro_build_login_args "$PROJECT" normal; printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -q -- --shared-home && printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -Fq -- "$STATE:/opt/oci/state" && printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -Fq -- "$PROJECT:/workspace"'
t 'servicios usan una sesión proot detached persistente con log de servicio' check_distro_detach_args
t 'el inicio interactivo AUTO arranca una ruta sin pedir rotación' check_launch_auto_uses_start
t 'solo se heredan claves allowlisted y proxies' pd_eval_env 'distro_build_login_args "$PROJECT"; printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -q OPENAI_API_KEY=test-key && printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -q HTTP_PROXY=http://127.0.0.1:8086 && ! printf "%s\n" "${DISTRO_PD_ARGS[@]}" | grep -q SECRET_TOKEN' OPENAI_API_KEY=test-key HTTP_PROXY=http://127.0.0.1:8086 SECRET_TOKEN=not-forwarded
rm -f "$PD_LOG"
t 'proot-distro login recibe -- y el comando sin concatenarlo' check_pd_login
rm -rf "$PDRUNTIME/containers/testbox"
t 'instalar Debian usa alias y crea el runtime guest' check_distro_install

printf '\n[symlinks guest y controlador de egress]\n'
t 'crear enlaces registra solo los administrados' check_create_links
t 'remove_links quita enlaces propios' check_remove_links
t 'enlace correcto preexistente se conserva y no se reclama' check_preexisting_link
rm -f "$PDROOT/usr/local/bin/opencode"
t 'un archivo ajeno no se sobrescribe' check_foreign_file
rm -f "$PDROOT/usr/local/bin/opencode"
t 'repair deja intacto un symlink administrado que cambió de destino' check_changed_link
t 'uninstall_links conserva el symlink cambiado' check_remove_changed_link
rm -f "$PDROOT/usr/local/bin/opencode"
t 'el wrapper OpenCode delega en oci --distro run' check_wrapper_create
rm -f "$OCI_CALL_LOG"
t 'el wrapper reenvía los argumentos originales' check_wrapper_call
t 'modes usa WRAP como ejecutable guest' pd_eval 'WRAP="$STATE/opencode-wrapper.sh"; [[ $(modes_oc_bin) == "$WRAP" ]]'

t 'egress host delega WARP/Tor al guest detached y no marca proxy como propio' check_egress_delegation
t 'el error de inicio incluye el registro detallado del guest' check_egress_start_diagnostic
t 'export_proxy transmite la ruta a OpenCode guest' pd_eval 'PROXY_URL=http://127.0.0.1:8119; export_proxy; [[ $HTTP_PROXY == "$PROXY_URL" && $HTTPS_PROXY == "$PROXY_URL" && $ALL_PROXY == "$PROXY_URL" ]]'
t 'help incluye instalación y operación Debian' bash -c 'OCI_STATE="$STATE" bash ./bin/oci.sh --help | grep -q -- --install-distro && OCI_STATE="$STATE" bash ./bin/oci.sh --help | grep -q -- "--distro run"'

printf '\n[runtime guest]\n'
t 'el runtime guest se puede cargar sin ejecutar main' guest_eval 'declare -F _guest_main >/dev/null && declare -F _guest_exec >/dev/null'
t 'servicio detached guarda salida y errores en el registro guest' check_guest_detached_egress_log
t 'el guest borra proxies heredados para una ruta directa' guest_eval 'HTTP_PROXY=http://stale; _guest_proxy_clear; [[ -z ${HTTP_PROXY:-} && $no_proxy == localhost,127.0.0.1,::1 ]]'
t 'trace guest limpia los proxies stale' guest_eval 'HTTP_PROXY=http://stale; _guest_trace >/dev/null && [[ -z ${HTTP_PROXY:-} ]]'
printf '198.51.100.10:8080\n198.51.100.11:8080\n' > "$GSTATE/proxies.txt"
t 'la lista de proxies se prueba desde el runtime guest' guest_eval 'PROXY_LIST_URL="$GSTATE/proxies.txt"; PROXY_LIST_MIN_BYTES=0; PROXY_TRY_MAX=2; PROXY_PROBE_TIMEOUT=1; _guest_proxy_pick | grep -Eq "^http://198\\.51\\.100\\.(10|11):8080$"'
t 'WARP valida trace y gateway dentro de Debian' guest_eval '_guest_warp_start(){ printf "http://127.0.0.1:8086\n"; }; _guest_trace(){ printf "warp=on\nip=192.0.2.21\n"; }; _guest_gateway_ok(){ [[ $1 == http://127.0.0.1:8086 ]]; }; _guest_egress_up WARP | grep -qx http://127.0.0.1:8086'
t 'WARP rechaza una ruta que falla validación de gateway' guest_eval '_guest_warp_start(){ printf "http://127.0.0.1:8086\n"; }; _guest_trace(){ printf "warp=on\n"; }; _guest_gateway_ok(){ return 1; }; ! _guest_egress_up WARP >/dev/null 2>&1'
t 'Tor también valida el gateway en el guest' guest_eval '_guest_tor_start(){ printf "http://127.0.0.1:8118\n"; }; _guest_gateway_ok(){ [[ $1 == http://127.0.0.1:8118 ]]; }; _guest_egress_up TOR | grep -qx http://127.0.0.1:8118'
t 'WARP_EXTRA permite solo opciones conocidas' guest_eval 'WARP_EXTRA="--scan --country us --invalid --cfon"; _guest_warp_extra_args; [[ ${GUEST_WEXTRA[*]} == "--scan --country US --cfon" ]]'
t 'egress guest valida y devuelve un solo proxy HTTP' check_guest_egress_proxy
t 'warp-cli expone HTTP mediante el bridge Privoxy del guest' check_guest_warp_cli_bridge
t 'warp-plus usa Privoxy y respeta su puerto de salida' check_guest_warp_plus_bridge
t 'usque HTTP proxy usa el puerto HTTP en su URL y en las validaciones' check_guest_usque_http_proxy
t 'guest permite ejecutar herramientas instaladas' check_guest_exec

t 'perfil minimal instala runtime y WARP opcional sin herramientas full' check_guest_install_base
t 'perfil full instala las herramientas Debian adicionales' check_guest_install_full
t 'instalar WARP respeta WARP_MODE=warp-plus aunque warp-cli esté disponible' check_guest_install_forced_warp_plus
t 'WARP en modo auto conserva los motores de reserva aunque instale warp-cli' check_guest_install_auto_warp_fallbacks
t 'el patrón usque encuentra assets Linux arm64/aarch64 reales' check_usque_pattern

printf '\n[confirmaciones y desinstalación segura]\n'
t 'distro run sin comando se rechaza con código 2' check_distro_run_requires_command
t 'distro run conserva flags del comando tras --' check_distro_run_preserves_flags
t 'remove distro se cancela sin TTY ni --yes' bash -c 'rm -f "$PD_LOG"; pd_cli --distro remove >/dev/null 2>&1; ! grep -qx remove "$PD_LOG" 2>/dev/null'
t 'remove distro requiere confirmación explícita para automatización' bash -c 'rm -f "$PD_LOG"; pd_cli --distro remove --yes >/dev/null 2>&1 && grep -qx remove "$PD_LOG"'
mkdir -p "$PDROOT/root" "$BACKUPS"; printf 'keep guest data\n' > "$PDROOT/root/user-data.txt"; printf 'KEEP=1\n' > "$STATE/config.env"; printf 'backup\n' > "$BACKUPS/keep.tgz"
t 'app uninstall conserva Debian, config, backup y guest data' check_app_uninstall
t 'CLI desinstalación no interactiva exige --yes' bash -c 'pd_cli --uninstall >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] && grep -q KEEP=1 "$STATE/config.env"'

printf '\n[protección de comandos host]\n'
mkdir -p "$SAFE_PREFIX/bin"; printf 'symlink target\n' > "$TMPD/link-target"; ln -s "$TMPD/link-target" "$SAFE_PREFIX/bin/opencode-tor"; printf 'user shortcut\n' > "$SAFE_PREFIX/bin/opencode-proxy"
t 'write_cmd crea el lanzador pero no pisa symlinks ni shortcuts ajenos' check_write_cmd
t 'remove_cmds quita solo los wrappers registrados por contenido' check_remove_cmds

printf '\n[sesiones, modos y mantenimiento]\n'
cat > "$SESSION_WRAP" <<'EOWRAP'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$WRAP_ARGS"
EOWRAP
chmod 755 "$SESSION_WRAP"
t '_run_session_inner mantiene WRAP y reenvía argumentos' check_session_wrap
t 'resume_run llama WRAP run --auto -c' check_resume_wrap
t 'catálogo de modos conserva los nueve agentes' bash -c '[[ $(modes_run md_count) == 9 ]] && modes_run "md_valid hacker" && ! modes_run "md_valid unknown"'
t 'render del modo incluye marca y frontmatter' bash -c 'modes_run "md_render hacker" | head -n 2 | grep -qx "# oci-mode: hacker" && modes_run "md_render hacker" | grep -qx "mode: primary"'
t 'instalar y quitar modos conserva archivos ajenos' check_modes_files
t 'modos por CLI funcionan y guardan OC_MODE' check_modes_cli
printf 'A=1\n' > "$STATE/config.env"
t 'backup crea archivo privado con config' check_backup
rm -f "$STATE/config.env"
t 'restore recupera config desde copia validada' check_restore
t 'mantenimiento expone backup/restore/clean/log' bash -c 'OCI_STATE="$STATE" bash ./bin/oci.sh --help | grep -q -- --backup && OCI_STATE="$STATE" bash ./bin/oci.sh --help | grep -q -- --restore && OCI_STATE="$STATE" bash ./bin/oci.sh --help | grep -q -- --clean && OCI_STATE="$STATE" bash ./bin/oci.sh --help | grep -q -- --log'
mkdir -p "$TMPD/tmp/oci-install.test"; printf 'temp\n' > "$TMPD/tmp/oci-install.test/file"; printf 'keep\n' > "$STATE/config.env"
t 'clean borra temporales y conserva configuración' check_clean
t 'help y versión del CLI siguen disponibles' bash -c 'OCI_STATE="$STATE" bash ./bin/oci.sh -V | grep -q "^2\\." && OCI_STATE="$STATE" bash ./bin/oci.sh --help | grep -q -- --install-distro'

printf '\n[instalador, desinstalador e interfaz]\n'
t 'install.sh --help y CLI help anuncian instalación Debian' bash -c 'bash ./install.sh --help | grep -q OCI_DISTRO=1 && OCI_STATE="$STATE" bash ./bin/oci.sh --help | grep -q -- --install-distro'
t 'UI carga y barra de progreso es correcta' check_ui
t 'uninstall.sh entiende --yes' bash -c 'bash ./uninstall.sh --help | grep -q -- --yes'

# Exercise the standalone uninstaller with an isolated HOME/PREFIX and a fake Debian rootfs.
UHOME="$TMPD/uninstall-home"; UPFX="$TMPD/uninstall-prefix"; USTATE="$UHOME/.config/opencode-infinite"
UROOT="$UPFX/var/lib/proot-distro/containers/oci/rootfs"
export UHOME UPFX USTATE UROOT
mkdir -p "$USTATE" "$UHOME/.local/share/oci/backups" "$UHOME/.config/opencode/agents" "$UPFX/bin" "$UROOT/etc" "$UROOT/opt/oci/bin" "$UROOT/opt/oci/libexec" "$UROOT/opt/oci/state"
printf 'ID=debian\n' > "$UROOT/etc/os-release"; printf 'keep guest\n' > "$UROOT/root-data"
printf '#!/bin/sh\nexit 0\n' > "$UROOT/opt/oci/bin/opencode"; chmod 755 "$UROOT/opt/oci/bin/opencode"
printf '#!/bin/bash\n' > "$UROOT/opt/oci/libexec/guest.sh"; chmod 755 "$UROOT/opt/oci/libexec/guest.sh"
printf 'KEEP=1\n' > "$USTATE/config.env"; printf 'backup\n' > "$UHOME/.local/share/oci/backups/keep.tgz"
printf 'user\n' > "$UHOME/.config/opencode/agents/custom.md"
printf '# oci-mode: hacker\n' > "$UHOME/.config/opencode/agents/hacker.md"
printf '#!/usr/bin/env bash\nexec bash "%s/oci.sh" "$@"\n' "$USTATE" > "$UPFX/bin/oci"; chmod 755 "$UPFX/bin/oci"
printf 'user shortcut\n' > "$UPFX/bin/opencode-proxy"
ln -s "$TMPD/link-target" "$UPFX/bin/opencode-tor"
t 'uninstall.sh conserva config, backups, rootfs y symlinks ajenos' check_uninstall_script

printf '\n'
printf '%d pasan, %d fallan\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
