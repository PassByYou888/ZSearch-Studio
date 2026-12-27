# ZSearch Studio 1.5.0
> 中文版：[README.md](README.md) | English version: [README_en.md](README_en.md)

**一个独立的 Windows 桌面 AI 深度搜索工具：Lazarus + FPC 原生界面 + Ember & Slate 双主题 + 首次启动自选本地模型配置并自动下载 + 14 个自研搜索插件 + 默认接入本机 zWiki-LF 知识库 + 集成 Z 系六大爬虫增强抓取 + Agent 自动选源改写 + 边搜边爬 + 反馈过滤器 + 本地文本/视觉大模型（经内置 Z-AgentHub 运行环境自动部署）+ AI 找图/以图搜图 + 与 Z-AgentChat 双向对话联动，MIT 许可证。**

![ZSearch Studio 主视觉](assets/branding/zsearch-studio-hero-1600x900.png)

## 这个仓库有什么用

## 1.5 更新重点

- **本机 zWiki-LF 默认知识源**：每次搜索前自动探测 `http://127.0.0.1:8790/api/health`（可用环境变量 `ZWIKI_URL` 或配置 `wiki_url` 覆盖，`wiki_enabled: false` 可关闭）。Wiki 在线时先检索 `/api/search`（FTS5 trigram + 自然语言多词覆盖过滤），把命中的 Wiki 页面以「本地 Wiki 文档」类型注入召回队列，再补充公共搜索引擎；离线时不影响原有搜索。
- **Wiki 结果走完整闭环**：Wiki 命中同样经过 RRF 排序、正文抓取与规则/AI 反馈过滤，并在评分中享有本地知识源优先加权；日志与 `engines` 明细会显示「本地 Wiki：N 条 · Xms」。
- **与 zWiki-LF 0.8.0 协同**：Wiki 的文档转换中心可把 Word / PDF / PPT / Excel / HTML 等文档批量转为 Markdown 页面，ZSearch 随即可以检索这些页面。
- **版本与安装包**：`ZSearchStudio-Setup-1.5.0.exe` 为 Windows x64 独立安装程序；对外 Release 只发布安装程序，不提供便携压缩包。

### 1.4 已交付能力

- **首启向导重做（Ember & Slate）**：启动器不再自动静默下载两款模型，而是先让用户选择「标准模式（文本 + 视觉，约 7 GB）」「仅文本模式（约 4 GB）」或「纯规则模式（零下载、立即进入）」，再自动部署内置 Z-AgentHub 运行时、按选择下载模型、拉起本地推理并打开主界面。纯规则模式把配置直接写为 `provider: "off"`，随时可在设置中切换为本地模型。
- **安装器与 Z-AgentChat 统一**：改为与 Z-AgentChat 同风格的 Inno Setup 7 现代向导（当前用户安装、无需管理员、品牌图标、开始菜单 / 桌面快捷方式 / 使用手册入口 / 标准卸载项），不再使用 7z SFX 自解压脚本。
- **保持独立工程**：ZSearch Studio 独立运行，不依赖 Z-AgentChat；同时保持「对话联动」按钮与 `--prefill` 双向衔接，Z-AgentChat 3.2 也会自动发现独立安装的 ZSearch Studio。
- **版本与安装包**：`ZSearchStudio-Setup-1.5.0.exe` 为 Windows x64 独立安装程序；对外 Release 只发布安装程序，不提供便携压缩包。

### 1.3 已交付能力

