# Disk Cleanup Candidates — 2026-12-13

Baseline: `/dev/nvme0n1p2 3.6T, 2.5T used, 1002G free (72%)`
Stack must stay running: llama-swap, goose, siyuan, siyuan-ai-companion, qdrant, grafana, prometheus, dcgm-exporter, comfyui, basalt-sd, pi-agent-harness (+exporter) = 12 containers Up.

**Estimated total reclaimable: ~1.0–1.1 TB** (items 1–6 + 10).

## A. Docker

| # | Item | Size | Risk | Recommended action |
|---|------|------|------|--------------------|
| 1 | **Build cache** (2,347 entries) | 484.7 GB total, **311.1 GB reclaimable** | LOW — only inactive cache; rebuilds get slower once | `docker builder prune -f` (keeps in-use layers) |
| 2 | **Dangling images** (30 untagged) | ~**223.6 GB** | LOW — none tagged/used; overlap with #1/#3 is small | `docker image prune -f` |
| 3 | **Unused tagged images** (no container references them) | notable uniques listed below | MEDIUM per item — pick list | `docker rmi` approved names only |
| 3a | pdf2epub: coverfix2, coverfix, pdf2epub:latest, bookcover, imgfix3, imgfix2, imgfix, pr8, gpu-t8, cpu-t8 (10 tags) | ~10 GB each, mostly shared layers | LOW — project retired (removed from repo in `24510e9`) | remove all 10 |
| 3b | ml-studio-backend:latest 21 GB + ml-studio-frontend 53 MB | ~21 GB | LOW-MED — ml-studio project dormant | remove if ml-studio not actively developed |
| 3c | vllm-moet-sm120:v024 | 22.7 GB | MED — old vLLM experiment | remove unless you still run MoE-T |
| 3d | yanwk/comfyui-boot:cu121 (old; active stack uses cu130-slim-v2) | 10.1 GB | LOW | remove |
| 3e | llama-stack-llama-swap:latest 11.5 GB + ghcr.io/mostlygeek/llama-swap:unified-cuda 5.96 GB | up to ~17 GB unique | **DO NOT — active** (running containers) | keep |
| 3f | open-webui:cuda 10.7 GB, openclaw 3.2 GB + openclaw-gateway 2.95 GB, mcp-mcpo-server 4.78 GB, yaeb-yabay/ronin-bot 2 GB, deepwell_infrastructure-* 1.8 GB, kucoin-bot-* 0.8 GB, business-ideas-* 0.25 GB, test-*/pi-agent-harness variants 2.4 GB, nifer:local + llama-stack-ninfer 2.83 GB, firefox2100/siyuan-ai-companion (old registry copy), basalt-cuda-test 6.75 GB | ~45 GB | MED — old side projects | individual yes/no |
| 4 | **Dangling volumes** (0 links) — names + sizes from `docker system df -v` | | **HIGH — data. Per-name approval only.** | |
| 4a | ml-studio_huggingface-cache | 63.35 GB | MED — dup of HF caches on disk; re-downloadable | candidate |
| 4b | withpostgresandworker_db_storage (n8n) | 40.05 GB | MED — n8n workflows DB from old project | candidate — check if you need those flows |
| 4c | openwebui-docker_open-webui | 2.02 GB | MED — old Open WebUI chat data | candidate |
| 4d | test-rl_grafana_data 536 MB, kucoin-bot_* ~50 MB, pdf2epub-models 172 MB (llama-stack_ prefixed, retired project), misc 88 B anonymous volumes (~250 of them) | ~1 GB | LOW | candidate |
| 4e | **KEEP regardless**: open-webui 3.5 GB (links=1), llama-stack_prometheus_data 252 MB (links=1), llama-stack_grafana_data 545 MB (links=1), pdf2epub-models 530 MB (links≥1), llama-stack-goose volume (in use) | — | — | never touch |
| 5 | Stopped old containers | 0.82 GB | LOW | `docker container prune -f` (keeps running 12) |

## B. Host

| # | Item | Size | Risk | Recommended action |
|---|------|------|------|--------------------|
| 6 | ~/.cache/pip + ~/.cache/uv | 45 G + 17 G | LOW — pure package caches | `pip cache purge`, `uv cache clean` (or rm dirs) |
| 7 | ~/ml-studio/.cache/hf — HuggingFace datasets cache: datasets/HuggingFaceFW___finewiki **105G**, hub/datasets--HuggingFaceFW--fineweb **75G**, hub/datasets--HuggingFaceFW--finewiki **36G**, .cache/huggingface 16G, rest small. Total .cache = 341G | 341 G | MED — re-downloadable, but fineweb/finewiki re-download is huge & slow | candidate: delete fineweb+finewiki only if ml-studio training is done |
| 8 | ~/Git/mistral-api/models — Mixtral-8x7B **178G**, Mistral-7B-v0.1 **55G**, Mistral-7B-v0.1_bak **55G** (exact dupe), _download 14G, _redownload 2.8G | 304 G | MED-HIGH — weights re-downloadable via HF but very slow | candidate: `_bak` + `_download` + `_redownload` first (72G, clearly redundant) |
| 9 | ~/snap 16 G, ~/.wine 11 G, ~/.steam 186 G | — | FLAG ONLY — personal software, out of scope | none (list for your manual review) |
| 10 | systemd journal | 4.0 G | LOW | `journalctl --vacuum-size=500M` (needs sudo) |

## Explicitly out of scope (never delete)

- llama-stack compose volumes/images/containers; `models/` (94G active packs + ComfyUI), `strata/data` (210G), `Strata-data/`, `downloads/`, basalt/ and strata-inkling2-src/ (source, small), SiYuan + Qdrant data volumes, ~/Git/*/ working trees & .git, ~/.steam, personal files, ml-studio/models (28G — may be in use), this pi session's runtime.
