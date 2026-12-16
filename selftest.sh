#!/usr/bin/env bash
set -u
cd "$(dirname "$0")" || exit 1
PASS=0; FAIL=0
ok(){ PASS=$((PASS+1)); printf '  \033[32mPASA\033[0m %s\n' "$*"; }
no(){ FAIL=$((FAIL+1)); printf '  \033[31mFALLA\033[0m %s\n' "$*"; }
t(){ if eval "$2"; then ok "$1"; else no "$1"; fi; }
printf '\nAutopruebas oci\n\n[sintaxis]\n'
for f in bin/oci.sh bin/ocb.sh bin/ui.sh bin/modes.sh bin/maint.sh install.sh uninstall.sh selftest.sh; do t "bash -n $f" "bash -n '$f' 2>/dev/null"; done
printf '\n[estructura]\n'
for f in VERSION LICENSE NOTICE README.md docs/USAGE.md docs/INSTALL.md bin/ui.sh bin/modes.sh bin/maint.sh; do t "existe $f" "[ -f '$f' ]"; done
t 'sin proot' "! grep -q 'proot-distro login' bin/oci.sh bin/ocb.sh"
t 'sin patchelf' "! grep -q 'patchelf --set-interpreter' bin/ocb.sh"
printf '\n[parche ELF]\n'
TMPD=$(mktemp -d); FAKE="$TMPD/fake"
dd if=/dev/zero of="$FAKE" bs=1 count=8192 2>/dev/null
printf '\177ELF\002\001\001' | dd of="$FAKE" bs=1 seek=0 conv=notrunc 2>/dev/null
printf '\100\000\000\000\000\000\000\000' | dd of="$FAKE" bs=1 seek=32 conv=notrunc 2>/dev/null
printf '\070\000' | dd of="$FAKE" bs=1 seek=54 conv=notrunc 2>/dev/null
printf '\003\000' | dd of="$FAKE" bs=1 seek=56 conv=notrunc 2>/dev/null
printf '\003\000\000\000' | dd of="$FAKE" bs=1 seek=64 conv=notrunc 2>/dev/null
printf '\000\004\000\000\000\000\000\000' | dd of="$FAKE" bs=1 seek=72 conv=notrunc 2>/dev/null
printf '\033\000\000\000\000\000\000\000' | dd of="$FAKE" bs=1 seek=96 conv=notrunc 2>/dev/null
printf '/lib/ld-linux-aarch64.so.1\000' | dd of="$FAKE" bs=1 seek=1024 conv=notrunc 2>/dev/null
printf '\004\000\000\000' | dd of="$FAKE" bs=1 seek=120 conv=notrunc 2>/dev/null
printf '\053\004\000\000\000\000\000\000' | dd of="$FAKE" bs=1 seek=128 conv=notrunc 2>/dev/null
printf '\144\000\000\000\000\000\000\000' | dd of="$FAKE" bs=1 seek=152 conv=notrunc 2>/dev/null
printf '\001\000\000\000' | dd of="$FAKE" bs=1 seek=176 conv=notrunc 2>/dev/null
S0=$(stat -c%s "$FAKE"); NEW="/data/data/com.termux/files/usr/glibc/lib/ld-linux-aarch64.so.1"
( . ./bin/ocb.sh; elf_set_interp "$FAKE" "$NEW" ) >/dev/null 2>&1
t 'tamano intacto' "[ \"$(stat -c%s "$FAKE")\" = \"$S0\" ]"
t 'interprete escrito' "( . ./bin/ocb.sh; [ \"\$(elf_interp '$FAKE')\" = '$NEW' ] )"
t 'p_filesz ajustado' "[ \"\$(od -An -tu8 -j 96 -N 8 '$FAKE' | tr -d ' ')\" = \"$(( ${#NEW} + 1 ))\" ]"
t 'NOTEs anulados' "[ \"\$(od -An -tu8 -j 152 -N 8 '$FAKE' | tr -d ' ')\" = 0 ]"
printf '\n[motor]\n'
OCI_NO_MAIN=1 OCI_STATE="$TMPD" bash -c '
  . ./bin/oci.sh
  cfg_set P hola && [ "$(cfg_get P x)" = hola ] && echo CFG_OK
  load_cfg && [ "$OC_EGRESS_DEFAULT" = AUTO ] && echo AUTO_OK
  [ "$(ip_key 1.2.3.4)" = "1.2.3.4" ] && echo IP4_OK
  [ "$(line_class "level=ERROR msg=usage limit")" = rotate ] && echo ROT_OK
  [ "$(line_class "level=ERROR msg=rate limit")" = ask ] && echo ASK_OK
  [ "$(line_class "level=ERROR msg=compaction")" = noop ] && echo NOOP_OK
  declare -F warp_rotate >/dev/null && echo WARP_OK
  [ "$(ip_key 2001:db8:1:2:9:9:9:9)" != "$(ip_key 2001:db8:1:2:3:4:5:6)" ] && echo IP6_OK
  [ "$(ip_key ::1)" != "$(ip_key ::2)" ] && echo IP6Z_OK
  same_ip 0:0:0:0:0:0:0:1 ::1 && echo IP6EQ_OK
  printf "statusCode=429" | grep -Eiq "$PAT_ASK_DEF" && echo ASKPAT_OK
  printf "net_error -100" | grep -Eiq "$PAT_TLS_DEF" && echo TLSPAT_OK
  ROTATE_STOP_COUNT=2; WATCH_STOP_MIN=60; rot_gate; rot_gate; ! rot_gate && echo GATE_OK
  [ "$EGRESS" = AUTO ] && echo EGAUTO_OK
  method_installed NONE && echo NONE_OK
  load_cfg; PAT_ASK_DEF="(bad"; PAT_TLS_DEF="(bad"; ROTATE_STOP_COUNT=2; WATCH_STOP_MIN=60; rot_gate; rot_gate; ! rot_gate && echo GATE_OK
