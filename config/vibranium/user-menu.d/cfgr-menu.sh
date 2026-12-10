#!/bin/bash

_default_apps_name() {
  local desktop="$1"
  [[ -z "$desktop" ]] && { echo "None"; return; }
  local dir file name
  for dir in "$HOME/.local/share/applications" /usr/local/share/applications /usr/share/applications; do
    file="$dir/$desktop"
    if [[ -f "$file" ]]; then
      name=$(grep -m1 '^Name=' "$file" | cut -d= -f2-)
      [[ -n "$name" ]] && { echo "$name"; return; }
    fi
  done
  echo "${desktop%.desktop}"
}

_default_apps_get() {
  local mime="$1"
  if [[ "$mime" == "x-terminal" ]]; then
    local term_desktop
    term_desktop=$(grep -m1 '\.desktop$' "$HOME/.config/xdg-terminals.list" 2>/dev/null)
    _default_apps_name "$term_desktop"
    return
  fi
  _default_apps_name "$(xdg-mime query default "$mime" 2>/dev/null)"
}

_default_apps_set() {
  local desktop="$1"
  shift
  local mimes=("$@")

  if [[ "${mimes[0]}" == "x-terminal" ]]; then
    mkdir -p "$HOME/.config"
    printf '%s\n' "$desktop" > "$HOME/.config/xdg-terminals.list"
    notify-send -a "Default Apps" "Terminal updated" "$(_default_apps_name "$desktop")"
    return
  fi

  xdg-mime default "$desktop" "${mimes[@]}"
  notify-send -a "Default Apps" "Default updated" "$(_default_apps_name "$desktop")"
}

_default_apps_list_candidates() {
  local mime="$1"
  local dir file base
  declare -A seen=()

  for dir in "$HOME/.local/share/applications" /usr/local/share/applications /usr/share/applications; do
    [[ -d "$dir" ]] || continue
    while IFS= read -r -d '' file; do
      base="${file##*/}"
      [[ -n "${seen[$base]}" ]] && continue
      grep -qE '^NoDisplay=true|^Hidden=true' "$file" && continue
      if [[ "$mime" == "x-terminal" ]]; then
        grep -qE '^Categories=.*TerminalEmulator' "$file" || continue
      else
        grep -qE "^MimeType=.*${mime}(;|$)" "$file" || continue
      fi
      seen["$base"]=1
      printf '%s\n' "$base"
    done < <(find "$dir" -maxdepth 1 -name '*.desktop' -print0 2>/dev/null)
  done
}

_default_apps_pick() {
  local title="$1"
  shift
  local mimes=("$@")
  local primary="${mimes[0]}"

  _b_pick() {
    local current desktop label
    current=$(xdg-mime query default "$primary" 2>/dev/null)
    [[ "$primary" == "x-terminal" ]] && current=$(grep -m1 '\.desktop$' "$HOME/.config/xdg-terminals.list" 2>/dev/null)

    while IFS= read -r desktop; do
      [[ -z "$desktop" ]] && continue
      label="$(_default_apps_name "$desktop")"
      [[ "$desktop" == "$current" ]] && label="$label  (active)"
      cfgr::item::action \
        --label "$label" \
        --func "_default_apps_set '$desktop' ${mimes[*]}; _default_apps_menu"
    done < <(_default_apps_list_candidates "$primary")
  }

  cfgr::run "$title" "_b_pick"
}