- **与 Z-AgentChat 双向联动**：顶栏「对话联动」按钮可把当前输入作为 `--prefill` 带入 Z-AgentChat；Z-AgentChat 3.2 在对话中按「联网·自动 / 总是 / 关闭」判断是否联网，需要时自动调用本工具的本机 CLI、引擎池、爬虫与过滤链，把来源、编号引用与「已联网搜索 · N 条来源」徽标回注回答；点击徽标可反向打开 ZSearch Studio 并继续检索。
- **统一 Ember & Slate 双主题**：ZSearch Studio 与 Z-AgentChat 共用余烬橙 + 暖羊皮纸 / 暖黑语义色板，主界面、结果卡片、详情与设置窗体整体重绘，保持 `.lfm + .pas` 成对维护。
- **品牌图标与开箱手册**：代码绘制独立品牌图标（16–256 多尺寸 `.ico` / 512 PNG），编译时嵌入主程序与启动器 exe，安装后的开始菜单、桌面、卸载项与「应用和功能」均显示自有图标；安装包内置 `docs\USER_MANUAL_zh.pdf` 使用手册与 `assets\branding\` 宣传图，开始菜单提供「ZSearch Studio 使用手册」入口。
- **Agent 自动搜索**：用户只需在输入条写下要找什么，勾选「Agent 自动规划」后由本地或 DeepSeek 模型充当 Agent：先判断意图与期望结果形态，自主决定从哪些插件、用哪几条改写检索式分别搜索，首轮覆盖不足时自动复盘并执行补充检索，再并发抓取正文、过滤、整理为可直接使用的回答。
- **多样化结果形态**：每条结果自动归为文档、文件、纯文本、URL、列表、图片、视频、磁力、代码、论文、网页 11 类；卡片与详情显示「内容类型」和「查看建议」，顶部可按形态筛选，回答会按名称/链接列表、清单或结论等合适形态组织，并保留 `[编号]` 引用。
- **面向“搜不到就换条路”的深度检索**：桌面端内置 14 个自研插件——必应、360、夸克、百度、DuckDuckGo（可选）、GitHub、arXiv、Hacker News、Stack Overflow、LimeTorrents、磁力镜像、百度图片、必应图片、百度识图；支持指定站点深搜、关键词改写与多轮变体。
- **本地大模型优先，绕开在线模型的关键词拒绝**：默认使用本机 `qwen3-4b-instruct-2507`（Q8_0 GGUF），Agent 规划、查询改写、相关性判定、带引用回答全部在本机完成；也支持配置 DeepSeek 在线接口作为计算源。
- **AI 找图 / 以图搜图**：上传或选择一张照片，本机视觉模型（默认 `qwen3-vl-4b-instruct`）先把图片拆成概述、主体、场景、图中文字、风格线索、关键词与多条检索式；随后自动勾选图片插件，多引擎并行召回网页、图片与百度识图同款/相似图，缓存缩略图并在详情页直接预览，最后给出带引用的 AI 回答。
- **边搜边爬 + 反馈过滤闭环**：多引擎召回后并发抓取正文，经 BM25 与可选向量重排，再由意图分类、词覆盖、必须/排除词、最低分、AI 二次判定和“有用/不相关”反馈学习做二次过滤，最后按信息、文档、文件、电影、视频、软件等类型输出。
- **按升级 UI 工艺重做界面**：Z-Studio 2.12 语义色板、侧栏 + 卡片式主界面、自绘圆角卡片与按钮、浅色/深色双主题，设置窗体拆成「计算源 / 视觉模型 / 搜索与抓取 / 引擎凭证」四张卡片，全部用 `.lfm + .pas` 成对维护。
- **成品安装包与源码双交付**：提供 Windows 独立安装程序（Inno Setup 7，当前用户目录安装，无需管理员权限）；首次启动由 Lazarus 启动器展示三种模型配置，按选择自动部署内置 Z-AgentHub 运行环境、下载模型并拉起本地推理服务，就绪后打开主界面。
- **可独立传播、可裁剪、可二次开发**：桌面端只依赖 Lazarus LCL；搜索核心 `core/` 只依赖 Python 标准库；Z-AgentHub 运行环境以固定快照放在 `vendor/z-agenthub/`。

### 适用场景

- 需要文档、教程、论文、软件、磁力资源等深度结果，而普通搜索首页信息密度太低。
- 手里有一张照片或截图，想知道它是什么、出处在哪里、哪里能买到同款或找相似图片。
- 想用本地模型做识图、改写、判定与总结，不希望把查询、图片和抓取内容交给在线大模型。
- 只想打开一个桌面程序输入需求就能拿到搜索报告，不想手工拼脚本。
- 想把搜索能力嵌入自己的工具或服务，复用 `core/` 的搜索引擎与前缀式 CLI。

## 仓库结构

```text
src/                  Lazarus/FPC 桌面主程序（.lfm + .pas 成对；含图像分析与自绘控件单元）
launcher/             Lazarus/FPC 启动器：Ember & Slate 首启模型选择、下载进度、拉起主程序
core/                 Python 标准库搜索内核、11 个文本插件与命令行（search_cli.py）；zcrawler_bridge.py 为 Z 系六爬虫编排桥
runtime/bootstrap.py  本地环境引导器：部署 Z-AgentHub、按 profile 下载模型、启动推理、写配置
vendor/z-agenthub/    内置 Z-AgentHub 运行时快照（已移除搜索子系统）
installer/            Inno Setup 7 安装脚本（ZSearchStudio.iss）与图标资源
tools/                构建脚本：编译、图标版本资源、组装负载、调用 ISCC 生成安装程序
docs/                 使用说明、界面设计、搜索指南与真实截图
src/zsearch.lpi       主程序工程；launcher/zsearch.launcher.lpi 启动器工程
```

## 快速开始

### 安装程序

1. 从 Release 下载 `ZSearchStudio-Setup-1.5.0.exe` 并运行，按 Inno Setup 向导完成安装（默认当前用户目录 `%LOCALAPPDATA%\Programs\ZSearch Studio`，无需管理员权限）。
2. 双击开始菜单或桌面的 **ZSearch Studio** 打开启动向导：选择「标准模式（文本 + 视觉）」「仅文本模式」或「纯规则模式」，点击「开始并进入 ZSearch」。
3. 程序按所选配置自动部署内置 Z-AgentHub 运行时、检查/下载对应模型（支持断点续传）、启动本地推理服务并写入 `app\zsearch.config.json`，就绪后自动打开主界面；之后启动会直接复用已下载模型。首次下载需要网络，完成后推理可离线进行（搜索引擎与网页抓取本身仍需联网）。

### 从源码构建

```powershell
# 桌面主程序与启动器（Lazarus 4.8 / FPC 3.2.2）
lazbuild --build-all src\zsearch.lpi
lazbuild --build-all launcher\zsearch.launcher.lpi
```

```powershell
# 生成 Windows 安装程序（Inno Setup 7；需要 ISCC.exe、嵌入式 Python 包与 llama.cpp Windows 目录）
powershell -ExecutionPolicy Bypass -File tools\build_resources.ps1
powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1 `
  -Version 1.4.0 `
  -PythonZip tools\.cache\python-3.12.9-embed-amd64.zip `
  -LlamaDir tools\.cache\llama-cpu `
  -Iscc "ISCC.exe"
