#!/usr/bin/env bash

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
        echo "{\"text\": \"●\", \"tooltip\": \"NVIDIA RTX 4050: In Use ($POWER_SRC / $PROFILE)\"}"
    else
        echo '{"text": ""}'
    fi
# On battery (or power-saver profile): read sysfs only (lets GPU stay suspended)
else
    STATUS=$(cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status 2>/dev/null)
    if [[ $STATUS == "active" ]]; then
        echo "{\"text\": \"●\", \"tooltip\": \"NVIDIA RTX 4050: Active ($POWER_SRC / $PROFILE)\"}"
    else
        echo '{"text": ""}'
    fi
fi
