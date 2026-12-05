#!/bin/bash
cd "$(dirname "$0")"
for f in .tmp/backend.pid .tmp/server.pid; do [ -f $f ] && kill $(cat $f) 2>/dev/null; rm -f $f; done
pkill -f 'llama-server.*--port 8081'; pkill -f 'mlx_lm.server.*8081'; pkill -f 'python server.py'; echo stopped
