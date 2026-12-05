#!/bin/bash
# Starts backend (8081) + UI/API proxy (8080). Ctrl-C stops both.
cd "$(dirname "$0")"
mkdir -p .cache .tmp .home
export HOME=$PWD/.home XDG_CACHE_HOME=$PWD/.cache UV_CACHE_DIR=$PWD/.cache/uv HF_HOME=$PWD/.cache/hf TMPDIR=$PWD/.tmp
M=${MODEL:-models/$(ls models | head -1)}
[ -e "$M" ] || M=models/$MODEL
THREADS=${THREADS:-8}; CTX=${CTX:-2048}; MOE=${NCMOE:+-ncmoe $NCMOE}; MOE=${MOE:--cmoe}
[ -x venv/bin/python ] || { uv venv -q venv && uv pip install -q --python venv/bin/python aiohttp; }
if [ -f "$M" ] && [ "$(head -c 4 "$M")" = "GGUF" ]; then
  command -v llama-server >/dev/null || brew install llama.cpp
  llama-server -m "$M" --host 127.0.0.1 --port 8081 -ngl 99 -fa on --jinja -c "$CTX" \
    $MOE -nr -t "$THREADS" -ctk q8_0 -ctv q8_0 $EXTRA > .tmp/backend.log 2>&1 &
elif [ -f "$M/config.json" ]; then
  [ -x venv/bin/mlx_lm.server ] || uv pip install -q --python venv/bin/python mlx-lm
  venv/bin/mlx_lm.server --model "$M" --host 127.0.0.1 --port 8081 > .tmp/backend.log 2>&1 &
else echo "Unknown model format: $M"; exit 1; fi
BP=$!; echo $BP > .tmp/backend.pid
venv/bin/python server.py > .tmp/server.log 2>&1 &
SP=$!; echo $SP > .tmp/server.pid
trap 'kill $BP $SP 2>/dev/null; wait 2>/dev/null; echo stopped' EXIT INT TERM
echo "Loading $M ..."
for i in $(seq 300); do curl -sf 127.0.0.1:8081/v1/models >/dev/null && break; kill -0 $BP 2>/dev/null || { tail -n 20 .tmp/backend.log; exit 1; }; sleep 2; done
curl -s 127.0.0.1:8081/completion -d '{"prompt":"Hello","n_predict":64}' >/dev/null  # warm hot experts into page cache
echo "Chat UI:     http://127.0.0.1:8080/"
echo "OpenAI API:  http://127.0.0.1:8080/v1"
wait $BP
