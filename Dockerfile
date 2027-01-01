# SPDX-License-Identifier: MIT
# Tundra in a container: a CUDA 12.8 runtime image with one Tundra release archive inside.
#
#   docker build -t tundra packaging/docker
#   docker build -t tundra:flash-next --build-arg TUNDRA_GEOMETRY=flash_next packaging/docker
#
# Folders inside the container (mount them, see docker-compose.yml):
#   /models  model weights, the same layout as models/ in a release folder
#   /config  profiles such as qwen4.json, written by configs/prepare.py
#   /cache   caches and settings that should survive a new container
#
# The image is updated by pulling or building a new one, so the in-place updater and its daily notice are off.

ARG CUDA_IMAGE=nvidia/cuda:12.8.1-runtime-ubuntu22.04

FROM ${CUDA_IMAGE} AS fetch
ARG TUNDRA_VERSION=0.3.1
# q4_lite is the main archive; flash_next is the Flash-Next archive.
ARG TUNDRA_GEOMETRY=q4_lite
ARG TUNDRA_REPO=alesha-pro/Tundra
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /fetch
# Download the archive and the release's SHA-256 list, and refuse an archive that does not match.
RUN set -eu; \
    case "$TUNDRA_GEOMETRY" in \
      q4_lite) name="tundra-${TUNDRA_VERSION}-linux-x86_64-cuda12.8.tar.gz" ;; \
      flash_next) name="tundra-${TUNDRA_VERSION}-flash_next-linux-x86_64-cuda12.8.tar.gz" ;; \
      *) echo "TUNDRA_GEOMETRY must be q4_lite or flash_next" >&2; exit 1 ;; \
    esac; \
    base="https://github.com/${TUNDRA_REPO}/releases/download/v${TUNDRA_VERSION}"; \
    curl -fsSL --retry 3 -o "$name" "$base/$name"; \
    curl -fsSL --retry 3 -o SHA256SUMS "$base/SHA256SUMS"; \
    awk -v n="$name" '{ sub(/\r$/, ""); f = $2; sub(/^\*/, "", f); sub(/^\.\//, "", f); if (f == n) print $1 "  " n }' \
        SHA256SUMS > want.sha256; \
    test "$(wc -l < want.sha256)" -eq 1 || { echo "SHA256SUMS does not name $name exactly once" >&2; exit 1; }; \
    sha256sum -c want.sha256; \
    mkdir /opt/tundra; \
    tar xzf "$name" -C /opt/tundra

FROM ${CUDA_IMAGE}
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends python3 python3-venv ca-certificates libgomp1 \
 && rm -rf /var/lib/apt/lists/*
COPY --from=fetch /opt/tundra /opt/tundra
# The server's Python packages, pinned by the release, in a virtual environment of their own.
RUN python3 -m venv /opt/tundra/.venv \
 && /opt/tundra/.venv/bin/pip install --no-cache-dir -r /opt/tundra/requirements.txt
# A user without root rights. Models and profiles live in the mounted folders: models/ and the profile names
# point there, so configs/prepare.py writes its profile to /config.
RUN useradd --create-home --uid 10001 tundra \
 && mkdir -p /models /config /cache \
 && chown tundra:tundra /models /config /cache \
 && ln -s /models /opt/tundra/models \
 && for name in qwen4 ud flash coder glimmer inkling nano nano-gguf hy40 hy41 dsv41; do \
      ln -s "/config/$name.json" "/opt/tundra/$name.json"; \
    done
ENV PATH=/opt/tundra/.venv/bin:$PATH \
    XDG_CACHE_HOME=/cache \
    XDG_CONFIG_HOME=/cache/config \
    TUNDRA_NO_UPDATE_CHECK=1
USER tundra
WORKDIR /opt/tundra
VOLUME ["/models", "/config", "/cache"]
EXPOSE 8080
ENTRYPOINT ["/opt/tundra/bin/tundra"]
# Listen on every interface inside the container. docker-compose.yml publishes the port on 127.0.0.1 only.
CMD ["serve", "--config", "/config/qwen4.json", "--host", "0.0.0.0", "--port", "8080"]
