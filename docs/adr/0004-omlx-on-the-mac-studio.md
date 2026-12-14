# The Mac Studio serves models with oMLX, installed with Homebrew

The Mac Studio (M1 Max, 64 GB) serves local models to LiteLLM on the NAS with oMLX, not Ollama. oMLX comes from its own Homebrew tap, pinned as a flake input, and runs as a launchd daemon. Port 8000 needs oMLX's API key and admits only the NAS and loopback.

A benchmark on 11 December 2026 ran Qwen4-35B-A3B on both, one at a time, through the OpenAI API. oMLX 0.8.5 ran `mlx-community/Qwen4-35B-A3B-4bit`. Ollama 0.40.22 ran its NVFP4 MLX tags `qwen4:35b-a3b` and `qwen4:35b-a3b-dflash2-nvfp4`. Thinking was on, and long prompts were source code.

| Measure | oMLX | Ollama | Ollama `dflash2` |
|---|---|---|---|
| Decode, one short request (tok/s) | 80 | 40–47 | 40–50 |
| Prefill, new 8K-token prompt (tok/s) | 435 | 477 | 513 |
| Time to first token, new 26.5K-token prompt | 67 s | 61 s | 51 s |
| The same 26.5K-token prompt from the third turn on | 0.4 s | 0.2 s | 0.2–0.3 s |
| The same prompt after a server restart | 0.3 s | not measured | not measured |
| Four short requests at once, total (tok/s) | 121 | 74 | 60 |
| Four 7K-token requests at once, wall time | 77 s | 66 s | 65 s |

On the M1 Max, reading new prompts is the bottleneck for both, so reusing prompt prefixes matters most. oMLX keeps them on SSD across restarts as well as in memory. The quantizations differ: the M1 has no FP4 hardware, so part of oMLX's decode lead may come from the format rather than the server.

## Considered options

- **Ollama from nixpkgs:** already declared, but 0.40.15 has no MLX runtime and cannot run Qwen4, which needs 0.40.21. It was slower at decoding and with concurrent requests.
- **oMLX packaged in Nix:** it is not in nixpkgs, and it needs MLX, mlx-lm, mlx-vlm and dozens of Python packages at versions nixpkgs does not track.
- **oMLX from source in a virtualenv:** its dependencies are not pinned. The benchmark install broke on opentelemetry-api 1.46.0, which FastAPI's request telemetry could not call.
- **Splash:** official builds need an M3 or newer, and the M1 port is behind the version that supports Qwen4.

## Consequences

- Homebrew is on the Mac Studio, only for oMLX.
- The tap input is pinned by hand. Its formula on `main` carries release candidates, and from 9 December 2026 a first install without full Xcode asks y/N, which activation cannot answer.
- pip resolves oMLX's dependencies when the formula installs or upgrades, outside the seven-day cooldown (0003-seven-day-cooldown.md).
- Without full Xcode, oMLX builds without its native custom kernels. The benchmark ran without them too.
- oMLX needs its API key in a file before it starts (0002-secrets-only-in-1password.md).
- LiteLLM reaches the Studio by its LAN address, which therefore needs a DHCP reservation.