```

### 直接运行搜索内核 CLI

```powershell
python core\search_cli.py --config core\zsearch.config.example.json status
python core\search_cli.py --config core\zsearch.config.example.json search "Lazarus FPC 教程" --engines bing,so360,quark --limit 5
python core\search_cli.py --config core\zsearch.config.example.json ai "Python GIL 是什么" --fetch-top 3 --top-k 6
python core\search_cli.py --config core\zsearch.config.example.json site https://docs.python.org "asyncio event loop" --max-pages 8
```

桌面主程序同样支持无界面参数：`zsearch.exe --cli --query="..." --provider=local --out=result.json`（Z-AgentChat 3.2 通过该入口自动调用本工具）（默认 Agent 模式，`--manual` 切换为手动来源/类型，`--agent` 强制 Agent）、`--selftest`、`--smoke`、`--live="..." --shot=live.bmp`、`--auto-image=<图片路径> --shot=find.bmp --tab=answer|detail|log`。

## 搜索插件与反馈过滤

- 桌面端 14 个自研插件：`bing`、`so360`、`quark`、`baidu`（匿名常需 Cookie）、`duckduckgo`（默认关闭，国内网络易超时）、`github`、`arxiv`、`hackernews`、`stackoverflow`、`limetorrents`、`magnet_meta`、`baidu_image`、`bing_image`、`baidu_shitu`。
- 全部插件为 Pascal 原生实现，只用 WinHTTP 与正则解析，不引入第三方搜索 SDK；新增引擎只需在 `src/zsearch.engines.pas` 注册并加入 `EngineCatalog`。
- 计算源三选一：本地模型（默认，推荐）、DeepSeek 接口、纯规则（无模型）。本地模型不可用时自动降级规则改写与词覆盖评分，不会让搜索中断。
- 视觉模型单独配置：默认地址 `http://127.0.0.1:1234/v1`、模型 `qwen3-vl-4b-instruct`，可在设置窗体「视觉模型（AI 找图/以图搜图）」卡片中测试连接、自动发现模型或手动填写。
- 结果形态（1.2）：文档、文件、纯文本、URL、列表、图片、视频、磁力、代码、论文、网页；过滤条「形态」可按类型筛选，卡片与详情带「内容类型 / 查看建议」；图片模式会保留图片结果并优先选中带缩略图的条目，详情页显示图片预览、直链与来源。
- Agent 决策完全可解释：日志与回答头部会记录意图、调度来源、检索式与目的、抓取页数、期望/实际结果形态；模型不可用时自动回退规则规划，仍保证原始需求作为首条检索式。取消勾选「Agent 自动规划」即可回到手动选择类型、来源与改写变体的模式。
- `core/` 中的 Python 内核保留 11 个文本搜索插件供命令行与二次开发使用；桌面端 1.2 的 14 插件、Agent 搜索与 AI 找图能力以 `src/` 为准。

