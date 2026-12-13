# local-ai-inference-stack

[![CI](https://github.com/jfensign/local-ai-inference-stack/actions/workflows/ci.yml/badge.svg)](https://github.com/jfensign/local-ai-inference-stack/actions/workflows/ci.yml)

A Docker Compose stack for running a fully local AI inference environment on a
single-GPU machine: model serving behind one OpenAI-compatible endpoint
(**llama-swap**), an agent server (**goose**), a knowledge base
with RAG (**SiYuan** + **Qdrant** + **siyuan-ai-companion**), plus optional
**ComfyUI** and a Prometheus/Grafana telemetry stack.

The repo is intended as a **generic foundation**: clone it, run `./setup.sh`,
fill in `.env`, point the model registry at the models you pull, and start.
Machine-specific values (models, tokens, ports) all live in config files you
own — none are baked into the stack.

## Architecture

```
                        ┌────────────────────────────────────────┐
 OpenAI clients ──────► │ llama-swap  :8080                      │
 (goose, companion,    │  OpenAI-compatible proxy that launches  │
  curl)                │  & multiplexes per-model server procs   │
                        │  (basalt serve examples below)        │
                        └──────────────┬─────────────────────────┘
                                       │ spawns
                        ┌──────────────▼──────────┐
                        │ basalt serve (per model)│  ./models (read-only)
                        └─────────────────────────┘

 goose :3284 (agent server) ──► llama-swap (LLM backend)
 goose ──► qdrant :6333 (RAG, FastEmbed offline cache)
 goose ──► siyuan :6806 (notes; api token from .env)

 siyuan-ai-companion :8001 (host) ──► siyuan :6806, qdrant, llama-swap

 comfyui :8188 (optional)                    ./models (read-only)
 telemetry: prometheus :9090, grafana :3033, dcgm-exporter :9400
```

## Services

| Service | Port(s) | Purpose |
| --- | --- | --- |
| **llama-swap** | 8088 (host) → 8080 (container) | Swap layer: one OpenAI endpoint over N model server processes, launched on demand from `llama-swap/config.yaml`. |
| **goose** | 3284 | Agent server (`serve --host 0.0.0.0`). LLM backend is llama-swap, not a public API. MCP extensions configured in `goose/config.yaml`. |
| **siyuan** | 6806 | Notes/knowledge base. Port is fixed by the b3log image (override requires customizing the image). |
| **qdrant** | 6333, 6334 | Vector store: goose RAG collections + companion index. |
| **siyuan-ai-companion** | 8001 (host) → 8000 (container) | RAG proxy over SiYuan notes into Qdrant, answering via llama-swap. |
| **comfyui** *(optional)* | 8188 | Image generation; model dirs shared from `./models`. |
| **llama-swap-exporter** | — | Scrape-target exporter for llama-swap. |
| **prometheus / grafana / dcgm-exporter** *(optional)* | 9090 / 3033 / 9400 | Telemetry: llama-swap, qdrant, and GPU metrics. Grafana dashboards in `grafana/dashboards/`. |

## Prerequisites

- NVIDIA GPU + driver. Default model entries assume a **single high-VRAM GPU
  (≥ 24 GB)**; tune `--max-context` / KV settings and model selection to
  whatever you have.
- Docker Engine + Compose plugin + [nvidia-container-toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html).
- A local **Basalt runtime** checkout at `./basalt` — run
  `scripts/download-basalt.sh` before the first `docker compose up`: it
  extracts the `jesdga95/basalt` release into `./basalt/` (the root
  `Dockerfile` copies it to `/opt/basalt` in the llama-swap image) and
  downloads the two `.basalt` model packs into `./models/`.
- (Optional) Hugging Face token for gated model repos, and the `hf` CLI
  (`pip install -U huggingface_hub`) for pulling models into `./models`.
- (Optional) craft CLI binaries on the host (`*-craft-cli` under
  `/usr/bin` or `CRAFT_BIN_SRC`) — staged into `goose/craft-bin/` by
  `setup.sh` for goose's shell tool.

## Quick start

```bash
git clone <your-repo-url> local-ai-inference-stack && cd local-ai-inference-stack
./setup.sh                 # prereqs, runtime dirs, .env, craft CLIs
$EDITOR .env               # at minimum: SiYuan API token (see below)
docker compose up -d       # builds llama-swap (needs ./basalt) & starts
curl -s localhost:8088/health
```

On the **first boot only**: get the SiYuan API token from the UI
(*Settings → About → API Token* at `http://localhost:6806`), put it in
`.env` as `SIYUAN_TOKEN`, and `docker compose up -d` again so
`siyuan-ai-companion` and goose can connect (the companion cannot start
without it — see *Operational notes*).

Then, in the llama-swap UI / API, request one of the model ids defined in
`llama-swap/config.yaml` (e.g. `qwen3.8-27b`). The first request cold-starts
its server process (`healthCheckTimeout: 900` gives it room).

To verify a fresh clone end-to-end, run `scripts/e2e.sh` — it clones the repo
to a temp dir, runs `setup.sh`, brings the whole stack up on host ports
remapped +1000 (so it never clashes with a running stack), exercises the
SiYuan token flow, health-checks every service, and tears itself down on
success. `E2E_REPO=<url-or-path>` points it at a specific clone source.

### Adding models

1. Pull files into `./models` with the host `hf` CLI (artifacts stay owned
   by your host uid):
   ```bash
   hf download <hf-repo> --local-dir ./models/<name>
   ```
2. Add a block to `llama-swap/config.yaml`: model id → server `cmd`
   (the shipped entries are working examples for Basalt `.basalt` packs —
   see `scripts/download-basalt.sh` for where the packs come from).
3. Request that model id on `localhost:8088` — no restart of existing
   processes needed; llama-swap spawns the new one on demand.

### Strata (Qwen3.8-Flash-Next NVFP4, 125B MoE)

A self-contained backend on the [Strata](https://github.com/Niko1221/Strata)
engine, run inside the existing llama-swap container (no new service). One
command, idempotent:

```bash
./setup-strata.sh
```

It clones Strata into `./strata` (pinned rev, git-ignored) and runs Strata's
own setup inside the `llama-swap:local` image, which downloads the ~120 GiB
NVFP4 GPTQ pack (resumable, sha256-verified) and generates
`./strata/strata-nvfp4-nvfp4.json`. The first run takes a while; later runs skip
completed phases.

- **Use:** request `model: "strata-nvfp4"` on `localhost:8088` (that is
  llama-swap's key, not the engine's model id).
- **Cold load:** the first request blocks ~5 min while the 125B model loads
  into RAM + GPU; the registry block's `healthCheckTimeout: 900` covers it,
  and `ttl: 1800` keeps it resident for 30 min afterwards.
- **Swap:** llama-swap stops a resident Basalt model to free the GPU before
  loading Strata and swaps back after the TTL expires.

### Basalt models (Qwen3.8-27B / Qwen4-35B-A3B)

Served through the [Basalt](https://github.com/jesdga95/basalt) engine
(CUDA 13 runtime installed inside the llama-swap image by the root
`Dockerfile`). One command, idempotent:

```bash
./scripts/download-basalt.sh
```

It extracts the latest pinned release runtime into `./basalt/` and downloads
the two `.basalt` packs (self-contained engine + tokenizer + sampling,
21 GiB / 34 GiB) into `./models/`.

- **Use:** request `model: "qwen3.8-27b"` or `"qwen4-35b-a3b"` on
  `localhost:8088`. Each swap entry runs
  `basalt serve --model <pack> --alias <entry name> --health-loading 503`;
  `--alias` must match the entry name or the server answers
  `model_not_found`.
- **Cold load:** the first request blocks for several minutes while the pack
  loads; `healthCheckTimeout: 900` covers it, `ttl: 1800` keeps the process
  resident for 30 min afterwards.
- **Concurrency:** `serve` defaults to `--max-running 1` — requests queue
  instead of double-allocating KV on the single GPU.

### Model routing cheatsheet

| Task | Model | Why |
| --- | --- | --- |
| Coding / SWE-style agent work | `qwen4-35b-a3b` | A3B MoE: 3B active params, fastest tool-calling on this box |
| Terminal / shell / debug assistant | `qwen3.8-27b` | dense 27B, tool-call reliability in tight loops |
| Long context | `qwen3.8-27b` | dense weights hold long contexts better than the MoE here |
| 128 K+ long context | `strata-nvfp4` | 125B MoE, biggest context budget |
| General chat / cheap drafts | `qwen4-35b-a3b` | fast + queues behind `--max-running 1` |

## Configuration

- **`.env`** (git-ignored; copy from `.env.example`): host uid/gid, HF token,
  SiYuan access-auth code + API token, companion token, Reddit MCP creds.
  `docker compose` substitutes `${VAR}` from it into service envs.
  `setup.sh` generates the access-auth code if you leave it empty; the API
  token still has to come from the SiYuan UI (see below).
- **`llama-swap/config.yaml`**: model registry (see above).
- **`goose/config.yaml`**: provider block points at
  `OPENAI_HOST=http://llama-swap:8080` with model id `GOOSE_MODEL`;
  MCP extensions (qdrant RAG, siyuan, reddit, …) — most are disabled by
  default; enable + fill in what you use.
- **`comfyui/extra_model_paths.yaml`**: maps the shared `./models` tree into
  ComfyUI's model folders.

## Operational notes

- **GPU concurrency:** Basalt `serve` defaults to `--max-running 1`, so
  requests queue on the single GPU instead of double-allocating KV (two long
  contexts running at once kill the process). The engine streams progress
  for the queued request while it waits.
- **FastEmbed offline cache:** the qdrant RAG extension caches embedding
  weights at `/models/.hf/hub` with `HF_HUB_OFFLINE=1`. The cache root **must**
  be `/models/.hf/hub` (not `/models/.hf`) or the offline lookup misses.
  Pre-warm the cache with network access once, or place the hub files
  under `./models/.hf/hub`.
- **SiYuan auth is two-layered:** the *access auth code* gates the web UI;
  the *API token* gates the REST API and is what goose/companion send.
  Both go in `.env`. The API token is **generated by the kernel after first
  boot** — open the SiYuan UI (`http://localhost:6806`, password = the
  access-auth code) → *Settings → About → API Token*, copy it into
  `SIYUAN_TOKEN` in `.env`, then `docker compose up -d` again so goose and
  siyuan-ai-companion pick it up. Until then the companion will not start
  (it aborts startup if it cannot reach the SiYuan API).
- **Craft CLIs:** bind mounts don't resolve symlinks, so goose gets **copies**
  in `goose/craft-bin/` (staged by `setup.sh`), mounted at `/opt/craft/bin`
  and prepended to `PATH` inside the container.
- **Host networking:** `goose` reaches the host via the
  `host.docker.internal` extra host; goose binds `0.0.0.0:3284`.
- **Optional services:** drop `comfyui`, `prometheus`, `grafana`,
  `dcgm-exporter`, and `llama-swap-exporter` (and their network lines) for a
  minimal inference-only stack.

## Engineering notes

**Observability.** The stack ships its own metrics pipeline:
a small custom exporter (`llama-swap-exporter`) wraps the llama-swap
API + the engine's Prometheus endpoint, `dcgm-exporter` covers the GPU,
and Prometheus scrapes both into three provisioned Grafana dashboards
(`llama-swap Full Observability`, `Basalt - Inference Engine`, and a
Qdrant overview). One screen covers exporter health, per-model token
throughput, speculative-decoding stats, GPU VRAM/clock, and host load:

![llama-swap Full Observability dashboard](docs/llama-swap-dashboard.png)

**GPU as a serialized resource.** llama-swap spawns one server process
per model id on demand and keeps them idle; each server admits one
request at a time with a queue, so the single GPU never double-allocates
KV while long contexts run. First request to a cold model pays a
one-time server start (`healthCheckTimeout: 900`); everything after that
is steady-state.

**Deterministic first boot.** The SiYuan token flow (section above) is
the one manual step by design: the token is kernel-generated, so the
stack refuses to guess. `scripts/e2e.sh` automates the rest — clone,
setup, build, token wiring, and per-service verification — and is the
same path used to validate every release from a fresh clone.

## Security

- All credentials come from `.env` (git-ignored). Never commit tokens,
  client secrets, or refresh tokens — the tracked configs contain only
  placeholders.
- The companion binds a published port for LAN use; front it
  with a reverse proxy or firewall rules if this box isn't isolated.