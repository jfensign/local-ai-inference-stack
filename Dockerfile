# Build the llama-swap image with the Basalt engine (github.com/jesdga95/basalt).
#
# PREREQ: run scripts/download-basalt.sh --runtime-only first — it re-resolves
# the latest Basalt release and extracts the runtime into ./basalt/ (bin/basalt,
# serve/, data/, tools/). The COPY below fails with a clear "not found" error
# if that step was skipped. scripts/build-image.sh runs both steps for you and
# prints the Basalt version baked into the image; prefer it over a bare
# `docker compose build llama-swap` so the engine is never stale.
FROM ghcr.io/mostlygeek/llama-swap:unified-cuda

# Basalt's binary links against the CUDA 13 runtime (libcudart.so.13,
# libcublas.so.13). The unified-cuda base only ships CUDA 12.9, and its apt
# sources already include the NVIDIA cuda repo, so install the CUDA 13.5
# runtime packages side by side (libcublasLt.so.13 ships inside libcublas).
ARG CUDA_MAJOR=13-5
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && \
    apt-get install -y --no-install-recommends cuda-cudart-${CUDA_MAJOR} libcublas-${CUDA_MAJOR} && \
    rm -rf /var/lib/apt/lists/*

COPY basalt /opt/basalt
ENV LD_LIBRARY_PATH=/usr/local/cuda-13.5/targets/x86_64-linux/lib
ENV PATH=/opt/basalt/bin:${PATH}

# Basalt >= 0.9 changed the server's Python packaging: no more
# requirements.txt — serve/ is a uv project (pyproject.toml + uv.lock, and
# [tool.uv] package=false so it is never pip-installed itself). `basalt serve`
# runs the interpreter in a .venv at the tree top when one exists, so create
# it here from the lockfile (test group is not installed by default).
RUN pip3 install --no-cache-dir --break-system-packages uv \
    && cd /opt/basalt \
    && uv sync --frozen
