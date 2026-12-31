#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# noctalia-chromeos single verification entrypoint
# =============================================================================
# Runs all checks strictly inside a temporary /tmp sandbox (zero mutation of
# ~/.config, ~/.local/state, or ~/.local/share):
#   1. Shell script syntax (`bash -n`) & executable permissions
#   2. Reference templates (`templates/noctalia`, `templates/niri`, `templates/gtk-qt`)
#   3. Theme Engine (`engine/`) unit tests + `noctalia config validate` on all presets
#   4. Noctalia v5 Luau plugin (`noctalia plugins lint chromeos-shell`)
#   5. Native Rust GPUI Studio (`studio/`) cargo test + cargo check (when present)
# =============================================================================

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

SANDBOX_ROOT="$(mktemp -d /tmp/noctalia-chromeos-verify.XXXXXX)"
cleanup() {
  rm -rf "$SANDBOX_ROOT"
}
trap cleanup EXIT INT TERM

# Isolate Noctalia environment completely inside /tmp (with repo plugin linked for 0-warning validation)
export NOCTALIA_CONFIG_HOME="$SANDBOX_ROOT/config"
export NOCTALIA_STATE_HOME="$SANDBOX_ROOT/state"
export NOCTALIA_DATA_HOME="$SANDBOX_ROOT/data"
mkdir -p "$NOCTALIA_CONFIG_HOME/noctalia" "$NOCTALIA_STATE_HOME/noctalia" "$NOCTALIA_DATA_HOME/noctalia/plugins"
if [[ -d "$REPO_ROOT/chromeos-shell" ]]; then
  ln -sfn "$REPO_ROOT/chromeos-shell" "$NOCTALIA_DATA_HOME/noctalia/plugins/chromeos-shell"
fi

PASS_COUNT=0
FAIL_COUNT=0

section() {
  printf '\n====================================================================\n'
  printf ' %s\n' "$*"
  printf '====================================================================\n'
}

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf '[PASS] %s\n' "$*"
}

fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf '[FAIL] %s\n' "$*" >&2
}

