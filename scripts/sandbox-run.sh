#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# noctalia-chromeos isolated sandbox runner
# =============================================================================
# Compiles a ChromeOS preset into a temporary /tmp directory using isolated
# NOCTALIA_CONFIG_HOME, NOCTALIA_STATE_HOME, and NOCTALIA_DATA_HOME, links the
# Luau plugin, validates everything offline, and optionally launches the native
# Rust GPUI Visual Studio pointed at the sandbox — zero mutation of ~/.config!
# =============================================================================

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
ENGINE_CLI="$REPO_ROOT/engine/src/cli.ts"
PLUGIN_SHELL_DIR="$REPO_ROOT/chromeos-shell"
STUDIO_DIR="$REPO_ROOT/studio"
STUDIO_BIN_NAME="noctalia-chromeos-studio"

PRESET="authentic-dark"
LAUNCH_STUDIO=false
KEEP_SANDBOX=false

usage() {
  cat <<'EOF'
Usage: scripts/sandbox-run.sh [OPTIONS]

Run an isolated ChromeOS-for-Noctalia sandbox inside /tmp without touching
your live ~/.config/noctalia or ~/.local/state/noctalia.

Options:
  --preset <name|path>  Preset to compile in sandbox (default: authentic-dark)
  --studio              Launch native Rust GPUI Visual Studio pointed at the sandbox
  --keep                Keep the temporary sandbox directory after exit
  -h, --help            Show this help message

Examples:
  ./scripts/sandbox-run.sh
  ./scripts/sandbox-run.sh --preset authentic-light --keep
  ./scripts/sandbox-run.sh --preset vibrant-dark --studio
EOF
}

log()  { printf '[sandbox] %s\n' "$*"; }
warn() { printf '[sandbox] WARNING: %s\n' "$*" >&2; }
err()  { printf '[sandbox] ERROR: %s\n' "$*" >&2; }

