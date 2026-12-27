# ZSearch Studio 1.4.0
> Chinese version: [README.md](README.md) | English version: [README_en.md](README_en.md)

**A standalone Windows desktop AI deep-search tool: native Lazarus/FPC UI with Ember & Slate themes, a first-run wizard that lets you pick and auto-download a local model profile, 14 self-built search plugins, bundled zWiki-LF integration, all six Z-series crawlers for augmented crawling, an Agent that autonomously plans sources and queries, search-while-crawling, a feedback filter, local text + vision models auto-deployed through a bundled Z-AgentHub runtime, and AI image search / reverse image lookup. MIT licensed.**

## What this repository is for

## Highlights in 1.4

- **Redesigned first-run wizard (Ember & Slate)**: the launcher no longer silently downloads both models. You first choose **Standard (text + vision, ~7 GB)**, **Text only (~4 GB)** or **Rules only (zero download, instant start)**; the launcher then deploys the bundled Z-AgentHub runtime, downloads only what your choice needs, starts local inference and opens the app. Rules-only writes `provider: "off"` and can be switched to a local model later in Settings.
- **Installer aligned with Z-AgentChat**: now uses the same Inno Setup 7 modern wizard style (per-user install, no admin, brand icon, Start Menu / Desktop / manual shortcuts, standard uninstall entry) instead of 7z SFX scripts.
- **Still a standalone project**: ZSearch Studio runs independently of Z-AgentChat while keeping the "对话联动" button and `--prefill` bridge; Z-AgentChat 3.2 also auto-discovers a separately installed ZSearch Studio.
- **Installer-only release**: `ZSearchStudio-Setup-1.4.0.exe` is the Windows x64 standalone installer. Public Releases publish the installer only, with no portable archive.

### Delivered in 1.3

- **Two-way integration with Z-AgentChat**: the top bar adds a "对话联动" button that opens Z-AgentChat with the current query as `--prefill`. Z-AgentChat 3.2's "联网·自动 / 总是 / 关闭" chip decides whether a message needs the web; when it does, it calls this app's local CLI, engine pool, crawler and feedback filter, then injects numbered sources and a "已联网搜索 · N 条来源" badge back into the answer. Clicking the badge reopens ZSearch Studio with the query.
- **Unified Ember & Slate light/dark themes**: ZSearch Studio and Z-AgentChat now share the ember-orange palette on warm paper / warm black surfaces, with the main window, result cards, detail pane and settings form redrawn as `.lfm + .pas` pairs.