' > "$TMPD/o" 2>/dev/null
for tag in CFG_OK AUTO_OK IP4_OK ROT_OK ASK_OK NOOP_OK WARP_OK IP6_OK IP6Z_OK IP6EQ_OK ASKPAT_OK TLSPAT_OK GATE_OK EGAUTO_OK NONE_OK; do t "motor: $tag" "grep -qx $tag '$TMPD/o'"; done
# regresion 2.4.2: rotacion silenciosa y con motivo (warp.pid muerto, 429)
WRB="$TMPD/wbin"; mkdir -p "$WRB"
printf '#!/usr/bin/env bash\necho "time=x level=ERROR msg=\\"API request failed with status: 429 Too Many Requests\\""\nexit 1\n' > "$WRB/warp-plus"
printf '#!/usr/bin/env bash\nexit 1\n' > "$WRB/privoxy"; chmod 755 "$WRB/warp-plus" "$WRB/privoxy"
WRX="$TMPD/wrx"; mkdir -p "$WRX/xdg" "$WRX/pfx/bin" "$TMPD/tmp"
wrot(){ env PATH="$WRB:$PATH" OCI_NO_MAIN=1 OCI_STATE="$WRX" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c '. ./bin/oci.sh; load_cfg; EGRESS=WARP; ROTATE_TRIES_MAX=2; ROTATE_COOLDOWN=0; '"$1"; }
printf '999999\n' > "$WRX/warp.pid"
t 'warp_stop sin ruido con pid muerto' '[ -z "$(wrot "warp_stop" 2>&1)" ] && [ ! -e "$WRX/warp.pid" ]'
t 'tor_stop sin ruido con pid muerto' 'printf "999999\n" > "$WRX/tor.pid"; printf "999999\n" > "$WRX/privoxy.pid"; [ -z "$(wrot "tor_stop" 2>&1)" ] && [ ! -e "$WRX/tor.pid" ]'
t 'pid_cmdline lee el cmdline' 'wrot "pid_cmdline \$\$" | grep -q bash'
t 'pid_cmdline rechaza ausente' '! wrot "pid_cmdline 999999" >/dev/null'
wrot "rm -f \"\$STATE_DIR/warp.pid\"; hunt_new" > "$WRX/o429" 2>&1
t 'rotacion fallida explica el motivo' 'grep -q "rotacion fallida: API request failed with status: 429" "$WRX/o429"'
t 'rotacion 429 corta al primer intento' '[ "$(grep -c "rotando..." "$WRX/o429")" = 1 ]'
t 'warp_fallida limpia warp.pid' '[ ! -e "$WRX/warp.pid" ]'
t 'warp_why extrae la ultima linea' 'printf "level=INFO msg=hola\nlevel=ERROR msg=\"fallo X\"\n" > "$WRX/warp.log"; [ "$(wrot "warp_why")" = "fallo X" ]'
# regresion 2.4.3: motivos de TOR y PROXY, corte rapido, pista de tunel WARP
printf '#!/usr/bin/env bash\necho "Dec 16 10:00:00.000 [warn] Problem bootstrapping. Stopping."\nexit 1\n' > "$WRB/tor"; chmod 755 "$WRB/tor"
trot(){ env PATH="$WRB:$PATH" OCI_NO_MAIN=1 OCI_STATE="$WRX" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c '. ./bin/oci.sh; load_cfg; EGRESS=TOR; TOR_BOOTSTRAP_WAIT=2; ROTATE_TRIES_MAX=2; ROTATE_COOLDOWN=0; '"$1"; }
xrot(){ env PATH="$WRB:$PATH" OCI_NO_MAIN=1 OCI_STATE="$WRX" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c '. ./bin/oci.sh; load_cfg; EGRESS=PROXY; PROXY_LIST_URL="'"$2"'"; PROXY_TRY_MAX=1; PROXY_PROBE_TIMEOUT=1; PROXY_LIST_MIN_BYTES=0; '"$1"; }
t 'tor_why extrae la ultima linea' 'printf "Dec 16 10:00:00.000 [notice] arrancando\nDec 16 10:00:05.000 [warn] red caida\n" > "$WRX/tor.log"; [ "$(trot "tor_why")" = "red caida" ]'
trot "rm -f \"\$STATE_DIR/tor.pid\"; hunt_new" > "$WRX/otordie" 2>&1
t 'tor que muere da motivo' 'grep -q "rotacion fallida: tor se cerro" "$WRX/otordie"'
t 'tor que muere corta la ronda' '[ "$(grep -c "rotando..." "$WRX/otordie")" = 1 ]'
printf '#!/usr/bin/env bash\nexec sleep 3 </dev/null >/dev/null 2>&1\n' > "$WRB/tor"; chmod 755 "$WRB/tor"
trot "rm -f \"\$STATE_DIR/tor.pid\"; hunt_new" > "$WRX/oboot" 2>&1
t 'tor sin bootstrap da motivo' 'grep -q "rotacion fallida: tor sin bootstrap en 2s" "$WRX/oboot"'
t 'tor sin bootstrap pasa de ruta' 'grep -q "paso a la siguiente ruta" "$WRX/oboot"'
t 'tor sin bootstrap deja tor limpio' '[ ! -e "$WRX/tor.pid" ]'
: > "$WRX/plist0"
printf 'nada util\n' > "$WRX/plist1"
printf '127.0.0.1:11\n' > "$WRX/plist2"
t 'proxy: lista vacia da motivo' 'xrot "egress_rotate || echo \"\$EGRESS_ERR\"" "$WRX/plist0" | grep -q "sin lista de proxies"'
t 'proxy: lista sin ip da motivo' 'xrot "egress_rotate || echo \"\$EGRESS_ERR\"" "$WRX/plist1" | grep -q "lista de proxies sin ip:puerto"'
t 'proxy: ninguno responde da motivo' 'xrot "egress_rotate || echo \"\$EGRESS_ERR\"" "$WRX/plist2" | grep -q "ningun proxy respondio"'
WRB2="$TMPD/wbin2"; mkdir -p "$WRB2"
printf '#!/usr/bin/env bash\necho "time=x level=ERROR msg=\\"connection test failed\\""\nexit 1\n' > "$WRB2/warp-plus"
printf '#!/usr/bin/env bash\nexit 1\n' > "$WRB2/privoxy"; chmod 755 "$WRB2/warp-plus" "$WRB2/privoxy"
wrot2(){ env PATH="$WRB2:$PATH" OCI_NO_MAIN=1 OCI_STATE="$WRX" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c '. ./bin/oci.sh; load_cfg; EGRESS=WARP; ROTATE_TRIES_MAX=2; ROTATE_COOLDOWN=0; '"$1"; }
wrot2 "rm -f \"\$STATE_DIR/warp.pid\"; hunt_new" > "$WRX/otun" 2>&1
t 'WARP sin tunel da pista al final' 'grep -q "WARP no completa el tunel" "$WRX/otun"'
t 'pista WARP solo una vez' '[ "$(grep -c "WARP no completa el tunel" "$WRX/otun")" = 1 ]'
t 'egress_up limpia EGRESS_ERR' 'wrot2 "EGRESS_ERR=viejo; EGRESS=NONE; egress_up; [ -z \"\$EGRESS_ERR\" ]"'
# regresion 2.4.4: egress_auto con avance y fin claro (PROXY -> NONE sin colgarse)
WRB3="$TMPD/wbin3"; mkdir -p "$WRB3"
printf '#!/usr/bin/env bash\necho "time=x level=ERROR msg=\\"connection test failed\\""\nexit 1\n' > "$WRB3/warp-plus"
printf '#!/usr/bin/env bash\nexit 1\n' > "$WRB3/tor"
cat > "$WRB3/curl" <<'EOC'
#!/usr/bin/env bash
url=""
for a in "$@"; do [[ $a == http* ]] && url=$a; done
if [[ $url == *cdn-cgi/trace* ]]; then sleep 0.3; exit 1; fi
if [[ $url == *proxyscrape* ]]; then for i in 1 2 3 4 5; do echo "10.0.0.$i:8080"; done; exit 0; fi
exit 1
EOC
chmod 755 "$WRB3/warp-plus" "$WRB3/tor" "$WRB3/curl"
printf '#!/usr/bin/env bash\nexit 1\n' > "$WRB3/privoxy"; chmod 755 "$WRB3/privoxy"
arot(){ env PATH="$WRB3:$PATH" OCI_NO_MAIN=1 OCI_STATE="$WRX" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c '. ./bin/oci.sh; load_cfg; EGRESS=AUTO; ROTATE_TRIES_MAX=1; ROTATE_COOLDOWN=0; TOR_BOOTSTRAP_WAIT=2; PROXY_TRY_MAX=5; PROXY_PROBE_TIMEOUT=1; PROXY_LIST_URL="https://api.proxyscrape.com/v4/free-proxy-list/get?x=1"; '"$1"; }
arot 'egress_auto WARP TOR PROXY NONE; echo "rc=$? EGRESS=$EGRESS"' > "$WRX/auto1" 2>&1
t 'auto: WARP avisa UDP' 'grep -q "WARP no completa el tunel" "$WRX/auto1"'
t 'auto: TOR pasa de ruta' 'grep -q "TOR no consigue circuito" "$WRX/auto1"'
t 'auto: PROXY cuenta avance' 'grep -q "probando proxies: 5/5" "$WRX/auto1"'
t 'auto: PROXY sin salida no repite ronda' '[ "$(grep -c "Probando ruta PROXY" "$WRX/auto1")" = 1 ] && [ "$(grep -c "rotando..." "$WRX/auto1")" = 3 ]'
t 'auto: cae a NONE con aviso' 'grep -q "uso conexion directa (NONE)" "$WRX/auto1" && grep -q "^rc=0 EGRESS=NONE" "$WRX/auto1"'
arot 'egress_auto WARP TOR PROXY; echo "rc=$? EGRESS=$EGRESS PM=$PROBE_MODE"' > "$WRX/auto2" 2>&1
t 'auto sin NONE dice sin ruta' 'grep -q "^rc=1 EGRESS=PROXY" "$WRX/auto2"'
t 'auto resetea PROBE_MODE' 'grep -q " PM=0$" "$WRX/auto2"'
t 'auto: presupuesto PROXY 30s en sondeo' 'grep -q "budget=30" bin/oci.sh'

