#!/bin/bash
set -euo pipefail

LIME_REPO="https://github.com/504ensicsLabs/lime.git"
TCP_PORT="${TCP_PORT:-4444}"
OUTFILE="${OUTFILE:-$(pwd)/ram.lime}"
FORMAT="${FORMAT:-lime}"

msg() { echo "[+] $*"; }
err() { echo "[-] $*"; exit 1; }

# Detectar gestor de paquetes
detect_pkg_manager() {
  if command -v apt-get >/dev/null; then echo "apt"
  elif command -v dnf >/dev/null; then echo "dnf"
  elif command -v yum >/dev/null; then echo "yum"
  elif command -v zypper >/dev/null; then echo "zypper"
  elif command -v pacman >/dev/null; then echo "pacman"
  else err "No se detectó gestor de paquetes soportado"
  fi
}

PKG_MANAGER=$(detect_pkg_manager)

install_pkg() {
  case "$PKG_MANAGER" in
    apt) sudo apt-get install -y "$@" ;;
    dnf) sudo dnf install -y "$@" ;;
    yum) sudo yum install -y "$@" ;;
    zypper) sudo zypper install -y "$@" ;;
    pacman) sudo pacman -Sy --noconfirm "$@" ;;
  esac
}

msg "Instalando dependencias de compilación..."
case "$PKG_MANAGER" in
  apt) install_pkg build-essential dkms bc flex bison libelf-dev dwarves git pkg-config zlib1g-dev ;;
  dnf|yum) install_pkg gcc make dkms bc flex bison elfutils-libelf-devel dwarves git pkgconfig zlib-devel ;;
  zypper) install_pkg gcc make dkms bc flex bison libelf-devel dwarves git pkg-config zlib-devel ;;
  pacman) install_pkg base-devel dkms bc flex bison libelf dwarves git pkgconf zlib ;;
esac

KREL="$(uname -r)"
msg "Instalando headers del kernel..."
case "$PKG_MANAGER" in
  apt) install_pkg "linux-headers-${KREL}" ;;
  dnf|yum|zypper) install_pkg "kernel-devel" ;;
  pacman) install_pkg "linux-headers" ;;
esac

# Clonar LiME
if [ -d lime ]; then
  cd lime && git pull --rebase
else
  git clone "$LIME_REPO" lime
  cd lime
fi

cd src
msg "Compilando LiME contra el kernel ${KREL}..."
make KERNELDIR="/lib/modules/${KREL}/build"

LIME_KO="$(realpath $(ls lime*.ko | head -n1))"
[ -f "$LIME_KO" ] || err "No se generó ningún lime*.ko"
msg "Módulo compilado: $LIME_KO"

cd ../..

# Scripts de uso
cat > run_lime_tcp.sh <<EOF
#!/bin/bash
set -euo pipefail
if lsmod | grep -q '^lime '; then
  echo "Descargando módulo LiME..."
  sudo rmmod lime
fi
echo "Cargando LiME para adquisición por red..."
sudo insmod $LIME_KO path=tcp:${TCP_PORT} format=${FORMAT}
echo "Adquisición por red lista. En el host receptor: nc <IP> ${TCP_PORT} > ${OUTFILE}"
EOF
chmod +x run_lime_tcp.sh

cat > run_lime_file.sh <<EOF
#!/bin/bash
set -euo pipefail
if lsmod | grep -q '^lime '; then
  echo "Descargando módulo LiME..."
  sudo rmmod lime
fi
echo "Cargando LiME para adquisición a archivo..."
sudo insmod $LIME_KO path=${OUTFILE} format=${FORMAT}
echo "Volcado listo en ${OUTFILE}"
EOF
chmod +x run_lime_file.sh

msg "Scripts listos:"
echo "  - ./run_lime_tcp.sh   (adquisición por red, puerto ${TCP_PORT})"
echo "  - ./run_lime_file.sh  (adquisición a archivo: ${OUTFILE})"
