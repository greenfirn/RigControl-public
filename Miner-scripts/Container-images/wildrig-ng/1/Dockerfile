ARG CUDA_IMAGE=nvidia/cuda:12.8.1-runtime-ubuntu22.04
FROM ${CUDA_IMAGE}
ARG WILDRIG_NG_VERSION=1.0.10
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /opt/wildrig-ng \
 && curl -fsSL "https://github.com/andru-kun/wildrig-ng/releases/download/${WILDRIG_NG_VERSION}/wildrig-ng-linux-${WILDRIG_NG_VERSION}.tar.gz" \
  | tar -xz --strip-components=1 -C /opt/wildrig-ng \
 && test -x /opt/wildrig-ng/wildrig-ng \
 && echo "${WILDRIG_NG_VERSION}" > /opt/wildrig-ng/.installed_version \
 && ln -s /opt/wildrig-ng/wildrig-ng /usr/local/bin/wildrig-ng
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
ENV NVIDIA_VISIBLE_DEVICES=all NVIDIA_DRIVER_CAPABILITIES=compute,utility
ENV POOL= WALLET= WORKER= ALGO=
ENTRYPOINT ["/entrypoint.sh"]
