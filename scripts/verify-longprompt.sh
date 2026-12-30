#!/bin/bash
# Long-prompt test on qwen3.8-flash-next (~70k tokens).
# Prompt is generated in-process by python and sent via urllib, so no
# shell argv length limit is hit. Model loads on demand via llama-swap.
set -uo pipefail
cd "$(dirname "$0")/.."
LOG=logs/verify-longprompt-$(date +%Y%m%d-%H%M).log
mkdir -p logs
log(){ echo "[$(date '+%H:%M:%S')] $*" | tee -a "$LOG"; }

log "waiting for qwen3.8-flash-next to load (120 tries x 30s)..."
ready=0
for i in $(seq 1 120); do
  code=$(curl -s -o /dev/null -w '%{http_code}' -m 3000 -X POST \
    http://127.0.0.1:8088/v1/chat/completions \
    -H 'Content-Type: application/json' \
    -d '{"model":"qwen3.8-flash-next","messages":[{"role":"user","content":"ping"}],"max_tokens":1}' 2>>"$LOG")
  if [ "$code" = 200 ]; then ready=1; log "model ready after ~$((i*30))s"; break; fi
  log "not ready (try $i, code $code), retry in 30s"
  sleep 30
done
[ "$ready" = 1 ] || { log "GAVE UP waiting for model"; exit 1; }

log "firing long-prompt test..."
out=$(python3 - <<'PY' 2>>"$LOG"
import json, urllib.request
p = ("The quick brown fox jumps over the lazy dog. " * 13300)[:300000]
body = json.dumps({
    "model": "qwen3.8-flash-next",
    "messages": [{"role": "user", "content": p + " Reply with just: OK"}],
    "max_tokens": 5,
}).encode()
req = urllib.request.Request(
    "http://127.0.0.1:8088/v1/chat/completions",
    data=body,
    headers={"Content-Type": "application/json"},
)
try:
    with urllib.request.urlopen(req, timeout=3000) as r:
        print(r.status, r.read(400).decode(errors="replace"))
except Exception as e:
    print("ERR", e); raise SystemExit(1)
PY
)
if [ $? -eq 0 ]; then
  log "long-prompt 200 -> $out"
  log "engine log evidence (context/KV lines from last 400):"
  docker logs llama-stack-llama-swap-1 --tail 400 2>&1 \
    | grep -iE 'max.?context|kv|context.?len|loading|loaded|allocat|cuda' | tail -40
  log "LONG-PROMPT OK"
else
  log "long-prompt FAILED: $out"
  exit 1
fi

# Re-pin this pi session's model so it is warm afterwards.
log "re-pinning qwen3.8-flash-next..."
for i in $(seq 1 60); do
  code=$(curl -s -o /dev/null -w '%{http_code}' -m 3000 -X POST \
    http://127.0.0.1:8088/v1/chat/completions \
    -H 'Content-Type: application/json' \
    -d '{"model":"qwen3.8-flash-next","messages":[{"role":"user","content":"ping"}],"max_tokens":1}' 2>>"$LOG")
  [ "$code" = 200 ] && { log "flash-next warm after ~$((i*20))s"; break; }
  sleep 20
done
log "DONE"