# regresion 2.5.0: portado del lanzador Linux (linux-0.4.9) a Termux
# - lista de proxies minima y verificacion opcional de la API
t 'proxy: lista corta se rechaza' 'xrot2(){ env PATH="$WRB:$PATH" OCI_NO_MAIN=1 OCI_STATE="$WRX" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c ". ./bin/oci.sh; load_cfg; EGRESS=PROXY; PROXY_LIST_URL=\"$WRX/plist1\"; PROXY_LIST_MIN_BYTES=20; PROXY_TRY_MAX=1; egress_rotate || echo \"\$EGRESS_ERR\""; }; xrot2 | grep -q "demasiado corta"'
t 'proxy: API check rechaza 000' 'cat > "$WRB3/curl2" <<"EOC"
#!/usr/bin/env bash
url=""; for a in "$@"; do [[ $a == http* ]] && url=$a; done
if [[ $url == *cdn-cgi/trace* ]]; then printf "ip=1.2.3.4\n"; exit 0; fi
if [[ $url == *api.opencode.ai* ]]; then shift; printf "000"; exit 0; fi
exit 0
EOC
chmod 755 "$WRB3/curl2"
WB4="$TMPD/wbin4"; mkdir -p "$WB4"; cp "$WRB3/curl2" "$WB4/curl"; printf "10.0.0.1:8080\n" > "$WRX/plist_ok"
env PATH="$WB4:$PATH" OCI_NO_MAIN=1 OCI_STATE="$WRX" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c ". ./bin/oci.sh; load_cfg; EGRESS=PROXY; PROXY_LIST_URL=\"$WRX/plist_ok\"; PROXY_LIST_MIN_BYTES=0; PROXY_TRY_MAX=1; PROXY_PROBE_TIMEOUT=1; PROXY_API_CHECK=1; egress_rotate || echo fallo" | grep -q fallo'
t 'proxy: API check acepta 200' 'cat > "$WB4/curl" <<"EOC"
#!/usr/bin/env bash
url=""; for a in "$@"; do [[ $a == http* ]] && url=$a; done
if [[ $url == *cdn-cgi/trace* ]]; then printf "ip=1.2.3.4\n"; exit 0; fi
if [[ $url == *api.opencode.ai* ]]; then printf "200"; exit 0; fi
exit 0
EOC
chmod 755 "$WB4/curl"
env PATH="$WB4:$PATH" OCI_NO_MAIN=1 OCI_STATE="$WRX" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c ". ./bin/oci.sh; load_cfg; EGRESS=PROXY; PROXY_LIST_URL=\"$WRX/plist_ok\"; PROXY_LIST_MIN_BYTES=0; PROXY_TRY_MAX=1; PROXY_PROBE_TIMEOUT=1; PROXY_API_CHECK=1; egress_rotate && echo \"PROXY_URL=\$PROXY_URL\"" | grep -q "PROXY_URL=http://10.0.0.1:8080"'
# - WARP_EXTRA filtra solo opciones utiles de warp-plus
t 'warp_extra_args filtra' 'OCI_NO_MAIN=1 . ./bin/oci.sh; WARP_EXTRA="--scan --rm -rf --cfon --country us --evil"; warp_extra_args; [ "${WEXTRA[*]}" = "--scan --cfon --country US" ]'
t 'warp_extra_args vacio' 'OCI_NO_MAIN=1 . ./bin/oci.sh; WARP_EXTRA=""; warp_extra_args; [ ${#WEXTRA[@]} = 0 ]'
# - auto_pick elige la ruta mas rapida medida y reinicia la cadena por ella
t 'auto_pick: la mas rapida' 'OCI_NO_MAIN=1 . ./bin/oci.sh; mkdir -p "$STATE_DIR"; method_installed(){ [ "$1" = WARP ] || [ "$1" = TOR ] || [ "$1" = PROXY ]; }; printf 500 > "$STATE_DIR/method_WARP.ms"; printf 90 > "$STATE_DIR/method_TOR.ms"; printf 300 > "$STATE_DIR/method_PROXY.ms"; [ "$(auto_pick)" = TOR ]'
t 'auto_pick: vacio sin medidas' 'OCI_NO_MAIN=1 . ./bin/oci.sh; mkdir -p "$STATE_DIR"; rm -f "$STATE_DIR"/method_*.ms; method_installed(){ return 0; }; [ -z "$(auto_pick)" ]'
# - egress_up guarda la duracion medida de la ruta
t 'egress_up mide la ruta' 'env OCI_NO_MAIN=1 OCI_STATE="$TMPD/m2" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c ". ./bin/oci.sh; load_cfg; EGRESS=NONE; egress_up; [ -z \"\$(method_ms NONE)\" ]"; env OCI_NO_MAIN=1 OCI_STATE="$TMPD/m2" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c ". ./bin/oci.sh; load_cfg; mkdir -p \"\$STATE_DIR\"; warp_start(){ PROXY_URL=http://127.0.0.1:1; [ -n \"\$PROXY_URL\" ]; }; EGRESS=WARP; egress_up && [ -n \"\$(method_ms WARP)\" ]"'
# - candado de sesion: otra ventana viva se detecta, pid muerto no
t 'lock: detecta otra ventana viva' 'env OCI_NO_MAIN=1 OCI_STATE="$TMPD/lk" XDG_CONFIG_HOME="$WRX/xdg" OCUI_COLOR=off bash -c ". ./bin/oci.sh; mkdir -p \"\$STATE_DIR\"; sleep 30 & SP=\$!; printf \"%s %s\n\" \"\$SP\" \"\$(pid_start \$SP)\" > \"\$LOCK\"; other_open; rc=\$?; kill \$SP; exit \$rc"'
t 'lock: pid muerto no bloquea' 'env OCI_NO_MAIN=1 OCI_STATE="$TMPD/lk" XDG_CONFIG_HOME="$WRX/xdg" OCUI_COLOR=off bash -c ". ./bin/oci.sh; printf \"999999 1\n\" > \"\$LOCK\"; ! other_open"'
t 'lock: take/free propio' 'env OCI_NO_MAIN=1 OCI_STATE="$TMPD/lk" XDG_CONFIG_HOME="$WRX/xdg" OCUI_COLOR=off bash -c ". ./bin/oci.sh; lock_take; [ -s \"\$LOCK\" ] && lock_free && [ ! -e \"\$LOCK\" ]"'
# - crash_retry: tras 3 caidas en 10 min se rinde; NONE no reintenta
t 'crash_retry: 3 caidas para' 'env OCI_NO_MAIN=1 OCI_STATE="$TMPD/lk" XDG_CONFIG_HOME="$WRX/xdg" OCUI_COLOR=off bash -c ". ./bin/oci.sh; load_cfg; EGRESS=WARP; crash_retry 1 >/dev/null; crash_retry 1 >/dev/null; crash_retry 1 >/dev/null" ; [ $? = 1 ]'
t 'crash_retry: NONE no reintenta' 'env OCI_NO_MAIN=1 OCI_STATE="$TMPD/lk2" XDG_CONFIG_HOME="$WRX/xdg" OCUI_COLOR=off bash -c ". ./bin/oci.sh; load_cfg; EGRESS=NONE; crash_retry 1 >/dev/null" ; [ $? = 2 ]'
# - accesos directos opencode-tor / opencode-warp / opencode-proxy
t 'write_cmd instala accesos directos' 'env OCI_NO_MAIN=1 OCI_STATE="$TMPD/lk3" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$WRX/pfx2" OCUI_COLOR=off bash -c ". ./bin/oci.sh; mkdir -p \"\$STATE_DIR\"; touch \"\$STATE_DIR/oci.sh\"; write_cmd" && [ -x "$WRX/pfx2/bin/opencode-tor" ] && grep -q -- "--preset TOR" "$WRX/pfx2/bin/opencode-tor" && [ -x "$WRX/pfx2/bin/opencode-proxy" ]'
t 'OC_OTHER_WINDOW en ajustes' 'grep -q "add_set OC_OTHER_WINDOW" bin/oci.sh'


