#!/bin/bash
# Reset NVIDIA GPUs after a miner or job stops. Fans are left alone.
#
# Power limits: one value for every GPU, or one per GPU number.
# The last value carries on to the remaining GPUs.
#   watts = that limit    0 = stock limit    - = leave the limit alone
#   gpu_reset_poststop.sh
#   gpu_reset_poststop.sh 150
#   gpu_reset_poststop.sh 150,0,100,-,320

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Give the driver up to 10 seconds to answer.
for _ in {1..10}; do
    nvidia-smi >/dev/null 2>&1 && break
    sleep 1
done

if [ $# -gt 0 ]; then
    rigtune reset --power "$@"
else
    rigtune reset
fi
code=$?
echo "[GPU-RESET] finished, exit code $code"
exit $code
