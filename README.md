# ZSearch Studio
> 中文版：[README.md](README.md) | English version: [README_en.md](README_en.md)

**一个独立的 Windows 桌面 AI 深度搜索工具：Lazarus + FPC 原生界面 + 11 个自研搜索插件 + 边搜边爬 + 反馈过滤器 + 本地大模型（经内置 Z-AgentHub 运行环境自动部署），MIT 许可证。**

## 这个仓库有什么用

- **面向“搜不到就换条路”的深度检索**：合并必应、360、夸克、GitHub、arXiv、Hacker News、Stack Overflow、LimeTorrents、磁力元搜索等 11 个自研插件（另有百度、DuckDuckGo 可选），支持指定站点深搜、关键词改写与多轮变体。
- **本地大模型优先，绕开在线模型的关键词拒绝**：默认使用本机 `qwen3-4b-instruct-2507`（Q8_0 GGUF），查询改写、相关性判定、带引用回答全部在本机完成；也支持配置 DeepSeek 在线接口作为计算源。
- **边搜边爬 + 反馈过滤闭环**：多引擎召回后并发抓取正文，经 BM25 与可选向量重排，再由意图分类、词覆盖、必须/排除词、最低分、AI 二次判定和“有用/不相关”反馈学习做二次过滤，最后按信息、文档、文件、电影、视频、软件等类型输出。
- **成品安装包与源码双交付**：提供 Windows 安装程序（7z SFX，自解压到当前用户目录，无需管理员权限）；首次启动由 Lazarus 启动器自动部署内置 Z-AgentHub 运行环境、下载本地模型并拉起本地推理服务，就绪后打开主界面。
- **可独立传播、可裁剪、可二次开发**：桌面端只依赖 Lazarus LCL；搜索核心 `core/` 只依赖 Python 标准库；Z-AgentHub 运行环境以固定快照放在 `vendor/z-agenthub/`。

### 适用场景

- 需要文档、教程、论文、软件、磁力资源等深度结果，而普通搜索首页信息密度太低。
- 想用本地模型做改写、判定与总结，不希望把查询和抓取内容交给在线大模型。
- 只想打开一个桌面程序输入需求就能拿到搜索报告，不想手工拼脚本。
- 想把搜索能力嵌入自己的工具或服务，复用 `core/` 的搜索引擎与前缀式 CLI。

## 仓库结构

```text
src/                  Lazarus/FPC 桌面主程序（.lfm + .pas 成对）
launcher/             Lazarus/FPC 启动器：首次运行引导、模型下载进度、拉起主程序
core/                 Python 标准库搜索内核、11 个插件与命令行（search_cli.py）
runtime/bootstrap.py  本地环境引导器：部署 Z-AgentHub、下载模型、启动本地推理、写配置
vendor/z-agenthub/    内置 Z-AgentHub 运行时快照（已移除搜索子系统）
installer/            安装脚本与 7z SFX 配置
tools/                构建脚本：编译、组装负载、生成安装程序
docs/                 使用说明、界面设计、搜索指南与真实截图
src/zsearch.lpi       主程序工程；launcher/zsearch.launcher.lpi 启动器工程
```

## 快速开始

### 安装程序

1. 从 Release 下载 `ZSearchStudio-Setup-1.0.0.exe` 并运行，按向导完成安装（默认当前用户目录）。
2. 双击开始菜单或桌面的 **ZSearch Studio**：启动器会依次部署内置 Z-AgentHub、检查/下载本地大模型（约 4.0 GB，支持断点续传）、启动本地推理服务并写入配置。
3. 就绪后自动打开主界面，输入需求即可搜索；首次启动需要网络，之后可完全离线搜索（搜索引擎本身仍需联网）。

### 从源码构建

```powershell
# 桌面主程序与启动器（Lazarus 4.8 / FPC 3.2.2）
lazbuild --build-all src\zsearch.lpi
lazbuild --build-all launcher\zsearch.launcher.lpi
```

```powershell
# 生成 Windows 安装程序（需要 7-Zip、嵌入式 Python 包与自编译/官方 llama.cpp Windows 目录）
powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1 `
  -Version 1.0.0 `
  -PythonZip tools\.cache\python-3.12.9-embed-amd64.zip `
  -LlamaDir tools\.cache\llama-cpu `
  -SfxModule tools\cache\7zS.sfx
```

### 直接运行搜索内核 CLI

