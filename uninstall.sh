#!/usr/bin/env bash
#
# Uninstaller for yay-ai-review.
#   - removes the reviewer script from ~/.local/bin
#   - removes the Lua hook module from ~/.config/yay
#   - removes the `require("yay-ai-review")` line from ~/.config/yay/init.lua
#   - offers to remove the config dir ~/.config/yay-ai-review (kept by default)

set -euo pipefail

bin_dir="$HOME/.local/bin"
yay_cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/yay"
review_cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/yay-ai-review"

info() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$*" >&2; }

# 1. reviewer script
reviewer="$bin_dir/yay-ai-review"
if [[ -f "$reviewer" ]]; then
    rm -f "$reviewer"
    info "Removed reviewer from $reviewer"
else
    info "No reviewer at $reviewer"
fi

# 2. Lua hook module
hook="$yay_cfg_dir/yay-ai-review.lua"
if [[ -f "$hook" ]]; then
    rm -f "$hook"
    info "Removed Lua hook from $hook"
else
    info "No Lua hook at $hook"
fi

# 3. unwire init.lua
init_lua="$yay_cfg_dir/init.lua"
require_line='require("yay-ai-review")'
path_line='package.path = (debug.getinfo(1, "S").source:match("^@?(.*/)") or "") .. "?.lua;" .. package.path'
if [[ -f "$init_lua" ]] && grep -qF "$require_line" "$init_lua"; then
    # Drop the require() line, the package.path line, and the comment above them.
    tmp="$(mktemp)"
    grep -vF -e "$require_line" \
            -e "$path_line" \
            -e '-- enable AI PKGBUILD review (yay-ai-review)' "$init_lua" > "$tmp"
    cat "$tmp" > "$init_lua"
    rm -f "$tmp"
    info "Removed require() from $init_lua"
else
    info "init.lua has no yay-ai-review require to remove"
fi

# 4. config (kept by default — it may hold the user's chosen backend/policy)
if [[ -d "$review_cfg_dir" ]]; then
    printf 'Also remove your config dir %s? [y/N] ' "$review_cfg_dir"
    read -r reply
    if [[ "$reply" =~ ^[Yy]$ ]]; then
        rm -rf "$review_cfg_dir"
        info "Removed $review_cfg_dir"
    else
        info "Kept config at $review_cfg_dir"
    fi
fi

info "Done."
