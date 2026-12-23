# Repositorio propio de BC OS: `[bc]`

- **Qué es**: un repositorio pacman alojado en GitHub Releases (etiquetas `repo-aarch64` y `repo-x86_64`):
  `https://github.com/borjacandeel/BC-OS/releases/download/repo-$arch`.
- **Paquetes**: `bc-shell` (escritorio y apps), `bc-core` (servicios), `bc-escritorio` (sesión, scripts `bc-*`,
  configuración de sway, `.desktop`, iconos de apps), `bc-fondos` (fondos y sonidos) y `bc-os` (metapaquete: todos + los paquetes
  base de la imagen, `build/packages/base.txt`; si se añade un paquete a la lista, llega a todos en la siguiente
  actualización).
- **Cómo se publica**: `.github/workflows/repo.yml` en cada push a `main` que toque `shell/`, `core/`, `build/overlay/`,
  `build/repo/`, `assets/` o `build/packages/` (o a mano). Versión = fecha y hora UTC (`AAAAMMDD.HHMM`).
- **Solo se baja lo cambiado**: cada paquete lleva la huella de su contenido (`contenido.txt`, en la release). Si no ha
  cambiado, se vuelve a publicar el mismo archivo con su versión y los equipos no lo descargan. Los fondos, que son lo que
  más ocupa (48 MB), van aparte por eso.
- **En el sistema**: la imagen añade `[bc]` antes de `[core]` en `/etc/pacman.conf`. `bc-actualizar` (y la Tienda ▸
  Actualizaciones) hace `pacman -Syu` y, la primera vez, instala `bc-os` adoptando los archivos de BC que puso la imagen
  (`--overwrite` solo en rutas de BC).
- **Firma**: los paquetes y la base de datos se firman en el workflow (secreto `BC_REPO_GPG_KEY`); la clave pública
  (`bcos-repo.asc`) va en la imagen con `SigLevel = Required`. Lo que se reutiliza se comprueba antes con esa clave.
- **Probar a mano**: `sudo build/repo/build-repo.sh <rootfs-alarm> <salida>`.
