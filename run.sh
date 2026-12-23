#!/usr/bin/env bash
#
# run.sh - one-shot setup + run for FitTrack AI.
#
# On a fresh machine: ./run.sh
#   - installs missing prerequisites (Node 22, MongoDB, Redis, Flutter,
#     Android SDK command-line tools, JDK)
#   - creates backend/.env from the example if missing
#   - installs backend + Flutter dependencies
#   - starts MongoDB, Redis, and the backend (on :4000)
#   - builds and runs the Flutter app
#
# Ollama is OPTIONAL (hosted Groq is the default LLM). Pass --with-ollama to
# install it, pull a model, and start the server.
#
# Flags:
#   --backend-only   start infra + backend, skip the Flutter app
#   --skip-android   do not install the Android SDK (requires a pre-installed one)
#   --with-ollama    install/start local Ollama (opt-in; needs LLM_PROVIDER=ollama)
#   --keep-running   accepted for compatibility; backend/infra now always stay up
#   -h, --help       show this help
#
# Re-running is safe: existing installs and already-running services are detected
# and left alone.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="$REPO_ROOT/data"
NODE_MAJOR="${NODE_MAJOR:-22}"
OLLAMA_MODEL="${OLLAMA_MODEL:-llama3.1:latest}"
BACKEND_URL="${BACKEND_URL:-http://127.0.0.1:4000}"

export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
export FLUTTER_ROOT="${FLUTTER_ROOT:-$HOME/flutter}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"

MODE="full"      # full | backend
SKIP_ANDROID=0
KEEP_RUNNING=0
WITH_OLLAMA=0

log()  { printf '\033[1;34m[run]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[ok]  \033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[err] \033[0m %s\n' "$*" >&2; exit 1; }

usage() { sed -n '2,22p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0; }

for arg in "$@"; do
  case "$arg" in
    --backend-only) MODE="backend" ;;
    --skip-android) SKIP_ANDROID=1 ;;
    --with-ollama)  WITH_OLLAMA=1 ;;
    --keep-running) KEEP_RUNNING=1 ;;
    -h|--help) usage ;;
    *) die "unknown argument: $arg (see --help)" ;;
  esac
done

have() { command -v "$1" >/dev/null 2>&1; }

is_running() { pgrep -f "$1" >/dev/null 2>&1; }

add_path() {
  for p in "$@"; do
    case ":$PATH:" in *":$p:"*) ;; *) export PATH="$p:$PATH" ;; esac
  done
}

prepend_path() {
  for p in "$@"; do
    case ":$PATH:" in *":$p:"*) ;; *) export PATH="$p:$PATH" ;; esac
  done
}

# Find an existing Android SDK before deciding to install one.
detect_android_sdk() {
  [ -d "$ANDROID_HOME/platform-tools" ] && return 0
  for cand in "$HOME/Android/Sdk" /usr/local/android-sdk /opt/android-sdk; do
    if [ -d "$cand/platform-tools" ]; then
      export ANDROID_HOME="$cand" ANDROID_SDK_ROOT="$cand"
      return 0
    fi
  done
  return 1
}