- **Brand icon and bundled manual**: code-drawn standalone icon set (multi-size `.ico` 16–256 + 512 PNG) embedded into the main and launcher executables at compile time; Start Menu, Desktop, uninstall entry and Apps & Features all show the brand icon; the installer bundles `docs\USER_MANUAL_zh.pdf`, promo images in `assets\branding\`, and a Start Menu manual shortcut.
- **Agent auto search (1.2 headline)**: type what you want and leave "Agent 自动规划" checked; a local or DeepSeek model acts as the Agent — it detects the intent and expected result types, picks which plugins to query, writes the query variants, reviews coverage after round one, runs supplementary retrieval when needed, fetches pages, filters, and composes a cited answer.
- **Diverse result shapes**: every result is classified as document, file, plain text, URL, list, image, video, magnet, code, paper or web page (11 types). Cards and detail show a content-type badge and a viewing hint; the toolbar filter can narrow by type; the answer is organized appropriately (named list with links, checklist, conclusion), keeping `[n]` citations.
- **Deep retrieval that takes another route when the first attempt fails**: the desktop app bundles 14 self-built plugins — Bing, 360, Quark, Baidu, DuckDuckGo (optional), GitHub, arXiv, Hacker News, Stack Overflow, LimeTorrents, magnet meta, Baidu Images, Bing Images and Baidu Shitu (reverse image search). It supports site-scoped deep search, query rewriting and multiple variants.
- **Local models first, avoiding online-model keyword refusals**: by default `qwen3-4b-instruct-2507` (Q8_0 GGUF) runs locally for Agent planning, query rewriting, relevance checks and cited answers; DeepSeek API or rule-only mode are also supported.
- **AI image search / reverse image lookup**: pick or attach a photo; the local vision model (default `qwen3-vl-4b-instruct`) decomposes it into summary, subject, scene, in-image text, style clues, keywords and several search queries. The tool then auto-selects image plugins, recalls web/image/reverse-image results in parallel, caches thumbnails for inline preview in the detail pane, and produces a cited AI answer.
- **Search-while-crawling + feedback filter loop**: parallel recall, concurrent page fetching, BM25 and optional vector rerank, then intent classification, term coverage, include/exclude words, minimum score, optional AI re-judging and useful/irrelevant feedback learning, with output kinds info, document, file, movie, video and software.
- **Redesigned UI following the upgraded Z-Studio 2.12 visual system**: semantic color palette, sidebar + card layout, custom-drawn rounded cards and buttons, light/dark themes, and a four-card settings window (text model, vision model, search & crawl, engine credentials), all maintained as `.lfm` + `.pas` pairs.
- **Installer and source in one repo**: Windows Inno Setup 7 installer installs per-user without admin rights; the Lazarus first-run wizard offers three model profiles, deploys Z-AgentHub, downloads the selected models, starts local inference, then opens the app.
- **Portable and hackable**: the desktop app only depends on Lazarus LCL; `core/` uses only the Python standard library; Z-AgentHub is pinned under `vendor/z-agenthub/`.

### Typical uses

- Deep results for docs, tutorials, papers, software and magnet resources where the first search page is too thin.
- Identify a photo/screenshot and find its source, matching product or similar images.
- Keep queries, images and fetched pages on local models instead of online LLM APIs.
- Use the search core from your own tools through the prefix-style CLI in `core/`.

## Repository layout

```text
src/                  Lazarus/FPC desktop app (.lfm + .pas pairs; vision + custom controls units)
launcher/             Lazarus/FPC first-run wizard (model profile choice, download progress, start app)
core/                 Python stdlib search kernel, 11 text plugins and CLI (search_cli.py)
runtime/bootstrap.py  Local bootstrap: Z-AgentHub, profile-based model download, inference, config
vendor/z-agenthub/    Bundled Z-AgentHub runtime snapshot (search subsystem removed)
installer/            Inno Setup 7 script (ZSearchStudio.iss) and icon assets
tools/                Build scripts: compile, icon/version resources, stage payload, invoke ISCC
docs/                 User guide, UI design, search guide and real screenshots
src/zsearch.lpi       Main project; launcher/zsearch.launcher.lpi is the launcher project
```

## Quick start

### Installer

1. Download `ZSearchStudio-Setup-1.3.0.exe` from Releases and run it (installs per user by default).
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
  -Version 1.3.0 `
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

The desktop executable also accepts headless flags: `--cli --query="..." --provider=local --out=result.json` (Agent mode by default; `--manual` restores manual sources/types, `--agent` forces Agent), `--selftest`, `--smoke`, `--live="..." --shot=live.bmp`, and `--auto-image=<path> --shot=find.bmp --tab=answer|detail|log`.

## Plugins and feedback filter

- Desktop plugins (14): `bing`, `so360`, `quark`, `baidu` (often needs Cookie), `duckduckgo` (off by default; often unreachable from mainland networks), `github`, `arxiv`, `hackernews`, `stackoverflow`, `limetorrents`, `magnet_meta`, `baidu_image`, `bing_image`, `baidu_shitu`.
- All desktop plugins are native Pascal using WinHTTP and regex parsing, with no third-party search SDK.
- Compute source: local model (default), DeepSeek API, or rule-only. If the local model is unavailable, the pipeline degrades to rule rewriting and lexical scoring instead of failing.
- Vision model is configured separately (default `http://127.0.0.1:1234/v1`, `qwen3-vl-4b-instruct`) in the settings window's Vision Model card, with connection test and model discovery.
- Result shapes (1.2): document, file, plain text, URL, list, image, video, magnet, code, paper, web page; a toolbar "形态" filter narrows by type, card and detail show a content-type badge and viewing hint. Image mode keeps image items and selects the first image item with a cached thumbnail; the detail pane shows preview, direct image URL and source.
- Agent decisions are fully visible: log and answer header record intent, scheduled sources, query steps and purposes, fetched pages, expected/actual result shapes. If the model is unavailable the planner falls back to deterministic rules while keeping the original request as the first query. Uncheck "Agent 自动规划" to return to manual type/source/variant control.
- `core/` keeps 11 text plugins for CLI and reuse; the 1.2 desktop 14-plugin set, Agent search and AI image search live in `src/`.

## Z-Series crawler augmentation

