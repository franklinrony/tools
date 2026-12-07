#!/usr/bin/env bash
set -euo pipefail

# Rocky Linux setup script: updates OS and installs rclone, tmux, ffmpeg,
# Python 3.12 with pip, and yt-dlp.

# Ensure /usr/local/bin is in PATH (sudo secure_path on Rocky Linux often omits it)
export PATH="/usr/local/bin:$PATH"

# Colors when attached to a TTY
if [[ -t 1 ]]; then
  CLR_RESET=$'\033[0m'
  CLR_BLUE=$'\033[1;34m'
  CLR_GREEN=$'\033[1;32m'
  CLR_YELLOW=$'\033[1;33m'
  CLR_RED=$'\033[1;31m'
else
  CLR_RESET=""
  CLR_BLUE=""
  CLR_GREEN=""
  CLR_YELLOW=""
  CLR_RED=""
fi

log_info() { printf '%s[INFO]%s %s\n' "$CLR_BLUE" "$CLR_RESET" "$*"; }
log_ok()   { printf '%s[OK]%s   %s\n' "$CLR_GREEN" "$CLR_RESET" "$*"; }
log_warn() { printf '%s[WARN]%s %s\n' "$CLR_YELLOW" "$CLR_RESET" "$*" >&2; }
log_err()  { printf '%s[ERR]%s  %s\n' "$CLR_RED" "$CLR_RESET" "$*" >&2; }

require_root() {
  if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    log_err "Este script debe ejecutarse como root o con sudo."
    log_err "Ejemplo: sudo bash $0"
    exit 1
  fi
}

detect_os() {
  if ! command -v dnf >/dev/null 2>&1; then
    log_err "No se encontró 'dnf'. Este script está pensado para Rocky Linux (EL 8/9/10)."
    exit 1
  fi

  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    source /etc/os-release
  else
    log_err "No se pudo leer /etc/os-release."
    exit 1
  fi

  if [[ "${ID:-}" != "rocky" ]]; then
    log_warn "Se detectó '${PRETTY_NAME:-desconocido}' en lugar de Rocky Linux. Continuando bajo compatibilidad EL..."
  fi

  EL_VERSION="$(rpm -E %rhel)"
  case "$EL_VERSION" in
    8|9|10) ;;
    *)
      log_err "Versión EL no soportada: '$EL_VERSION'. Se requiere Rocky Linux 8, 9 o 10."
      exit 1
      ;;
  esac

  log_info "Sistema detectado: ${PRETTY_NAME:-Rocky Linux} (EL${EL_VERSION})"
}

update_os() {
  log_info "Actualizando caché de paquetes y sistema operativo..."
  dnf makecache --refresh
  dnf upgrade -y
  dnf install -y dnf-plugins-core curl unzip ca-certificates
  log_ok "Sistema operativo y utilidades base actualizados."
}

