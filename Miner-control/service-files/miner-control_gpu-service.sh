# miner-control_gpu.service - runs /usr/local/bin/miner-control.sh (written by the monitor script) for GPU
sudo tee /etc/systemd/system/miner-control_gpu.service > /dev/null <<'EOF'
[Unit]
Description=Miner Control GPU Miner Monitor
After=network.target docker.service podman.socket rigcontrol-agent.service
Wants=docker.service
[Service]
Type=simple
User=root
Environment="OC_FILE=/etc/rigcontrol/rig-gpu.json"
Environment="MINER_CONTROL_CONF=/etc/rigcontrol/miner-control.conf"
Environment="POWER_LIMIT="
ExecStopPost=/usr/local/bin/gpu_reset_poststop.sh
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