- **All six Z-series crawlers are integrated**: `zCrawl-LF` (Scrapy deep crawl), `zScrapling-LF` (page fetch / anti-bot), `zTrafilatura-LF` (main-text extraction), `zYtDlp-LF` (video-site lookup/search), `zColly-LF` (same-domain multi-page crawl) and `zKatana-LF` (link/endpoint discovery). `core/zcrawler_bridge.py` (Python standard library only) orchestrates them as child processes.
- **Automatic selection by search goal**: after search recall and body fetching, the pipeline infers the target (movie/file/software/document/image/info) from intent and result types and dispatches the suitable crawlers from top-ranked HTTP seeds concurrently. Candidate links from level-1 pages feed a level-2 follow-up (e.g. movie search → detail page → extract magnets and direct links → HTTP HEAD/Range probe confirms downloadable, magnets marked downloadable). Items are labelled `爬虫[Name] 第N级 · ...` and merged into ranking/filtering; external callers (Z-AgentChat / CLI) stay unaware and just receive enhanced results.
- **Switches and conditions**: the sidebar card "Z 系爬虫 · 增强抓取" has the master switch ("启用爬虫（按搜索目的自动调度）") and six crawler checkboxes; the "爬虫条件" dialog configures depth (1–2), max pages (2–30), per-crawler timeout (5–90 s), download verification, crawler suite root and Python interpreter, plus a one-click "探测爬虫环境" probe. Persisted in `zsearch.config.json` as `crawler_enabled`, `crawlers`, `crawler_depth`, `crawler_max_pages`, `crawler_timeout_sec`, `crawler_download_probe`, `crawler_root`, `crawler_python`.
- **Auto discovery**: crawler root resolves via `crawler_root` → `ZSEARCH_CRAWLER_ROOT` / `Z_CRAWLER_ROOT` → `crawlers\` next to the exe → common development drive roots auto-detected (containing the crawler repositories); Python resolves via `crawler_python` → `ZSEARCH_CRAWLER_PYTHON` → `runtime\python\python.exe` → `PATH`. A missing or failing crawler is logged and skipped, never blocking the search.
- **CLI**: `zsearch.exe --cli ...` accepts `--crawler` / `--no-crawler`, `--crawlers=zcrawl,zcolly`, `--crawler-depth=1|2`, `--crawler-pages=N`, `--crawler-timeout=sec`, `--download-probe` / `--no-download-probe`, `--crawler-root=dir`, `--crawler-python=path`; JSON output adds `crawler_enabled`, `crawlers_cfg`, `crawler_depth`, `crawler_max_pages`, `crawler_timeout_sec`, `crawler_download_probe` and per-crawler `engines` stats (`Z 系爬虫 · zColly：✓ N 条 · Xms` in the log).

## Runtime & installation notes

- Windows x64, per-user install; bundles `runtime/python` (embedded Python), `runtime/llama/cpu` (llama.cpp server) and `vendor/z-agenthub`.
- `ZSEARCH_MODEL_PATH` / `ZSEARCH_VISION_MODEL_PATH` / `ZSEARCH_VISION_MMPROJ_PATH` reuse existing local models (for example LM Studio files); otherwise models are downloaded from ModelScope with HuggingFace mirror fallback.
- Existing compatible local inference on `127.0.0.1:1234`/`12345` is reused; otherwise the bundled `llama-server` starts text inference (CPU fallback / Vulkan GPU) and vision inference with `--mmproj`, then writes `app/zsearch.config.json`.
- App data lives in `%LOCALAPPDATA%\ZSearchStudio`.

## Status & boundaries

- Verified 1.4.0 on Windows x64: `ZSearchStudio-Setup-1.4.0.exe` (Inno Setup 7) silent install succeeded with uninstall registry `DisplayName=ZSearch Studio`, `DisplayVersion=1.4.0` and `DisplayIcon` pointing to the brand icon; installed copy `--selftest` and `--smoke` both exit 0; rules-only bootstrap wrote `provider: "off"` and skipped model downloads; first-run Ember & Slate wizard screenshot reviewed. The 1.2.0 offline records (48/48 selftest, 33/33 smoke, live local-model Agent and AI image search) still apply; built on Windows x64 with Lazarus 4.8 / FPC 3.2.2; the 1.1 local vision AI image search record (about 3 s analysis, about 13 s end-to-end) still applies.
- Cross-platform: written in Lazarus/FPC but only tested on Windows x64; Linux/macOS untested.
- Baidu web and some magnet mirrors may hit verification walls; a failing engine is logged without blocking others.
- Answer quality depends on the chosen local model and RAM/VRAM; GPU acceleration requires a llama.cpp build with Vulkan/CUDA, while the installer ships the CPU build by default.
- The project does not bypass laws or platform restrictions; it performs aggregation, query variants, page fetching, image search and local filtering. Follow target-site terms and local laws.

## User manual and brand assets

- Manual: Chinese PDF [docs/USER_MANUAL_zh.pdf](docs/USER_MANUAL_zh.pdf) · editable HTML [docs/USER_MANUAL_zh.html](docs/USER_MANUAL_zh.html) · Markdown [docs/USER_MANUAL_zh.md](docs/USER_MANUAL_zh.md)
- Brand icons are drawn purely in code by `tools/make_brand_assets.py` (Pillow + numpy, no AI image model): `assets/branding/zsearch-studio.ico`, `zsearch-studio-512.png`, `zsearch-studio-256.png` and an icon size sheet.
- Compile-time embedding: `tools/build_resources.ps1` runs `windres` to build `src/zsearch.res` (icon + VERSIONINFO) and `launcher/zsearch.launcher.res` (icon + manifest + VERSIONINFO), linked into the executables via `{$R}`.
- Installer branding: `installer/ZSearchStudio.iss` sets the brand icon through `SetupIconFile` / `UninstallDisplayIcon` and `[Icons]` for the installer, Start Menu, Desktop, manual and uninstall entry; Inno Setup writes the standard uninstall registry entry, with no 7z SFX or `rcedit` step.
- Promo images: `assets/branding/zsearch-studio-hero-1600x900.png`, `assets/branding/zsearch-studio-promo-1200x630.png`.

## Screenshots

First-run launcher:

![First-run launcher](docs/images/zsearch-launcher.png)

1.2 live Agent auto search (one request, Agent-planned sources and queries, follow-up retrieval, cited answer; detail shows content type and viewing hint):

![Agent search answer](docs/images/zsearch-agent-answer.jpg)

![Agent search detail](docs/images/zsearch-agent-detail.jpg)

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

## Z-Series Tool System and Repository Links

- Base of the tool system: Z-AgentHub (including the Z-AgentHub RAG information support subsystem).
- Tools that depend on Z-AgentHub: Z-AgentHub RAG, Z-AgentChat, ZSearch Studio, zWiki-LF.
- Layering: Z-AgentChat is the top-level application; below it sits ZSearch Studio in the middle; the base is Z-AgentHub (with RAG).
- Retrieval chain: when Z-AgentChat triggers a search, it forwards the request to ZSearch Studio; ZSearch Studio decides by environment whether to search zWiki-LF, and forwards the query to Z-AgentHub RAG at the same time.
- This repository: This repository is the middle-layer search tool of the Z-series tool system; called by Z-AgentChat, it searches zWiki-LF automatically by environment and also forwards the query to Z-AgentHub RAG; it depends on the Z-AgentHub base.

### Other Z-series tool repositories

- Z-Studio Desktop: https://github.com/PassByYou888/Z-Studio
- Z-AgentHub (with RAG): https://github.com/PassByYou888/Z-AgentHub
- Z-AgentChat: https://github.com/PassByYou888/Z-AgentChat
- Z-MediaStudio: https://github.com/PassByYou888/Z-MediaStudio
- Z.ImLang Studio: https://github.com/PassByYou888/Z-ImLang
- zCaption Studio (zCaption-LF): https://github.com/PassByYou888/zCaption-LF
- zWiki-LF: https://github.com/PassByYou888/zWiki-LF
- zFileTunnel-LF: https://github.com/PassByYou888/zFileTunnel-LF
- Z-Snap: https://github.com/PassByYou888/Z-Snap
- zSDCPP-LF (zSDStudio): https://github.com/PassByYou888/zSDCPP-LF
- zShell (remote execution studio): https://github.com/PassByYou888/zShell

## License

MIT License, see [LICENSE](LICENSE). The bundled Z-AgentHub snapshot is MIT licensed; llama.cpp is MIT licensed; Qwen3 models follow their respective open-source licenses.

## About

Maintained by Lao Zhang since 2026. Issues and PRs are welcome; please build and verify before adopting.