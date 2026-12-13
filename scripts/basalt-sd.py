#!/usr/bin/env python3
"""Basalt engine target discovery for Prometheus file_sd.

Polls llama-swap's /running endpoint and rewrites the ready Basalt engines'
proxy ports into a Prometheus file_sd targets JSON. llama-swap assigns a
dynamic ${PORT} per engine and binds it on 0.0.0.0 inside its container, so
from the Prometheus container the engine is reachable at <llama-swap-host>:<port>.

Env:
  LLAMA_SWAP_URL     default http://llama-swap:8080
  SD_INTERVAL        seconds between polls, default 15
  SD_TARGETS_PATH    file_sd JSON to write, default ./basalt-targets.json
  ENGINE_MARKER      substring identifying Basalt engines in cmd,
                     default /opt/basalt/bin/basalt
"""
import contextlib
import json
import os
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

LLAMA_SWAP_URL = os.environ.get("LLAMA_SWAP_URL", "http://llama-swap:8080")
SD_INTERVAL = float(os.environ.get("SD_INTERVAL", "15"))
SD_TARGETS_PATH = os.environ.get("SD_TARGETS_PATH", "./basalt-targets.json")
ENGINE_MARKER = os.environ.get("ENGINE_MARKER", "/opt/basalt/bin/basalt")
# Host Prometheus uses to reach a port bound on 0.0.0.0 inside llama-swap.
TARGET_HOST = os.environ.get("TARGET_HOST", "llama-swap")

# Handler-restricted opener: only http/https are reachable; any other scheme
# (file:, custom) raises ValueError inside the opener itself.
_OPENER = urllib.request.build_opener(
    urllib.request.HTTPHandler, urllib.request.HTTPSHandler
)


def fetch_running() -> list[dict] | None:
    """Return the running list, or None when llama-swap is unreachable."""
    url = LLAMA_SWAP_URL.rstrip("/") + "/running"
    if urllib.parse.urlsplit(url).scheme not in ("http", "https"):
        raise ValueError(f"LLAMA_SWAP_URL must be http(s), got {url!r}")
    try:
        with _OPENER.open(url, timeout=10) as resp:
            payload = json.load(resp)
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
        print(f"warn: /running fetch failed: {exc}", file=sys.stderr, flush=True)
        return None
    return payload.get("running", [])


def port_from_proxy(proxy: str) -> str | None:
    # proxy looks like "http://localhost:5802"
    _, _, rest = proxy.partition("://")
    _, _, port = rest.rpartition(":")
    return port or None


def build_targets(running: list[dict]) -> list[dict]:
    targets = []
    for item in running:
        if item.get("state") != "ready":
            continue
        if ENGINE_MARKER not in item.get("cmd", ""):
            continue
        port = port_from_proxy(item.get("proxy", ""))
        if not port:
            continue
        targets.append(
            {
                "targets": [f"{TARGET_HOST}:{port}"],
                "labels": {"model": item.get("model", "unknown")},
            }
        )
    return targets


def write_targets(targets: list[dict]) -> None:
    directory = os.path.dirname(os.path.abspath(SD_TARGETS_PATH)) or "."
    fd, tmp = tempfile.mkstemp(dir=directory, prefix=".basalt-targets.", suffix=".tmp")
    try:
        # mkstemp creates 0600 owned by the sidecar user; Prometheus and the
        # host user must be able to read the published file.
        os.fchmod(fd, 0o644)
        with os.fdopen(fd, "w") as handle:
            json.dump(targets, handle)
        os.replace(tmp, SD_TARGETS_PATH)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def main() -> int:
    previous = None
    while True:
        running = fetch_running()
        if running is not None:
            try:
                targets = build_targets(running)
                write_targets(targets)
                rendered = json.dumps(targets, sort_keys=True)
                if rendered != previous:
                    print(f"targets -> {rendered}", flush=True)
                    previous = rendered
            except OSError as exc:
                # Keep last written targets if the file write fails.
                print(f"warn: {exc}", file=sys.stderr, flush=True)
        time.sleep(SD_INTERVAL)


if __name__ == "__main__":
    sys.exit(main())
