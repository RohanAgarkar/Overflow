# Results (Apple M5, 24 GB, llama.cpp b12359 Metal)
| Model | Precision | Bandwidth (numpy copy) | Ceiling (if resident) | Config | Decode tok/s (3 runs) | Prefill tok/s | RSS | Swap |
|---|---|---|---|---|---|---|---|---|
| Gemma 4 26B-A4B It (MoE 128/8) | Q8_0, 26.9 GB | 111 GB/s | ~26 tok/s (~4.3 GB active/token) | -ngl 99 -fa on -c 4096 | GPU OOM (kIOGPU…OutOfMemory) | – | – | – |
| same | Q8_0 | | | -ncmoe 10 | GPU OOM | – | – | +7.9 GB |
| same | Q8_0 | | | -ncmoe 18 -c 4096 | 4.66 / 3.56 / 3.97 | ~1-2 (cold pages) | 11.1 GB | +7.9 GB |
| same (**kept**) | Q8_0 | | | -ncmoe 14 -c 2048 KV q8_0 | 4.67 / 4.69 / 4.37 (chat API 5.0-5.9) | ~1-2 | 14.4 GB | +6.6 GB |

Target 18-20 tok/s **NOT met**. Model file (26.9 GB) exceeds 24 GB RAM, so weights page from SSD every token; real ceiling is SSD-bound, not bandwidth-bound.

## Round 2 (still Q8_0, no requantization)
| Config | Decode tok/s (3x256) | RSS | Swap |
|---|---|---|---|
| -ncmoe 14 --no-repack | 8.45 / 7.09 / 7.70 | 14.3 GB | flat |
| -ncmoe 12 --no-repack | 8.08 / 3.96 / 10.87 | 14.2 GB | flat |
| -cmoe --no-repack -t 4 | 12.42 / 17.03 / 15.37 | 17.3 GB | flat |
| **-cmoe --no-repack -t 8 (kept)** | 14.23 / 16.14 / 17.77 | 17.4 GB | flat |
| -cmoe --no-repack -t 10 | 14.13 / 15.24 / 16.60 | 17.5 GB | flat |
| run.sh end-to-end via :8080 chat API (after warmup) | 15.5 / 20.2 / 20.7 | ~17.4 GB | flat (1349M used) |

How: repacking had made anonymous copies of the expert weights, which caused the swap growth. With `--no-repack` and every expert on the CPU via mmap, the macOS page cache keeps the frequently routed ("hot") experts in RAM and evicts only cold ones, so the model works even though the file is bigger than RAM. Speed rises as the cache warms; the first request after start is slower. Prefill is slow (~5-20 tok/s) on a cold cache.
