#!/usr/bin/env bash
set -u
cd "$(dirname "$0")" || exit 1
say(){ printf '\n\033[36m%s\033[0m\n' "$*"; }
ok(){ printf '  \033[32mok\033[0m %s\n' "$*"; }
bad(){ printf '  \033[31mfallo\033[0m %s\n' "$*"; }
printf '\n\033[1moci %s\033[0m\n' "$(cat VERSION)"
case "${PREFIX:-}" in *com.termux*) ok Termux ;; *) bad 'no es Termux'; exit 1 ;; esac
case "$(uname -m)" in aarch64|arm64|x86_64) ok "$(uname -m)" ;; *) bad arch; exit 1 ;; esac
say 'Paso 1/4: paquetes'
pkg update -y >/dev/null 2>&1 || true
for p in curl tor tar coreutils gzip openssl-tool unzip; do
  command -v "$p" >/dev/null 2>&1 && ok "$p" || { pkg install -y "$p" >/dev/null 2>&1 && ok "$p" || bad "$p"; }; done
command -v privoxy >/dev/null || { pkg install -y tur-repo >/dev/null 2>&1; pkg install -y privoxy >/dev/null 2>&1 && ok privoxy || bad privoxy; }
[ -d "$HOME/storage" ] || { termux-setup-storage 2>/dev/null || true; sleep 2; }
say 'Paso 2/4: instalacion'
mkdir -p "$PREFIX/bin" "$HOME/.config/opencode-infinite" "$HOME/.opencode"
install -m 755 bin/oci.sh "$HOME/.config/opencode-infinite/oci.sh"
install -m 644 bin/ocb.sh "$HOME/.opencode/ocb.sh"
printf '#!/usr/bin/env bash\nexec bash "%s" "$@"\n' "$HOME/.config/opencode-infinite/oci.sh" > "$PREFIX/bin/oci"
chmod 755 "$PREFIX/bin/oci"; ok "oci en $PREFIX/bin/oci"
say 'Paso 3/4: opencode y WARP'
bash "$HOME/.config/opencode-infinite/oci.sh" --install || bad 'la instalacion fallo'
say 'Paso 4/4: docs y pruebas'
mkdir -p "$HOME/.local/share/oci/docs"; cp -f docs/*.md "$HOME/.local/share/oci/docs/" 2>/dev/null
cp -f LICENSE NOTICE VERSION "$HOME/.local/share/oci/" 2>/dev/null
[ -x ./selftest.sh ] && bash ./selftest.sh
printf '\nListo.\n\n  oci            menu\n  oci --update   actualizar\n  oci --repair   reparar\n  oci --auto     sesion automatica\n\n'
