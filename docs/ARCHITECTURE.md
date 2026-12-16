# Arquitectura

```
oci
├── ocb.sh     descarga, verifica, parchea, lanzador, shim, reparar, actualizar
├── modes.sh   agentes primarios de opencode: generar, instalar, modo por defecto
├── maint.sh   copias de seguridad, restauracion, limpieza y registro
├── egress     WARP | tor+privoxy | proxies | none
├── vigilante  tail del log y clasificación
├── rotación   warp_rotate | tor_stop/start | proxy_pick
└── ejecución  $PREFIX/bin/opencode -> env glibc -> ~/.opencode/libexec/opencode
```

## Parche

Validar ELF64 LE → leer `e_phoff`/`e_phentsize`/`e_phnum` → localizar `PT_INTERP` → extender el
hueco sobre los `PT_NOTE` siguientes → escribir ruta + ceros → fijar `p_filesz`/`p_memsz` →
anular NOTE → comprobar tamaño intacto. Hueco en 2.0.22: 96 bytes.

## Por qué no patchelf

Reconstruye LOAD y baja la base 0x200000→0x1e0000; en ET_EXEC con direcciones absolutas eso
desplaza cada referencia a `.rodata`/`.got` y mata el proceso.

## Por qué WARP primero

Tor reparte pocas salidas y muy usadas; la primera IP suele estar gastada. WARP da identidad
nueva por registro. Rotar = borrar `~/.cache/warp-plus` y rearrancar.
