# docker_events_cpu.service - runs /usr/local/bin/docker_events_universal.sh (written by the monitor script) for CPU
sudo tee /etc/systemd/system/docker_events_cpu.service > /dev/null <<'EOF'
[Unit]
Description=Docker Events CPU Miner Monitor
After=docker.service rigcontrol-agent.service
Requires=docker.service
[Service]
Type=simple
User=root
Environment="OC_FILE=/etc/rigcontrol/rig-cpu.json"
Environment="IDLE_CONFIRM_LOOPS=7"
ExecStartPre=-/bin/bash -c 'systemctl is-enabled --quiet rigcontrol-agent.service && timeout 30 bash -c "until [ -f /run/rigcontrol-agent.connected ]; do sleep 1; done"'
ExecStartPre=/bin/chmod +x /usr/local/bin/docker_events_universal.sh
ExecStart=/usr/local/bin/docker_events_universal.sh
Restart=always
RestartSec=10
KillSignal=SIGTERM

KillMode=mixed
TimeoutStopSec=60
StandardOutput=journal
StandardError=journal
SendSIGKILL=no
[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
