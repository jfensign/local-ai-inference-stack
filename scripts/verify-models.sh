#!/bin/bash
# Sequentially verify each new llama-swap alias after the Basalt rebuild.
# Order: smallest packs first, muse-glimmer-1.5-unbound LAST so the default
# goose/pi model is warm at the end.
set -uo pipefail
cd "$(dirname "$0")/.."
LOG=logs/verify-models-$(date +%Y%m%d-%H%M).log
mkdir -p logs
log(){ echo "[$(date '+%H:%M:%S')] $*" | tee -a "$LOG"; }

ping(){ # $1=model -> prints body, 0 on 200 with "choices"
  curl -sf -m 3000 -X POST http://127.0.0.1:8088/v1/chat/completions \
    -H 'Content-Type: application/json' \
    -d "{\"model\":\"$1\",\"messages\":[{\"role\":\"user\",\"content\":\"ping\"}],\"max_tokens\":1}" 2>>"$LOG"
}

wait_model(){ # $1=model
  local m=$1 tries=0
  until out=$(ping "$m"); do
    tries=$((tries+1)); [ $tries -ge 120 ] && { log "$m: GAVE UP after $((tries*30))s"; return 1; }
    log "$m: not ready (try $tries), retry in 30s"
    sleep 30
  done
  log "$m: chat 200 -> $(echo "$out" | head -c 200)"
  return 0
}

snap_logs(){ # $1=model : engine startup evidence (context/KV/load lines)
  log "--- engine log evidence for $1 (last 60 relevant lines) ---"
  docker logs llama-stack-llama-swap-1 --tail 400 2>&1 \
    | grep -iE 'max.?context|kv|context.?len|loading|loaded|model.*init|allocat|cuda' | tail -60 >>"$LOG"
}

LONGPROMPT=$(python3 - <<'PY'
text = ("The quick brown fox jumps over the lazy dog. " * 4000)
print(text[:280000])  # ~70k tokens
PY
)

for m in muse-glimmer-1.5 nemochonk-nano nemochonk-nano-uncensored qwen3.8-flash-next-uncensored qwen3.8-flash-next deepseek-v4.1-flash-1214 muse-glimmer-1.5-unbound; do
  log "===== phase: $m ====="
  if wait_model "$m"; then snap_logs "$m"; else log "PHASE FAILED: $m"; fi
  if [ "$m" = "muse-glimmer-1.5-unbound" ]; then
    log "long-prompt test on muse-glimmer-1.5-unbound ($(echo -n "$LONGPROMPT" | wc -c) chars)"
    if out=$(curl -sf -m 3000 -X POST http://127.0.0.1:8088/v1/chat/completions \
        -H 'Content-Type: application/json' \
        -d "$(python3 -c 'import json,sys; print(json.dumps({"model":"muse-glimmer-1.5-unbound","messages":[{"role":"user","content":sys.argv[1]+" Reply with just: OK"}],"max_tokens":5}))' "$LONGPROMPT")"); then
      log "long-prompt 200 -> $(echo "$out" | head -c 200)"
    else
      log "long-prompt FAILED"
    fi
  fi
done
log "ALL PHASES DONE"