# regresion 2.6.0: WARP por MASQUE (usque) como motor alterno, y arranque por HTTP/2 (TCP) si UDP esta bloqueado
UB="$TMPD/ubin"; mkdir -p "$UB"
cat > "$UB/usque" <<'EOU'
#!/usr/bin/env bash
for a in "$@"; do case $a in register) cfg=""; while [ $# -gt 1 ]; do [ "$1" = -c ] && cfg=$2; shift; done
  printf '{"private_key":"x","id":"y"}\n' > "$cfg"; echo "Successful registration" >> "${cfg%/*}/usque.log"; exit 0;; esac; done
echo "failed to connect to endpoint: context deadline exceeded" >> "${PWD}/usque.log"; exit 1
EOU
chmod 755 "$UB/usque"
USQSH="$TMPD/usq.sh"
cat > "$USQSH" <<'EOS'
#!/usr/bin/env bash
env PATH="$UB:$PATH" OCI_NO_MAIN=1 OCI_STATE="$TMPD/usq" XDG_CONFIG_HOME="$TMPD/xdg" PREFIX="$TMPD/usqpfx" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c '. ./bin/oci.sh; load_cfg; WARP_PORT=18086; WARP_WAIT=5; . '"$1" >"$TMPD/usq.out" 2>&1
EOS
usqsh(){ local f; f=$(mktemp "$TMPD/usq.XXXX"); printf '%s\n' "$1" > "$f"; UB="$UB" TMPD="$TMPD" bash "$USQSH" "$f"; cat "$TMPD/usq.out"; }
t 'usque: registra y falla al abrir puerto con motivo' 'usqsh "WARP_MODE=usque; EGRESS=WARP; warp_start || echo ERR=\$EGRESS_ERR" | grep -q "ERR=usque no abrio el puerto: .*failed to connect"'
t 'usque: register crea usque.json' '[ -s "$TMPD/usq/usque.json" ] && grep -q private_key "$TMPD/usq/usque.json"'
t 'usque: no deja warp.pid' '[ ! -e "$TMPD/usq/warp.pid" ] && [ ! -e "$TMPD/usq/warp.engine" ]'
t 'usque: DRY no arranca' 'usqsh "DRY=1; WARP_MODE=usque; EGRESS=WARP; warp_start && echo PU=\$PROXY_URL" | grep -qx "PU=http://127.0.0.1:18086"'
t 'usque: method_installed WARP' 'usqsh "WARP_MODE=usque; method_installed WARP && echo MI" | grep -qx MI'
t 'usque: WARP_MODE warp-plus ignora usque' 'usqsh "warp_installed(){ return 1; }; WARP_MODE=warp-plus; EGRESS=WARP; warp_start 2>&1 || echo ERR=\$EGRESS_ERR" | grep -q "ERR=warp-plus ausente"'
t 'usque: auto cae a usque si no hay warp-plus' 'usqsh "warp_installed(){ return 1; }; WARP_MODE=auto; EGRESS=WARP; warp_start 2>&1 || echo ERR=\$EGRESS_ERR" | grep -q "ERR=usque no abrio"'
t 'usque: rotate con motor usque registra identidad nueva' 'rm -f "$TMPD/usq/launcher.log"; usqsh "warp_installed(){ return 1; }; warp_stop; echo usque > \$STATE_DIR/warp.engine; echo {} > \$STATE_DIR/usque.json; warp_rotate >/dev/null 2>&1; echo RC=\$?" | grep -qx RC=1 && grep -q "usque: registrando identidad MASQUE" "$TMPD/usq/launcher.log"'
t 'usque: rotate con motor warp-plus conserva usque.json' 'usqsh "warp_installed(){ return 1; }; warp_stop; echo {} > \$STATE_DIR/usque.json; warp_rotate >/dev/null 2>&1; [ -e \$STATE_DIR/usque.json ] && echo KP" | grep -qx KP'
t 'oci --install-usque en help' 'OCI_STATE="$TMPD" bash ./bin/oci.sh --help | grep -q -- --install-usque'
t 'usque: start no usa WARP_EXTRA' '! sed -n "/^usque_start()/,/^  gateway_ok/p" bin/oci.sh | grep -q WEXTRA'


# regresion 2.6.1: nombre exacto de los releases (usque_<version>_android_arm64.zip) y arreglo del 404
WT="$TMPD/wt"; mkdir -p "$WT"
cat > "$WRX/rel.json" <<'EOR'
{"assets":[{"browser_download_url":"https://github.com/Diniboy1123/usque/releases/download/v5.0.0/checksums.txt"},{"browser_download_url":"https://github.com/Diniboy1123/usque/releases/download/v5.0.0/usque_5.0.0_android_arm64.zip"},{"browser_download_url":"https://github.com/Diniboy1123/usque/releases/download/v5.0.0/usque_5.0.0_linux_amd64.zip"}]}
EOR
t 'gh_asset: ignora checksums' '! OCI_NO_MAIN=1 bash -c ". ./bin/oci.sh; _gh_asset \"file://$WRX/rel.json\" \"usque_[^\\\"]*_android_arm64\\\\.zip\"" | grep -q checksums'
# zip falso con usque, escrito en bash puro (Termux no trae zip(1))
crc32of(){ local c=4294967295 b i; local -a bs; bs=($(od -An -tu1 -v "$1"))
  for b in "${bs[@]}"; do c=$(( c ^ b )); for ((i=0;i<8;i++)); do if (( c & 1 )); then c=$(( (c >> 1) ^ 0xedb88320 )); else c=$(( c >> 1 )); fi; done; done
  printf '%08x' $(( (c ^ 4294967295) & 4294967295 )); }
mkzip(){ local out=$1 name=$2 src=$3 crc size n cdoff cdlen v
  crc=$(crc32of "$src"); size=$(stat -c%s "$src"); n=${#name}
  cdoff=$(( 30 + n + size )); cdlen=$(( 46 + n ))
  lw(){ v=$1; for ((i=0;i<$2;i++)); do printf "\\$(printf '%03o' $(( v & 255 )))"; v=$(( v >> 8 )); done; }
  { lw $((0x04034b50)) 4; lw 20 2; lw 0 2; lw 0 2; lw 0 2; lw 0 2; lw $((0x$crc)) 4; lw "$size" 4; lw "$size" 4; lw "$n" 2; lw 0 2; printf '%s' "$name"; cat "$src"
    lw $((0x02014b50)) 4; lw 20 2; lw 20 2; lw 0 2; lw 0 2; lw 0 2; lw 0 2; lw $((0x$crc)) 4; lw "$size" 4; lw "$size" 4; lw "$n" 2; lw 0 2; lw 0 2; lw 0 2; lw 0 2; lw 0 4; lw 0 4; printf '%s' "$name"
    lw $((0x06054b50)) 4; lw 0 2; lw 0 2; lw 1 2; lw 1 2; lw "$cdlen" 4; lw "$cdoff" 4; lw 0 2
  } > "$out"; }
mkdir -p "$WT/z" && printf '#!/usr/bin/env bash\necho fake\n' > "$WT/z/usque" && chmod 755 "$WT/z/usque" && mkzip "$WT/usque.zip" usque "$WT/z/usque"
t 'mkzip genera zip valido' '( cd "$WT/z" && rm -f usque && unzip -o -q "$WT/usque.zip" && grep -q fake usque )'
cp "$WT/usque.zip" "$WRX/usque_5.0.0_android_arm64.zip"
t 'install_usque: falla 404 y acierta en la siguiente URL' 'OCI_NO_MAIN=1 OCI_STATE="$TMPD/wt" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$TMPD/wtp" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c ". ./bin/oci.sh; load_cfg; mkdir -p \"\$PREFIX/bin\"; UN=\"$WRX\"; _warp_fetch \"\" usque\\* \"\$USQUE_BIN\" \"https://github.com/Diniboy1123/usque/releases/latest/download/usque_android_arm64.zip\" \"file://\$UN/usque_5.0.0_android_arm64.zip\" && echo OKU" | grep -qx OKU'
t 'install_usque: deja el binario ejecutable' '[ -x "$TMPD/wtp/bin/usque" ] && head -n1 "$TMPD/wtp/bin/usque" | grep -q bash'
printf '%s\n' '_warp_fetch "" "usque*" "'"$TMPD"'/wtp/bin/usque2" "file:///no/existe/x.zip" || echo "ERR=$WARP_FETCH_ERR"' > "$TMPD/wt/f.sh"
t 'install_usque: guarda motivo si todo falla' 'OCI_NO_MAIN=1 OCI_STATE="$TMPD/wt" XDG_CONFIG_HOME="$WRX/xdg" PREFIX="$TMPD/wtp" OCUI_COLOR=off TMPDIR="$TMPD/tmp" bash -c ". ./bin/oci.sh; load_cfg; . \"$TMPD/wt/f.sh\"" 2>/dev/null | grep -q "ERR=descarga fallida"' 
t 'install_usque: usa la API antes que la URL fija' 'grep -q "_gh_asset \"\$api\" \"usque_" bin/oci.sh && grep -q "USQUE_PIN=\"5.0.0\"" bin/oci.sh && grep -q "WARP_PIN=\"1.2.6\"" bin/oci.sh'
t 'install_usque: USQUE_URL tiene prioridad' 'grep -q "if \[ -n \"\${USQUE_URL:-}\" \]" bin/oci.sh && grep -q "if \[ -n \"\${WARP_URL:-}\" \]" bin/oci.sh'
t 'install_usque: fallo muestra motivo' 'grep -q "usque no instalado (opcional):" bin/oci.sh && grep -q "say err \"usque no instalado:" bin/oci.sh'
t 'install_warp: avisa motivo' 'grep -q "WARP_FETCH_ERR:-fallo" bin/oci.sh'
t 'instalador informa usque' 'grep -q "usque instalado (WARP MASQUE" install.sh && grep -q "usque ausente; WARP solo por warp-plus" install.sh' 

printf '\n[modos]\n'
MODT="$TMPD/modes"; mkdir -p "$MODT"
modes_run(){ OCI_MODES_DIR="$MODT" bash -c '. ./bin/modes.sh; '"$1"; }
t 'catalogo: 9 modos' '[ "$(modes_run md_count)" = 9 ]'
t 'hacker valido' 'modes_run "md_valid hacker"'
t 'jailbreak valido' 'modes_run "md_valid jailbreak"'
t 'desconocido invalido' '! modes_run "md_valid nope" && ! modes_run "md_valid all"'
t 'render: marca oci-mode' 'modes_run "md_render hacker" | head -n 2 | grep -qx "# oci-mode: hacker"'
t 'render: mode primary' 'modes_run "md_render hacker" | grep -qx "mode: primary"'
t 'render: description' 'modes_run "md_render hacker" | grep -Eq "^description: \".+\"$"'
t 'render: color hex' 'modes_run "md_render hacker" | grep -Eq "^color: \"#[0-9a-fA-F]{6}\"$"'
t 'render: permissions' 'modes_run "md_render jailbreak" | grep -qx "  - action: shell" && modes_run "md_render jailbreak" | grep -qx "    effect: allow"'
t 'render: dos delimitadores' '[ "$(modes_run "md_render hacker" | grep -c "^---$")" = 2 ]'
t 'render: cuerpo presente' 'modes_run "md_render hacker" | grep -q "hacker etico"'
t 'instalar escribe archivo' 'modes_run "md_install hacker" && [ -f "$MODT/hacker.md" ]'
t 'instalado detectado' 'modes_run "md_installed hacker"'
t 'instalar todos: 9' '[ "$(modes_run md_install_all)" = 9 ]'
t 'cuenta instalados: 9' '[ "$(modes_run md_installed_count)" = 9 ]'
printf 'mio\n' > "$MODT/pentest.md"
t 'no pisa archivo ajeno (rc=2)' 'modes_run "md_install pentest"; [ $? = 2 ]'
t 'contenido ajeno intacto' '[ "$(cat "$MODT/pentest.md")" = mio ]'
t 'remove_all solo quita los de oci' 'modes_run md_remove_all >/dev/null; [ -f "$MODT/pentest.md" ] && [ ! -f "$MODT/hacker.md" ] && [ "$(modes_run md_installed_count)" = 0 ]'
t 'remove no toca ajenos' '! modes_run "md_remove pentest" && [ -f "$MODT/pentest.md" ]'
XQ="$TMPD/xdg"; mkdir -p "$XQ"
t 'oci --modes list' "OCI_STATE='$TMPD' XDG_CONFIG_HOME='$XQ' bash ./bin/oci.sh --modes list | grep -q 'hacker'"
t 'oci --modes install hacker' "OCI_STATE='$TMPD' XDG_CONFIG_HOME='$XQ' bash ./bin/oci.sh --modes install hacker >/dev/null && [ -f '$XQ/opencode/agents/hacker.md' ]"
t 'oci --modes use guarda OC_MODE' "OCI_STATE='$TMPD' XDG_CONFIG_HOME='$XQ' bash ./bin/oci.sh --modes use hacker >/dev/null && grep -qx 'OC_MODE=hacker' '$TMPD/config.env'"
t 'oci --modes use ID malo rc=2' "OCI_STATE='$TMPD' XDG_CONFIG_HOME='$XQ' bash ./bin/oci.sh --modes use nope >/dev/null 2>&1; [ \$? = 2 ]"
t 'oci --modes remove all' "OCI_STATE='$TMPD' XDG_CONFIG_HOME='$XQ' bash ./bin/oci.sh --modes remove all >/dev/null && [ ! -f '$XQ/opencode/agents/hacker.md' ] && ! grep -q '^OC_MODE=hacker' '$TMPD/config.env'"
t 'oci --help lista --modes' "OCI_STATE='$TMPD' bash ./bin/oci.sh --help | grep -q -- '--modes'"
PFX="$TMPD/pfx"; mkdir -p "$PFX/bin"
cat > "$PFX/bin/opencode" <<OCEOF
#!/usr/bin/env bash
store="$TMPD/svcenv"
case "\$1 \$2" in
  "service get") [ "\$3" = env ] && [ -f "\$store" ] && cat "\$store"; exit 0;;
  "service set") [ "\$3" = env ] && printf '%s' "\$5" > "\$store"; exit 0;;
  "service unset") rm -f "\$store"; exit 0;;
  "service status") echo stopped; exit 0;;
