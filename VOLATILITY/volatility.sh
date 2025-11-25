#!/bin/bash
set -euo pipefail

# Enable tracing if DEBUG=1
if [ "${DEBUG:-0}" = "1" ]; then
  set -x
fi

msg()  { echo "[+] $*"; }
warn() { echo "[!] $*"; }
err()  { echo "[-] $*"; exit 1; }
dbg()  { echo "[D] $*"; }

# Detect package manager
detect_pkg_manager() {
  if command -v apt-get >/dev/null; then echo "apt"
  elif command -v dnf >/dev/null; then echo "dnf"
  elif command -v yum >/dev/null; then echo "yum"
  elif command -v zypper >/dev/null; then echo "zypper"
  elif command -v pacman >/dev/null; then echo "pacman"
  else echo "none"
  fi
}

PKG_MANAGER=$(detect_pkg_manager)
dbg "Package manager detected: ${PKG_MANAGER}"

install_pkg() {
  dbg "Installing packages: $*"
  case "$PKG_MANAGER" in
    apt) sudo apt-get install -y "$@" ;;
    dnf) sudo dnf install -y "$@" ;;
    yum) sudo yum install -y "$@" ;;
    zypper) sudo zypper install -y "$@" ;;
    pacman) sudo pacman -Sy --noconfirm "$@" ;;
    *) warn "Please install manually: $*";;
  esac
}

msg "Installing basic dependencies..."
case "$PKG_MANAGER" in
  apt) install_pkg python3 python3-pip python3-venv git dwarfdump golang ;;
  dnf|yum) install_pkg python3 python3-pip python3-virtualenv git dwarfdump golang ;;
  zypper) install_pkg python3 python3-pip python3-virtualenv git dwarfdump go ;;
  pacman) install_pkg python python-pip python-virtualenv git dwarfdump go ;;
esac

# Paths
BASE_DIR="$(pwd)"
VENV_DIR="${BASE_DIR}/volatility-env"
SYMBOLS_DIR="${BASE_DIR}/symbols"
LINUX_DIR="${SYMBOLS_DIR}/linux"
LIME_DUMP="${BASE_DIR}/../LIME/ram.lime"

dbg "BASE_DIR=${BASE_DIR}"
dbg "VENV_DIR=${VENV_DIR}"
dbg "SYMBOLS_DIR=${SYMBOLS_DIR}"
dbg "LINUX_DIR=${LINUX_DIR}"
dbg "LIME_DUMP=${LIME_DUMP}"

# Virtual environment
if [ ! -d "$VENV_DIR" ]; then
  msg "Creating virtual environment in $VENV_DIR..."
  python3 -m venv "$VENV_DIR"
fi

# Activate venv and install Volatility 3 + extras
. "$VENV_DIR/bin/activate"
msg "Installing Volatility 3..."
pip install --upgrade pip
pip install volatility3
# Extra dependencies for plugins
pip install pycryptodome yara-python || true

# Kernel debug packages
KREL="$(uname -r)"
msg "Kernel release detected: ${KREL}"
msg "Installing kernel debug packages for ${KREL}..."
case "$PKG_MANAGER" in
  apt)
    sudo apt-get install -y "linux-image-${KREL}-dbg" || true
    ;;
  dnf|yum)
    sudo dnf debuginfo-install -y "kernel-debuginfo-${KREL}" || true
    ;;
  zypper)
    sudo zypper install -y kernel-debuginfo || true
    ;;
  pacman)
    sudo pacman -Sy --noconfirm linux-debug || true
    ;;
esac

SYSTEM_MAP="/boot/System.map-${KREL}"
VMLINUX="/usr/lib/debug/boot/vmlinux-${KREL}"

dbg "SYSTEM_MAP=${SYSTEM_MAP}"
dbg "VMLINUX=${VMLINUX}"

# Generate kernel symbols
msg "Generating kernel symbols..."
mkdir -p "$LINUX_DIR"
cd "$LINUX_DIR"

if [ ! -d dwarf2json ]; then
  git clone https://github.com/volatilityfoundation/dwarf2json
fi
if [ ! -x dwarf2json/dwarf2json ]; then
  (cd dwarf2json && go build)
fi