```powershell
python core\search_cli.py --config core\zsearch.config.example.json status
python core\search_cli.py --config core\zsearch.config.example.json search "Lazarus FPC 教程" --engines bing,so360,quark --limit 5
python core\search_cli.py --config core\zsearch.config.example.json ai "Python GIL 是什么" --fetch-top 3 --top-k 6
python core\search_cli.py --config core\zsearch.config.example.json site https://docs.python.org "asyncio event loop" --max-pages 8
```

桌面主程序同样支持无界面参数：`zsearch.exe --cli --query="..." --provider=local --out=result.json`、`--selftest`、`--smoke`、`--live="..." --shot=live.bmp`。

## 搜索插件与反馈过滤

- 内置插件：`bing`、`so360`、`quark`、`baidu`（默认未启用，可配置 Cookie）、`duckduckgo`、`github`、`arxiv`、`hackernews`、`stackoverflow`、`limetorrents`、`magnet_meta`。
- 全部插件位于 `core/search_plugins/`，只用 `urllib` 与正则解析，不引入第三方搜索 SDK；新增引擎只需继承 `SearchPlugin` 并加入 `builtin_plugins()`。
- 计算源三选一：本地模型（默认，推荐）、DeepSeek 接口、纯规则（无模型）。本地模型不可用时自动降级规则改写与词覆盖评分，不会让搜索中断。
- 输出类型：信息、文档、文件、电影、视频、软件；可指定站点深搜、包含词/排除词、最低分、抓取 TopN、结果导出与历史反馈。

## 安装与运行环境

- 安装程序面向 Windows x64，默认安装到当前用户目录；内置 `runtime/python`（嵌入式 Python）、`runtime/llama/cpu`（自编译 llama.cpp 推理服务）与 `vendor/z-agenthub`。
- 引导器使用 `ZSEARCH_MODEL_PATH` 复用本机已有模型（例如 LM Studio 模型目录）；未找到时从魔搭社区下载 `lmstudio-community/Qwen3-4B-Instruct-2507-GGUF`，失败回退 HuggingFace 镜像。
- 若本机已有兼容的本地推理服务监听 `127.0.0.1:1234`/`12345`，引导器会直接复用；否则启动内置 `llama-server` 并写入 `app/zsearch.config.json`。
- 应用数据位于 `%LOCALAPPDATA%\ZSearchStudio`（Z-AgentHub 运行时、模型、日志）。

## 项目状态与边界

- 已验证：Windows x64 上 Lazarus 4.8 / FPC 3.2.2 全量编译主程序与启动器；Python 3.14 下核心 CLI 插件枚举与离线单测；安装脚本与 7z SFX 安装；本地模型经统一引导器加载与会话（以仓库内验证记录为准）。
- 跨平台：桌面端按 Lazarus/FPC 编写，当前只实测 Windows x64；Linux/macOS 未实测。
- 百度与部分磁力镜像受网络与安全验证影响可能不可用；单个引擎失败只记录在 `errors`，不影响其它引擎。
- 本地模型回答质量取决于所选模型与显存/内存；GPU 加速需自备支持 Vulkan/CUDA 的 llama.cpp 构建，安装程序默认附带 CPU 版本。
- 本项目不绕过任何法律与平台禁令，只做聚合检索、改写变体、站内爬取与本地过滤；请自行遵守目标网站条款与当地法律。


## 界面截图

首次启动引导器（自动部署运行时、检查/下载模型并拉起主程序）：

![首次启动引导器](docs/images/zsearch-launcher.png)

主界面浅色主题与深色主题：

![主界面浅色主题](docs/images/zsearch-studio-light.jpg)

![主界面深色主题](docs/images/zsearch-studio-dark.jpg)

设置面板、结果详情与运行日志：

![设置面板](docs/images/zsearch-studio-settings.jpg)

![结果详情](docs/images/zsearch-studio-detail.jpg)

![运行日志](docs/images/zsearch-studio-log.jpg)

多引擎聚合与站内深搜（核心搜索链路实跑记录）：

![多引擎聚合](docs/images/search-multi-engine.jpg)

![站内深搜](docs/images/search-site-deep.jpg)

![带引用 AI 回答](docs/images/search-ai-answer.jpg)

## 许可证

MIT License，详见 [LICENSE](LICENSE)。内置的 Z-AgentHub 运行时快照同样采用 MIT 许可证；llama.cpp 采用 MIT 许可证。

## 关于作者

老张（QQ：600585）。做这个工具是为了让个人也能在本地拥有一套可定制、可解释、不被关键词轻易挡住的深度搜索闭环。欢迎 Issue / PR；采用前请自行编译验证。

2026 年起维护。