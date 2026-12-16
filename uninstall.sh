#!/usr/bin/env bash
set -u
printf '\nQuitar oci, opencode y warp-plus. Continuar? [s/N] '
read -r a; case "${a,,}" in s|si|sí|y|yes) ;; *) echo cancelado; exit 0 ;; esac
P="${PREFIX:-/data/data/com.termux/files/usr}"
rm -f "$P/bin/oci" "$P/bin/opencode" "$P/bin/opencode2" "$P/bin/warp-plus"
rm -rf "$HOME/.opencode" "$HOME/.local/share/oci" "$HOME/.cache/warp-plus"
OCFG="${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}"
for f in "$OCFG"/agents/*.md; do [ -f "$f" ] || continue
  head -n 4 "$f" 2>/dev/null | grep -q '^# oci-mode:' && rm -f "$f"
done
rm -rf "$HOME/.config/opencode-infinite"
echo hecho
