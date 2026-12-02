# options: --curve "temp:percent,temp:percent,..."  sets the fan curve, for example
#   curl -fsSL URL | sudo bash -s -- --curve "30:30,40:45,50:65,55:90,65:100"
CURVE=""
while [ $# -gt 0 ]; do
    case "$1" in
        --curve) CURVE="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
        --curve=*) CURVE="${1#*=}"; shift ;;
        -h|--help) echo "usage: sudo bash $0 [--curve \"30:30,40:45,50:65,55:90,65:100\"]"; exit 0 ;;
        *) echo "unknown option: $1 (usage: --curve \"temp:percent,temp:percent,...\")" >&2; exit 1 ;;
    esac
done
if [ -n "$CURVE" ] && ! [[ "$CURVE" =~ ^[0-9]+:[0-9]+(,[0-9]+:[0-9]+)+$ ]]; then
    echo "error: --curve must be at least two temp:percent points like 30:30,65:100 (got '$CURVE')" >&2
    exit 1
fi
# --- write fan-curve.service ---
sudo tee /etc/systemd/system/fan-curve.service > /dev/null << 'EOF'
[Unit]
Description=NVIDIA Fan Curve Controller (NVML, no Xorg/Coolbits required)
After=multi-user.target nvidia-persistenced.service
Wants=nvidia-persistenced.service
StartLimitIntervalSec=0
[Service]
Type=notify
NotifyAccess=main
User=root
Environment=PYTHONUNBUFFERED=1
# seconds to wait for startup (READY=1) before systemd kills and restarts the unit
TimeoutStartSec=30
# seconds between required watchdog pings; should stay above --interval + worst-case cooldown
WatchdogSec=15
# send SIGTERM on watchdog timeout so fan_curve.py resets fans to AUTO before exiting
WatchdogSignal=SIGTERM
ExecStartPre=/bin/bash -c 'sleep 3'
# per-rig curve — edit this line for each machine, then:
#   sudo systemctl daemon-reload && sudo systemctl restart fan-curve.service
ExecStart=/usr/bin/python3 /usr/local/bin/fan_curve.py \
    --interval 2 --hysteresis 2 \
    --cooldown-delta 10 --cooldown-seconds 15 \
    --resume-delay 10 --max-backoff 60 --reinit-after 5 --ignore-after 10 \
    --curve "30:30,40:45,50:65,55:90,65:100"
Restart=always
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
# put the chosen curve into the unit (the built-in default stays if there is none)
if [ -n "$CURVE" ]; then
    sudo sed -i "s|--curve \"[^\"]*\"|--curve \"$CURVE\"|" /etc/systemd/system/fan-curve.service
fi
sudo systemctl daemon-reload
sudo systemctl restart fan-curve.service
# should show "Status: Controlling N GPU(s)" once ready
sleep 2
sudo systemctl status fan-curve.service --no-pager -n 5
journalctl -u fan-curve.service -n 20 --no-pager
# follow the log live: journalctl -u fan-curve.service -f
