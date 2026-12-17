#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# noctalia-chromeos non-destructive installer & uninstaller
# =============================================================================
# Guarantees:
#   - Never destroys or overwrites your existing ~/.config/noctalia/config.toml
#   - Creates timestamped backups before modifying or removing any existing file
#   - Supports --dry-run, --preset <name>, --with-niri, --with-gtk, --uninstall
# =============================================================================

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
ENGINE_CLI="$REPO_ROOT/engine/src/cli.ts"
PLUGIN_SRC_DIR="$REPO_ROOT/plugin"
PLUGIN_SHELL_DIR="$REPO_ROOT/plugin/shell"
GTK_CSS_SRC="$REPO_ROOT/templates/gtk-qt/chromeos-overrides.css"

DRY_RUN=false
UNINSTALL=false
WITH_NIRI=false
WITH_GTK=false
NO_RELOAD=false
PRESET="authentic-dark"

# Resolve XDG / Noctalia directories (avoid double-nesting if NOCTALIA_*_HOME already ends in /noctalia)
resolve_noctalia_dir() {
  local override="$1"
  local xdg_fallback="$2"
  if [[ -n "$override" ]]; then
    local trimmed="${override%/}"
    if [[ "$(basename -- "$trimmed")" == "noctalia" ]]; then
      printf '%s\n' "$trimmed"
    else
      printf '%s/noctalia\n' "$trimmed"
    fi
  else
    printf '%s/noctalia\n' "${xdg_fallback%/}"
  fi
}

NOCTALIA_CONFIG_DIR="$(resolve_noctalia_dir "${NOCTALIA_CONFIG_HOME:-}" "${XDG_CONFIG_HOME:-$HOME/.config}")"
NOCTALIA_STATE_DIR="$(resolve_noctalia_dir "${NOCTALIA_STATE_HOME:-}" "${XDG_STATE_HOME:-$HOME/.local/state}")"
NOCTALIA_DATA_DIR="$(resolve_noctalia_dir "${NOCTALIA_DATA_HOME:-}" "${XDG_DATA_HOME:-$HOME/.local/share}")"
NIRI_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/niri"
GTK4_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-4.0"
STATE_DIR_OVERRIDDEN=false
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT=""
BACKUP_DIR=""
BACKUP_CREATED=false

PLUGIN_SOURCE_NAME="chromeos-dev"
PLUGIN_ID="chromeos/shell"
PLUGIN_LINK_NAME="chromeos-shell"
NIRI_INCLUDE_LINE='include "chromeos-blur.kdl"'
GTK_IMPORT_LINE='@import url("chromeos-overrides.css");'

usage() {
  cat <<'EOF'
Usage: scripts/install.sh [OPTIONS]

Non-destructive installer for ChromeOS GM3 (Jelly) theme & shell plugin on Noctalia v5.6.0.

Options:
  --preset <name|path>  Preset name in presets/ or path to chromeos-theme.json
                        (default: authentic-dark)
  --with-niri           Install Niri 26.04 chromeos-blur.kdl and wire include into config.kdl
  --with-gtk            Install optional GTK4/libadwaita ChromeOS polish stylesheet
  --no-reload           Do not invoke live `noctalia msg` reload/IPC commands
  --dry-run             Print planned actions without writing or mutating anything
  --uninstall           Remove noctalia-chromeos files, plugin link, and Niri/GTK includes
  --config-dir <dir>    Override Noctalia config dir (default: ~/.config/noctalia)
  --state-dir <dir>     Override Noctalia state dir  (default: ~/.local/state/noctalia)
  --data-dir <dir>      Override Noctalia data dir   (default: ~/.local/share/noctalia)
  --niri-dir <dir>      Override Niri config dir     (default: ~/.config/niri)
  --gtk-dir <dir>       Override GTK4 config dir     (default: ~/.config/gtk-4.0)
  -h, --help            Show this help message

Examples:
  ./scripts/install.sh --dry-run --preset authentic-dark --with-niri
  ./scripts/install.sh --preset authentic-light --with-niri
  ./scripts/install.sh --uninstall
EOF
}

