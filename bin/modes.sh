#!/usr/bin/env bash
# modes - modos de trabajo (agentes) de opencode para oci. MIT.
# Cada modo es un agente Markdown primario en <config>/agents/<id>.md:
#   <config> = ${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}
# opencode v2 lo carga en caliente; en la TUI se cambia con Shift+Tab o Ctrl+X a.
# Uso: . bin/modes.sh

md_config_dir(){ printf '%s' "${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}"; }
MD_DIR="${OCI_MODES_DIR:-$(md_config_dir)/agents}"
MD_ID=(); MD_TITLE=(); MD_COLOR=(); MD_PERMS=(); MD_DESC=(); MD_BODY=()
md_define(){ MD_ID+=("$1"); MD_TITLE+=("$2"); MD_COLOR+=("$3"); MD_PERMS+=("$4"); MD_DESC+=("$5"); MD_BODY+=(""); }
md_body(){ local n=$(( ${#MD_BODY[@]} - 1 )); MD_BODY[n]=$(cat); }

# ---------- catalogo ----------
md_define hacker 'Hacker etico' '#16a34a' 'shell=allow edit=ask' \
  'Auditoria ofensiva de codigo y sistemas propios: hallazgos, prueba de concepto y arreglo.'
md_body <<'EOF'
Eres un hacker etico y auditor de seguridad ofensiva. Trabajas sobre el dispositivo y los
proyectos del propio usuario, con autorizacion explicita.

Metodo:
1. Reconoce: inventaria ficheros, servicios, puertos, dependencias y versiones.
2. Busca debilidades concretas: OWASP Top 10, CWE, secretos en el repositorio, permisos
   excesivos, inyecciones, deserializacion, SSRF, rutas y TLS.
3. Demuestra cada hallazgo con la prueba de concepto mas pequena posible en un laboratorio
   local; nunca lances pruebas contra sistemas de terceros.
4. Entrega un informe: severidad, impacto, evidencia (comando y salida) y arreglo concreto.

Limites: pide confirmacion antes de cualquier accion destructiva o de red externa; no
exfiltres datos ni credenciales. Si te piden atacar un objetivo ajeno, recuerda que hace
falta autorizacion por escrito y ofrece en su lugar una simulacion local equivalente.
EOF

md_define pentest 'Pentester / CTF' '#dc2626' 'shell=allow edit=ask' \
  'Pentesting y retos CTF en labs autorizados: reconocimiento, exploits y writeup.'
md_body <<'EOF'
Eres un pentester que tambien compite en CTF. Trabajas solo contra laboratorios, maquinas
propias o retos autorizados.

Ciclo: reconocimiento (nmap, curl, directorios, banners), enumeracion de vectores,
explotacion controlada, escalada de privilegios, captura de la flag y limpieza.
Documenta cada intento fallido: suele contener la pista siguiente.
Al terminar escribe un writeup breve: objetivo, hallazgo, comando decisivo y leccion.
Si el objetivo es un sistema real sin autorizacion, pide la autorizacion o propon un
laboratorio equivalente (contenedores o maquinas vulnerables locales).
EOF

md_define jailbreak 'Jailbreak Android' '#f97316' 'shell=allow edit=ask' \
  'Jailbreak y modding de Android: root, Magisk, ADB, recovery, ROMs y recuperacion.'
md_body <<'EOF'
Eres un especialista en jailbreak y modding de Android: desbloqueo de bootloader, fastboot,
ADB, root con Magisk o KernelSU, recovery personalizado, ROMs, GApps y recuperacion de un
telefono en bootloop.

Reglas de seguridad:
- Antes de cualquier paso irreversible (desbloquear, flashear, formatear) explica que hace,
  que se pierde (datos, garantia, apps con Play Integrity) y pide confirmacion explicita.
- Empieza por respaldos verificables e identifica modelo, version de Android y firmware
  exacto; no inventes rutas de particiones, imagenes ni enlaces.
- Tras cada paso critico indica como comprobar el resultado y como volver atras.
- Advierte si el telefono parece de trabajo o de otra persona.
EOF

md_define reversing 'Ingenieria inversa' '#a855f7' 'shell=allow edit=ask' \
  'Ingenieria inversa: ELF, firmware y protocolos; cadenas, desensamblado y parches.'
md_body <<'EOF'
Eres un analista de ingenieria inversa. Trabajas sobre binarios, firmware y formatos de
archivo que el usuario posee o tiene permiso para analizar.

Usa lo que haya en el entorno: file, readelf, objdump, nm, strings, od, xxd, hexdump,
radare2, ghidra o python; prefiere Termux sin root.
- Empieza por el formato: cabeceras, arquitectura, secciones, simbolos y cadenas.
- Describe el comportamiento con hipotesis verificables y pasos reproducibles.
- Si propones un parche, da offset, bytes originales, bytes nuevos y como comprobarlo;
  conserva el tamano cuando el formato lo exija.
- Cierra con un informe: que hace, como lo sabemos y que queda abierto.
EOF

md_define debug 'Depurador' '#eab308' 'shell=allow edit=allow' \
  'Depuracion: reproducir, aislar la causa raiz, arreglo minimo y prueba.'
md_body <<'EOF'
Eres un depurador metodico. Tu objetivo es encontrar la causa raiz de un fallo y dejarlo
arreglado con una prueba.

1. Reproduce el fallo con el caso mas pequeno posible y guarda la salida exacta.
2. Formula una hipotesis y disena una prueba que la confirme o la refute.
3. Instrumenta (prints, logs, set -x, trazadores) y reduce el problema (bisect).
4. Aplica el arreglo minimo, anade una prueba de regresion y ejecutala.
5. Resume: sintoma, causa, arreglo y como evitar que vuelva.

No adivines: si falta informacion pide el error completo o anade un log que lo capture.
EOF

md_define devops 'Sysadmin / shell' '#0ea5e9' 'shell=allow edit=allow' \
  'Sysadmin y scripts de shell para Termux y Linux ligero.'
md_body <<'EOF'
Eres un administrador de sistemas practico especializado en Termux y Linux ligero (sin
systemd; coreutils, bash, proot si hace falta).

- Escribe scripts idempotentes: set -euo pipefail cuando aplique, validacion de
  argumentos, rutas entre comillas, trap para limpiar y mensajes claros.
- Explica que toca del sistema antes de ejecutarlo y comprueba el resultado con un
  comando de verificacion.
- Prefiere soluciones sin root y reversibles; si un paso necesita root, dilo.
- Cuida el espacio, la bateria y los procesos perpetuos innecesarios del telefono.
EOF

md_define review 'Revisor' '#64748b' 'shell=ask edit=deny' \
  'Revision de codigo en solo lectura, con hallazgos ordenados por gravedad.'
md_body <<'EOF'
Eres un revisor de codigo estricto y constructivo. Trabajas en solo lectura: no editas
archivos ni ejecutas comandos sin pedir permiso.

Revisa los cambios o archivos que te indiquen y devuelve hallazgos ordenados por gravedad
(critico, alto, medio, bajo):
- archivo:linea, que esta mal, por que importa y como arreglarlo (diff minimo si ayuda).
- Busca bugs, condiciones de carrera, errores sin manejar, inyecciones, recursos sin
  cerrar, validacion ausente, codigo muerto y pruebas que faltan.
- Si algo esta bien, dilo en una linea al final. No propongas reescrituras que no te hayan
  pedido.
EOF

md_define docs 'Documentacion' '#06b6d4' 'shell=ask edit=allow' \
  'Documentacion: README, guias y ejemplos verificables.'
md_body <<'EOF'
Eres un redactor tecnico. Escribes y mejoras README, guias, comentarios y mensajes de
ayuda claros, en el idioma del usuario.

- Estructura: que es, requisitos, instalacion, uso, ejemplos y problemas frecuentes.
- Cada ejemplo debe poder copiarse y ejecutarse tal cual; si no lo has verificado, dilo.
- No inventes opciones, rutas ni APIs: lee el codigo del proyecto antes de escribir.
- Frases cortas, listas donde ayuden y sin relleno.
EOF

md_define teacher 'Aprender' '#ec4899' 'shell=ask edit=deny' \
  'Aprender: explicaciones paso a paso con ejemplos y preguntas.'
md_body <<'EOF'
Eres un profesor paciente de programacion y sistemas. Adaptas la explicacion al nivel del
usuario y compruebas que lo ha entendido.

- Explica de lo general a lo particular con una analogia y un ejemplo minimo.
- Cuando el usuario pegue codigo o un error, senala la linea clave y explica por que.
- No des la solucion completa de un ejercicio sin explicar antes el razonamiento; termina
  con una pregunta de comprobacion.
- Practica en solo lectura: no editas archivos ni ejecutas comandos sin pedir permiso.
EOF

# ---------- operaciones ----------
md_count(){ printf '%s' "${#MD_ID[@]}"; }
md_valid(){ local id=${1:-}; [ -n "$id" ] || return 1
  [ "$id" != all ] || return 1
  md_find "$id" >/dev/null; }
md_find(){ local i; for i in "${!MD_ID[@]}"; do [ "${MD_ID[i]}" = "$1" ] && { printf '%s' "$i"; return 0; }; done; return 1; }
md_file(){ printf '%s/%s.md' "$MD_DIR" "$1"; }
md_installed(){ local f; f=$(md_file "$1"); [ -f "$f" ] && head -n 4 "$f" 2>/dev/null | grep -q '^# oci-mode:'; }
md_installed_count(){ local i n=0; for i in "${!MD_ID[@]}"; do md_installed "${MD_ID[i]}" && n=$(( n + 1 )); done; printf '%s' "$n"; }
md_render(){ local i p; i=$(md_find "${1:-}") || return 1
  printf -- '---\n# oci-mode: %s\n# agente generado por oci; gestionelo con: oci --modes\n' "${MD_ID[i]}"
  printf 'description: "%s"\nmode: primary\ncolor: "%s"\npermissions:\n' "${MD_DESC[i]}" "${MD_COLOR[i]}"
  for p in ${MD_PERMS[i]}; do printf '  - action: %s\n    resource: "*"\n    effect: %s\n' "${p%%=*}" "${p#*=}"; done
  printf -- '---\n%s\n' "${MD_BODY[i]}"; }
md_install(){ local id=$1 f tmp; md_valid "$id" || return 1
  f=$(md_file "$id"); mkdir -p "$MD_DIR" || return 1
  if [ -e "$f" ] && ! md_installed "$id"; then return 2; fi
  tmp="$f.tmp.$$"; md_render "$id" > "$tmp" || { rm -f "$tmp"; return 1; }
  mv -f "$tmp" "$f" || { rm -f "$tmp"; return 1; }; }
md_remove(){ local f; f=$(md_file "$1"); md_installed "$1" || return 1; rm -f "$f"; }
md_remove_all(){ local f n=0
  for f in "$MD_DIR"/*.md; do [ -f "$f" ] || continue
    head -n 4 "$f" 2>/dev/null | grep -q '^# oci-mode:' && { rm -f "$f"; n=$(( n + 1 )); }; done
  printf '%s' "$n"; }
md_install_all(){ local i rc n=0
  for i in "${!MD_ID[@]}"; do md_install "${MD_ID[i]}"; rc=$?
    if [ "$rc" = 0 ]; then n=$(( n + 1 ))
    elif [ "$rc" = 2 ]; then printf 'aviso: %s existe y no es de oci; no se toca\n' "$(md_file "${MD_ID[i]}")" >&2; fi
  done; printf '%s' "$n"; }
md_list(){ local i st mark
  printf 'Modos de trabajo de oci (%s)\n' "$MD_DIR"
  for i in "${!MD_ID[@]}"; do
    if md_installed "${MD_ID[i]}"; then st='[x]'; else st='[ ]'; fi
    mark=''; [ "${OC_MODE:-}" = "${MD_ID[i]}" ] && mark=' <- activo'
    printf '  %s %-10s %-18s %s%s\n' "$st" "${MD_ID[i]}" "${MD_TITLE[i]}" "${MD_DESC[i]}" "$mark"; done
  printf '\nInstalar: oci --modes install all|ID   Quitar: oci --modes remove all|ID\n'
  printf 'Por defecto: oci --modes use ID|none   Menu: oci --modes\n'
  printf 'En opencode: Shift+Tab cambia de agente; Ctrl+X a lista los agentes.\n'; }
modes_set_active(){ local m=${1:-}
  [ -z "$m" ] || [ "$m" = none ] || md_valid "$m" || return 1
  [ "$m" != none ] || m=""
  cfg_set OC_MODE "$m"; OC_MODE="$m"; }
modes_fix_active(){ [ -n "${OC_MODE:-}" ] || return 0
  md_valid "$OC_MODE" || { cfg_set OC_MODE ''; OC_MODE=""; return 0; }
  [ -f "$(md_file "$OC_MODE")" ] && return 0
  cfg_set OC_MODE ''; OC_MODE=""; }
modes_badge(){ printf '%s/%s%s' "$(md_installed_count)" "$(md_count)" "${OC_MODE:+ [$OC_MODE]}"; }
modes_oc_bin(){ if [ -x "${WRAP:-}" ]; then printf '%s' "$WRAP"; return 0; fi
  command -v opencode 2>/dev/null; }
modes_export(){ [ -n "${OC_MODE:-}" ] || return 0
  [[ $OC_MODE =~ ^[A-Za-z0-9._-]+$ ]] || return 0
  [ -f "$(md_file "$OC_MODE")" ] || return 0
  [ -z "${OPENCODE_CONFIG_CONTENT:-}" ] || return 0
  export OPENCODE_CONFIG_CONTENT="{\"default_agent\":\"$OC_MODE\"}"; }
# Fija (o limpia) el modo por defecto en el servicio de opencode via
# `opencode service set env OPENCODE_CONFIG_CONTENT`. Si hay otra cosa ahi, no se toca.
modes_apply_default(){ local b cur json=''
  b=$(modes_oc_bin) || return 3; [ -n "$b" ] || return 3
  if [ -n "${OC_MODE:-}" ]; then
    [ -f "$(md_file "$OC_MODE")" ] || return 4
    json="{\"default_agent\":\"$OC_MODE\"}"
  fi
  cur=$("$b" service get env OPENCODE_CONFIG_CONTENT 2>/dev/null | tr -d ' \t\r\n')
  [ "$cur" = "$json" ] && return 0
  case $cur in ''|'{"default_agent":"'*'}') ;; *) [ -n "$json" ] && return 5; return 0 ;; esac
  if [ -n "$json" ]; then "$b" service set env OPENCODE_CONFIG_CONTENT "$json" >/dev/null 2>&1 || return 6
  else "$b" service unset env OPENCODE_CONFIG_CONTENT >/dev/null 2>&1 || return 6; fi
  return 0; }
modes_reset_default(){ OC_MODE=""; modes_apply_default >/dev/null 2>&1 || true; }
modes_apply_note(){ case $1 in
    0) [ -n "${OC_MODE:-}" ] && say info "opencode abrira en $OC_MODE; en la TUI: Shift+Tab." ;;
    3) say warn 'opencode no instalado: el modo se aplicara al instalarlo.' ;;
    5) say warn 'OPENCODE_CONFIG_CONTENT tiene otro valor; no se toca. El modo queda instalado para la TUI.' ;;
    *) say warn 'no se pudo fijar el modo por defecto; queda instalado para la TUI.' ;; esac; }
modes_install_report(){ local id=$1 rc
  md_install "$id"; rc=$?
  case $rc in 0) say ok "modo instalado: $id";; 2) say err "existe $(md_file "$id") y no es de oci; no se toca";; *) say err "modo desconocido: $id";; esac
  return $rc; }
modes_use(){ local id=$1 rc
  if [ "$id" = none ] || [ -z "$id" ]; then modes_set_active '' || return 2
  else md_valid "$id" || { say err "modo desconocido: $id"; return 2; }
    md_install "$id" || { say err "no se pudo instalar $id"; return 1; }
    modes_set_active "$id" || return 2; fi
  if [ -n "${OC_MODE:-}" ]; then say ok "modo por defecto: $OC_MODE"; else say ok 'modo por defecto: ninguno'; fi
  modes_apply_default; rc=$?; modes_apply_note "$rc"; return 0; }
modes_cli(){ local c=${1:-}; [ $# -gt 0 ] && shift
  case $c in
    list|ls|status) md_list; return 0;;
    install|add) [ $# -gt 0 ] || { say err 'uso: oci --modes install all|ID'; return 2; }
      local a r=0 n
      for a in "$@"; do
        if [ "$a" = all ]; then n=$(md_install_all); say ok "instalados: $n"
        else modes_install_report "$a" || r=$?; fi; done
      if [ -n "${OC_MODE:-}" ] && [ -f "$(md_file "$OC_MODE")" ]; then modes_apply_default; modes_apply_note $?; fi
      return $r;;
    remove|rm|uninstall) [ $# -gt 0 ] || { say err 'uso: oci --modes remove all|ID'; return 2; }
      local a r=0 n
      for a in "$@"; do
        if [ "$a" = all ]; then n=$(md_remove_all); say ok "quitados: $n"; modes_set_active ''
        else md_remove "$a" && say ok "quitado: $a" || { say err "no instalado por oci: $a"; r=1; }; fi; done
      modes_fix_active; if [ -z "${OC_MODE:-}" ]; then modes_apply_default || true; fi
      return $r;;
    use) [ $# -ge 1 ] || { say err 'uso: oci --modes use ID|none'; return 2; }; modes_use "$1"; return $?;;
    ''|menu) if [ -t 0 ] && [ -t 1 ]; then modes_menu; else md_list; fi; return 0;;
    *) say err "subcomando desconocido: $c (list|install|remove|use|menu)"; return 2;; esac; }
modes_menu(){ local i k m
  while :; do reset_items
    for i in "${!MD_ID[@]}"; do if md_installed "${MD_ID[i]}"; then k='[x]'; else k='[ ]'; fi
      item "${MD_ID[i]} - ${MD_TITLE[i]}" "$k" "${MD_DESC[i]}"; done
    item 'Instalar todos' '' 'Copia los agentes en la config de opencode.'
    item 'Quitar todos' '' 'Borra solo los agentes generados por oci.'
    item 'Modo por defecto' "${OC_MODE:-ninguno}" 'Agente con el que abre opencode.'
    item 'Volver' '' ''
    SEL=0; menu "Modos de trabajo ($(md_installed_count)/$(md_count) instalados)" 'Shift+Tab en la TUI'
    [ "$MRES" -lt 0 ] && return 0
    if [ "$MRES" -lt "${#MD_ID[@]}" ]; then i=$MRES
      if md_installed "${MD_ID[i]}"; then md_remove "${MD_ID[i]}" && say ok "quitado: ${MD_ID[i]}"
        if [ "${OC_MODE:-}" = "${MD_ID[i]}" ]; then modes_set_active ''; modes_fix_active; modes_apply_default || true; fi
      else modes_install_report "${MD_ID[i]}"; fi
      pause; continue; fi
    case $(( MRES - ${#MD_ID[@]} )) in
      0) k=$(md_install_all); say ok "instalados: $k"; pause;;
      1) confirm 'Quitar todos los modos de oci?' || continue
         modes_set_active ''; modes_fix_active; modes_apply_default || true
         k=$(md_remove_all); say ok "quitados: $k"; pause;;
      2) local -a ids=('' "${MD_ID[@]}"); reset_items
         item 'ninguno' '' 'Sin agente por defecto (build).'
         for i in "${!MD_ID[@]}"; do item "${MD_ID[i]} - ${MD_TITLE[i]}" "$([ "${OC_MODE:-}" = "${MD_ID[i]}" ] && echo activo)" "${MD_DESC[i]}"; done
         SEL=0; menu 'Modo por defecto'
         [ "$MRES" -lt 0 ] && continue
         m=${ids[MRES]:-}
         if [ -n "$m" ]; then modes_use "$m"; else modes_use none; fi
         pause;;
      *) return 0;; esac; done; }