## Z 系爬虫增强抓取

- **集成 Z 系全部 6 个爬虫**：`zCrawl-LF`（Scrapy 深度抓取）、`zScrapling-LF`（页面抓取/反爬）、`zTrafilatura-LF`（正文抽取）、`zYtDlp-LF`（视频站解析与搜索）、`zColly-LF`（站内多页抓取）、`zKatana-LF`（链接/端点发现）；由 `core/zcrawler_bridge.py`（纯 Python 标准库）统一调度，以子进程方式调用，不影响主程序启动。
- **按搜索目的自动选爬虫**：搜索召回与正文抓取之后，流水线按查询意图与结果形态自动判定目标（影视/文件/软件/文档/图片/信息），从高分 http 种子出发并发调度对应爬虫；一级页面提取的候选链接再自动进入二级追搜（如搜电影 → 追到详情页 → 抓出磁力与直链 → HTTP HEAD/Range 探测确认可下载，磁力直接标记可下载）。结果以 `爬虫[名称] 第N级 · ...` 标注并合并进现有排序与过滤；外部调用方（Z-AgentChat / CLI）无需感知爬虫细节，只拿到增强后的结果。
- **开关与条件**：主界面侧栏「Z 系爬虫 · 增强抓取」提供总开关（`启用爬虫（按搜索目的自动调度）`）与六爬虫勾选；「爬虫条件」对话框配置爬取深度（1–2 级）、最大页数（2–30）、每爬虫超时（5–90 秒）、是否校验可下载性、爬虫目录与 Python 解释器，并可一键「探测爬虫环境」查看六个爬虫的可用性与版本。条件保存在 `zsearch.config.json`：`crawler_enabled`、`crawlers`、`crawler_depth`、`crawler_max_pages`、`crawler_timeout_sec`、`crawler_download_probe`、`crawler_root`、`crawler_python`。
- **目录与环境自动探测**：爬虫目录按 `crawler_root` → 环境变量 `ZSEARCH_CRAWLER_ROOT` / `Z_CRAWLER_ROOT` → 程序目录 `crawlers\` → 常见开发盘根目录自动定位（向上探测包含各爬虫仓库的位置）；Python 按 `crawler_python` → `ZSEARCH_CRAWLER_PYTHON` → `runtime\python\python.exe` → `PATH` 自动定位。某个爬虫未安装或失败只记录日志并跳过，不会阻塞搜索。
- **CLI 参数**：`zsearch.exe --cli ...` 支持 `--crawler` / `--no-crawler`、`--crawlers=zcrawl,zcolly`、`--crawler-depth=1|2`、`--crawler-pages=N`、`--crawler-timeout=秒`、`--download-probe` / `--no-download-probe`、`--crawler-root=目录`、`--crawler-python=路径`；输出 JSON 增加 `crawler_enabled`、`crawlers_cfg`、`crawler_depth`、`crawler_max_pages`、`crawler_timeout_sec`、`crawler_download_probe` 与各爬虫的 `engines` 统计条目（日志中为 `Z 系爬虫 · zColly：✓ N 条 · Xms`）。

## 安装与运行环境

- 安装程序面向 Windows x64，默认安装到当前用户目录；内置 `runtime/python`（嵌入式 Python）、`runtime/llama/cpu`（自编译 llama.cpp 推理服务）与 `vendor/z-agenthub`。
- 引导器使用 `ZSEARCH_MODEL_PATH` / `ZSEARCH_VISION_MODEL_PATH` / `ZSEARCH_VISION_MMPROJ_PATH` 复用本机已有模型（例如 LM Studio 模型目录）；未找到时从魔搭社区下载，失败回退 HuggingFace 镜像。
- 若本机已有兼容的本地推理服务监听 `127.0.0.1:1234`/`12345`，引导器会直接复用；否则用内置 `llama-server` 启动文本推理（CPU 回退 / Vulkan GPU 加速）与视觉推理（带 `--mmproj`），并写入 `app/zsearch.config.json`。
- 应用数据位于 `%LOCALAPPDATA%\ZSearchStudio`（Z-AgentHub 运行时、模型、日志）。

## 项目状态与边界

- 已验证（1.4.0）：`ZSearchStudio-Setup-1.5.0.exe`（Inno Setup 7，Windows x64）静默试装成功，卸载注册表 `DisplayName=ZSearch Studio`、`DisplayVersion=1.4.0`、`DisplayIcon` 指向品牌图标；已安装副本 `--selftest`、`--smoke` 均退出码 0；纯规则 profile 引导实测写入 `provider: "off"` 并跳过模型下载；首启向导 Ember & Slate 界面截图验收。1.2.0 的离线自检 48/48、冒烟 33/33 与真实本地模型 Agent / AI 找图实跑记录继续适用；Windows x64 上 Lazarus 4.8 / FPC 3.2.2 全量编译主程序与启动器；1.1 的本地视觉模型 AI 找图实跑记录（识图约 3 秒、整链约 13 秒）仍然适用。
- 跨平台：桌面端按 Lazarus/FPC 编写，当前只实测 Windows x64；Linux/macOS 未实测。
- 百度网页与部分磁力镜像受网络与安全验证影响可能不可用；单个引擎失败只记录在日志，不影响其它引擎。
- 本地模型回答质量取决于所选模型与显存/内存；GPU 加速需自备支持 Vulkan/CUDA 的 llama.cpp 构建，安装程序默认附带 CPU 版本。
- 本项目不绕过任何法律与平台禁令，只做聚合检索、改写变体、站内爬取、图片搜索与本地过滤；请自行遵守目标网站条款与当地法律。

## 使用手册与品牌物料

- 使用手册：中文 PDF [docs/USER_MANUAL_zh.pdf](docs/USER_MANUAL_zh.pdf) · 可编辑 HTML [docs/USER_MANUAL_zh.html](docs/USER_MANUAL_zh.html) · Markdown [docs/USER_MANUAL_zh.md](docs/USER_MANUAL_zh.md)
- 品牌图标：主视觉图标由 `tools/make_brand_assets.py` 纯代码绘制（Pillow + numpy，不使用 AI 生图模型），输出 `assets/branding/zsearch-studio.ico`（16/20/24/32/40/48/64/128/256）、`zsearch-studio-512.png`、`zsearch-studio-256.png` 与尺寸展示图。
- 编译期嵌入：`tools/build_resources.ps1` 用 `windres` 生成 `src/zsearch.res`（图标 + VERSIONINFO）与 `launcher/zsearch.launcher.res`（图标 + manifest + VERSIONINFO），主程序与启动器 lpr 通过 `{$R}` 编译进 exe。
- 安装器品牌化：`installer/ZSearchStudio.iss` 通过 `SetupIconFile` / `UninstallDisplayIcon` 与 `[Icons]` 为安装程序、开始菜单、桌面、使用手册和卸载项统一设置品牌图标，Inno Setup 自动写入标准卸载注册表项，不再依赖 7z SFX 与 `rcedit`。
- 宣传图：`assets/branding/zsearch-studio-hero-1600x900.png`、`assets/branding/zsearch-studio-promo-1200x630.png`。

## 界面截图

首次启动向导（Ember & Slate：自选标准 / 仅文本 / 纯规则模式，再自动部署运行时、下载模型并拉起主程序）：

![首次启动引导器](docs/images/zsearch-launcher.png)

1.3 Agent 自动搜索实跑（Ember & Slate 界面，支持与 Z-AgentChat 对话联动）（输入「找一部 2024 年科幻电影 4K 磁力下载」，Agent 自主调度来源、改写检索式、复盘补充检索并输出带引用回答；详情页显示内容类型与查看建议）：

![Agent 自动搜索回答页](docs/images/zsearch-agent-answer.jpg)

![Agent 自动搜索详情页](docs/images/zsearch-agent-detail.jpg)

新版主界面浅色主题与深色主题（Z-Studio 2.12 视觉语言）：

![主界面浅色主题](docs/images/zsearch-studio-light.jpg)

![主界面深色主题](docs/images/zsearch-studio-dark.jpg)

AI 找图实跑：本地视觉模型拆解马克杯照片，自动搜索网页/图片/百度识图并生成带引用的回答：

![AI 找图回答页](docs/images/zsearch-ai-image-answer.jpg)

![AI 找图详情页（图片预览与同款商品）](docs/images/zsearch-ai-image-detail.jpg)

设置窗体、结果详情与运行日志：

![设置面板](docs/images/zsearch-studio-settings.jpg)

![结果详情](docs/images/zsearch-studio-detail.jpg)

![运行日志](docs/images/zsearch-studio-log.jpg)

核心搜索链路实跑记录（Python `core/` 命令行与旧版记录）：

![多引擎聚合](docs/images/search-multi-engine.jpg)

![站内深搜](docs/images/search-site-deep.jpg)

![带引用 AI 回答](docs/images/search-ai-answer.jpg)

## Z 系工具体系与仓库互链

- 工具体系底座：Z-AgentHub（含 Z-AgentHub RAG 信息支持子系统）。
- 依赖 Z-AgentHub 的工具：Z-AgentHub RAG、Z-AgentChat、ZSearch Studio、zWiki-LF。
- 层级关系：Z-AgentChat 是最高层应用；其下为中间层 ZSearch Studio；底座为 Z-AgentHub（含 RAG）。
- 检索链路：Z-AgentChat 触发搜索时，把搜索请求转给 ZSearch Studio；ZSearch Studio 按当前环境决定是否检索 zWiki-LF，并同时把查询转给 Z-AgentHub RAG。
- 本仓库定位：本仓库是 Z 系工具体系的中间层搜索工具；被 Z-AgentChat 调用，按当前环境自动检索 zWiki-LF，并同时把查询转给 Z-AgentHub RAG；依赖底座 Z-AgentHub。

### 其他 Z 系工具仓库

- Z-Studio Desktop：https://github.com/PassByYou888/Z-Studio
- Z-AgentHub（含 RAG）：https://github.com/PassByYou888/Z-AgentHub
- Z-AgentChat：https://github.com/PassByYou888/Z-AgentChat
- Z-MediaStudio：https://github.com/PassByYou888/Z-MediaStudio
- Z.ImLang Studio：https://github.com/PassByYou888/Z-ImLang
- zCaption Studio（zCaption-LF）：https://github.com/PassByYou888/zCaption-LF
- zWiki-LF：https://github.com/PassByYou888/zWiki-LF
- zFileTunnel-LF：https://github.com/PassByYou888/zFileTunnel-LF
- Z-Snap：https://github.com/PassByYou888/Z-Snap
- zSDCPP-LF（zSDStudio）：https://github.com/PassByYou888/zSDCPP-LF
- zShell（远程执行工作室）：https://github.com/PassByYou888/zShell

## 许可证

MIT License，详见 [LICENSE](LICENSE)。内置的 Z-AgentHub 运行时快照同样采用 MIT 许可证；llama.cpp 采用 MIT 许可证；Qwen3 模型遵循其各自开源许可证。

## 关于作者

老张（QQ：600585）。做这个工具是为了让个人也能在本地拥有一套可定制、可解释、不被关键词轻易挡住的深度搜索闭环。欢迎 Issue / PR；采用前请自行编译验证。

2026 年起维护。