AGENT_VENV="${AGENT_VENV:-/usr/local/lib/rigcontrol-agent/.venv}"
sudo tee /etc/systemd/system/rigcontrol_watchdog.service > /dev/null <<EOF
[Unit]
Description=RigControl Mining & Log Watchdog
After=miner-control_gpu.service miner-control_cpu.service rigcontrol-agent.service
Wants=rigcontrol-agent.service
[Service]
Type=simple
User=root
ExecStart=$AGENT_VENV/bin/python3 /usr/local/bin/rigcontrol_watchdog.py \\
    --conf /etc/rigcontrol/rigcontrol-watchdog.conf
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal
[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
echo "rigcontrol_watchdog.service installed but not started - configure real thresholds from the dashboard's Watchdog Config module, then start it from the WD button (or: sudo systemctl enable --now rigcontrol_watchdog.service). After an update of the watchdog program, restart it: sudo systemctl restart rigcontrol_watchdog.service"