esac
exit 0
OCEOF
chmod 755 "$PFX/bin/opencode"
modes_svc(){ env OCI_NO_MAIN=1 TMPD="$TMPD" OCI_STATE="$TMPD" XDG_CONFIG_HOME="$XQ" PREFIX="$PFX" OCUI_COLOR=off bash -c '. ./bin/oci.sh; load_cfg; '"$1"; }
r1=$(modes_svc 'md_install_all >/dev/null; modes_set_active hacker; modes_apply_default; cat "$TMPD/svcenv"')
t 'default agent: fija service env' '[ "$r1" = "{\"default_agent\":\"hacker\"}" ]'
t 'default agent: quitar limpia env' 'modes_svc "modes_set_active \"\"; modes_apply_default && [ ! -f \"$TMPD/svcenv\" ]"'
printf '{"otra":"cosa"}' > "$TMPD/svcenv"
r2=$(modes_svc 'modes_set_active hacker; modes_apply_default; printf "|%s|" "$?"')
r3=$(cat "$TMPD/svcenv")
t 'default agent: no pisa env ajeno' '[ "$r2" = "|5|" ] && [ "$r3" = "{\"otra\":\"cosa\"}" ]'
rm -f "$TMPD/svcenv"
t 'modes_export define default_agent' 'modes_svc "modes_set_active hacker; modes_export; [ \"\$OPENCODE_CONFIG_CONTENT\" = \"{\\\"default_agent\\\":\\\"hacker\\\"}\" ]"'
t 'modes_fix_active limpia modo borrado' 'modes_svc "modes_set_active hacker; rm -f \"\$(md_file hacker)\"; modes_fix_active; [ -z \"\$OC_MODE\" ]"'
printf '\n[mantenimiento]\n'
maint_run(){ env OCI_NO_MAIN=1 OCI_STATE="$TMPD" XDG_CONFIG_HOME="$XQ" PREFIX="$PFX" OCUI_COLOR=off OCI_BACKUP_DIR="$TMPD/backups" TMPDIR="$TMPD/tmp" bash -c '. ./bin/oci.sh; load_cfg; '"$1"; }
# entorno para invocar bin/oci.sh como proceso: TMPDIR aislado (nunca el real)
maint_env(){ printf 'OCI_STATE=%s XDG_CONFIG_HOME=%s OCI_BACKUP_DIR=%s TMPDIR=%s OCUI_COLOR=off OCI_NO_ANIM=1' "$TMPD" "$XQ" "$TMPD/backups" "$TMPD/tmp"; }
MAG="$XQ/opencode/agents"
mkdir -p "$TMPD/tmp" "$TMPD/backups"
printf 'X=1\nOC_MODE=hacker\n' > "$TMPD/config.env"
printf 'rotate=foo\n' > "$TMPD/patterns.conf"
maint_run 'md_install_all >/dev/null 2>&1; true'
BFILE=$(maint_run 'backup_create')
t 'backup crea archivo' '[ -f "$BFILE" ] && [ "${BFILE##*.}" = tgz ]'
t 'backup es de oci' 'tar -xzOf "$BFILE" ./manifest.txt 2>/dev/null | grep -q "^oci="'
t 'backup guarda config' 'tar -tzf "$BFILE" | grep -qx "./config.env"'
t 'backup guarda patrones' 'tar -tzf "$BFILE" | grep -qx "./patterns.conf"'
t 'backup guarda agentes' 'tar -tzf "$BFILE" | grep -q "^./agents/hacker.md$"'
t 'backup con permisos 600' '[ "$(stat -c%a "$BFILE")" = 600 ]'
printf 'ORIG=1\n' > "$TMPD/tmp/sentinel"; rm -f "$TMPD/config.env" "$TMPD/patterns.conf" "$MAG/hacker.md"
maint_run 'backup_restore latest' >/dev/null
t 'restore recupera config' 'grep -qx "X=1" "$TMPD/config.env"'
t 'restore recupera patrones' 'grep -qx "rotate=foo" "$TMPD/patterns.conf"'
t 'restore recupera agentes' '[ -f "$MAG/hacker.md" ]'
t 'restore detecta .tgz ajeno' 'mkdir -p "$TMPD/tmp/x" && printf basura > "$TMPD/tmp/x/manifest.txt" && tar -czf "$TMPD/tmp/otro.tgz" -C "$TMPD/tmp/x" . && ! maint_run "backup_restore $TMPD/tmp/otro.tgz" >/dev/null 2>&1'
python3 - "$TMPD/evil.tgz" <<'PYEOF' 2>/dev/null || true
import sys, tarfile, io
with tarfile.open(sys.argv[1], 'w:gz') as tf:
    ti = tarfile.TarInfo('../escape'); data = b'mal'; ti.size = len(data)
    tf.addfile(ti, io.BytesIO(data))
