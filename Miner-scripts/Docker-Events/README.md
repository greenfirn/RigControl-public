[Get started](../../README.md#get-started)

# Docker Events

> ⚠️ **Use extreme caution with any custom scripts — you're risking your host or account being banned.** Test thoroughly before relying on this... not a good option for VastAI (CPU only) ... keep in mind power limit while idle mining will be what is shown in marketplace, so use locked core to limit power, Clore uses oc profiles that can't be over writen so not best if switching between mining very different coins

---

# Important

keryx-miner notes ( escrow files, updating ): [keryx.md](../keryx/keryx.md)

[update_miner_versions.sh](../update_miner_versions.sh) miner-name miner-name -- no options for all -- do not spam run this script uses github api, you will get rate limited

## Setup

-- [no-container-docker_events_monitor--LATEST-log.sh](no-container-docker_events_monitor--LATEST-log.sh) -- with screen session --

-- [no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh](no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh) --

- most recent updated, others may not work as is
- naming/layout may have changed for clore, nosana, etc

1. [write-script-files-LATEST.sh](../write-script-files-LATEST.sh) (see [lib](../lib/) to explore original seperate files)
2. [write-api.conf](../write-api.conf) -- miner api settings
3. [write-miner_conf.sh](../write-miner_conf.sh) -- miner versions
4. miner start/stop scripts:
   - [keryx-miner.service.sh](../keryx/keryx-miner.service.sh)
   - using flightsheets:
   - [no-docker_launcher.sh](../no-docker_launcher.sh) -- same miner conf,api,etc for systems without docker
   - [no-docker service files](../no-docker-service-files/) -- gpu, cpu, aux services for the no docker launchers ( they only write the script )
   - [no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh](no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh) -- no screen, logs in service
   - [no-container-docker_events_monitor--LATEST-log.sh](no-container-docker_events_monitor--LATEST-log.sh) -- with miner screen session
   - clore, etc
   - [manual install scripts](<manual install/>) ( cpu / gpu, docker / podman ) only write the script ( `docker_events_cpu.sh` / `docker_events_gpu.sh` ), their services are in [manual install/service-files](<manual install/service-files/>)
   - service files, run after the monitor script ( the monitor scripts only write the script ):
   - [docker_events_gpu-service.sh](service-files/docker_events_gpu-service.sh)
   - [docker_events_cpu-service.sh](service-files/docker_events_cpu-service.sh)
   - [docker_events_aux-service.sh](service-files/docker_events_aux-service.sh)
5. [rig-confs](../rig-confs/) -- "flightsheets"
6. [py-nvtool-install-usage.txt](../../py-nvtool/py-nvtool-install-usage.txt) -- 'overclocks' Reset / Apply
7. [update_miner_versions.sh](../update_miner_versions.sh) -- see warning in # Important above

** show last 20 lines of service log... journalctl -u docker_events_gpu.service -n 20 --no-pager **

[no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh](no-container-docker_events_monitor--no-screen-log-aux-FIXED.sh) or [no-container-docker_events_monitor--LATEST-log.sh](no-container-docker_events_monitor--LATEST-log.sh) for octaspace

[manual_start_gpu.sh](../manual_start_gpu.sh), [manual_stop_gpu.sh](../manual_stop_gpu.sh) (in Miner-scripts/) another option for octaspace start/stop idle miner (sudo manual_...)

[no-container-docker_events_monitor--no-screen-clore.sh](platform-specific/no-container-docker_events_monitor--no-screen-clore.sh), [no-container-docker_events_monitor-clore.sh](platform-specific/no-container-docker_events_monitor-clore.sh) ... run idle job parallel with clore idle job (empty script ubuntu image etc)

[podman_events_monitor--no-screen.sh](platform-specific/podman_events_monitor--no-screen.sh), [podman_events_monitor.sh](platform-specific/podman_events_monitor.sh) ... Nosana podman containers