# Ensure an Android device/emulator is connected; if not, boot the first AVD.
ensure_device() {
  if adb devices | grep -qE "^[a-zA-Z0-9._-]+\s+device"; then
    log "connected device: $(adb devices | grep -E '^[a-zA-Z0-9._-]+\s+device' | head -1 | cut -f1)"
    return 0
  fi
  log "no device connected; looking for an available emulator (AVD)..."
  local emu
  emu="$(flutter emulators 2>/dev/null | grep -E '•.*(android|google)' | head -1 | awk '{print $1}')"
  if [ -z "$emu" ]; then
    return 1
  fi
  log "booting emulator: $emu"
  flutter emulators --launch "$emu" >/dev/null 2>&1 || true
  adb wait-for-device 2>/dev/null || true
  for _ in $(seq 1 60); do
    if [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; then
      ok "emulator booted: $emu"
      sleep 2
      return 0
    fi
    sleep 2
  done
  warn "emulator did not report boot_completed in time; continuing anyway"
  return 0
}

sudo_maybe() {
  if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi
}

apt_install() {
  log "installing system packages via apt: $*"
  sudo_maybe apt-get update -y >/dev/null
  sudo_maybe apt-get install -y "$@" >/dev/null
}

# ---------------------------------------------------------------------------
# 1. OS prerequisites
# ---------------------------------------------------------------------------
if [ "$(uname -s)" != "Linux" ]; then
  warn "this script is tuned for Linux; continuing anyway (may fail)."
fi

PKGS="curl wget git unzip xz-utils ca-certificates"
if have apt-get; then
  missing=()
  for p in curl wget git unzip xz-utils ca-certificates; do
    have "$p" || missing+=("$p")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    log "installing base packages: ${missing[*]}"
    sudo_maybe apt-get update -y >/dev/null
    sudo_maybe apt-get install -y "${missing[@]}" >/dev/null
  fi
fi

# ---------------------------------------------------------------------------
# 2. Node.js 22
# ---------------------------------------------------------------------------
install_node() {
  log "installing Node.js $NODE_MAJOR via nvm..."
  if [ ! -s "$NVM_DIR/nvm.sh" ]; then
    curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
  fi
  # shellcheck disable=SC1091
  . "$NVM_DIR/nvm.sh"
  nvm install "$NODE_MAJOR" >/dev/null
  nvm alias default "$NODE_MAJOR" >/dev/null
  export PATH="$NVM_DIR/versions/node/$(node -v | tr -d 'v')/bin:$PATH"
}

if ! have node || [ "$(node -e 'console.log(process.versions.node.split(".")[0])')" -lt "$NODE_MAJOR" ]; then
  install_node
fi
if [ ! -s "$NVM_DIR/nvm.sh" ]; then
  # nvm isn't interactive; add its bin dir to PATH for npm
  for d in "$NVM_DIR"/versions/node/*/bin; do
    [ -d "$d" ] && prepend_path "$d"
  done
fi
log "node: $(node -v)  npm: $(npm -v)"

# ---------------------------------------------------------------------------
# 3. MongoDB
# ---------------------------------------------------------------------------
if have mongod && mongod --version >/dev/null 2>&1; then
  ok "mongod found"
elif have apt-get; then
  log "installing MongoDB (official repo)..."
  curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc | sudo_maybe gpg --dearmor -o /usr/share/keyrings/mongodb-server-7.0.gpg
  echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse" | sudo_maybe tee /etc/apt/sources.list.d/mongodb-org-7.0.list >/dev/null
  sudo_maybe apt-get update -y >/dev/null
  sudo_maybe apt-get install -y mongodb-org >/dev/null
  ok "mongod installed"
else
  die "mongod not found and no apt-get available. Install MongoDB then re-run."
fi

# ---------------------------------------------------------------------------
# 4. Redis
# ---------------------------------------------------------------------------
if have redis-server; then
  ok "redis-server found"
elif have apt-get; then
  log "installing Redis via apt..."
  sudo_maybe apt-get install -y redis-server >/dev/null
  ok "redis-server installed"
else
  die "redis-server not found and no apt-get available. Install Redis then re-run."
fi

# ---------------------------------------------------------------------------
# 5. Ollama (OPTIONAL — hosted Groq is the default LLM; enable with --with-ollama)
# ---------------------------------------------------------------------------
if [ "$WITH_OLLAMA" -eq 1 ]; then
  if ! have ollama; then
    log "installing Ollama..."
    curl -fsSL https://ollama.com/install.sh | sh
  fi
  add_path "$HOME/.local/bin"
  export PATH="$PATH:/usr/local/bin"
else
  warn "skipping Ollama (default LLM is hosted Groq). Use --with-ollama to enable."
fi

# ---------------------------------------------------------------------------
# 6. Flutter (+ Android SDK)
# ---------------------------------------------------------------------------
if [ "$MODE" = "full" ]; then
  if [ ! -x "$FLUTTER_ROOT/bin/flutter" ]; then
    log "cloning Flutter (stable) into $FLUTTER_ROOT..."
    git clone -q --depth 1 -b stable https://github.com/flutter/flutter.git "$FLUTTER_ROOT"
  fi
  prepend_path "$FLUTTER_ROOT/bin"
  log "flutter: $(flutter --version 2>/dev/null | head -1)"
  flutter config --no-analytics >/dev/null 2>&1 || true

  if [ "$SKIP_ANDROID" -eq 0 ] && ! detect_android_sdk; then
    log "no Android SDK found; installing command-line tools into $ANDROID_HOME..."
    if ! have java; then
      log "installing JDK 17..."
      sudo_maybe apt-get install -y openjdk-17-jdk >/dev/null
    fi
    mkdir -p "$ANDROID_HOME/cmdline-tools"
    local_tmp="$(mktemp -d)"
    curl -fsSL -o "$local_tmp/cmdline-tools.zip" "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"
    unzip -q "$local_tmp/cmdline-tools.zip" -d "$local_tmp"
    mv "$local_tmp/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
    rm -rf "$local_tmp"
    prepend_path "$ANDROID_HOME/cmdline-tools/latest/bin" "$ANDROID_HOME/platform-tools"
    yes | sdkmanager --licenses >/dev/null 2>&1 || true
    sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.1" >/dev/null
    ok "Android SDK ready"
  else
    prepend_path "$ANDROID_HOME/cmdline-tools/latest/bin" "$ANDROID_HOME/platform-tools"
  fi
fi

# ---------------------------------------------------------------------------
# 7. Backend env + deps
# ---------------------------------------------------------------------------
cd "$REPO_ROOT/backend"
[ -f .env ] || { log "creating backend/.env from example"; cp .env.example .env; }

log "installing backend dependencies (npm install)..."
npm install --no-audit --no-fund >/dev/null

# ---------------------------------------------------------------------------
# 8. Ollama model (opt-in)
# ---------------------------------------------------------------------------
if [ "$WITH_OLLAMA" -eq 1 ]; then
  if have ollama && ! ollama list 2>/dev/null | grep -q "^$OLLAMA_MODEL[[:space:]]"; then
    log "pulling Ollama model $OLLAMA_MODEL (first run can take a while)..."
    ollama pull "$OLLAMA_MODEL"
  fi
fi

# ---------------------------------------------------------------------------
# 9. Start infra (idempotent)
# ---------------------------------------------------------------------------
mkdir -p "$DATA_DIR/mongodb" "$DATA_DIR/redis"
if ! is_running mongod; then
  log "starting MongoDB..."
  mongod --dbpath "$DATA_DIR/mongodb" --logpath "$DATA_DIR/mongod.log" --fork >/dev/null
  ok "mongod started"
else
  ok "mongod already running"
fi

if ! is_running redis-server; then
  log "starting Redis..."
  redis-server --dir "$DATA_DIR/redis" --daemonize yes
  ok "redis started"
else
  ok "redis already running"
fi

if [ "$WITH_OLLAMA" -eq 1 ] && have ollama && ! is_running "ollama serve"; then
  log "starting Ollama..."
  nohup ollama serve >"$DATA_DIR/ollama.log" 2>&1 &
  sleep 2
  ok "ollama started"
fi

# ---------------------------------------------------------------------------
# 10. Backend
# ---------------------------------------------------------------------------
if is_running "src/server.js"; then
  ok "backend already running"
else
  log "starting backend on :4000 (log: $DATA_DIR/backend.log)..."
  cd "$REPO_ROOT/backend"
  # setsid detaches the backend into its own session so it survives the run.sh
  # shell (and any later flutter run exit) instead of being torn down with it.
  setsid nohup npm start >"$DATA_DIR/backend.log" 2>&1 < /dev/null &
  for _ in $(seq 1 30); do
    if curl -fsS "$BACKEND_URL/api/health" >/dev/null 2>&1; then break; fi
    sleep 1
  done
  curl -fsS "$BACKEND_URL/api/health" >/dev/null 2>&1 \
    || die "backend did not become healthy; see $DATA_DIR/backend.log"
  ok "backend healthy at $BACKEND_URL"
fi

# ---------------------------------------------------------------------------
# 11. Flutter app
# ---------------------------------------------------------------------------
if [ "$MODE" = "backend" ]; then
  log "backend-only mode. MongoDB, Redis and the API are up."
  log "backend stays running; stop it with: pkill -f 'node src/server.js'"
  exit 0
fi

log "installing Flutter dependencies (flutter pub get)..."
cd "$REPO_ROOT/frontend"
flutter pub get >/dev/null

if [ "$SKIP_ANDROID" -eq 0 ] && ! have adb; then
  prepend_path "$ANDROID_HOME/platform-tools"
fi
if [ "$SKIP_ANDROID" -eq 0 ]; then
  adb start-server >/dev/null 2>&1 || true
  # Physical devices reach the host backend through adb reverse; without this,
  # the app's 127.0.0.1:4000 points at the phone itself and login fails.
  adb reverse tcp:4000 tcp:4000 >/dev/null 2>&1 || true
fi

if ! ensure_device; then
  warn "no Android device or emulator (AVD) is available on this machine."
  warn "options:"
  warn "  - create an AVD:  flutter emulators --create [--name xyz]"
  warn "  - connect a device over USB/ADB"
  warn "  - run only infra + API:  ./run.sh --backend-only"
  warn "  - run the web build instead: cd frontend && flutter run -d chrome"
  die "no device available"
fi

FLUTTER_DEVICE=""
API_DEFINE=""
if [ "$(adb devices | grep -cE '^[a-zA-Z0-9._-]+\s+device')" -eq 1 ]; then
  DEVICE_SERIAL="$(adb devices | grep -E '^[a-zA-Z0-9._-]+\s+device' | head -1 | cut -f1)"
  FLUTTER_DEVICE="-d $DEVICE_SERIAL"
  # The emulator reaches the host via 10.0.2.2; a physical device reaches it
  # via 127.0.0.1 through the adb reverse set up above.
  if echo "$DEVICE_SERIAL" | grep -qE '^emulator-[0-9]+$|^localhost:[0-9]+$'; then
    API_DEFINE="--dart-define=API_BASE_URL=http://10.0.2.2:4000"
  else
    API_DEFINE="--dart-define=API_BASE_URL=http://127.0.0.1:4000"
  fi
fi

log "launching Flutter app on Android device/emulator..."
flutter run $FLUTTER_DEVICE $API_DEFINE

# ---------------------------------------------------------------------------
# 12. Teardown
# ---------------------------------------------------------------------------
# The backend deliberately stays up after the app exits: the installed app on
# the phone keeps talking to it (and curl works), so killing it here is what
# made the backend appear to "not stay up". Stop it later with:
#   pkill -f "node src/server.js"
log "backend left running on :4000 (stop it with: pkill -f 'node src/server.js')"
ok "done."
