#!/usr/bin/env bash

# Exit cleanly on non-NVIDIA machines
if ! command -v nvidia-smi >/dev/null 2>&1; then
  echo '{"text": "", "class": "inactive"}'
  exit 0
fi

# Auto-detect NVIDIA GPU PCI device (vendor 0x10de, VGA or 3D controller)
NVIDIA_PCI=""
for dev in /sys/bus/pci/devices/*; do
  [[ -r $dev/vendor && -r $dev/class ]] || continue
  if [[ $(cat "$dev/vendor") == "0x10de" ]]; then
    case $(cat "$dev/class") in
    0x0300* | 0x0302*)
      NVIDIA_PCI="$dev"
      break
      ;;
    esac
  fi
done

if [[ -z $NVIDIA_PCI ]]; then
  echo '{"text": "", "class": "inactive"}'
  exit 0
fi

ON_AC=0
POWER_SRC="Battery"
for ps in /sys/class/power_supply/*; do
  [[ -r $ps/online && -r $ps/type ]] || continue
  type=$(cat "$ps/type")
  [[ $type == "Mains" || $type == "USB" ]] || continue
  if [[ $(cat "$ps/online") == "1" ]]; then
    ON_AC=1
    POWER_SRC="AC"
    break
  fi
done

PROFILE=$(vb-core-power --get 2>/dev/null || busctl get-property net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile 2>/dev/null | awk -F'"' '{print $2}')
PROFILE=${PROFILE:-balanced}

# On AC power and not in power-saver: use nvidia-smi pmon (keeps GPU awake)
if [[ $ON_AC -eq 1 && $PROFILE != "power-saver" ]]; then
  APPS=$(nvidia-smi pmon -c 1 2>/dev/null | awk 'NR>2 && $2 != "-" {print $2}')
  if [[ -n $APPS ]]; then
    echo "{\"text\": \"●\", \"tooltip\": \"NVIDIA GPU: In Use ($POWER_SRC / $PROFILE)\"}"
  else
    echo '{"text": "", "class": "inactive"}'
  fi
# On battery (or power-saver profile): read sysfs only (lets GPU stay suspended)
else
  STATUS=$(cat "$NVIDIA_PCI/power/runtime_status" 2>/dev/null)
  if [[ $STATUS == "active" ]]; then
    echo "{\"text\": \"●\", \"tooltip\": \"NVIDIA GPU: Active ($POWER_SRC / $PROFILE)\"}"
  else
    echo '{"text": "", "class": "inactive"}'
  fi
fi
