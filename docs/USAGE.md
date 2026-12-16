# Uso

`oci` abre el menú: instalar o actualizar, reparar, abrir opencode, estado, diagnóstico,
ajustes, informe, desinstalar.

Las operaciones largas (`--install`, `--update`, `--repair`, `--install-warp` y las mismas
desde el menú) muestran spinner, barra de descarga con velocidad y tiempo restante, y mensajes
`✔`/`✗`. Sin terminal o con `OCI_NO_ANIM=1` se degrada a texto plano; `OCUI_COLOR=off` quita el
color y `OCI_ASCII=1` evita unicode.

## Al agotarse el cupo

1. El vigilante clasifica la línea del log.
2. Cupo → cierra opencode, rota la IP, valida la ruta.
3. Prueba en sesión temporal, la borra.
4. Si responde, reanuda; si no, rota otra vez.

`429` pregunta, salvo en `--auto`.

## Rutas

`AUTO` (por defecto) prueba `WARP`, `TOR`, `PROXY` y cae a `NONE`; `ASK` pregunta en cada
sesión. `WARP` (IP limpia por registro), `TOR` (salidas compartidas, casi siempre gastadas),
`PROXY` (caduca), `NONE` (no rota). Tras 6 proxies quemados pasa solo a WARP.

## Protecciones

`ROTATE_STOP_COUNT` rotaciones en `WATCH_STOP_MIN` minutos paran el ciclo. IP repetida:
reintenta y se rinde. TLS roto: descarta. `auth.json`: copia y restaura. Caída: 2 reintentos
(después se rinde). Actualización fallida: rollback del binario y de la versión.

## Ajustes útiles

`PROBE` (gasta cupo), `TARGET_COUNTRY`, `AUTO_ROTATE`, `ROTATE_STOP_COUNT`, `WATCH`.

Patrones en `~/.config/opencode-infinite/patterns.conf`: `rotate=`, `ask=`, `noop=`, `tls=`.
Si un patrón no compila, se usa el de defecto y se anota en el log.

Fuera de una terminal interactiva, el menú no se abre: usa `--auto`, `--run`, `--new-ip` o `--preset`.