usage() {
  cat <<'EOF'
Usage: scripts/verify.sh

Runs the full offline/sandbox verification suite for noctalia-chromeos:
  1. Shell script syntax (bash -n) and executable bit checks
  2. Reference template validation (Noctalia TOML, Niri KDL, GTK4 CSS)
  3. Theme Engine unit tests + compile & noctalia config validate on all presets
  4. Luau plugin static lint (noctalia plugins lint chromeos-shell)
  5. Native Rust GPUI Studio cargo test + cargo check (if cargo & studio/ exist)

All checks execute strictly inside /tmp with zero mutation of ~/.config.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

# -----------------------------------------------------------------------------
# 1. Shell Scripts (bash -n & +x)
# -----------------------------------------------------------------------------
section "1/6 Shell scripts syntax & permissions"
for script in "$REPO_ROOT"/scripts/*.sh; do
  if bash -n "$script"; then
    pass "bash -n $(basename -- "$script")"
  else
    fail "bash -n $(basename -- "$script")"
  fi
  if [[ -x "$script" ]]; then
    pass "chmod +x $(basename -- "$script")"
  else
    fail "missing +x on $(basename -- "$script")"
  fi
done

# -----------------------------------------------------------------------------
# 2. Reference Templates Validation
# -----------------------------------------------------------------------------
section "2/6 Reference templates validation"

TMPL_OUT="$SANDBOX_ROOT/templates"
mkdir -p "$TMPL_OUT"

# Render 90-chromeos.toml.tmpl with concrete ChromeOS Authentic Dark defaults
sed \
  -e 's/{{COLOR_MODE}}/dark/g' \
  -e 's/{{PALETTE_NAME}}/ChromeOS/g' \
  -e 's/{{FONT_FAMILY}}/Noto Sans/g' \
  -e 's/{{TYPOGRAPHY_SCALE}}/1.0/g' \
  -e 's/{{CORNER_RADIUS_SCALE}}/2.0/g' \
  -e 's/{{BLUR_ENABLED}}/true/g' \
  -e 's/{{PANEL_TRANSPARENCY_MODE}}/glass/g' \
  -e 's/{{PANEL_BORDER_COLOR}}/#ffffff14/g' \
  -e 's/{{SHELF_POSITION}}/bottom/g' \
  -e 's/{{SHELF_HEIGHT}}/48/g' \
  -e 's/{{SHELF_OPACITY}}/0.90/g' \
  -e 's/{{SHELF_MARGIN_EDGE}}/0/g' \
  -e 's/{{SHELF_MARGIN_ENDS}}/0/g' \
  -e 's/{{SHELF_RADIUS}}/0/g' \
  -e 's/{{SHELF_AUTO_HIDE}}/false/g' \
  -e 's/{{SHOW_DATE_PILL}}/true/g' \
  -e 's/{{TOAST_OPACITY}}/0.80/g' \
  -e 's/{{HIGHLIGHT_BORDER_ENABLED}}/true/g' \
  -e 's/{{BUBBLE_SHADOW_ENABLED}}/false/g' \
  -e 's/{{WORK_AREA_PADDING}}/8/g' \
  -e 's/{{MOTION_ENABLED}}/true/g' \
  -e 's/{{ANIMATION_SPEED}}/1.0/g' \
  "$REPO_ROOT/templates/noctalia/90-chromeos.toml.tmpl" > "$TMPL_OUT/90-chromeos.toml"

printf '[plugins]\nenabled = ["bergabruh/chromeos-shell"]\n' > "$TMPL_OUT/00-plugins.toml"

if grep -q '{{' "$TMPL_OUT/90-chromeos.toml"; then
  fail "Unresolved placeholders remain in rendered 90-chromeos.toml"
elif noctalia config validate "$TMPL_OUT"; then
  pass "noctalia config validate templates/noctalia/90-chromeos.toml.tmpl"
else
  fail "noctalia config validate templates/noctalia/90-chromeos.toml.tmpl"
fi

# Render chromeos-blur.kdl.tmpl with concrete defaults
sed \
  -e 's/{{BLUR_PASSES}}/3/g' \
  -e 's/{{BLUR_OFFSET}}/3.0/g' \
  -e 's/{{BLUR_NOISE}}/0.02/g' \
  -e 's/{{BLUR_SATURATION}}/1.1/g' \
  -e 's/{{BLUR_ENABLED}}/true/g' \
  -e 's/{{WINDOW_CORNER_RADIUS}}/12/g' \
  "$REPO_ROOT/templates/niri/chromeos-blur.kdl.tmpl" > "$TMPL_OUT/chromeos-blur.kdl"

if grep -q '{{' "$TMPL_OUT/chromeos-blur.kdl"; then
  fail "Unresolved placeholders remain in rendered chromeos-blur.kdl"
elif command -v niri >/dev/null 2>&1; then
  if niri validate -c "$TMPL_OUT/chromeos-blur.kdl"; then
    pass "niri validate templates/niri/chromeos-blur.kdl.tmpl"
  else
    fail "niri validate templates/niri/chromeos-blur.kdl.tmpl"
  fi
else
  pass "rendered templates/niri/chromeos-blur.kdl.tmpl (niri binary not installed; skipped niri validate)"
fi

# Verify GTK4 CSS overrides file exists and has balanced braces
GTK_CSS="$REPO_ROOT/templates/gtk-qt/chromeos-overrides.css"
if [[ -s "$GTK_CSS" ]] && node -e '
  const fs = require("node:fs");
  const css = fs.readFileSync(process.argv[1], "utf8");
  const open = (css.match(/\{/g) || []).length;
  const close = (css.match(/\}/g) || []).length;
  if (open === 0 || open !== close) process.exit(1);
' "$GTK_CSS"; then
  pass "templates/gtk-qt/chromeos-overrides.css syntax check"
else
  fail "templates/gtk-qt/chromeos-overrides.css syntax check"
fi

# -----------------------------------------------------------------------------
# 3. Theme Engine Tests & All-Preset Validation
# -----------------------------------------------------------------------------
section "3/6 Theme Engine unit tests & preset validation"

if [[ -f "$REPO_ROOT/engine/src/cli.ts" ]]; then
  if (cd "$REPO_ROOT/engine" && node --test tests/*.test.ts); then
    pass "engine unit tests (node --test)"
  else
    fail "engine unit tests (node --test)"
  fi

  PRESET_COUNT=0
  for preset in "$REPO_ROOT"/presets/*.json; do
    [[ -f "$preset" ]] || continue
    PRESET_COUNT=$((PRESET_COUNT + 1))
    preset_name="$(basename -- "$preset" .json)"
    out_dir="$SANDBOX_ROOT/presets/$preset_name"
    mkdir -p "$out_dir"

    printf '[plugins]\nenabled = ["bergabruh/chromeos-shell"]\n' > "$out_dir/00-plugins.toml"

    if node "$REPO_ROOT/engine/src/cli.ts" compile "$preset" --out-dir "$out_dir" \
      && noctalia config validate "$out_dir"; then
      pass "compile + noctalia config validate preset/$preset_name"
    else
      fail "compile + noctalia config validate preset/$preset_name"
    fi

    if command -v niri >/dev/null 2>&1 && [[ -f "$out_dir/chromeos-blur.kdl" ]]; then
      if niri validate -c "$out_dir/chromeos-blur.kdl"; then
        pass "niri validate preset/$preset_name"
      else
        fail "niri validate preset/$preset_name"
      fi
    fi
  done

  if [[ "$PRESET_COUNT" -eq 0 ]]; then
    fail "No presets found in $REPO_ROOT/presets/"
  fi

  # Non-destructive smoke check of install.sh --dry-run
  if "$REPO_ROOT/scripts/install.sh" --dry-run --with-niri --with-gtk >/dev/null; then
    pass "scripts/install.sh --dry-run smoke check"
  else
    fail "scripts/install.sh --dry-run smoke check"
  fi
else
  fail "engine/src/cli.ts not found"
fi

# -----------------------------------------------------------------------------
# 4. Noctalia v5 Luau Plugin Lint
# -----------------------------------------------------------------------------
section "4/6 Noctalia v5 Luau plugin lint"

if [[ -f "$REPO_ROOT/chromeos-shell/plugin.toml" ]]; then
  if noctalia plugins lint "$REPO_ROOT/chromeos-shell"; then
    pass "noctalia plugins lint chromeos-shell"
  else
    fail "noctalia plugins lint chromeos-shell"
  fi
else
  fail "chromeos-shell/plugin.toml not found"
fi

# -----------------------------------------------------------------------------
# 5. Native Rust GPUI Studio (studio/)
# -----------------------------------------------------------------------------
section "5/5 Native Rust GPUI Studio (studio/)"

if [[ -f "$REPO_ROOT/studio/Cargo.toml" ]]; then
  if command -v cargo >/dev/null 2>&1; then
    if cargo test --manifest-path "$REPO_ROOT/studio/Cargo.toml"; then
      pass "studio cargo test"
    else
      fail "studio cargo test"
    fi
    if cargo check --manifest-path "$REPO_ROOT/studio/Cargo.toml"; then
      pass "studio cargo check"
    else
      fail "studio cargo check"
    fi
  else
    pass "studio/Cargo.toml present (cargo not installed; skipped Rust checks)"
  fi
else
  pass "studio/Cargo.toml not present (skipped)"
fi

# -----------------------------------------------------------------------------
# Summary
# -----------------------------------------------------------------------------
section "Verification Summary"
printf 'Passed: %d | Failed: %d\n' "$PASS_COUNT" "$FAIL_COUNT"
if [[ "$FAIL_COUNT" -gt 0 ]]; then
  exit 1
fi
printf 'All checks passed cleanly inside /tmp sandbox (zero ~/.config mutation).\n'