log()  { printf '[install] %s\n' "$*"; }
warn() { printf '[install] WARNING: %s\n' "$*" >&2; }
err()  { printf '[install] ERROR: %s\n' "$*" >&2; }

run_cmd() {
  if [[ "$DRY_RUN" == true ]]; then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
    return 0
  fi
  "$@"
}

backup_file() {
  local src="$1"
  local label="$2"
  if [[ ! -e "$src" && ! -L "$src" ]]; then
    return 0
  fi
  local dst="$BACKUP_DIR/$label"
  if [[ "$DRY_RUN" == true ]]; then
    log "[dry-run] Would back up $src -> $dst"
    return 0
  fi
  mkdir -p "$(dirname -- "$dst")"
  cp -a "$src" "$dst"
  BACKUP_CREATED=true
  log "Backed up $src -> $dst"
}

resolve_preset() {
  local spec="$1"
  if [[ -f "$spec" ]]; then
    printf '%s\n' "$(cd -- "$(dirname -- "$spec")" && pwd)/$(basename -- "$spec")"
    return 0
  fi
  local candidate="$REPO_ROOT/presets/$spec"
  if [[ -f "$candidate" ]]; then
    printf '%s\n' "$candidate"
    return 0
  fi
  candidate="$REPO_ROOT/presets/${spec}.json"
  if [[ -f "$candidate" ]]; then
    printf '%s\n' "$candidate"
    return 0
  fi
  # Also allow underscore/hyphen equivalence (e.g. authentic_dark -> authentic-dark)
  local dashed="${spec//_/-}"
  candidate="$REPO_ROOT/presets/${dashed}.json"
  if [[ -f "$candidate" ]]; then
    printf '%s\n' "$candidate"
    return 0
  fi
  err "Preset '$spec' not found. Available presets:"
  if [[ -d "$REPO_ROOT/presets" ]]; then
    ls -1 "$REPO_ROOT/presets"/*.json 2>/dev/null | xargs -r -n1 basename | sed 's/^/  - /' >&2
  fi
  return 1
}

noctalia_running() {
  command -v noctalia >/dev/null 2>&1 && noctalia msg status >/dev/null 2>&1
}

check_settings_overrides() {
  local settings_toml="$NOCTALIA_STATE_DIR/settings.toml"
  [[ -f "$settings_toml" ]] || return 0

  local found=()
  if awk '/^\[bar\]/{in_s=1; next} /^\[/{in_s=0} in_s && /^[[:space:]]*order[[:space:]]*=/{found=1} END{exit !found}' "$settings_toml"; then
    found+=("bar.order")
  fi
  if awk '/^\[bar\.chromeos_shelf\]/{in_s=1; next} /^\[/{in_s=0} in_s && /^[[:space:]]*end[[:space:]]*=/{found=1} END{exit !found}' "$settings_toml"; then
    found+=("bar.chromeos_shelf.end")
  fi
  if awk '/^\[osd\]/{in_s=1; next} /^\[/{in_s=0} in_s && /^[[:space:]]*position[[:space:]]*=/{found=1} END{exit !found}' "$settings_toml"; then
    found+=("osd.position")
  fi

  if [[ "${#found[@]}" -gt 0 ]]; then
    log "Note: $settings_toml contains GUI overrides (${found[*]}) which take precedence over 90-chromeos.toml."
    log "      Adjust them in Noctalia Settings (or remove those keys from settings.toml) if you want ChromeOS defaults."
  fi
}

# Parse CLI arguments
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    --uninstall)
      UNINSTALL=true
      shift
      ;;
    --with-niri)
      WITH_NIRI=true
      shift
      ;;
    --with-gtk)
      WITH_GTK=true
      shift
      ;;
    --no-reload)
      NO_RELOAD=true
      shift
      ;;
    --preset)
      [[ $# -ge 2 ]] || { err "--preset requires an argument"; exit 1; }
      PRESET="$2"
      shift 2
      ;;
    --config-dir)
      [[ $# -ge 2 ]] || { err "--config-dir requires an argument"; exit 1; }
      NOCTALIA_CONFIG_DIR="$2"
      shift 2
      ;;
    --state-dir)
      [[ $# -ge 2 ]] || { err "--state-dir requires an argument"; exit 1; }
      NOCTALIA_STATE_DIR="$2"
      STATE_DIR_OVERRIDDEN=true
      shift 2
      ;;
    --data-dir)
      [[ $# -ge 2 ]] || { err "--data-dir requires an argument"; exit 1; }
      NOCTALIA_DATA_DIR="$2"
      shift 2
      ;;
    --niri-dir)
      [[ $# -ge 2 ]] || { err "--niri-dir requires an argument"; exit 1; }
      NIRI_CONFIG_DIR="$2"
      shift 2
      ;;
    --gtk-dir)
      [[ $# -ge 2 ]] || { err "--gtk-dir requires an argument"; exit 1; }
      GTK4_CONFIG_DIR="$2"
      shift 2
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

# Compute backup directory AFTER flag parsing so --state-dir and NOCTALIA_STATE_HOME stay isolated
if [[ "$STATE_DIR_OVERRIDDEN" == true ]]; then
  BACKUP_BASE="$(dirname -- "${NOCTALIA_STATE_DIR%/}")"
else
  BACKUP_BASE="${NOCTALIA_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}}"
  BACKUP_BASE="${BACKUP_BASE%/}"
  if [[ "$(basename -- "$BACKUP_BASE")" == "noctalia" ]]; then
    BACKUP_BASE="$(dirname -- "$BACKUP_BASE")"
  fi
fi
BACKUP_ROOT="$BACKUP_BASE/noctalia-chromeos/backups"
BACKUP_DIR="$BACKUP_ROOT/$TIMESTAMP"

do_uninstall() {
  log "Uninstalling noctalia-chromeos (non-destructive; user config.toml is untouched)..."

  local noctalia_files=(
    "$NOCTALIA_CONFIG_DIR/90-chromeos.toml"
    "$NOCTALIA_CONFIG_DIR/palettes/ChromeOS.json"
    "$NOCTALIA_CONFIG_DIR/chromeos-tokens.json"
    "$NOCTALIA_CONFIG_DIR/chromeos-theme.json"
  )

  for f in "${noctalia_files[@]}"; do
    if [[ -e "$f" || -L "$f" ]]; then
      backup_file "$f" "noctalia/$(basename -- "$f")"
      run_cmd rm -f "$f"
      log "Removed $f"
    fi
  done

  local plugin_link="$NOCTALIA_DATA_DIR/plugins/$PLUGIN_LINK_NAME"
  if [[ -L "$plugin_link" ]]; then
    run_cmd rm -f "$plugin_link"
    log "Removed plugin symlink $plugin_link"
  elif [[ -e "$plugin_link" ]]; then
    warn "$plugin_link is not a symlink; leaving untouched for safety."
  fi

  local niri_blur="$NIRI_CONFIG_DIR/chromeos-blur.kdl"
  if [[ -e "$niri_blur" ]]; then
    backup_file "$niri_blur" "niri/chromeos-blur.kdl"
    run_cmd rm -f "$niri_blur"
    log "Removed $niri_blur"
  fi

  local niri_cfg="$NIRI_CONFIG_DIR/config.kdl"
  if [[ -f "$niri_cfg" ]] && grep -Fq "$NIRI_INCLUDE_LINE" "$niri_cfg"; then
    backup_file "$niri_cfg" "niri/config.kdl"
    if [[ "$DRY_RUN" == true ]]; then
      log "[dry-run] Would remove '$NIRI_INCLUDE_LINE' from $niri_cfg"
    else
      local tmp_cfg
      tmp_cfg="$(mktemp)"
      { grep -Fv "$NIRI_INCLUDE_LINE" "$niri_cfg" || true; } > "$tmp_cfg"
      mv "$tmp_cfg" "$niri_cfg"
      log "Removed '$NIRI_INCLUDE_LINE' from $niri_cfg"
    fi
  fi

  local gtk_override="$GTK4_CONFIG_DIR/chromeos-overrides.css"
  if [[ -e "$gtk_override" ]]; then
    backup_file "$gtk_override" "gtk-4.0/chromeos-overrides.css"
    run_cmd rm -f "$gtk_override"
    log "Removed $gtk_override"
  fi

  local gtk_css="$GTK4_CONFIG_DIR/gtk.css"
  if [[ -f "$gtk_css" ]] && grep -Fq "$GTK_IMPORT_LINE" "$gtk_css"; then
    backup_file "$gtk_css" "gtk-4.0/gtk.css"
    if [[ "$DRY_RUN" == true ]]; then
      log "[dry-run] Would remove '$GTK_IMPORT_LINE' from $gtk_css"
    else
      local tmp_gtk
      tmp_gtk="$(mktemp)"
      { grep -Fv "$GTK_IMPORT_LINE" "$gtk_css" || true; } > "$tmp_gtk"
      mv "$tmp_gtk" "$gtk_css"
      log "Removed '$GTK_IMPORT_LINE' from $gtk_css"
    fi
  fi

  if [[ "$NO_RELOAD" == false ]] && noctalia_running; then
    log "Notifying running Noctalia instance..."
    if [[ "$DRY_RUN" == true ]]; then
      log "[dry-run] noctalia msg plugins disable $PLUGIN_ID"
      log "[dry-run] noctalia msg plugins source remove $PLUGIN_SOURCE_NAME"
      log "[dry-run] noctalia msg config-reload"
    else
      noctalia msg plugins disable "$PLUGIN_ID" >/dev/null 2>&1 || true
      noctalia msg plugins source remove "$PLUGIN_SOURCE_NAME" >/dev/null 2>&1 || true
      noctalia msg config-reload >/dev/null 2>&1 || true
    fi
  fi

  if [[ "$BACKUP_CREATED" == true ]]; then
    log "Backup saved to: $BACKUP_DIR"
  fi
  log "Uninstall complete. Your ~/.config/noctalia/config.toml was never modified."
}

do_install() {
  command -v node >/dev/null 2>&1 || { err "node (>= 24) is required."; exit 1; }
  [[ -f "$ENGINE_CLI" ]] || { err "Theme engine CLI not found at $ENGINE_CLI"; exit 1; }
  [[ -d "$PLUGIN_SHELL_DIR" ]] || { err "Plugin directory not found at $PLUGIN_SHELL_DIR"; exit 1; }

  local preset_file
  preset_file="$(resolve_preset "$PRESET")"

  log "Preset:              $preset_file"
  log "Noctalia config dir: $NOCTALIA_CONFIG_DIR"
  log "Noctalia state dir:  $NOCTALIA_STATE_DIR"
  log "Noctalia data dir:   $NOCTALIA_DATA_DIR"
  if [[ "$WITH_NIRI" == true ]]; then
    log "Niri config dir:     $NIRI_CONFIG_DIR"
  fi
  if [[ "$DRY_RUN" == true ]]; then
    log "Mode:                DRY RUN (no files will be modified)"
  fi

  # 1. Back up any existing ChromeOS-managed files before writing (never touch config.toml)
  backup_file "$NOCTALIA_CONFIG_DIR/90-chromeos.toml" "noctalia/90-chromeos.toml"
  backup_file "$NOCTALIA_CONFIG_DIR/palettes/ChromeOS.json" "noctalia/palettes/ChromeOS.json"
  backup_file "$NOCTALIA_CONFIG_DIR/chromeos-tokens.json" "noctalia/chromeos-tokens.json"
  backup_file "$NOCTALIA_CONFIG_DIR/chromeos-theme.json" "noctalia/chromeos-theme.json"

  # 2. Ensure target directories exist
  run_cmd mkdir -p "$NOCTALIA_CONFIG_DIR/palettes" "$NOCTALIA_DATA_DIR/plugins"

  # 3. Compile and apply preset via shared Theme Engine CLI
  local apply_args=(
    "$ENGINE_CLI" apply "$preset_file"
    --config-home "$NOCTALIA_CONFIG_DIR"
    --state-home "$NOCTALIA_STATE_DIR"
  )
  if [[ "$WITH_NIRI" == true ]]; then
    backup_file "$NIRI_CONFIG_DIR/chromeos-blur.kdl" "niri/chromeos-blur.kdl"
    run_cmd mkdir -p "$NIRI_CONFIG_DIR"
    apply_args+=(--niri-out "$NIRI_CONFIG_DIR/chromeos-blur.kdl")
  fi
  if [[ "$NO_RELOAD" == true ]]; then
    apply_args+=(--no-reload)
  fi

  log "Compiling and applying ChromeOS theme..."
  run_cmd node "${apply_args[@]}"

  # 4. Register Noctalia v5 Luau plugin (local symlink + path source if running)
  local plugin_link="$NOCTALIA_DATA_DIR/plugins/$PLUGIN_LINK_NAME"
  if [[ -e "$plugin_link" && ! -L "$plugin_link" ]]; then
    backup_file "$plugin_link" "plugins/$PLUGIN_LINK_NAME"
    run_cmd rm -rf "$plugin_link"
  fi
  log "Linking Luau plugin: $plugin_link -> $PLUGIN_SHELL_DIR"
  run_cmd ln -sfn "$PLUGIN_SHELL_DIR" "$plugin_link"

  if [[ "$NO_RELOAD" == false ]] && noctalia_running; then
    log "Registering plugin source and enabling $PLUGIN_ID on running Noctalia..."
    if [[ "$DRY_RUN" == true ]]; then
      log "[dry-run] noctalia msg plugins source add $PLUGIN_SOURCE_NAME path $PLUGIN_SRC_DIR"
      log "[dry-run] noctalia msg plugins enable $PLUGIN_ID"
      log "[dry-run] noctalia msg config-set plugin_settings.\"chromeos/shell\".repo_path \"$REPO_ROOT\""
      log "[dry-run] noctalia msg config-reload"
    else
      noctalia msg plugins source add "$PLUGIN_SOURCE_NAME" path "$PLUGIN_SRC_DIR" >/dev/null 2>&1 || true
      noctalia msg plugins enable "$PLUGIN_ID" >/dev/null 2>&1 || true
      noctalia msg config-set 'plugin_settings."chromeos/shell".repo_path' "$REPO_ROOT" >/dev/null 2>&1 || true
      noctalia msg config-reload >/dev/null 2>&1 || true
    fi
  elif [[ "$NO_RELOAD" == false ]]; then
    log "Noctalia is not running; plugin symlink is installed and will load on next start."
  fi

  # 5. Validate generated 90-chromeos.toml offline with Noctalia (with chromeos/shell enabled in temp overlay)
  if command -v noctalia >/dev/null 2>&1; then
    if [[ "$DRY_RUN" == true ]]; then
      log "[dry-run] noctalia config validate $NOCTALIA_CONFIG_DIR/90-chromeos.toml"
    else
      log "Validating generated $NOCTALIA_CONFIG_DIR/90-chromeos.toml..."
      local val_tmp
      val_tmp="$(mktemp -d /tmp/noctalia-install-validate.XXXXXX)"
      mkdir -p "$val_tmp/cfg/noctalia" "$val_tmp/state/noctalia" "$val_tmp/data/noctalia/plugins"
      printf '[plugins]\nenabled = ["chromeos/shell"]\n' > "$val_tmp/cfg/noctalia/00-plugins.toml"
      cp "$NOCTALIA_CONFIG_DIR/90-chromeos.toml" "$val_tmp/cfg/noctalia/90-chromeos.toml"
      ln -sfn "$PLUGIN_SHELL_DIR" "$val_tmp/data/noctalia/plugins/$PLUGIN_LINK_NAME"
      local val_rc=0
      NOCTALIA_CONFIG_HOME="$val_tmp/cfg" \
      NOCTALIA_STATE_HOME="$val_tmp/state" \
      NOCTALIA_DATA_HOME="$val_tmp/data" \
        noctalia config validate "$val_tmp/cfg/noctalia" || val_rc=$?
      rm -rf "$val_tmp"
      [[ "$val_rc" -eq 0 ]] || return "$val_rc"
    fi
  else
    warn "'noctalia' binary not found in PATH; skipping config validate."
  fi

  # 6. Wire Niri 26.04 blur include if --with-niri
  if [[ "$WITH_NIRI" == true ]]; then
    local niri_blur="$NIRI_CONFIG_DIR/chromeos-blur.kdl"
    local niri_cfg="$NIRI_CONFIG_DIR/config.kdl"

    if command -v niri >/dev/null 2>&1 && [[ "$DRY_RUN" == false && -f "$niri_blur" ]]; then
      log "Validating generated $niri_blur with niri..."
      niri validate -c "$niri_blur"
    fi

    if [[ -f "$niri_cfg" ]]; then
      if grep -Fq "$NIRI_INCLUDE_LINE" "$niri_cfg"; then
        log "$niri_cfg already includes chromeos-blur.kdl"
      else
        backup_file "$niri_cfg" "niri/config.kdl"
        if [[ "$DRY_RUN" == true ]]; then
          log "[dry-run] Would append '$NIRI_INCLUDE_LINE' to $niri_cfg"
        else
          printf '\n// Added by noctalia-chromeos installer\n%s\n' "$NIRI_INCLUDE_LINE" >> "$niri_cfg"
          log "Appended '$NIRI_INCLUDE_LINE' to $niri_cfg"
          if command -v niri >/dev/null 2>&1; then
            niri validate -c "$niri_cfg" || warn "niri validate reported an issue with $niri_cfg — backup is at $BACKUP_DIR/niri/config.kdl"
          fi
        fi
      fi
    else
      log "Niri config.kdl not found at $niri_cfg; add '$NIRI_INCLUDE_LINE' manually to your Niri config."
    fi
  fi

  # 7. Optional GTK4/libadwaita ChromeOS polish CSS
  if [[ "$WITH_GTK" == true ]]; then
    local gtk_dst="$GTK4_CONFIG_DIR/chromeos-overrides.css"
    local gtk_css="$GTK4_CONFIG_DIR/gtk.css"
    run_cmd mkdir -p "$GTK4_CONFIG_DIR"
    backup_file "$gtk_dst" "gtk-4.0/chromeos-overrides.css"
    run_cmd cp "$GTK_CSS_SRC" "$gtk_dst"
    if [[ -f "$gtk_css" ]]; then
      if ! grep -Fq "$GTK_IMPORT_LINE" "$gtk_css"; then
        backup_file "$gtk_css" "gtk-4.0/gtk.css"
        if [[ "$DRY_RUN" == true ]]; then
          log "[dry-run] Would append '$GTK_IMPORT_LINE' to $gtk_css"
        else
          printf '\n/* Added by noctalia-chromeos installer */\n%s\n' "$GTK_IMPORT_LINE" >> "$gtk_css"
          log "Appended '$GTK_IMPORT_LINE' to $gtk_css"
        fi
      fi
    else
      if [[ "$DRY_RUN" == true ]]; then
        log "[dry-run] Would create $gtk_css importing chromeos-overrides.css"
      else
        printf '/* Added by noctalia-chromeos installer */\n%s\n' "$GTK_IMPORT_LINE" > "$gtk_css"
        log "Created $gtk_css importing chromeos-overrides.css"
      fi
    fi
  fi

  if [[ "$BACKUP_CREATED" == true ]]; then
    log "Backups saved to: $BACKUP_DIR"
  fi
  check_settings_overrides
  log "Done! Existing $NOCTALIA_CONFIG_DIR/config.toml was left untouched."
  log "Tip: Open In-Shell Customizer via: noctalia msg panel-toggle $PLUGIN_ID:customizer"
  log "Tip: Open ChromeOS Quick Settings via: noctalia msg panel-toggle $PLUGIN_ID:quick-settings"
}

if [[ "$UNINSTALL" == true ]]; then
  do_uninstall
else
  do_install
fi
