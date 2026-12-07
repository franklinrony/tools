# tools

Scripts y herramientas útiles para administración de servidores y utilidades.

## Scripts disponibles

### `scripts/rocky-setup.sh`

Script idempotente para inicializar o actualizar un servidor con **Rocky Linux (8, 9 o 10)**. Actualiza el sistema operativo e instala las herramientas esenciales de consola, multimedia y descarga.

#### ¿Qué instala y configura?

| Componente | Descripción | Origen |
| --- | --- | --- |
| Sistema operativo | `dnf upgrade -y` + utilidades base (`curl`, `unzip`, `ca-certificates`) | Repositorios oficiales |
| Repositorios | Habilita `CRB` (o `PowerTools` en EL8), `EPEL` y `RPM Fusion` (Free y Nonfree) | Rocky / Fedora / RPM Fusion |
| `rclone` | Sincronización y montaje (`fuse3`) con almacenamiento en la nube | Instalador oficial (`rclone.org/install.sh`) |
| `tmux` | Multiplexor de terminal para sesiones persistentes | DNF |
| `ffmpeg` | Procesamiento de audio y video completo | RPM Fusion |
| `Python 3.12` + `pip` | Python 3.12 y su gestor de paquetes | AppStream (`python3.12` / EL10 nativo) |
| `yt-dlp` | Descarga de video/audio (`yt-dlp[default]`) ejecutándose sobre Python 3.12 | PyPI (`python3.12 -m pip`) |

#### Uso

**Ejecución directa con `curl`:**

```bash
curl -fsSL https://raw.githubusercontent.com/franklinrony/tools/main/scripts/rocky-setup.sh | sudo bash
```

**O clonando el repositorio:**

```bash
git clone https://github.com/franklinrony/tools.git
cd tools
sudo ./scripts/rocky-setup.sh
```

#### Notas

- **Python del sistema en Rocky 8/9:** El script instala `python3.12` en paralelo sin reemplazar `/usr/bin/python3`, ya que herramientas del sistema como `dnf` dependen de la versión de Python nativa. Usa `python3.12` y `python3.12 -m pip` (o `pip3.12`) explícitamente.
- **`rclone`:** Una vez finalizada la instalación, configura tus remotos ejecutando `rclone config`.
- **`PATH`:** El script instala `yt-dlp` y `rclone` en `/usr/local/bin`. Verifica que `/usr/local/bin` forme parte de tu variable `PATH`.
