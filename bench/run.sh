#!/bin/bash
# usage: bench/run.sh <label> <llama-server extra args...>
L=$1; shift
pkill -f 'llama-server.*8081'; sleep 2
s0=$(sysctl -n vm.swapusage|awk '{print $6}')
nohup llama-server -m models/$(ls models|head -1) --host 127.0.0.1 --port 8081 --jinja "$@" > .tmp/ls.log 2>&1 &
for i in $(seq 120); do curl -sf 127.0.0.1:8081/health >/dev/null && break; sleep 2; done
for r in 1 2 3; do
 curl -s 127.0.0.1:8081/completion -d '{"prompt":"Write a long story about a lighthouse keeper.","n_predict":256,"ignore_eos":true,"cache_prompt":false}' | jq -r '"\(.timings.prompt_per_second|floor) pp  \(.timings.predicted_per_second*100|floor/100) tg"'
done
rss=$(ps -o rss= -p $(pgrep -f 'llama-server.*8081'|head -1)); s1=$(sysctl -n vm.swapusage|awk '{print $6}')
echo "$L: RSS=$((rss/1024))MB swap $s0 -> $s1"
