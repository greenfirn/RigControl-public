# docker_events_cpu.service - runs /usr/local/bin/docker_events_cpu.sh ( written by docker_events_cpu-podman-manual-install.sh ) for Podman
sudo tee /etc/systemd/system/docker_events_cpu.service > /dev/null <<'EOF'
[Unit]
Description=Docker Events CPU Miner Monitor (Podman)
After=docker.service rigcontrol-agent.service
Requires=docker.service
[Service]
Type=simple
User=root
Environment="IDLE_CONFIRM_LOOPS=7"
ExecStartPre=/bin/chmod +x /usr/local/bin/docker_events_cpu.sh
ExecStart=/usr/local/bin/docker_events_cpu.sh
Restart=always
RestartSec=10
KillSignal=SIGTERM

KillMode=mixed
TimeoutStopSec=60
Environment=PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
StandardOutput=journal
StandardError=journal
SendSIGKILL=no
[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
# then, as needed:
# sudo systemctl enable docker_events_cpu.service
# sudo systemctl start docker_events_cpu.service
# sudo systemctl stop docker_events_cpu.service
# sudo systemctl status docker_events_cpu.service
# sudo journalctl -u docker_events_cpu.service -f
# sudo systemctl disable docker_events_cpu.service
