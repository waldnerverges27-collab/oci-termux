#!/usr/bin/env bash
set -u
cd "$(dirname "$0")" || exit 1
PASS=0; FAIL=0
ok(){ PASS=$((PASS+1)); printf '  \033[32mPASA\033[0m %s\n' "$*"; }
no(){ FAIL=$((FAIL+1)); printf '  \033[31mFALLA\033[0m %s\n' "$*"; }
t(){ if eval "$2"; then ok "$1"; else no "$1"; fi; }
printf '\nAutopruebas oci\n\n[sintaxis]\n'
for f in bin/oci.sh bin/ocb.sh install.sh uninstall.sh selftest.sh; do t "bash -n $f" "bash -n '$f' 2>/dev/null"; done
printf '\n[estructura]\n'
for f in VERSION LICENSE NOTICE README.md docs/USAGE.md; do t "existe $f" "[ -f '$f' ]"; done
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
printf '\n[interfaz]\n'
t '-V responde' "OCI_STATE='$TMPD' bash ./bin/oci.sh -V | grep -q '^2\.'"
t 'help lista --update' "OCI_STATE='$TMPD' bash ./bin/oci.sh --help | grep -q -- '--update'"
rm -rf "$TMPD"
printf '\n%d pasan, %d fallan\n' "$PASS" "$FAIL"; [ "$FAIL" = 0 ]