_default_apps_menu() {
  _b_defaults() {
    cfgr::item::action \
      --label "Browser: $(_default_apps_get 'x-scheme-handler/http')" \
      --func "_default_apps_pick 'Default Browser' x-scheme-handler/http x-scheme-handler/https text/html" \
      --icon vb-pwa

    cfgr::item::action \
      --label "Files: $(_default_apps_get 'inode/directory')" \
      --func "_default_apps_pick 'Default File Manager' inode/directory" \
      --icon vb-package

    cfgr::item::action \
      --label "Terminal: $(_default_apps_get 'x-terminal')" \
      --func "_default_apps_pick 'Default Terminal' x-terminal" \
      --icon vb-console

    cfgr::item::action \
      --label "PDF: $(_default_apps_get 'application/pdf')" \
      --func "_default_apps_pick 'Default PDF Viewer' application/pdf" \
      --icon vb-help

    cfgr::item::action \
      --label "Editor: $(_default_apps_get 'text/plain')" \
      --func "_default_apps_pick 'Default Text Editor' text/plain text/x-shellscript application/json" \
      --icon vb-tools

    cfgr::item::action \
      --label "Video: $(_default_apps_get 'video/mp4')" \
      --func "_default_apps_pick 'Default Video Player' video/mp4 video/x-matroska video/webm" \
      --icon vb-video

    cfgr::item::action \
      --label "Images: $(_default_apps_get 'image/png')" \
      --func "_default_apps_pick 'Default Image Viewer' image/png image/jpeg image/webp" \
      --icon vb-screenshot
  }

  cfgr::run "Default Apps" "_b_defaults"
}

cfgr::item::action \
  --label "Default Apps" \
  --func "_default_apps_menu" \
  --icon vb-pwa

_autostart_apps_toggle() {
  local base="$1"
  local src="$2"
  local autostart_dir="$HOME/.config/autostart"
  local target="$autostart_dir/$base"
  local name

  mkdir -p "$autostart_dir"
  name=$(_default_apps_name "$base")

  if [[ -f "$target" ]] && ! grep -q '^Hidden=true' "$target"; then
    sed -i '/^Hidden=/d' "$target"
    printf 'Hidden=true\n' >> "$target"
    notify-send -a "Autostart" "App disabled" "$name"
  else
    [[ -f "$target" ]] || cp "$src" "$target"
    sed -i '/^Hidden=/d' "$target"
    printf 'Hidden=false\n' >> "$target"
    notify-send -a "Autostart" "App enabled" "$name"
  fi
}

_autostart_service_toggle() {
  local unit="$1"
  if systemctl --user is-enabled "$unit" &>/dev/null; then
    systemctl --user disable --now "$unit" &>/dev/null
    notify-send -a "Autostart" "Service disabled" "$unit"
  else
    systemctl --user enable --now "$unit" &>/dev/null
    notify-send -a "Autostart" "Service enabled" "$unit"
  fi
}

_autostart_apps_candidates() {
  local dir file base
  declare -A seen=()

  for dir in "$HOME/.local/share/applications" /usr/local/share/applications /usr/share/applications; do
    [[ -d "$dir" ]] || continue
    while IFS= read -r -d '' file; do
      base="${file##*/}"
      [[ -n "${seen[$base]:-}" || "$base" == power-*.desktop ]] && continue
      grep -qE '^NoDisplay=true|^Hidden=true' "$file" && continue
      grep -q '^Exec=' "$file" || continue
      if grep -q '^OnlyShowIn=' "$file" && ! grep -qE '^OnlyShowIn=.*Hyprland' "$file"; then
        continue
      fi
      seen["$base"]=1
      printf '%s\t%s\t%s\n' "$(_default_apps_name "$base")" "$base" "$file"
    done < <(find "$dir" -maxdepth 1 -name '*.desktop' -print0 2>/dev/null)
  done | sort -f -k1,1
}

_autostart_apps_add_menu() {
  _b_autostart_add() {
    local name base file
    while IFS=$'\t' read -r name base file; do
      [[ -z "$base" ]] && continue
      cfgr::item::action \
        --label "$name" \
        --func "_autostart_apps_toggle '$base' '$file'; _autostart_apps_menu"
    done < <(_autostart_apps_candidates)
  }

  cfgr::run "Add Autostart App" "_b_autostart_add"
}

