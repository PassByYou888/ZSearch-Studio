# ZSearch Studio 1.1
> Chinese version: [README.md](README.md) | English version: [README_en.md](README_en.md)

**A standalone Windows desktop AI deep-search tool: native Lazarus/FPC UI, 14 self-built search plugins, search-while-crawling, a feedback filter, local text + vision models auto-deployed through a bundled Z-AgentHub runtime, and AI image search / reverse image lookup. MIT licensed.**

## What this repository is for

- **Deep retrieval that takes another route when the first attempt fails**: the desktop app bundles 14 self-built plugins — Bing, 360, Quark, Baidu, DuckDuckGo (optional), GitHub, arXiv, Hacker News, Stack Overflow, LimeTorrents, magnet meta, Baidu Images, Bing Images and Baidu Shitu (reverse image search). It supports site-scoped deep search, query rewriting and multiple variants.
- **Local models first, avoiding online-model keyword refusals**: by default `qwen3-4b-instruct-2507` (Q8_0 GGUF) runs locally for query rewriting, relevance checks and cited answers; DeepSeek API or rule-only mode are also supported.
- **AI image search / reverse image lookup**: pick or attach a photo; the local vision model (default `qwen3-vl-4b-instruct`) decomposes it into summary, subject, scene, in-image text, style clues, keywords and several search queries. The tool then auto-selects image plugins, recalls web/image/reverse-image results in parallel, caches thumbnails for inline preview in the detail pane, and produces a cited AI answer.
- **Search-while-crawling + feedback filter loop**: parallel recall, concurrent page fetching, BM25 and optional vector rerank, then intent classification, term coverage, include/exclude words, minimum score, optional AI re-judging and useful/irrelevant feedback learning, with output kinds info, document, file, movie, video and software.
- **Redesigned UI following the upgraded Z-Studio 2.12 visual system**: semantic color palette, sidebar + card layout, custom-drawn rounded cards and buttons, light/dark themes, and a four-card settings window (text model, vision model, search & crawl, engine credentials), all maintained as `.lfm` + `.pas` pairs.
- **Installer and source in one repo**: Windows 7z SFX installer unpacks per-user without admin rights; the Lazarus launcher deploys Z-AgentHub, downloads/checks the local text and vision models, starts local inference, then opens the app.
- **Portable and hackable**: the desktop app only depends on Lazarus LCL; `core/` uses only the Python standard library; Z-AgentHub is pinned under `vendor/z-agenthub/`.

### Typical uses

- Deep results for docs, tutorials, papers, software and magnet resources where the first search page is too thin.
- Identify a photo/screenshot and find its source, matching product or similar images.
- Keep queries, images and fetched pages on local models instead of online LLM APIs.
- Use the search core from your own tools through the prefix-style CLI in `core/`.

## Repository layout

```text
src/                  Lazarus/FPC desktop app (.lfm + .pas pairs; vision + custom controls units)
launcher/             Lazarus/FPC first-run launcher (bootstrap progress, model download, start app)
core/                 Python stdlib search kernel, 11 text plugins and CLI (search_cli.py)
runtime/bootstrap.py  Local environment bootstrap: Z-AgentHub, text/vision models, inference, config
vendor/z-agenthub/    Bundled Z-AgentHub runtime snapshot (search subsystem removed)
installer/            Installer scripts and 7z SFX config
tools/                Build scripts: compile, stage payload, generate installer
docs/                 User guide, UI design, search guide and real screenshots
src/zsearch.lpi       Main project; launcher/zsearch.launcher.lpi is the launcher project
```

## Quick start

### Installer

1. Download `ZSearchStudio-Setup-1.1.0.exe` from Releases and run it (installs per user by default).
2. Launch **ZSearch Studio** from Start Menu or Desktop: the launcher deploys the bundled Z-AgentHub, checks/downloads the local text model (~4.0 GB) and vision model (~2.5 GB + 0.8 GB projector, resumable), starts local inference and writes config.
3. The main window opens when ready. Type a request to search, or click **AI 找图** and choose an image. First launch needs network; afterwards local inference is offline-capable (search engines and page fetching still need network).

### Build from source

```powershell
# Desktop app and launcher (Lazarus 4.8 / FPC 3.2.2)
lazbuild --build-all src\zsearch.lpi
lazbuild --build-all launcher\zsearch.launcher.lpi
```

```powershell
# Build Windows installer (needs 7-Zip, embedded Python zip and a llama.cpp Windows directory)
powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1 `
  -Version 1.1.0 `
  -PythonZip tools\.cache\python-3.12.9-embed-amd64.zip `
  -LlamaDir tools\.cache\llama-cpu `
  -SfxModule tools\cache\7zS.sfx
```

### Use the Python search core CLI