if [ -f "$SYSTEM_MAP" ] && [ -f "$VMLINUX" ]; then
  OUT_JSON="${LINUX_DIR}/${KREL}.json"
  if [ ! -s "$OUT_JSON" ]; then
    ./dwarf2json/dwarf2json linux --system-map "$SYSTEM_MAP" --elf "$VMLINUX" > "$OUT_JSON"
    msg "Symbols generated: ${OUT_JSON}"
  else
    msg "Symbols already exist: ${OUT_JSON}"
  fi
else
  err "System.map or vmlinux not found for ${KREL}. Cannot generate symbols."
fi

cd "$BASE_DIR"

# Generate analyze_ram.sh
msg "Generating analyze_ram.sh script..."
cat <<'EOF' > analyze_ram.sh
#!/bin/bash
set -euo pipefail

if [ "${DEBUG:-0}" = "1" ]; then
  set -x
fi

log()  { echo "[+] $*"; }
warn() { echo "[!] $*"; }
err()  { echo "[-] $*"; exit 1; }
dbg()  { echo "[D] $*"; }

if [ $# -lt 1 ]; then
  echo "Usage: $0 <ram_dump.lime>"
  exit 1
fi

MEMFILE="$1"
BASE_DIR="$(cd "$(dirname "$0")" && pwd)"
VENV_DIR="${BASE_DIR}/volatility-env"
SYMBOL_DIR="${BASE_DIR}/symbols/linux"
KREL="$(uname -r)"
SYMBOL_FILE="${SYMBOL_DIR}/${KREL}.json"

dbg "BASE_DIR=${BASE_DIR}"
dbg "MEMFILE=${MEMFILE}"
dbg "VENV_DIR=${VENV_DIR}"
dbg "SYMBOL_DIR=${SYMBOL_DIR}"
dbg "SYMBOL_FILE=${SYMBOL_FILE}"

if [ ! -f "$MEMFILE" ]; then
  err "File not found: $MEMFILE"
fi
if [ ! -d "$VENV_DIR" ]; then
  err "Virtual environment not found. Run ${BASE_DIR}/volatility.sh first."
fi
if [ ! -s "$SYMBOL_FILE" ]; then
  err "Symbol file not found: $SYMBOL_FILE"
fi

. "${VENV_DIR}/bin/activate"

# Prefer vol binary from venv, fallback to system vol
if [ -x "${VENV_DIR}/bin/vol" ]; then
  VOL_CMD="${VENV_DIR}/bin/vol"
else
  VOL_CMD="vol"
fi
dbg "VOL_CMD=${VOL_CMD}"

RESULTS_DIR="${BASE_DIR}/results/$(date +'%Y%m%d_%H%M%S')"
mkdir -p "${RESULTS_DIR}"
log "Writing results to: ${RESULTS_DIR}"
log "Using symbol file: ${SYMBOL_FILE}"

${VOL_CMD} -vv -f "${MEMFILE}" --symbol-file "${SYMBOL_FILE}" linux.pslist    > "${RESULTS_DIR}/pslist.txt"    || warn "pslist failed"
${VOL_CMD} -vv -f "${MEMFILE}" --symbol-file "${SYMBOL_FILE}" linux.pstree    > "${RESULTS_DIR}/pstree.txt"    || warn "pstree failed"
${VOL_CMD} -vv -f "${MEMFILE}" --symbol-file "${SYMBOL_FILE}" linux.lsmod     > "${RESULTS_DIR}/lsmod.txt"     || warn "lsmod failed"
${VOL_CMD} -vv -f "${MEMFILE}" --symbol-file "${SYMBOL_FILE}" linux.sockstat  > "${RESULTS_DIR}/sockstat.txt"  || warn "sockstat failed"
${VOL_CMD} -vv -f "${MEMFILE}" --symbol-file "${SYMBOL_FILE}" linux.lsof      > "${RESULTS_DIR}/lsof.txt"      || warn "lsof failed"

log "Basic analysis completed. Results saved in: ${RESULTS_DIR}"
EOF

chmod +x analyze_ram.sh
msg "analyze_ram.sh script generated successfully."
echo
msg "To analyze a dump, run: ./analyze_ram.sh ../LIME/ram.lime"
