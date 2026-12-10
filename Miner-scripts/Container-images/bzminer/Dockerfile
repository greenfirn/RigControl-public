# bzminer RUNTIME image - what users pull and run. Not the build image.
#
# docker/Dockerfile (the sibling) is the BUILD toolchain: old glibc, new clang,
# vcpkg. This one carries no compiler at all. It carries the already-built
# release binary and the GPU userspace that binary dlopens at runtime, so that a
# rig needs Docker and a kernel driver and nothing else.
#
# ---- what a GPU actually needs inside a container ------------------------------
# The three vendors are NOT symmetric, and the asymmetry is the whole design:
#
#   NVIDIA  ships NOTHING here. libcuda.so.1 and libnvidia-ml.so.1 are versioned
#           against the HOST kernel module, so they cannot be baked in - a pinned
#           copy would break on every host driver update. The NVIDIA Container
#           Toolkit injects the host's own libraries at `docker run --gpus all`
#           time. The ENVs at the bottom are how this image asks for that.
#
#   AMD     ships the WHOLE OpenCL userspace (ROCm). The host provides only the
#           amdgpu kernel driver via /dev/kfd + /dev/dri; there is no injection
#           mechanism, so if libamdocl64.so is not in the image the card is
#           invisible. This is the ~150 MB of download below and the reason this
#           image is not 200 MB.
#
#   Intel   same as AMD - the NEO compute runtime is userspace and must be here -
#           but it is a few MB, and it brings libze_loader.so.1, which is what
#           bzgpu dlopens for Intel telemetry.
#
# ---- why the vendor stacks are in the image and the binary still finds them ----
# bzcuda/src/cuda_loader.cpp and bzopencl/src/opencl_loader.cpp do not dlopen a
# bare soname. They walk a list of ABSOLUTE paths and refuse any candidate that
# is not a root-owned, non-group-writable regular file - a deliberate defence
# against a same-user shim collecting the decrypted kernels. Both lists start
# with /usr/lib/x86_64-linux-gnu/, which is where the container toolkit injects
# libcuda.so.1 and where ocl-icd-libopencl1 installs libOpenCL.so.1, and apt
# installs as root. So the security check and the container agree by default -
# but it does mean a hand-mounted driver into a non-root-owned path is IGNORED,
# silently and on purpose. Mount over /usr/lib/x86_64-linux-gnu or not at all.
#
# ---- base ---------------------------------------------------------------------
# 24.04, and unrelated to the build image's 20.04. The build image is old on
# purpose (a binary's minimum glibc is whatever it was built against, and this
# one must start on HiveOS). A RUNTIME base has the opposite constraint: glibc is
# backward compatible, so a binary with a 2.31 floor runs on noble's 2.39 fine,
# while noble is what has current Intel NEO in universe and current ROCm from
# repo.radeon.com. Verified: the shipped v100.23 binary runs on a bare ubuntu:24.04
# with zero packages installed - libc++ is statically linked in (see
# scripts/release/release-unix.sh), so nothing below is needed to START bzminer.
# Everything below is there to let it SEE hardware.
FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive

