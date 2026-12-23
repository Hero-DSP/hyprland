#!/usr/bin/env bash

ROFI_THEME="$HOME/.config/rofi/themes/vibranium.rasi"
HYPR_THEME="$HOME/.config/vibranium/current/theme/hyprland.lua"

if [[ "$THEME" == "catppuccin-macchiato" ]]; then
  # Swap Macchiato purple (c6a0f6) to Macchiato blue (8aadf4) in Hyprland borders/glow/shadow/groupbar
  sed -i 's/c6a0f6/8aadf4/g' "$HYPR_THEME"
  # Point Rofi divider line to @blue
  sed -i 's/border-color: @accent;/border-color: @blue;/' "$ROFI_THEME"
  hyprctl reload >/dev/null 2>&1
else
  # Keep every other theme's Rofi divider on its original @accent
  sed -i 's/border-color: @blue;/border-color: @accent;/' "$ROFI_THEME"
fi
