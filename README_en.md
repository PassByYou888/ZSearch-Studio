# ZSearch Studio
> Chinese version: [README.md](README.md) | English version: [README_en.md](README_en.md)

**A standalone Windows desktop AI deep-search tool: a native Lazarus + FPC UI, 11 self-built search plugins, search-while-crawling, a feedback filter, and a local LLM deployed automatically via a bundled Z-AgentHub runtime. MIT licensed.**

## What this repository is for

- **Deep retrieval when a single search is not enough**: aggregates Bing, 360, Quark, GitHub, arXiv, Hacker News, Stack Overflow, LimeTorrents and a magnet meta-search plugin (Baidu and DuckDuckGo are optional), with site-scoped deep search, query rewriting and multiple query variants.
- **Local LLM first**: the default compute source is a local `qwen3-4b-instruct-2507` Q8_0 GGUF model, so rewriting, relevance judging and cited answers stay on your machine. A DeepSeek endpoint can be configured as an alternative.
- **Search + crawl + feedback loop**: parallel multi-engine recall, concurrent page fetching, BM25 plus optional embedding rerank, then a second-pass filter using intent classification, term coverage, required/excluded words, minimum score, optional AI judging and useful/irrelevant feedback learning. Results are labeled as info, document, file, movie, video or software.
- **Installer and source**: a Windows installer (7z SFX, per-user, no administrator rights) whose launcher deploys the bundled Z-AgentHub runtime, downloads the local model with resume support, starts the local inference server and opens the desktop tool.
- **Portable and hackable**: the UI only needs Lazarus LCL; `core/` uses only the Python standard library; the Z-AgentHub runtime is a pinned snapshot under `vendor/z-agenthub/`.

### Typical uses

- You need documents, tutorials, papers, software or magnet links and ordinary result pages are too shallow.
- You want query rewriting and summaries handled by a local model instead of an online service.
- You want to type a request into one desktop program and receive a search report.
- You want to embed the search engine into your own tool or service through `core/` and the prefix-style CLI.

## Repository layout

```text
src/                  Lazarus/FPC desktop app (.lfm + .pas pairs)
launcher/             Lazarus/FPC launcher with first-run progress and model download
core/                 stdlib-only Python search engine, 11 plugins and search_cli.py
runtime/bootstrap.py  deploys Z-AgentHub, downloads the model, starts inference, writes config
vendor/z-agenthub/    bundled Z-AgentHub runtime snapshot (search subsystem removed)
installer/            install scripts and 7z SFX configuration
tools/                build scripts: compile, assemble payload, build installer
docs/                 user guide, UI design notes, search guide and real screenshots
```

## Quick start

### Installer

1. Download `ZSearchStudio-Setup-1.0.0.exe` from Releases and run it (installs per user by default).
2. Open **ZSearch Studio** from the Start Menu or desktop. The launcher deploys the bundled Z-AgentHub runtime, checks or downloads the local model (about 4.0 GB, resumable), starts local inference and writes the app config.
3. The main window opens automatically. The first launch needs network access; after that searching and filtering work offline (search engines themselves still need network).

### Build from source

```powershell
lazbuild --build-all src\zsearch.lpi
lazbuild --build-all launcher\zsearch.launcher.lpi
```

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1 `
  -Version 1.0.0 `
  -PythonZip tools\.cache\python-3.12.9-embed-amd64.zip `
  -LlamaDir tools\.cache\llama-cpu
```

### Run the search core CLI

```powershell
python core\search_cli.py --config core\zsearch.config.example.json status
python core\search_cli.py --config core\zsearch.config.example.json search "Lazarus FPC tutorial" --engines bing,so360,quark --limit 5
python core\search_cli.py --config core\zsearch.config.example.json ai "What is the Python GIL" --fetch-top 3 --top-k 6
python core\search_cli.py --config core\zsearch.config.example.json site https://docs.python.org "asyncio event loop" --max-pages 8
```

The desktop executable also supports headless modes: `zsearch.exe --cli --query="..." --provider=local --out=result.json`, `--selftest`, `--smoke`, `--live="..." --shot=live.bmp`.

## Plugins and feedback filter

- Built-in plugins: `bing`, `so360`, `quark`, `baidu` (off by default, cookie configurable), `duckduckgo`, `github`, `arxiv`, `hackernews`, `stackoverflow`, `limetorrents`, `magnet_meta`.
- All plugins live in `core/search_plugins/` and use only `urllib` plus regex parsing. Adding an engine means subclassing `SearchPlugin` and appending it to `builtin_plugins()`.
- Three compute sources: local model (default), DeepSeek API, or rule-only. If the local model is unavailable the pipeline falls back to rule rewriting and term-coverage scoring without aborting.
- Output kinds: info, document, file, movie, video, software; site-scoped deep search, include/exclude words, minimum score, fetch top-N, export and feedback history are supported.

## Runtime and boundaries

- The installer targets Windows x64 and installs under the current user profile. It contains `runtime/python` (embedded Python), `runtime/llama/cpu` (self-built llama.cpp server) and `vendor/z-agenthub`.
- The bootstrap reuses an existing model through `ZSEARCH_MODEL_PATH` (for example an LM Studio model directory); otherwise it downloads `lmstudio-community/Qwen3-4B-Instruct-2507-GGUF` from ModelScope and falls back to the HuggingFace mirror.
- If a compatible local inference server already listens on `127.0.0.1:1234`/`12345`, the bootstrap reuses it; otherwise it starts the bundled `llama-server` and writes `app/zsearch.config.json`.
- Application data lives under `%LOCALAPPDATA%\ZSearchStudio` (Z-AgentHub runtime, model, logs).

## Status and limits

- Verified: full Lazarus 4.8 / FPC 3.2.2 build of the app and launcher on Windows x64; Python 3.14 core CLI plugin listing and offline unit tests; installer script and 7z SFX installation; local model loading and a session through the bootstrap.
- Cross-platform: written with Lazarus/FPC, tested on Windows x64 only; Linux and macOS are untested.
- Baidu and some magnet mirrors may be unavailable due to verification pages or network conditions; a failing engine is reported in `errors` and does not stop others.
- Answer quality depends on the chosen local model and available memory/VRAM. GPU acceleration requires a Vulkan/CUDA llama.cpp build; the default installer bundles the CPU build.
- This project does not bypass laws or platform rules. It performs aggregated retrieval, query variants, on-site crawling and local filtering; follow target-site terms and local laws.


## Screenshots

First-run bootstrap (deploys the bundled runtime, checks/downloads the model, launches the app):

![First-run bootstrap](docs/images/zsearch-launcher.png)

Main window, light and dark themes:

![Main window light](docs/images/zsearch-studio-light.jpg)

![Main window dark](docs/images/zsearch-studio-dark.jpg)

Settings, result detail and run log:

![Settings](docs/images/zsearch-studio-settings.jpg)

![Result detail](docs/images/zsearch-studio-detail.jpg)

![Run log](docs/images/zsearch-studio-log.jpg)

Multi-engine aggregation and in-site deep search:

![Multi-engine aggregation](docs/images/search-multi-engine.jpg)

![In-site deep search](docs/images/search-site-deep.jpg)

![AI answer with citations](docs/images/search-ai-answer.jpg)

## License

MIT License, see [LICENSE](LICENSE). The bundled Z-AgentHub runtime snapshot is also MIT licensed; llama.cpp is MIT licensed.

## About the author

老张 (QQ: 600585). Built so individuals can own a local, explainable deep-search loop that is not easily blocked by a single keyword refusal. Issues and PRs are welcome; compile and verify before adopting.

Maintained since 2026.