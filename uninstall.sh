#!/usr/bin/env bash
set -u
printf '\nQuitar oci, opencode y warp-plus. Continuar? [s/N] '
read -r a; case "${a,,}" in s|si|sí|y|yes) ;; *) echo cancelado; exit 0 ;; esac
P="${PREFIX:-/data/data/com.termux/files/usr}"
rm -f "$P/bin/oci" "$P/bin/opencode" "$P/bin/opencode2" "$P/bin/warp-plus"
rm -rf "$HOME/.opencode" "$HOME/.local/share/oci" "$HOME/.cache/warp-plus"
rm -f "$HOME/.config/opencode-infinite/config.env"
echo hecho
