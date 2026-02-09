# sys-inv
Inventario de software e imágenes de contenedores (Bash)

Script Bash para listar inventario de software e imágenes de contenedores, detectando el gestor de paquetes disponible.

## Qué hace
- Detecta la distro leyendo `os-release` (`/etc/os-release` o `/usr/lib/os-release`).
- Selecciona el gestor principal según distro:
  - Debian/Ubuntu/Pop!/Mint/Kali:
    - `dpkg` (inventario completo vía `dpkg-query`)
    - `apt` (paquetes “manuales” vía `apt-mark showmanual`, si existe `apt-mark`)
  - Arch/Manjaro/EndeavourOS/CachyOS: `pacman`
  - Fedora/Nobara: `rpm` (y secciones `dnf`/`yum` si detecta esos comandos)
- Añade “extras” si están instalados: `flatpak`, `snap`, `pkcon`, `nix`, `guix`, `brew`, `pipx`, `npm`, `cargo`, `docker`, `podman`.
- Opcionalmente escanea AppImages en `$HOME` con `--list-appimaged`.
- Soporta salida en texto (`txt`) o JSON (`json`).

## Requisitos
- `bash`
- `timeout` (GNU coreutils)
- `jq` (solo necesario si se usa `--format json`)

## Instalación
- `git clone <repo>`
- `cd sys-inv`
- `chmod +x sys-inv.sh`

## Uso
- `./sys-inv.sh`

## Opciones
- `-h`, `--help`  
  Mostrar uso y salir.
- `--no-color`  
  Desactivar colores (o si no hay TTY).
- `-o PATH`, `--out PATH`, `--out=PATH`  
  Guardar salida en fichero manteniendo la salida por terminal.
- `--list-appimaged`  
  Escanear `$HOME` buscando `*.AppImage` (puede ser lento).
- `-f txt|json`, `--format txt|json`  
  Seleccionar formato de salida:
  - `txt` (por defecto): salida legible por humanos.
  - `json`: salida estructurada (requiere `jq`).

## Ejemplos
- Texto plano sin colores y exportando a fichero:  
  `./sys-inv.sh --no-color --out=inventory.txt --list-appimaged`
- Exportar en JSON:  
  `./sys-inv.sh --format json --out=inventory.json`

## Notas
- Algunos backends usan `timeout` para evitar bloqueos.
- Debian/Ubuntu: la sección `apt` muestra paquetes marcados como “manuales”; no es un inventario completo de `dpkg`.
- Arch: si detecta `yay` o `paru`, añade sección `aur` basada en `pacman -Qmq` (paquetes “foreign”: AUR y locales).
- Fedora/Nobara: `rpm` es el inventario base. Las secciones `dnf`/`yum` son consultas opcionales y pueden fallar según el sistema (por ejemplo, si `repoquery` no está disponible).
- Para el inventariado de contenedores:
  - `docker`: el usuario que ejecuta el script debe ser `root` o pertenecer al grupo `docker`.
  - `podman`:
    - En modo rootless, solo se listan las imágenes del propio usuario.
    - En modo rootful, es necesario ejecutar el script como `root` para ver las imágenes del sistema.
- En formato `json`, los avisos se incluyen en la clave `warnings`.

## Licencia
GPL-3.0. Ver `LICENSE`.
