#!/bin/bash

if ! vb-hw-gpu nvidia; then
  exit 0
fi

gpu_arch=""
packages=("nvidia-settings")

# Check for newer Turing+ architectures using the GSR capabilities flag
if vb-hw-gpu -g nvidia; then
  packages+=(nvidia-open-dkms nvidia-utils nvidia-prime lib32-nvidia-utils libva-nvidia-driver)
  gpu_arch="turing_plus"
else
  packages+=(nvidia-580xx-dkms nvidia-580xx-utils lib32-nvidia-580xx-utils)
  gpu_arch="maxwell_pascal_volta"
fi

if [[ -z "$gpu_arch" ]]; then
  helpers::log::warn "No compatible driver for your NVIDIA GPU"
  helpers::log::warn "See: ${CYAN}https://wiki.archlinux.org/title/NVIDIA${RESET}"
  exit 0
fi

# On CachyOS, chwd already manages NVIDIA drivers, modprobe, and mkinitcpio
if [[ -r /etc/os-release ]] && grep -q '^ID=cachyos$' /etc/os-release &&
  { [[ -f /etc/mkinitcpio.conf.d/10-chwd.conf ]] || command -v chwd >/dev/null 2>&1; }; then
  printf '%s' "$gpu_arch" >/tmp/nvidia-arch
  helpers::log::info "CachyOS detected (chwd manages NVIDIA) — skipping driver install for ${CYAN}${gpu_arch}${RESET}"
  exit 0
fi

# Match the installed kernel variant so dkms gets headers for the exact kernel that is running.
kernel_pkg="$(pacman -Qoq "/usr/lib/modules/$(uname -r)/vmlinuz" 2>/dev/null | head -1)"

if [[ -z "$kernel_pkg" ]]; then
  helpers::log::error "Could not determine installed kernel package, aborting NVIDIA setup" >&2
  exit 1
fi

kernel_headers="${kernel_pkg}-headers"

helpers::install_pkg "$kernel_headers" "${packages[@]}"

helpers::write_file /etc/modprobe.d/nvidia.conf <<EOF
options nvidia_drm modeset=1
EOF

helpers::write_file /etc/mkinitcpio.conf.d/nvidia.conf <<EOF
MODULES+=(nvidia nvidia_modeset nvidia_uvm nvidia_drm)
EOF

helpers::log::info "Regenerating mkinitcpio"
sudo mkinitcpio -P &>/dev/null

printf '%s' "$gpu_arch" >/tmp/nvidia-arch
helpers::log::info "NVIDIA driver installed for ${CYAN}${gpu_arch}${RESET}"