# ca-certificates: bzsdk/src/net.cpp falls back to SSL_CTX_set_default_verify_paths
#   on Linux, so an empty /etc/ssl/certs means `--ssl-verify` on a pool and any
#   HTTPS the updater does fail with a confusing verification error rather than a
#   missing-file one.
# ocl-icd-libopencl1: the Khronos ICD LOADER. Every vendor below installs only a
#   vendor library plus an /etc/OpenCL/vendors/*.icd pointing at it; something has
#   to enumerate those, and the NVIDIA toolkit does not inject a loader.
# clinfo: 200 kB, and it is the first thing to ask for when a user reports "my GPU
#   is not detected". `docker run --rm --gpus all bzminer/bzminer clinfo` answers
#   whether the problem is the container or bzminer, without a second image.
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates ocl-icd-libopencl1 clinfo curl gnupg \
    && rm -rf /var/lib/apt/lists/*

# ---- AMD: ROCm OpenCL runtime -------------------------------------------------
# rocm-opencl-runtime, not the rocm-opencl metapackage and emphatically not the
# full ROCm SDK: bzminer loads PRE-COMPILED AMD code objects through
# clCreateProgramWithBinary (see docs/amd-opencl-migration-20260915.md - 42 native
# C29 images, 7 Pearl WMMA images), so nothing here ever compiles a kernel and the
# ~10 GB of HIP/compiler packages would be dead weight in every user's pull.
#
# Pin the version. The code objects are validated against a driver ABI (that doc
# records AMD OpenCL driver 3581.0), and letting apt drift to whatever is newest
# turns "the image built yesterday works" into a support question nobody can
# reproduce. Bump deliberately, and re-run the AMD coverage tests when you do.
ARG ROCM_VERSION=6.4.4
RUN curl -fsSL https://repo.radeon.com/rocm/rocm.gpg.key \
        | gpg --dearmor -o /usr/share/keyrings/rocm.gpg \
    && echo "deb [arch=amd64 signed-by=/usr/share/keyrings/rocm.gpg] https://repo.radeon.com/rocm/apt/${ROCM_VERSION} noble main" \
        > /etc/apt/sources.list.d/rocm.list \
    && apt-get update && apt-get install -y --no-install-recommends \
        rocm-opencl-runtime \
    && rm -rf /var/lib/apt/lists/*

# ---- Intel: NEO compute runtime + Level Zero ----------------------------------
# intel-opencl-icd is the OpenCL side; libze1 + libze-intel-gpu1 are Level Zero,
# which bzgpu/src/nvml.cpp's Intel sibling dlopens as "libze_loader.so.1" for
# clocks and temperatures. Without the loader the GPU still mines and simply
# reports no telemetry, which reads to a user as a broken monitor.
RUN apt-get update && apt-get install -y --no-install-recommends \
        intel-opencl-icd libze1 libze-intel-gpu1 \
    && rm -rf /var/lib/apt/lists/*

# ---- the miner ----------------------------------------------------------------
# Last, and in its own layer. The release tarball is downloaded and extracted with
# --strip-components=1 at BUILD time ( BZMINER_VERSION, the version inside the
# image ) and entrypoint.sh checks GitHub for a newer release on every START and
# updates in place, so the image keeps running the latest bzminer without a
# rebuild. The binary is the released one, not a rebuild.
ARG BZMINER_VERSION=v100.94
RUN set -e \
    && mkdir -p /opt/bzminer/docs /tmp/bz \
    && curl -fsSL "https://github.com/bzminer/bzminer/releases/download/${BZMINER_VERSION}/bzminer_${BZMINER_VERSION}_linux.tar.gz" \
        | tar -xz --strip-components=1 -C /tmp/bz \
    && test -f /tmp/bz/bzminer \
    && test -f /tmp/bz/THIRD_PARTY_NOTICES.txt \
    && install -m 0755 /tmp/bz/bzminer /opt/bzminer/bzminer \
    && for d in config.txt env-vars.txt README.txt BC250.md CMP100.md CMP90.md THIRD_PARTY_NOTICES.txt; do \
         if [ -f "/tmp/bz/$d" ]; then cp "/tmp/bz/$d" "/opt/bzminer/docs/$d"; fi; \
       done \
    && echo "${BZMINER_VERSION}" > /opt/bzminer/.installed_version \
    && rm -rf /tmp/bz
COPY DOCKER.md /opt/bzminer/docs/DOCKER.md
COPY entrypoint.sh /usr/local/bin/bzminer-entrypoint

# sed away CRLF: the repository is developed on Windows and a shell script with
# \r on the shebang line fails as "no such file or directory" naming a file that
# is plainly there. The build image does the same to the same end.
RUN sed -i 's/\r$//' /usr/local/bin/bzminer-entrypoint \
    && chmod +x /usr/local/bin/bzminer-entrypoint /opt/bzminer/bzminer \
    && ln -s /opt/bzminer/bzminer /usr/local/bin/bzminer

# /data is the working directory, so `config.txt` - which bzcore resolves relative
# to the CWD - and bzminer.worker.log land in the user's mount and survive the
# container. Never put the miner's CWD on the image's writable layer: a `docker rm`
# would take the log of the crash you are investigating with it.
WORKDIR /data
VOLUME ["/data"]

# The web dashboard. Publishing it is the user's call (`-p 127.0.0.1:4014:4014`),
# and note it also needs `--set http_address=0.0.0.0`: the default 127.0.0.1 binds
# the container's own loopback, which no port publish can reach.
EXPOSE 4014

# What `--gpus all` grants. "compute" is CUDA + the NVIDIA OpenCL ICD; "utility"
# is NVML, without which every NVIDIA card mines with no temperature, no fan and
# no power reading. Both are needed; neither is the toolkit's default.
ENV NVIDIA_VISIBLE_DEVICES=all \
    NVIDIA_DRIVER_CAPABILITIES=compute,utility

LABEL org.opencontainers.image.title="bzminer" \
      org.opencontainers.image.description="bzminer with the NVIDIA, AMD (ROCm OpenCL) and Intel (NEO) GPU runtimes it needs" \
      org.opencontainers.image.url="https://www.bzminer.com" \
      org.opencontainers.image.documentation="https://www.bzminer.com/guides/" \
      org.opencontainers.image.licenses="LicenseRef-bzminer-EULA"

ENTRYPOINT ["/usr/local/bin/bzminer-entrypoint"]
