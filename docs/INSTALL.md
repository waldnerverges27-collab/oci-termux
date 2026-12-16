# Instalación

Requiere Termux de F-Droid o GitHub, arm64 preferente, ~300 MB libres y red (el instalador
avisa con menos de 220 MB; entre 220 y 320 MB descarga en streaming sin verificar sha512).

```bash
bash install.sh
oci --doctor
```

Todo automático: paquetes, glibc, opencode parcheado, WARP, lanzador, docs y pruebas.
Después: `oci` → carpeta → WARP → login dentro de opencode.

`opencode upgrade` está interceptado; usa `oci --update`.
