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
| **siyuan-mcp** | 127.0.0.1:3010 | SiYuan MCP server (66 tools, streamable HTTP at `/mcp`) for Pi/goose clients. Built from a pinned upstream commit with a per-session transport patch (`siyuan-mcp/`). |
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
  downloads the seven `.basalt` model packs into `./models/` (see *Basalt models* below).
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
./scripts/build-image.sh   # refreshes ./basalt to the latest release, builds llama-swap:local
docker compose up -d       # starts (image already built above)
curl -s localhost:8088/health
```

On the **first boot only**: get the SiYuan API token from the UI
(*Settings → About → API Token* at `http://localhost:6806`), put it in
`.env` as `SIYUAN_TOKEN`, and `docker compose up -d` again so
`siyuan-ai-companion` and goose can connect (the companion cannot start
without it — see *Operational notes*).

Then, in the llama-swap UI / API, request one of the model ids defined in
`llama-swap/config.yaml` (e.g. `muse-glimmer-1.5-unbound`). The first request cold-starts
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

### Basalt models

All seven registered models are Basalt `.basalt` packs, served through the
[Basalt](https://github.com/jesdga95/basalt) engine (CUDA 13 runtime
installed inside the llama-swap image by the root `Dockerfile`). One
command, idempotent:

```bash
./scripts/download-basalt.sh
```

It extracts the latest Basalt release into `./basalt/` (re-resolved on every
run, `BASALT_TAG=vX.Y.Z` pins one; `--runtime-only` skips the packs — what
`scripts/build-image.sh` uses) and downloads the packs below into
`./models/`. Packs are ~18–243 GiB and `models/` is git-ignored, so a fresh
clone needs a fast connection or local copies. The full lineup:

| Model id | Pack | Size | Notes |
| --- | --- | --- | --- |
| `qwen3.8-flash-next` | `Qwen3.8-FN-NVFP4-DQ6_K.basalt` | ~123 GiB | 125B MoE, NVFP4, DQ6_K dense projections; experts stream from RAM/NVMe. |
| `qwen3.8-flash-next-uncensored` | `Qwen3.8-FN-Uncensored-NVFP4-DQ6_K.basalt` | ~123 GiB | Abliterated Flash-Next, same format. |
| `nemochonk-nano` | `Mistral-5-Nano-Preview-MXFP4.basalt` | ~56 GiB | 95B total / ~7B active MoE, MXFP4, vision. |
| `nemochonk-nano-uncensored` | `NemoChonk-Nano-95B-A7B-Heretic-MXFP4.basalt` | ~56 GiB | Refusal-ablated ("Heretic") edit of the above. |
| `muse-glimmer-1.5` | `Muse-Glimmer-1.5-30B-NVFP4.basalt` | ~18 GiB | 30B NVFP4, vision; 500,008-token context. |
| `muse-glimmer-1.5-unbound` | `Muse-Glimmer-1.5-30B-Unbound-NVFP4.basalt` | ~18 GiB | Unbound variant (default for goose); SHA-256 verified on download. |
| `deepseek-v4.1-flash-1214` | `DeepSeek-V4.1-Flash-1214-UD-IQ1_M.basalt` | ~243 GiB | 552B backbone / 8B active, UD-IQ1_M, vision, DSpark drafter. |

Per-model `--max-context`, KV dtype, and vision flags live in the comments
next to each entry in `llama-swap/config.yaml` — that file is the source of
truth if this table and it ever disagree.

- **Use:** request a model id above on `localhost:8088`. Each swap entry
  runs `basalt serve --model <pack> --alias <entry name> --health-loading
  503`; `--alias` must match the entry name or the server answers
  `model_not_found`.
- **Cold load:** the first request blocks for several minutes while the pack
  loads; `healthCheckTimeout: 900` covers it, `ttl: 1800` keeps the process
  resident for 30 min afterwards.
- **Concurrency:** `serve` defaults to `--max-running 1` — requests queue
  instead of double-allocating KV on the single GPU.
- **Verify:** `scripts/verify-models.sh` cold-loads every alias smallest
  first and finishes with a ~70k-token long-prompt test on the default
  model; `scripts/verify-longprompt.sh` re-checks long prompts on
  `qwen3.8-flash-next` alone.

### Model routing cheatsheet

| Task | Model | Why |
| --- | --- | --- |
| Default agent / long context (up to 500 K) | `muse-glimmer-1.5-unbound` | 30B NVFP4, 500,008-token context, vision; goose's `GOOSE_MODEL`. |
| Largest model / hardest reasoning | `qwen3.8-flash-next` | 125B MoE, 171,072-token context. |
| Uncensored research use | `qwen3.8-flash-next-uncensored` / `nemochonk-nano-uncensored` | Abliterated / refusal-ablated builds, same formats as their clean counterparts. |
| Vision-first work | `deepseek-v4.1-flash-1214` | 552B backbone, 8B active, DSpark drafter, vision; heaviest pack. |
| Fast 95B MoE with vision | `nemochonk-nano` | ~7B active params, 262,144-token context, MTP speculative decoding. |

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
- Grafana's admin password is `GRAFANA_ADMIN_PASSWORD` in `.env`
  (defaults to `admin` only for local use — set it before exposing port 3033).