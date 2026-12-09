# miner-control_aux.service - runs /usr/local/bin/miner-control.sh (written by the monitor script) for AUX
sudo tee /etc/systemd/system/miner-control_aux.service > /dev/null <<'EOF'
[Unit]
Description=Miner Control AUX Miner Monitor
After=network.target docker.service podman.socket rigcontrol-agent.service
Wants=docker.service
[Service]
Type=simple
User=root
Environment="OC_FILE=/etc/rigcontrol/rig-aux.json"
Environment="MINER_CONTROL_CONF=/etc/rigcontrol/miner-control.conf"
ExecStartPre=/bin/chmod +x /usr/local/bin/miner-control.sh
ExecStart=/usr/local/bin/miner-control.sh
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
