#!/usr/bin/env bash
#
# Installer for yay-ai-review.
#   - installs the reviewer script to ~/.local/bin
#   - installs the Lua hook module to ~/.config/yay
#   - seeds ~/.config/yay-ai-review/config from config.example (if absent)
#   - offers to add `require("yay-ai-review")` to ~/.config/yay/init.lua

set -euo pipefail

src_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

bin_dir="$HOME/.local/bin"
yay_cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/yay"
review_cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/yay-ai-review"

info() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$*" >&2; }

# 1. reviewer script
install -Dm755 "$src_dir/yay-ai-review" "$bin_dir/yay-ai-review"
info "Installed reviewer to $bin_dir/yay-ai-review"

# 2. Lua hook module
install -Dm644 "$src_dir/yay-ai-review.lua" "$yay_cfg_dir/yay-ai-review.lua"
info "Installed Lua hook to $yay_cfg_dir/yay-ai-review.lua"

# 3. config file (never clobber an existing one)
cfg="$review_cfg_dir/config"
if [[ -f "$cfg" ]]; then
    info "Kept existing config at $cfg"
else
    install -Dm644 "$src_dir/config.example" "$cfg"
    info "Created config at $cfg (edit to choose backend/model/block policy)"
fi

# 4. wire up init.lua
init_lua="$yay_cfg_dir/init.lua"
require_line='require("yay-ai-review")'
# yay's Lua does not search the config dir, so make the require() resolve by
# prepending init.lua's own directory to package.path first.
path_line='package.path = (debug.getinfo(1, "S").source:match("^@?(.*/)") or "") .. "?.lua;" .. package.path'
if [[ -f "$init_lua" ]] && grep -qF "$require_line" "$init_lua"; then
    info "init.lua already requires yay-ai-review"
else
    printf 'Add `%s` to %s now? [y/N] ' "$require_line" "$init_lua"
    read -r reply
    if [[ "$reply" =~ ^[Yy]$ ]]; then
        mkdir -p "$yay_cfg_dir"
        # Append only — never rewrite the user's existing config.
        printf '\n-- enable AI PKGBUILD review (yay-ai-review)\n%s\n%s\n' "$path_line" "$require_line" >> "$init_lua"
        info "Appended require() to $init_lua"
    else
        warn "Skipped. Add these lines to $init_lua yourself to enable the hook:"
        warn "    $path_line"
        warn "    $require_line"
    fi
fi

# 5. sanity checks
if ! command -v claude >/dev/null 2>&1 && ! command -v codex >/dev/null 2>&1; then
    warn "Neither 'claude' nor 'codex' found on PATH — install one and set BACKEND in $cfg"
fi
case ":$PATH:" in
    *":$bin_dir:"*) ;;
    *) warn "$bin_dir is not on your PATH — add it so yay can find yay-ai-review" ;;
esac

info "Done."