resolve_preset() {
  local spec="$1"
  if [[ -f "$spec" ]]; then
    printf '%s\n' "$(cd -- "$(dirname -- "$spec")" && pwd)/$(basename -- "$spec")"
    return 0
  fi
  for candidate in \
    "$REPO_ROOT/presets/$spec" \
    "$REPO_ROOT/presets/${spec}.json" \
    "$REPO_ROOT/presets/${spec//_/-}.json"; do
    if [[ -f "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  err "Preset '$spec' not found in $REPO_ROOT/presets/"
  return 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --preset)
      [[ $# -ge 2 ]] || { err "--preset requires an argument"; exit 1; }
      PRESET="$2"
      shift 2
      ;;
    --studio)
      LAUNCH_STUDIO=true
      shift
      ;;
    --keep)
      KEEP_SANDBOX=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      err "Unknown option: $1"
      usage >&2
      exit 1
      ;;
  esac
done

command -v node >/dev/null 2>&1 || { err "node (>= 24) is required."; exit 1; }
[[ -f "$ENGINE_CLI" ]] || { err "Theme engine CLI not found at $ENGINE_CLI"; exit 1; }
[[ -d "$PLUGIN_SHELL_DIR" ]] || { err "Plugin directory not found at $PLUGIN_SHELL_DIR"; exit 1; }

PRESET_FILE="$(resolve_preset "$PRESET")"

SANDBOX_ROOT="$(mktemp -d /tmp/noctalia-chromeos-sandbox.XXXXXX)"
export NOCTALIA_CONFIG_HOME="$SANDBOX_ROOT/config"
export NOCTALIA_STATE_HOME="$SANDBOX_ROOT/state"
export NOCTALIA_DATA_HOME="$SANDBOX_ROOT/data"

NOCTALIA_CONFIG_DIR="$NOCTALIA_CONFIG_HOME/noctalia"
NOCTALIA_STATE_DIR="$NOCTALIA_STATE_HOME/noctalia"
NOCTALIA_DATA_DIR="$NOCTALIA_DATA_HOME/noctalia"
NIRI_SANDBOX_DIR="$SANDBOX_ROOT/niri"

CHILD_PIDS=()

cleanup() {
  local pid
  for pid in "${CHILD_PIDS[@]:-}"; do
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
  done
  if [[ "$KEEP_SANDBOX" == true ]]; then
    log "Sandbox kept at: $SANDBOX_ROOT"
  else
    rm -rf "$SANDBOX_ROOT"
  fi
}
trap cleanup EXIT INT TERM

mkdir -p "$NOCTALIA_CONFIG_DIR/palettes" "$NOCTALIA_STATE_DIR" "$NOCTALIA_DATA_DIR/plugins" "$NIRI_SANDBOX_DIR"

log "Sandbox root:        $SANDBOX_ROOT"
log "NOCTALIA_CONFIG_HOME $NOCTALIA_CONFIG_HOME"
log "NOCTALIA_STATE_HOME  $NOCTALIA_STATE_HOME"
log "NOCTALIA_DATA_HOME   $NOCTALIA_DATA_HOME"
log "Preset:              $PRESET_FILE"

# 1. Compile and apply preset strictly inside sandbox
log "Step 1/4: Compiling preset into sandbox..."
node "$ENGINE_CLI" apply "$PRESET_FILE" \
  --config-home "$NOCTALIA_CONFIG_DIR" \
  --state-home "$NOCTALIA_STATE_DIR" \
  --niri-out "$NIRI_SANDBOX_DIR/chromeos-blur.kdl" \
  --no-reload

# 2. Link Luau plugin into isolated NOCTALIA_DATA_HOME and enable it in sandbox
log "Step 2/4: Linking chromeos-shell/ into sandbox..."
ln -sfn "$PLUGIN_SHELL_DIR" "$NOCTALIA_DATA_DIR/plugins/chromeos-shell"
printf '[plugins]\nenabled = ["bergabruh/chromeos-shell"]\n' > "$NOCTALIA_CONFIG_DIR/00-plugins.toml"

# 3. Validate Noctalia config & Luau plugin offline
log "Step 3/4: Validating Noctalia config & Luau plugin..."
if command -v noctalia >/dev/null 2>&1; then
  noctalia config validate "$NOCTALIA_CONFIG_DIR"
  noctalia plugins lint "$PLUGIN_SHELL_DIR"
else
  warn "'noctalia' not found in PATH; skipping noctalia validation."
fi

# 4. Validate generated Niri blur KDL if niri is installed
log "Step 4/4: Validating generated Niri 26.04 KDL..."
if command -v niri >/dev/null 2>&1 && [[ -f "$NIRI_SANDBOX_DIR/chromeos-blur.kdl" ]]; then
  niri validate -c "$NIRI_SANDBOX_DIR/chromeos-blur.kdl"
else
  log "Skipping niri validate (niri not installed or file not generated)."
fi

log "Sandbox artifacts generated:"
find "$SANDBOX_ROOT" -maxdepth 4 \( -type f -o -type l \) | sort | sed 's/^/  /'

if [[ "$LAUNCH_STUDIO" == true ]]; then
  [[ -f "$STUDIO_DIR/Cargo.toml" ]] || { err "Native GPUI Studio not found at $STUDIO_DIR/Cargo.toml"; exit 1; }
  STUDIO_BIN=""
  if [[ -x "$STUDIO_DIR/target/release/$STUDIO_BIN_NAME" ]]; then
    STUDIO_BIN="$STUDIO_DIR/target/release/$STUDIO_BIN_NAME"
  elif [[ -x "$STUDIO_DIR/target/debug/$STUDIO_BIN_NAME" ]]; then
    STUDIO_BIN="$STUDIO_DIR/target/debug/$STUDIO_BIN_NAME"
  else
    command -v cargo >/dev/null 2>&1 || { err "cargo is required to build native GPUI Visual Studio (--studio)."; exit 1; }
    log "Building native Rust GPUI Visual Studio (debug)..."
    cargo build --manifest-path "$STUDIO_DIR/Cargo.toml"
    STUDIO_BIN="$STUDIO_DIR/target/debug/$STUDIO_BIN_NAME"
  fi
  log "Launching native Rust GPUI Visual Studio pointed at sandbox..."
  log "  Sandbox config dir: $NOCTALIA_CONFIG_DIR (--no-reload; live desktop is untouched)"
  "$STUDIO_BIN" --config-home "$NOCTALIA_CONFIG_DIR" --no-reload
else
  log "Sandbox validation passed!"
  log "To open native GPUI Visual Studio against a sandbox, run:"
  log "  ./scripts/sandbox-run.sh --preset $PRESET --studio"
fi