```powershell
python core\search_cli.py --config core\zsearch.config.example.json status
python core\search_cli.py --config core\zsearch.config.example.json search "Lazarus FPC tutorial" --engines bing,so360,quark --limit 5
python core\search_cli.py --config core\zsearch.config.example.json ai "What is the Python GIL" --fetch-top 3 --top-k 6
python core\search_cli.py --config core\zsearch.config.example.json site https://docs.python.org "asyncio event loop" --max-pages 8
```

The desktop executable also accepts headless flags: `--cli --query="..." --provider=local --out=result.json`, `--selftest`, `--smoke`, `--live="..." --shot=live.bmp`, and `--auto-image=<path> --shot=find.bmp --tab=answer|detail|log`.

## Plugins and feedback filter

- Desktop plugins (14): `bing`, `so360`, `quark`, `baidu` (often needs Cookie), `duckduckgo` (off by default; often unreachable from mainland networks), `github`, `arxiv`, `hackernews`, `stackoverflow`, `limetorrents`, `magnet_meta`, `baidu_image`, `bing_image`, `baidu_shitu`.
- All desktop plugins are native Pascal using WinHTTP and regex parsing, with no third-party search SDK.
- Compute source: local model (default), DeepSeek API, or rule-only. If the local model is unavailable, the pipeline degrades to rule rewriting and lexical scoring instead of failing.
- Vision model is configured separately (default `http://127.0.0.1:1234/v1`, `qwen3-vl-4b-instruct`) in the settings window's Vision Model card, with connection test and model discovery.
- Output kinds: info, document, file, movie, video, software. Image mode keeps image items and selects the first image item with a cached thumbnail; the detail pane shows preview, direct image URL and source.
- `core/` keeps 11 text plugins for CLI and reuse; the 1.1 desktop 14-plugin set and AI image search live in `src/`.

## Runtime & installation notes

- Windows x64, per-user install; bundles `runtime/python` (embedded Python), `runtime/llama/cpu` (llama.cpp server) and `vendor/z-agenthub`.
- `ZSEARCH_MODEL_PATH` / `ZSEARCH_VISION_MODEL_PATH` / `ZSEARCH_VISION_MMPROJ_PATH` reuse existing local models (for example LM Studio files); otherwise models are downloaded from ModelScope with HuggingFace mirror fallback.
- Existing compatible local inference on `127.0.0.1:1234`/`12345` is reused; otherwise the bundled `llama-server` starts text inference (CPU fallback / Vulkan GPU) and vision inference with `--mmproj`, then writes `app/zsearch.config.json`.
- App data lives in `%LOCALAPPDATA%\ZSearchStudio`.

## Status & boundaries

- Verified on Windows x64 with Lazarus 4.8 / FPC 3.2.2: full build, `--selftest` all PASS, `--smoke` 23/23 PASS, real local vision-model AI image search (about 3 s analysis, about 13 s end-to-end) returning Baidu Shitu matching products and similar images.
- Cross-platform: written in Lazarus/FPC but only tested on Windows x64; Linux/macOS untested.
- Baidu web and some magnet mirrors may hit verification walls; a failing engine is logged without blocking others.
- Answer quality depends on the chosen local model and RAM/VRAM; GPU acceleration requires a llama.cpp build with Vulkan/CUDA, while the installer ships the CPU build by default.
- The project does not bypass laws or platform restrictions; it performs aggregation, query variants, page fetching, image search and local filtering. Follow target-site terms and local laws.

## Screenshots

First-run launcher:

![First-run launcher](docs/images/zsearch-launcher.png)

Redesigned main window (light / dark, Z-Studio 2.12 visual language):

![Main window light](docs/images/zsearch-studio-light.jpg)

![Main window dark](docs/images/zsearch-studio-dark.jpg)

AI image search live run (local vision model decomposes a mug photo, searches web/images/Baidu Shitu and answers with citations):

![AI image search answer](docs/images/zsearch-ai-image-answer.jpg)

![AI image search detail with preview and matching product](docs/images/zsearch-ai-image-detail.jpg)

Settings, result detail and run log:

![Settings](docs/images/zsearch-studio-settings.jpg)

![Result detail](docs/images/zsearch-studio-detail.jpg)

![Run log](docs/images/zsearch-studio-log.jpg)

Core search pipeline records (Python `core/` CLI and earlier release records):

![Multi-engine aggregation](docs/images/search-multi-engine.jpg)

![Site-scoped deep search](docs/images/search-site-deep.jpg)

![Cited AI answer](docs/images/search-ai-answer.jpg)

## License

MIT License, see [LICENSE](LICENSE). The bundled Z-AgentHub snapshot is MIT licensed; llama.cpp is MIT licensed; Qwen3 models follow their respective open-source licenses.

## About

Maintained by Lao Zhang since 2026. Issues and PRs are welcome; please build and verify before adopting.