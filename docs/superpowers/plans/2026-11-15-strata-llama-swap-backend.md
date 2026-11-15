# Strata llama-swap Backend — Implementation Plan

**Goal:** Add the 125B Qwen3.8-Flash-Next NVFP4 model (run by the Strata engine) to
/home/joseph/llama-stack as a new `strata-nvfp4` llama-swap backend, following Strata's
documented llama-swap integration pattern, with the entire Strata runtime self-contained
under the gitignored `./strata` directory.

**Architecture:** No new container, no Dockerfile change. `serve/server.py` is pure stdlib
plus local packages and the `llama-swap:local` image already has Python 3.12.3 and CUDA 13,
so Strata's venv, prebuilt engine, 119 GiB model pack, and runtime data all live in the
host directory `./strata`, bind-mounted read-write into the existing llama-swap container
at `/strata`. A new idempotent `setup-strata.sh` clones the pinned Strata checkout, pulls
the model, and runs Strata's own `setup.sh` once inside the llama-swap image. llama-swap
gains one `config.yaml` block and starts `serve/server.py` on demand, swapping it against
the existing ninfer backends.

**Tech Stack:** bash (setup script, mirrors `setup.sh` helpers), YAML
(`llama-swap/config.yaml`), docker compose, Strata engine (prebuilt `strata-linux-x64.zip`
+ two nvidia pip wheels, no compilation), Python 3.12.3 in the existing `llama-swap:local`
image.

**Spec:** `docs/superpowers/specs/2026-11-15-strata-llama-swap-backend-design.md`

## Global Constraints

- `STRATA_REV` = `13eedf552417a6a791a7d13c6597e24300ee3a09` (upstream Niko1221/Strata).
- Model: HF repo `Maximilian228/Qwen3.8-Flash-Next-NVFP4-GPTQ-Strata`, pinned revision
  `640a1db97446ddd5e89d2b70ecd0297987192c93` (verified by Strata's setup.py SHA-256 table;
  `pack/experts.bin` sha256 `325e5e0d85c262a8d8278daf73b20696ec877d9a3ff584e57391fa69ad10bc64`,
  `qwen-nvfp4-gptq-dense.gguf` sha256
  `abdf74336b53d8f7ca3d99947f1eac8f19b8a544966750127cb61e561b127e3b`).
- Model pack is ~119 GiB on disk (`pack/experts.bin` alone is 63.28 GiB). Host has 651 GiB
  free — fits. `setup.py` downloads are SHA-256-verified and resumable; re-runs skip
  verified files.
- Strata data dir inside the container is `/strata/data` (host: `./strata/data`).
  `--models-dir` default `/strata/data/models`. The llama-swap service's `./models:/models`
  mount is `read_only: true`, so Strata must NOT write there — the writable `/strata`
  volume is where all Strata runtime writes (pack, expert cache, MTP draft) go.
- Headless setup invocation: `./setup.sh --yes --no-start --family nvfp4 --model NVFP4
  --data-dir /strata/data` (setup.py flags confirmed from the pinned source: `--yes`
  accepts recommended answers, `--no-start` installs without launching the server,
  `FAMILIES["nvfp4"]` tag `nvfp4-`, `MODELS["NVFP4"]` is `nvidia_only` with
  `download_gb 128.0, ram_gb 80, arena_gb 68.0` — the 124 GiB host runs FULL mode, no
  `--resident-budget-gib`).
- Generated config file: `strata-nvfp4-nvfp4.json` (setup.py names it
  `strata-{family-tag}-{model-name}.json` — family `nvfp4` + model `NVFP4` — and the
  llama-swap registry key `strata-nvfp4` is its own alias, not the file name), containing
  `{"exe": <engine>, "args": [...]}` with absolute `/strata/...` paths.
- llama-swap `config.yaml` key: `strata-nvfp4`. llama-swap routes by its own key (the
  server internally reports model id `qwen3.8-flash-next`); clients request model
  `strata-nvfp4` on the :8088 endpoint.