configure_repos() {
  log_info "Configurando repositorios CRB/PowerTools, EPEL y RPM Fusion..."

  if [[ "$EL_VERSION" -eq 8 ]]; then
    dnf config-manager --set-enabled powertools
  else
    if [[ -x /usr/bin/crb ]]; then
      /usr/bin/crb enable
    else
      dnf config-manager --set-enabled crb
    fi
  fi

  if ! rpm -q epel-release >/dev/null 2>&1; then
    dnf install -y epel-release || \
      dnf install -y "https://dl.fedoraproject.org/pub/epel/epel-release-latest-${EL_VERSION}.noarch.rpm"
  fi

  local rpmfusion_urls=()
  if ! rpm -q rpmfusion-free-release >/dev/null 2>&1; then
    rpmfusion_urls+=("https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-${EL_VERSION}.noarch.rpm")
  fi
  if ! rpm -q rpmfusion-nonfree-release >/dev/null 2>&1; then
    rpmfusion_urls+=("https://mirrors.rpmfusion.org/nonfree/el/rpmfusion-nonfree-release-${EL_VERSION}.noarch.rpm")
  fi

  if [[ ${#rpmfusion_urls[@]} -gt 0 ]]; then
    dnf install -y --nogpgcheck "${rpmfusion_urls[@]}"
  fi

  dnf makecache
  log_ok "Repositorios configurados correctamente."
}

install_tmux() {
  log_info "Instalando tmux..."
  dnf install -y tmux
  log_ok "tmux instalado."
}

install_ffmpeg() {
  log_info "Instalando ffmpeg..."
  # --allowerasing resolves conflicts if EPEL's ffmpeg-free packages are installed
  dnf install -y --allowerasing ffmpeg
  log_ok "ffmpeg instalado."
}

install_rclone() {
  log_info "Instalando rclone (con fuse3 para montajes si está disponible)..."
  dnf install -y fuse3 || true

  local tmp_script=""
  tmp_script="$(mktemp)"
  # Clean up temp installer safely under set -u
  trap 'rm -f "${tmp_script:-}"' RETURN

  curl -fsSL https://rclone.org/install.sh -o "$tmp_script"

  local rc=0
  bash "$tmp_script" || rc=$?
  # rclone's install.sh returns exit code 3 when the latest version is already installed
  if [[ "$rc" -ne 0 && "$rc" -ne 3 ]]; then
    log_err "El instalador oficial de rclone falló con código de salida $rc."
    exit "$rc"
  fi

  log_ok "rclone instalado/actualizado."
}

install_python312() {
  log_info "Instalando Python 3.12 y pip (sin reemplazar el python3 del sistema en EL8/9)..."

  if [[ "$EL_VERSION" -eq 10 ]]; then
    # Rocky Linux 10 ships Python 3.12 as the native python3 stream
    dnf install -y python3 python3-pip
  else
    dnf install -y python3.12 python3.12-pip
  fi

  if ! command -v python3.12 >/dev/null 2>&1; then
    log_err "No se encontró el binario 'python3.12' después de la instalación."
    exit 1
  fi

  if ! python3.12 -m pip --version >/dev/null 2>&1; then
    log_warn "pip no respondió en python3.12; intentando inicializar con ensurepip..."
    python3.12 -m ensurepip --upgrade
  fi

  log_ok "Python 3.12 y pip instalados."
}

install_ytdlp() {
  log_info "Instalando yt-dlp con Python 3.12..."

  local pip_args=(-m pip install --upgrade "yt-dlp[default]")
  local stdlib_dir=""
  stdlib_dir="$(python3.12 -c 'import sysconfig; print(sysconfig.get_path("stdlib"))')"

  if [[ -f "${stdlib_dir}/EXTERNALLY-MANAGED" ]]; then
    pip_args=( -m pip install --break-system-packages --upgrade "yt-dlp[default]" )
  fi

  python3.12 "${pip_args[@]}"
  log_ok "yt-dlp instalado."
}

print_summary() {
  echo
  log_ok "=== Resumen de instalación ==="
  echo "  SO:         ${PRETTY_NAME:-Rocky Linux}"
  echo "  rclone:     $(rclone --version | head -n 1)"
  echo "  tmux:       $(tmux -V)"
  echo "  ffmpeg:     $(ffmpeg -version | head -n 1)"
  echo "  yt-dlp:     $(yt-dlp --version)"
  echo "  python3.12: $(python3.12 --version)"
  echo "  pip (3.12): $(python3.12 -m pip --version)"
  echo
  log_info "Notas:"
  echo "  - Asegúrate de que '/usr/local/bin' esté en tu PATH para ejecutar 'yt-dlp' y 'rclone' sin ruta completa."
  echo "  - Si se actualizó el kernel durante el 'dnf upgrade', recuerda reiniciar el servidor ('sudo reboot')."
  echo "  - Para configurar tus remotos de almacenamiento en la nube, ejecuta: rclone config"
}

main() {
  require_root
  detect_os
  update_os
  configure_repos
  install_tmux
  install_ffmpeg
  install_rclone
  install_python312
  install_ytdlp
  print_summary
}

main "$@"
