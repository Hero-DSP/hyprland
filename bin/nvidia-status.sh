#!/usr/bin/env bash

AC_FILE="/sys/class/power_supply/AC/online"
[ -f "$AC_FILE" ] || AC_FILE="/sys/class/power_supply/ADP1/online"
[ -f "$AC_FILE" ] || AC_FILE=$(ls /sys/class/power_supply/A*/online 2>/dev/null | head -n 1)

ON_AC=$(cat "$AC_FILE" 2>/dev/null || echo "0")
PROFILE=$(vb-core-power --get 2>/dev/null || busctl get-property net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile 2>/dev/null | awk -F'"' '{print $2}')
PROFILE=${PROFILE:-balanced}

# On AC power and not in power-saver: use nvidia-smi pmon (keeps GPU awake)
if [ "$ON_AC" = "1" ] && [ "$PROFILE" != "power-saver" ]; then
    APPS=$(nvidia-smi pmon -c 1 2>/dev/null | awk 'NR>2 && $2 != "-" {print $2}')
    if [ -n "$APPS" ]; then
        echo '{"text": "●", "tooltip": "NVIDIA RTX 4050: In Use (AC / '"$PROFILE"')"}'
    else
        echo '{"text": ""}'
    fi
# On battery (or power-saver profile): read sysfs only (lets GPU stay suspended)
else
    STATUS=$(cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status 2>/dev/null)
    if [ "$STATUS" = "active" ]; then
        echo '{"text": "●", "tooltip": "NVIDIA RTX 4050: Active (Battery / '"$PROFILE"')"}'
    else
        echo '{"text": ""}'
    fi
fi