- llama-swap block values: `checkEndpoint: /health` (answers only once the model is
  loaded — the clean readiness signal), `healthCheckTimeout: 900` (119 GiB cold load ≈
  4–6 min), `ttl: 1800` (keep warm; Strata's own docs recommend 1800),
  `env: ["STRATA_ALLOWED_HOSTS=llama-swap"]` (DNS-rebinding guard).
- `exec .venv/bin/python serve/server.py ...` in `cmd` — `exec` so SIGTERM reaches the
  engine directly and the GPU is freed < 2 s for llama-swap's swap.
- Server binds `127.0.0.1:${PORT}` (its default host) inside the container, matching the
  existing ninfer blocks.
- `setup-strata.sh` mirrors `setup.sh` conventions: `set -euo pipefail`, `cd
  "$(dirname "$0")"`, `say/warn/fail` printf helpers, idempotent (safe to re-run; a
  half-finished download resumes, a half-finished venv is completed by Strata's own
  setup.sh).
- No changes to the llama-swap Dockerfile, the existing ninfer `config.yaml` blocks, or
  other services.

## Review Focus

1. **`cmd`/path mismatch in `llama-swap/config.yaml`** — the `cd`/venv/`--config` paths
   must be exactly as they exist inside the container after setup; a wrong path makes the
   backend die on every launch attempt. → verified by Task 4 step 1 (file exists at the
   exact path from inside the running service container) and Task 5 (backend actually
   starts and loads).
2. **Hosts / API rejection** — Strata's server 403s unknown `Host` headers unless
   `STRATA_ALLOWED_HOSTS` is set (or `api_key` in the config). llama-swap probes
   `/health` from inside the same container (localhost), but the env var is the
   documented guard. → verified by Task 5 (curl through llama-swap :8088 succeeds, no
   403 in llama-swap logs).
3. **Cold-load timeout** — if `healthCheckTimeout` is too short, llama-swap kills a
   healthy load in progress. 900 s covers the 4–6 min estimate with margin. → verified
   by Task 5 (a single request survives the full cold load and returns a completion).
4. **GPU contention with ninfer backends** — the RTX 5090 currently holds ~28.9 GiB of
   32 GiB for ninfer; Strata needs ~12 GiB. llama-swap must swap ninfer out on demand. →
   verified by Task 5 (observe llama-swap logs show the ninfer backend stopping before
   strata loads; if it does not, stop ninfer manually once and record that as the
   documented manual step).
5. **Wrong model data layout / duplicate downloads** — pre-pulling via hf-downloader
   would create a duplicate 119 GiB copy (HF layout `pack/experts.bin` vs Strata's
   `<data>/packs/nvfp4/`) because setup.py's expected layout differs. → verified by Task
   2 step 1 (hf-downloader pull is the only copy on disk) and Task 3 (setup reuses the
   files, `du -sh ./strata` ≈ 120 GiB total, not 240 GiB).

---

### Task 1: Clone and pin the Strata checkout into `./strata`

**Files:**
- Create: `/home/joseph/llama-stack/strata` (gitignored checkout)
- Modify: `/home/joseph/llama-stack/.gitignore`

**Interfaces:**
- Consumes: nothing (network clone).
- Produces: `./strata/` containing `setup.sh`, `setup.py`, `serve/server.py` at the
  pinned rev — the directory all later tasks operate on.

**Steps:**
- [ ] Add a `strata/` entry to `.gitignore` (near the `models/` block, with a comment:
      "Strata checkout + 119 GiB model pack (created by setup-strata.sh; never commit)").
- [ ] `git clone https://github.com/Niko1221/Strata strata` then
      `git -C strata checkout 13eedf552417a6a791a7d13c6597e24300ee3a09`.
- [ ] Verify the checkout: `test -f strata/setup.sh && test -f strata/setup.py && test -f
      strata/serve/server.py` and
      `git -C strata rev-parse HEAD` equals `13eedf552417a6a791a7d13c6597e24300ee3a09`.
      On mismatch, fail (wrong rev would drift the whole design).
- [ ] `git add .gitignore && git commit -m "chore: gitignore Strata checkout dir"` (the
      checkout itself is untracked and stays out of the repo).

### Task 2: Clone script step — `setup-strata.sh` scaffolding (pinned clone)

**Files:**
- Create: `/home/joseph/llama-stack/setup-strata.sh`

**Interfaces:**
- Consumes: nothing (git + network to github.com).
- Produces: an executable idempotent script; after its clone phase runs:
  `./strata` at the pinned rev.
- Note (partner decision 2026-11-15): the model pack is downloaded by the
  in-container `setup.py` itself (Task 3) into `./strata/data` — a single copy.
  The `hf-downloader` service is NOT used for the Strata pack: its `./models`
  layout cannot feed setup.py's `data/packs/nvfp4/` layout, and downloading
  twice would waste 119 GiB + ~2h. (setup.py's `download()` is idempotent,
  resumable, and sha256-verified — files already at pinned size+hash are
  reused, never re-fetched.)

**Steps:**
- [ ] Write `setup-strata.sh` header + helpers mirroring `setup.sh` (`set -euo pipefail`,
      `cd "$(dirname "$0")"`, `say/warn/fail`), with:
      `STRATA_REV="${STRATA_REV:-13eedf552417a6a791a7d13c6597e24300ee3a09}"`,
      `STRATA_URL="https://github.com/Niko1221/Strata"`,
      `STRATA_DIR="strata"`.
- [ ] Add the clone phase: if `strata/setup.py` is missing, `git clone "$STRATA_URL"
      "$STRATA_DIR"`; then if `git -C "$STRATA_DIR" rev-parse HEAD` ≠ `$STRATA_REV`,
      `git -C "$STRATA_DIR" fetch --depth 1 origin "$STRATA_REV"` and
      `git -C "$STRATA_DIR" checkout "$STRATA_REV"`; else `say "strata checkout present
      at pinned rev — skipping clone"`.
- [ ] `chmod +x setup-strata.sh`.
- [ ] Verify the script: `bash -n setup-strata.sh` (syntax) and read it back to confirm
      the three variables (`STRATA_REV`, `STRATA_URL`, `STRATA_DIR`) hold the pinned
      values. Do NOT run it yet — the full first run
      happens in Task 3 (its in-container phase needs the compose volume decision
      settled first).
- [ ] Commit: `git add setup-strata.sh && git commit -m "feat: add setup-strata.sh
      (pinned Strata clone)"`.

### Task 3: In-container setup phase (venv + engine + model placement)

**Files:**
- Modify: `/home/joseph/llama-stack/setup-strata.sh` (add the in-container setup phase)

**Interfaces:**
- Consumes: the `llama-swap:local` image (Python 3.12.3 + CUDA 13) and the compose
  volume mapping `./strata:/strata` (added in Task 4 — run the one-off `docker run` with
  explicit `-v` flags so it does not depend on compose config existing yet).
- Produces: `./strata/.venv`, the prebuilt engine under `./strata`, `./strata/data/`
  (≈119 GiB: `packs/nvfp4/` + `models/` GGUFs), and `./strata/strata-nvfp4-nvfp4.json`
  containing `{"exe": ..., "args": [...]}` with `/strata/...` absolute paths.

**Steps:**
- [ ] Append to `setup-strata.sh`: if `strata/strata-nvfp4-nvfp4.json` is missing, run:
      `docker run --rm --gpus all -v "$PWD/strata:/strata" -w /strata llama-swap:local
      sh -c './setup.sh --yes --no-start --family nvfp4 --model NVFP4 --data-dir
      /strata/data'`; else `say "strata-nvfp4-nvfp4.json present — skipping in-container
      setup"`. This is the long step: setup.py downloads the model pack itself
      (~119 GiB into /strata/data, idempotent/resumable/sha256-verified) plus the
      prebuilt engine, and builds the venv.
- [ ] After the docker phase, verify inside the host tree:
      `test -s strata/strata-nvfp4-nvfp4.json` and `python3 -c
      "import json,sys; c=json.load(open('strata/strata-nvfp4-nvfp4.json'));
      assert c.get('exe') and c.get('args'), c"` (the generated config is parseable JSON
      with non-empty exe and args).
- [ ] Verify the pack landed and is the right size: `du -sh strata/data` ≈ 120 GiB
      (±20%); `ls -l strata/data/packs/nvfp4/` shows `experts.bin` (≈ 63 GiB) and
      `index.txt`; `sha256sum` of
      `strata/data/.../qwen-nvfp4-gptq-dense.gguf` equals
      `abdf74336b53d8f7ca3d99947f1eac8f19b8a544966750127cb61e561b127e3b` (find the file
      with `find strata/data -name 'qwen-nvfp4-gptq-dense.gguf'` first).
- [ ] Run `./setup-strata.sh` for real end-to-end (long-running; use a background task
      or a generous timeout). Capture its full output to a log file
      (`./setup-strata.sh 2>&1 | tee /tmp/setup-strata.log`).
- [ ] `git add setup-strata.sh && git commit -m "feat: setup-strata.sh in-container
      setup phase (venv + engine + model placement)"`.

### Task 4: Wire the volume into compose and add the llama-swap backend block

**Files:**
- Modify: `/home/joseph/llama-stack/docker-compose.yml` (llama-swap service volumes)
- Modify: `/home/joseph/llama-stack/llama-swap/config.yaml` (new `strata-nvfp4` block)

**Interfaces:**
- Consumes: the `./strata` tree from Task 3 (the volume mount target).
- Produces: the running llama-swap service with one extra volume and one new backend
  entry, ready to start Strata on demand.

**Steps:**
- [ ] In `docker-compose.yml`, add `./strata:/strata` to the `llama-swap` service's
      `volumes:` list (no `read_only` — Strata writes its runtime data there). Leave the
      existing `./models:/models` (read_only) and config.yaml mounts untouched.
- [ ] `docker compose config -q` (the compose file still parses).
- [ ] In `llama-swap/config.yaml`, add the new model block after the existing three
      ninfer blocks:
      ```yaml
      strata-nvfp4:
        # Strata engine, Qwen3.8-Flash-Next NVFP4 (125B MoE, sergqwer GPTQ pack).
        # Self-contained under ./strata (gitignored): venv, prebuilt engine, 119 GiB
        # pack, runtime data. /health answers only once the model is fully loaded, so
        # healthCheckTimeout must cover the 4-6 min cold load. exec → SIGTERM reaches
        # the engine directly so the GPU frees <2s for llama-swap to swap ninfer in.
        cmd: >-
          sh -c 'cd /strata && exec .venv/bin/python serve/server.py
          --engine strata --config /strata/strata-nvfp4-nvfp4.json --port ${PORT}'
        env: ["STRATA_ALLOWED_HOSTS=llama-swap"]
        checkEndpoint: /health
        healthCheckTimeout: 900
        ttl: 1800
      ```
- [ ] Verify the YAML: `python3 -c "import yaml,sys; d=yaml.safe_load(open('llama-
      swap/config.yaml')); assert 'strata-nvfp4' in d['models']; print('ok')"` and
      `docker compose config -q` (the config is bind-mounted, so compose parses the
      mount line, not the file's contents — the yaml module check is what validates the
      block itself).
- [ ] Recreate the service so it picks up the new volume + config:
      `docker compose up -d llama-swap`. Then
      `docker compose logs llama-swap --tail 30` shows a clean start (no errors, the
      existing ninfer backends still listed).
- [ ] Commit: `git add docker-compose.yml llama-swap/config.yaml && git commit -m
      "feat: add strata-nvfp4 llama-swap backend (Strata engine, 125B NVFP4)"`.

### Task 5: End-to-end verification (cold load + completion + swap behavior)

**Files:** none (verification only).

**Interfaces:**
- Consumes: everything from Tasks 1–4.
- Produces: a working, verified backend; the acceptance evidence recorded in the
  commit message of Task 4 (amended) or a follow-up `docs/` note if desired.

**Steps:**
- [ ] Verify the exact paths the `cmd` uses exist from INSIDE the running service
      container:
      `docker compose exec -T llama-swap sh -c 'test -f /strata/.venv/bin/python &&
      test -f /strata/serve/server.py && test -f /strata/strata-nvfp4-nvfp4.json && echo
      ok'` → `ok`.
- [ ] Confirm the generated config's `exe` and `args` paths also resolve from inside
      the container:
      `docker compose exec -T llama-swap python3 -c "import json,os; c=json.load(open(
      '/strata/strata-nvfp4-nvfp4.json')); assert os.path.exists(c['exe']), c['exe'];
      print('exe ok')"`.
- [ ] Trigger a cold load through the public endpoint and confirm it survives the full
      load (10-min timeout):
      `curl -s -m 600 http://localhost:8088/v1/chat/completions -H
      'Content-Type: application/json' -d '{"model":"strata-nvfp4",
      "messages":[{"role":"user","content":"Say exactly: strata ok"}],
      "max_tokens":16}'` → expect a JSON completion containing a response; the model id
      in the response is `strata-nvfp4` (llama-swap's key). A 403 in the llama-swap
      logs means `STRATA_ALLOWED_HOSTS` did not take effect — re-check the env line.
- [ ] Confirm the server's own model id and health from inside the container while it
      is warm: `docker compose exec -T llama-swap curl -s
      http://127.0.0.1:<port>/health` (get `<port>` from the llama-swap logs / process
      list) returns 200; `curl -s http://localhost:8088/v1/models` lists `strata-nvfp4`
      alongside the ninfer ids.
- [ ] Observe swap behavior: `docker compose logs llama-swap --tail 50` shows llama-swap
      starting the strata backend and (if a ninfer backend was resident) stopping it to
      free the GPU before Strata loaded. If llama-swap did NOT auto-swap and the load
      failed on GPU OOM, record that ninfer must be stopped manually first
      (`docker compose exec -T llama-swap` has no stop verb — the manual step is to
      remove the ninfer model from `config.yaml`'s live set or restart llama-swap with
      ninfer evicted) and add a one-line note to the README section (Task 6).
- [ ] Verify the warm second request is fast (the `ttl: 1800` keeps it resident): a
      second `curl` (same body) returns in seconds, not minutes.
- [ ] Record the verification outcome. If all green, the feature is complete; commit any
      README note from the swap-observation step as `docs: note Strata swap behavior`.

### Task 6: README section

**Files:**
- Modify: `/home/joseph/llama-stack/README.md`

**Interfaces:**
- Consumes: the working setup from Tasks 1–5.
- Produces: documented, discoverable instructions.

**Steps:**
- [ ] Add a short section (near the other model/setup sections) titled "Strata
      (Qwen3.8-Flash-Next NVFP4, 125B)": what it is, the one command `./setup-strata.sh`
      (idempotent; first run downloads ~128 GiB and takes a while), how to use it
      (`model: strata-nvfp4` on :8088), the cold-load caveat (first request waits ~5
      min), and the swap note from Task 5. Keep it to ~15 lines.
- [ ] Commit: `git add README.md && git commit -m "docs: Strata backend setup + usage"`.