_autostart_services_menu() {
  _b_services() {
    local unit_file unit label
    for unit_file in "$HOME/.config/systemd/user"/*.service; do
      [[ -f "$unit_file" ]] || continue
      unit="${unit_file##*/}"
      [[ "$unit" == *@.service ]] && continue
      if systemctl --user is-enabled "$unit" &>/dev/null; then
        label="${unit%.service}  (enabled)"
      else
        label="${unit%.service}  (disabled)"
      fi
      cfgr::item::action \
        --label "$label" \
        --func "_autostart_service_toggle '$unit'; _autostart_services_menu"
    done
  }

  cfgr::run "Startup Services" "_b_services"
}

_autostart_register_cmd() {
  local name="$1"
  local cmd_b64="$2"
  local cmd slug
  cmd=$(printf '%s' "$cmd_b64" | base64 -d)
  slug=$(printf '%s' "$name" | tr '[:upper:] ' '[:lower:]-' | tr -cd 'a-z0-9-')
  mkdir -p "$HOME/.config/autostart"
  cat << EOF_DESKTOP > "$HOME/.config/autostart/${slug}.desktop"
[Desktop Entry]
Type=Application
Name=$name
Exec=$cmd
Hidden=false
NoDisplay=false
EOF_DESKTOP
  notify-send -a "Autostart" "Added to autostart" "$name"
}

_autostart_running_menu() {
  _b_running() {
    local comm b64
    while IFS=$'\t' read -r comm b64; do
      [[ -z "$comm" || -z "$b64" ]] && continue
      cfgr::item::action \
        --label "$comm" \
        --func "_autostart_register_cmd '$comm' '$b64'; _autostart_apps_menu"
    done < <(ps -u "$USER" -o args= | awk '
      {
        cmd = $1
        sub(/^.*\//, "", cmd)
        if (cmd == "" || seen[cmd]++) next
        if (cmd ~ /^(ps|awk|sort|rofi|cfgr)$/) next
        print cmd "\t" $0
      }
    ' | sort -f | while IFS=$'\t' read -r c a; do
      printf '%s\t%s\n' "$c" "$(printf '%s' "$a" | base64 -w0)"
    done)
  }

  cfgr::run "Add Running Process" "_b_running"
}

_autostart_apps_menu() {
  _b_autostart() {
    local autostart_dir="$HOME/.config/autostart"
    local file base name label

    cfgr::item::action \
      --label "+ Add App" \
      --func "_autostart_apps_add_menu" \
      --icon vb-install

    cfgr::item::action \
      --label "+ Add Running Process" \
      --func "_autostart_running_menu" \
      --icon vb-console

    cfgr::item::action \
      --label "User Services" \
      --func "_autostart_services_menu" \
      --icon vb-settings

    mkdir -p "$autostart_dir"
    local dir
    declare -A seen_auto=()
    for dir in "$autostart_dir" /etc/xdg/autostart; do
      [[ -d "$dir" ]] || continue
      while IFS= read -r -d '' file; do
        base="${file##*/}"
        [[ -n "${seen_auto[$base]:-}" ]] && continue
        if grep -q '^OnlyShowIn=' "$file" && ! grep -qE '^OnlyShowIn=.*Hyprland' "$file"; then
          continue
        fi
        seen_auto["$base"]=1
        name=$(awk -F= '/^Name=/{print $2; exit}' "$file")
        [[ -n "$name" ]] || name=$(_default_apps_name "$base")
        if grep -q '^Hidden=true' "$file"; then
          label="$name  (disabled)"
        else
          label="$name  (enabled)"
        fi
        cfgr::item::action \
          --label "$label" \
          --func "_autostart_apps_toggle '$base' '$file'; _autostart_apps_menu"
      done < <(find "$dir" -maxdepth 1 -name '*.desktop' -print0 2>/dev/null | sort -z)
    done
  }

  cfgr::run "Autostart" "_b_autostart"
}

cfgr::item::action \
  --label "Autostart" \
  --func "_autostart_apps_menu" \
  --icon vb-launcher
