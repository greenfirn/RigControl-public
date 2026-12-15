[03-cpu_threads.sh](../lib/03-cpu_threads.sh): %CPU_THREADS% in the args is the thread count ( threads - 1 ), %CPU_AFFINITY% is `--cpu-affinity=mask` ( every core but core 1, for 24 and 32 thread CPUs ) for the miners xmrig and rabid-miner-cpu, empty for other miners / CPUs

[04-algo_config.sh](../lib/04-algo_config.sh): bzminer... %WARTHOG_TARGET% in cmd

[02-load_configs.sh](../lib/02-load_configs.sh): Worker name from hostname, upper case worker name x,t,s

```bash
WORKER_NAME="$(cat /etc/hostname)"
WORKER_NAME="${WORKER_NAME//x/X}"
WORKER_NAME="${WORKER_NAME//t/T}"
WORKER_NAME="${WORKER_NAME//s/S}"
```
