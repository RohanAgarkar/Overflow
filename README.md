# Overflow: Local LLM Chat Server

> Run a 27 GB Gemma 4 MoE model on a 24 GB Mac: a local chat UI and OpenAI-compatible API, with expert weights paged from SSD through the OS page cache.

![Python](https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white)
![llama.cpp](https://img.shields.io/badge/llama.cpp-Metal-orange)
![Platform](https://img.shields.io/badge/Platform-macOS%20Apple%20Silicon-lightgrey?logo=apple)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)

## Overview
A single `./run.sh` starts a `llama.cpp` backend (`llama-server`, port 8081) and a small aiohttp proxy (port 8080). The proxy serves a browser chat UI and forwards `/v1/*` to the backend, so any OpenAI client can talk to the local model. The bundled model (Gemma 4 26B-A4B, Q8_0, 26.9 GB) is larger than the machine's 24 GB of RAM. Speed came from tuning memory placement rather than requantizing (see [Performance](#performance)).

## Features
- OpenAI-compatible `/v1` endpoint with streaming (SSE) passthrough.
- Chat UI with a collapsible reasoning block and a per-request reasoning budget (Off / 128 / 512 / 2048 / Unlimited).
- `open_canvas` tool: the model can open a sandboxed HTML/JS panel beside the chat.
- Auto-continues answers cut off by `max_tokens` (up to 8 times).
- One-command start/stop with cleanup on Ctrl-C.

## Tech Stack
| Layer | Tools |
|---|---|
| Inference | llama.cpp (`llama-server`, Metal, `-fa on`, `--no-repack`) |
| Proxy / API | Python 3, aiohttp |
| UI | Vanilla HTML/CSS/JS (single file) |
| Env / packaging | uv, venv, Homebrew |
| Benchmarking | bash, numpy (memory bandwidth probe) |

## Architecture
```mermaid
flowchart LR
    B[Browser UI] -->|HTTP :8080| P[server.py<br/>aiohttp proxy]
    C[OpenAI client] -->|/v1 :8080| P
    P -->|/v1 :8081| L[llama-server<br/>llama.cpp + Metal]
    L --> M[(GGUF model<br/>mmap, experts on CPU)]
```

## Getting Started
### Prerequisites
- macOS on Apple Silicon (tested: M5, 24 GB RAM)
- [Homebrew](https://brew.sh) (`run.sh` installs `llama.cpp` if missing)
- [uv](https://docs.astral.sh/uv/)
- A GGUF or MLX model in `models/` (not included; ~27 GB)

### Installation
```bash
git clone <repo-url> && cd LLM-Run-Test
brew install uv
# Place the model file in models/ (see "Models" below)
./run.sh
```
`run.sh` creates `venv/` with aiohttp on first run and keeps all caches inside the project (`.cache/`, `.home/`, `.tmp/`).

### Usage
Open the chat UI at http://127.0.0.1:8080/, or call the API:
```python
from openai import OpenAI

c = OpenAI(base_url="http://127.0.0.1:8080/v1", api_key="none")
r = c.chat.completions.create(
    model="local",
    messages=[{"role": "user", "content": "Say hi in French."}],
    max_tokens=600,  # Gemma 4 reasons first; small budgets can return empty content
)
print(r.choices[0].message.content)
```
Stop everything with `./stop.sh` (or Ctrl-C in the `run.sh` terminal).

**Configuration (environment variables read by `run.sh`):**

| Variable | Default | Effect |
|---|---|---|
| `MODEL` | first file in `models/` | Path to a GGUF file or an MLX folder with `config.json` |
| `NCMOE` | unset (all experts on CPU) | Keep experts of the first N layers on CPU; lower = more on GPU, but OOM below ~12 |
| `THREADS` | `8` | CPU threads |
| `CTX` | `2048` | Context length |
| `EXTRA` | unset | Extra raw `llama-server` flags |

The proxy reads `BACKEND` (default `http://127.0.0.1:8081`).

### Models
Gemma 4 26B-A4B It, GGUF Q8_0 (26.9 GB, 128 experts / 8 active). Only the bundled model has been run. Engineering notes and experiments are in [`LOG.md`](LOG.md).

<details>
<summary>Candidate models >24 GB (not tested)</summary>

| Hugging Face repo | File | Approx. size |
|---|---|---|
| `ggml-org/gemma-4-26B-A4B-it-GGUF` | `gemma-4-26B-A4B-it-Q8_0.gguf` | ~27 GB |
| `Qwen/Qwen3-30B-A3B-GGUF` | `Qwen3-30B-A3B-Q8_0.gguf` | ~32 GB |
| `mlx-community/Qwen3-30B-A3B-8bit` | MLX 8-bit folder | ~32 GB |

Sizes are estimates. Download with `huggingface-cli download <repo> --include "<file>" --local-dir models/`.
</details>

## Performance
Apple M5, 24 GB RAM, llama.cpp b12359 Metal, Q8_0:

| Config | Decode tok/s (3 runs) | RSS | Swap |
|---|---|---|---|
| `-ngl 99 -ncmoe 14` (repacked) | 4.7 | 14.4 GB | +6.6 GB |
| `-cmoe --no-repack -t 8` (**current**) | 14.2 / 16.1 / 17.8 | 17.4 GB | flat |

- Root cause of the early swap growth: CPU weight repacking made anonymous copies of expert weights. `--no-repack` keeps them as mmap'd file pages.
- The OS page cache keeps frequently routed ("hot") experts in RAM and evicts cold ones. Speed rises after warm-up; the first request is slow.
- The ~18–20 tok/s target was not met. The 26.9 GB file exceeds RAM, so the ceiling is SSD-bound. Requantizing to a smaller format was rejected because the model must stay Q8_0.

Full benchmark tables: [`bench/RESULTS.md`](bench/RESULTS.md). Reproduce with `bench/run.sh <label> <llama-server args>`.

## Project Structure
```
.
├── run.sh          # starts llama-server (8081) + proxy (8080)
├── stop.sh         # stops both
├── server.py       # aiohttp UI + /v1 proxy
├── static/
│   └── index.html  # chat UI (single file)
├── bench/
│   ├── run.sh      # llama-server throughput/swap benchmark
│   ├── bw.py       # memory bandwidth probe (numpy)
│   └── RESULTS.md  # benchmark results
├── LOG.md          # engineering log of decisions and experiments
├── models/         # GGUF/MLX weights (gitignored)
└── venv/           # Python env (gitignored)
```

## Troubleshooting
- `kIOGPUCommandBufferCallbackErrorOutOfMemory` in `.tmp/backend.log`: increase `NCMOE`.
- Empty replies: raise `max_tokens`; the model's reasoning used the budget.
- Port busy: run `./stop.sh`.
- Logs: `.tmp/backend.log`, `.tmp/server.log`.

## Roadmap
- [ ] Benchmark a smaller quant (e.g. Q4_K_M) for full GPU residency and compare tok/s
- [ ] Add an automated smoke test for `/v1/models` and streaming chat

## License
MIT. See [LICENSE](LICENSE).

## Contact
Rohan Agarkar · [GitHub](<!-- TODO: link -->) · [LinkedIn](<!-- TODO: link -->)
