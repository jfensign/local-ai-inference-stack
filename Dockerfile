# Build the llama-swap image with the Basalt engine (github.com/jesdga95/basalt).
#
# PREREQ: run scripts/download-basalt.sh first — it extracts the Basalt runtime
# into ./basalt/ (bin/basalt, serve/, data/, tools/). The COPY below fails with
# a clear "not found" error if that step was skipped.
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

# basalt serve is a Python server (serve/server.py); the C++ binary
# dispatches to it and needs the pinned deps from the release tarball.
RUN pip3 install --no-cache-dir --break-system-packages --ignore-installed -r /opt/basalt/requirements.txt