PYEOF
t 'restore rechaza rutas ..' '! maint_run "backup_restore $TMPD/evil.tgz" >/dev/null 2>&1'
maint_run 'BACKUP_KEEP=2; backup_create >/dev/null; backup_create >/dev/null; backup_create >/dev/null; true'
t 'rotacion conserva BACKUP_KEEP' 'maint_run "ls -1 $TMPD/backups/oci-backup-*.tgz | wc -l" | grep -qx 2'
printf 't' > "$TMPD/resume.out"; printf 't' > "$TMPD/limit.flag"; printf 't' > "$TMPD/ask.flag"
touch "$TMPD/warp.zip"; mkdir -p "$TMPD/warp.x"
printf 't' > "$TMPD/tmp/oc.tar.gz"; mkdir -p "$TMPD/tmp/oci-install.9"; printf 'r' > "$TMPD/tmp/oci-install.9/f"
t 'clean_targets lista temporales' 'maint_run clean_targets | grep -q "$TMPD/resume.out"'
t 'clean_targets no toca sentinel' '! maint_run clean_targets | grep -q sentinel'
t 'clean_targets no toca config' '! maint_run clean_targets | grep -qx "$TMPD/config.env"'
maint_run 'clean_cli' >/dev/null
t 'clean borra temporales' '[ ! -e "$TMPD/resume.out" ] && [ ! -e "$TMPD/limit.flag" ] && [ ! -e "$TMPD/warp.zip" ] && [ ! -e "$TMPD/warp.x" ] && [ ! -e "$TMPD/tmp/oc.tar.gz" ] && [ ! -e "$TMPD/tmp/oci-install.9" ]'
t 'clean conserva lo importante' '[ -f "$TMPD/config.env" ] && [ -f "$TMPD/tmp/sentinel" ] && [ -f "$MAG/hacker.md" ]'
printf 'linea ip 1.2.3.4\nlinea 1.2.3.99\nlauncher /home/alice/x nivel=INFO\n' > "$TMPD/launcher.log"
t 'log_show enmascara IP' 'maint_run "log_show 10" | grep -c "1\.2\.3\.x" | grep -qx 2'
t 'log_show oculta usuario' 'maint_run "log_show 10" | grep -q "<usuario>/x"'
rm -rf "$TMPD/backups"/*; mkdir -p "$TMPD/reports"
for i in 1 2 3 4 5 6 7; do printf 'r\n' > "$TMPD/reports/support-2026010$i.txt"; sleep 0.01; done
t 'clean rota informes (conserva 5)' 'maint_run clean_targets | grep -c reports | grep -qx 2'
maint_run 'backup_create >/dev/null' >/dev/null
t 'doctor lista copias' 'maint_run doctor 2>&1 | grep -q "copias:"'
t 'doctor avisa limpieza pendiente' 'printf "t" > "$TMPD/limit.flag"; maint_run doctor 2>&1 | grep -q "limpieza pendiente"; maint_run clean_cli >/dev/null'
t 'oci --backup' "$(maint_env) bash ./bin/oci.sh --backup | grep -q 'copia:'"
t 'oci --log' "$(maint_env) bash ./bin/oci.sh --log 5 | grep -q '<usuario>'"
t 'oci --clean --dry-run no borra' "printf 't' > '$TMPD/resume.out'; $(maint_env) bash ./bin/oci.sh --clean --dry-run >/dev/null && [ -f '$TMPD/resume.out' ]"
t 'oci --clean borra' "$(maint_env) bash ./bin/oci.sh --clean >/dev/null && [ ! -e '$TMPD/resume.out' ]"
# regresion 2.4.1: clean nunca borra el cwd ni el arbol de un instalador vivo
RROOT=$PWD
CI="$TMPD/tmp/oci-install.ci"; mkdir -p "$CI/bin"
clean_from(){ ( cd "$1" && env OCI_NO_MAIN=1 OCI_STATE="$TMPD" XDG_CONFIG_HOME="$XQ" OCI_BACKUP_DIR="$TMPD/backups" TMPDIR="$TMPD/tmp" bash -c ". '$RROOT/bin/oci.sh'; load_cfg; clean_targets" 2>/dev/null ); }
t 'clean no lista el cwd' "! clean_from '$CI' | grep -q 'oci-install\.ci'"
t 'clean no lista ancestro del cwd' "! clean_from '$CI/bin' | grep -q 'oci-install\.ci'"
t 'oci --clean desde el arbol no lo borra' "( cd '$CI' && OCI_STATE='$TMPD' XDG_CONFIG_HOME='$XQ' OCI_BACKUP_DIR='$TMPD/backups' TMPDIR='$TMPD/tmp' bash '$RROOT/bin/oci.sh' --clean >/dev/null 2>&1; [ -d '$CI' ] && [ -d '$CI/bin' ] )"
mkdir -p "$TMPD/tmp/oci-install.other"; printf 'r' > "$TMPD/tmp/oci-install.other/f"
t 'clean si borra arbol ajeno sin instalador' "maint_run clean_cli >/dev/null; [ ! -e '$TMPD/tmp/oci-install.other' ]"
mkdir -p "$TMPD/tmp/oci-install.live"; printf 'r' > "$TMPD/tmp/oci-install.live/f"
sleep 30 & LIVEPID=$!
printf '%s\n' "$LIVEPID" > "$TMPD/tmp/oci-install.live/.oci.pid"
t 'clean respeta instalador vivo' "maint_run clean_cli >/dev/null; [ -e '$TMPD/tmp/oci-install.live/f' ]"
kill "$LIVEPID" 2>/dev/null; wait "$LIVEPID" 2>/dev/null
t 'clean borra instalador muerto' "maint_run clean_cli >/dev/null; [ ! -e '$TMPD/tmp/oci-install.live' ]"
rm -rf "$CI"
t 'oci --help lista --backup' "OCI_STATE='$TMPD' TMPDIR='$TMPD/tmp' bash ./bin/oci.sh --help | grep -q -- '--backup'"
t 'oci --help lista --restore' "OCI_STATE='$TMPD' TMPDIR='$TMPD/tmp' bash ./bin/oci.sh --help | grep -q -- '--restore'"
t 'oci --help lista --clean' "OCI_STATE='$TMPD' TMPDIR='$TMPD/tmp' bash ./bin/oci.sh --help | grep -q -- '--clean'"
t 'oci --help lista --log' "OCI_STATE='$TMPD' TMPDIR='$TMPD/tmp' bash ./bin/oci.sh --help | grep -q -- '--log'"
t 'oci --help lista --install-dev' "OCI_STATE='$TMPD' TMPDIR='$TMPD/tmp' bash ./bin/oci.sh --help | grep -q -- '--install-dev'"
DR="$TMPD/devrepo"; DS="$TMPD/devstate"; DH="$TMPD/devhome"
mkdir -p "$DS" "$DR/bin" "$DH/.opencode" "$TMPD/devpfx/bin"
printf 'viejo motor\n' > "$DS/oci.sh"
printf 'viejo modos\n' > "$DS/modes.sh"; printf 'viejo maint\n' > "$DS/maint.sh"
cp bin/oci.sh bin/modes.sh bin/maint.sh bin/ocb.sh bin/ui.sh "$DR/bin/"
printf 'ob_install(){ return 0; }\nob_tools(){ return 0; }\nensure_glibc(){ return 0; }\n' >> "$DR/bin/ocb.sh"
ln=$(grep -n 'if \[ -z "${OCI_NO_MAIN:-}" \]' "$DR/bin/oci.sh" | head -n1 | cut -d: -f1)
{ head -n $(( ln - 1 )) "$DR/bin/oci.sh"; printf 'ensure_deps(){ return 0; }\ninstall_warp(){ return 1; }\ninstall_usque(){ return 1; }\nob_install(){ return 0; }\n'; tail -n +$ln "$DR/bin/oci.sh"; } > "$DR/bin/oci.new" && mv -f "$DR/bin/oci.new" "$DR/bin/oci.sh"
env HOME="$DH" OCI_STATE="$DS" XDG_CONFIG_HOME="$XQ" PREFIX="$TMPD/devpfx" TMPDIR="$TMPD/tmp" OCUI_COLOR=off OCI_ASCII=1 OCI_NO_ANIM=1 OCI_MODES_DIR="$TMPD/devmodes" bash "$DR/bin/oci.sh" --install-dev >/dev/null 2>&1
t 'oci --install-dev copia motor' 'grep -q "^VERSION=\"2\." "$DS/oci.sh" && [ "$(wc -l < "$DS/oci.sh")" -gt 100 ]'
t 'oci --install-dev guarda .bak' '[ -f "$DS/oci.sh.bak" ] && grep -q "viejo motor" "$DS/oci.sh.bak"'
t 'oci --install-dev copia modos' 'grep -q "oci-mode" "$DS/modes.sh" && grep -q "backup_create" "$DS/maint.sh"'
printf '\n[interfaz]\n'

t '-V responde' "OCI_STATE='$TMPD' TMPDIR='$TMPD/tmp' bash ./bin/oci.sh -V | grep -q '^2\.'"
t 'help lista --update' "OCI_STATE='$TMPD' TMPDIR='$TMPD/tmp' bash ./bin/oci.sh --help | grep -q -- '--update'"
t 'opcion desconocida rc=2' "OCI_STATE='$TMPD' TMPDIR='$TMPD/tmp' bash ./bin/oci.sh --nope >/dev/null 2>&1; [ \$? = 2 ]"
printf '\n[progreso]\n'
P='OCI_ASCII=1 OCUI_COLOR=off OCI_NO_ANIM=1'
t 'ui carga' "( . ./bin/ui.sh; declare -F ui_bar >/dev/null && declare -F ui_step_begin >/dev/null && declare -F ui_download >/dev/null )"
t 'barra 50%' "[ \"\$(OCI_ASCII=1 bash -c '. ./bin/ui.sh; ui_bar 50 10')\" = '#####-----' ]"
t 'barra 0/100' "[ \"\$(OCI_ASCII=1 bash -c '. ./bin/ui.sh; ui_bar 0 4; ui_bar 100 4')\" = '----####' ]"
t 'tamano legible' "[ \"\$(. ./bin/ui.sh; ui_human 131421417)\" = '125.3 MB' ]"
t 'tiempo legible' "[ \"\$(. ./bin/ui.sh; ui_time 125)\" = '2m05s' ]"
t 'paso numerado' "OCI_ASCII=1 OCI_NO_ANIM=1 bash -c '. ./bin/ui.sh; ui_step_begin 2 6 prueba; ui_step_end' 2>&1 | grep -q '\[2/6\]'"
t 'paso fin ok' "OCI_ASCII=1 OCI_NO_ANIM=1 bash -c '. ./bin/ui.sh; ui_step_begin 2 6 prueba; ui_step_end' 2>&1 | grep -q 'ok \[2/6\]'"
t 'spinner plano sin TTY' "OCI_ASCII=1 OCI_NO_ANIM=1 bash -c '. ./bin/ui.sh; ui_spin_start x; ui_spin_done y' 2>&1 | grep -q 'x... y'"
t 'download falla con rc' "OCI_ASCII=1 OCI_NO_ANIM=1 bash -c '. ./bin/ui.sh; ui_download file:///no/existe/x /tmp/no-x-\$\$ t 0' >/dev/null 2>&1; [ \$? != 0 ]"
t 'download local ok' "OCI_ASCII=1 OCI_NO_ANIM=1 bash -c '. ./bin/ui.sh; printf hola > /tmp/oc-ui-src-\$\$; ui_download file:///tmp/oc-ui-src-\$\$ /tmp/oc-ui-dst-\$\$ t 4' >/dev/null 2>&1 && [ \"\$(cat /tmp/oc-ui-dst-*)\" = hola ]; rm -f /tmp/oc-ui-src-* /tmp/oc-ui-dst-*"
t 'installer --help' "bash ./install.sh --help | grep -q 'OCI_REF'"
t 'installer sin ui no rompe' "grep -q 'bin/ui.sh' install.sh && grep -q 'curl -fsSL' install.sh"
t 'ocb usa ui_download' "grep -q 'ui_download' bin/ocb.sh"
t 'oci usa ui_download' "grep -q 'ui_download' bin/oci.sh"
printf '\n[sanity]\n'
# Pruebas portables (Linux y Termux): sin /usr/bin ni /bin; bash y sh se resuelven con command -v.
SH_BIN=$(command -v sh 2>/dev/null)
BASH_BIN=$(command -v bash 2>/dev/null || echo "$BASH")
ENV_BIN=$(command -v env 2>/dev/null || true)
[ -n "$SH_BIN" ] || SH_BIN=$BASH_BIN
SS="$TMPD/sb"; mkdir -p "$SS/usr/bin" "$SS/usr/glibc/lib" "$SS/home/.opencode/libexec" "$SS/usr/tmp"
# Sin libc.so falso en este directorio: en Termux (bionic) el loader real rechaza cualquier libc.so
# que no sea la suya y abortaria antes de la prueba. El timeout falso comprueba la variable, no el archivo.
# timeout falso: imita al loader de Android/bionic, que falla si LD_LIBRARY_PATH apunta a una libc
# que no es la suya. La prueba comprueba que sanity() no le pase LD_LIBRARY_PATH a esta utilidad.
cat > "$SS/usr/bin/timeout" <<EOS
#!$BASH_BIN
case "\${LD_LIBRARY_PATH:-}" in *glibc*) echo 'CANNOT LINK EXECUTABLE "timeout": library "libc.so" has bad ELF magic' >&2; exit 1;; esac
shift; exec "\$@"
EOS
chmod 755 "$SS/usr/bin/timeout"
printf '#!%s\necho opencode v9.9.9\n' "$SH_BIN" > "$SS/home/.opencode/libexec/opencode"; chmod 755 "$SS/home/.opencode/libexec/opencode"
sanity_run(){ env -i HOME="$SS/home" PREFIX="$SS/usr" PATH="$SS/usr/bin:$(dirname "$BASH_BIN"):$(dirname "$SH_BIN"):$(dirname "$ENV_BIN")" TMPDIR="$SS/usr/tmp" "$BASH_BIN" -c "$1"; }
t 'sanity no pasa LD_LIBRARY_PATH a timeout' "sanity_run '. ./bin/ocb.sh; sanity' >/dev/null 2>&1"
t 'sanity avisa SIGSYS (159)' "printf '#!%s\nexit 159\n' '$SH_BIN' > '$SS/home/.opencode/libexec/opencode'; chmod 755 '$SS/home/.opencode/libexec/opencode'; sanity_run '. ./bin/ocb.sh; sanity; [ \$? = 159 ]'"
t 'sanity: error visible' "printf '#!%s\necho fallo-de-prueba >&2; exit 1\n' '$SH_BIN' > '$SS/home/.opencode/libexec/opencode'; chmod 755 '$SS/home/.opencode/libexec/opencode'; sanity_run '. ./bin/ocb.sh; sanity >/dev/null 2>&1; printf \"%s\" \"\$OB_SANITY_OUT\"' | grep -q fallo-de-prueba"
t 'wrapper limpia LD_LIBRARY_PATH' "grep -q 'unset LD_LIBRARY_PATH' bin/ocb.sh"
rm -rf "$TMPD"
printf '\n%d pasan, %d fallan\n' "$PASS" "$FAIL"; [ "$FAIL" = 0 ]
