# ZSearch Studio 1.1：可独立传播的 AI 深度搜索与 AI 找图桌面工具

ZSearch Studio 是独立的原生桌面搜索工具（Lazarus + FPC / LCL）。
它把「计算源 → 多引擎搜索 → 边搜边爬 → 反馈信息过滤器 → 按结果类型输出」做成闭环，
并新增「AI 找图 / 以图搜图」：本地视觉模型把图片拆成文字与检索式，再驱动多引擎与百度识图找同款、出处与相似图。
工具由 GitHub Release 的 Windows 安装程序安装，首次启动自动部署运行环境、下载本地文本与视觉模型；源码位于本仓库 `src/` 与 `core/`。

## 1. 定位与闭环

```mermaid
flowchart LR
    Q["搜索需求 / 指定站点 / 图片"] --> V["本地视觉模型拆图（图片模式）"]
    V --> R["计算源改写检索式"]
    Q --> R
    R --> E["14 个自研搜索插件（多选，含图片与百度识图）"]
    E --> F["抓取正文与磁力 / 缓存缩略图"]
    F --> G["反馈信息过滤器（规则 + AI 二次判定）"]
    G --> O["AI 回答 + 结果卡片 + 图片预览 + 导出报告"]
    O -->|"有用 / 不相关"| FB["反馈学习库"]
    FB --> G
```

- **计算源三选一**：本地模型（OpenAI 兼容地址）、DeepSeek、不使用模型（纯规则）。
- **视觉计算源独立配置**：默认 `http://127.0.0.1:1234/v1` + `qwen3-vl-4b-instruct`，只在本机处理图片。
- **14 个自研搜索插件**：桌面端全部用 Pascal 实现 HTTP 直连，不依赖第三方搜索 SDK 或外部程序；`core/` 中的 Python 内核保留 11 个文本插件供命令行与二次开发使用。
- **反馈信息过滤器**在工具内部完成二次过滤，不把原始结果直接丢给用户。
- **输出类型**：信息、文档、文件、电影、视频、软件，另有自动判定；图片模式额外保留图片结果。

## 2. 界面与点击路径

主窗体（`bin\zsearch.exe`，1360×900，Z-Studio 2.12 视觉语言）：

1. 在 Hero 搜索卡输入需求（占位提示「输入你想深挖的内容…」），可填「类型」「站点」「计算源」。
2. 在左侧「搜索插件 · 14 个自研来源」勾选引擎（默认 13 个，DuckDuckGo 可选）；可点「全选」「清空」。
3. 在过滤条填写「包含词」「排除词」，调整最低分、抓取页数、AI 二次判定、反馈学习。
4. 点击「开始搜索」或按 Enter；搜索中可点「停止」；结束后可点「重新过滤」只跑规则与反馈。
5. 在左侧结果卡片列表选中条目，右侧切换「AI 回答 / 结果详情 / 运行日志」页签；双击打开链接。
6. 底部操作栏：打开链接、复制链接、复制磁力、有用 +、不相关 −、导出报告。

**AI 找图**：

1. 点击搜索卡右侧「AI 找图」，选择 jpg/png 图片（大于 2MB 或非 jpg/png 会自动缩到最长边 1280 再上传）。
2. 顶部出现图片卡，显示本地缩略图、文件名与识图摘要；状态显示「本地视觉模型正在拆解图片…」。
3. 识图完成后自动把首条检索式写入搜索框、勾选图片插件并开始多引擎搜索；可点「重新识图」或「清除图片」。
4. 搜索完成后自动选中第一条带缓存缩略图的图片结果，在「结果详情」页直接显示图片预览、标题、链接、来源与打分理由。
5. 也可直接在搜索框输入图片分析给出的检索式继续文本搜索；此时底栏「有用 +」可继续触发基于图片上下文的搜索。

**设置窗体**（主窗体右上角「设置」，860×840，四张卡片）：

1. 「计算源（文本模型）」：选择本地模型 / DeepSeek / 不使用模型，填写地址与模型名或 Key。
2. 「视觉模型（AI 找图/以图搜图）」：填写视觉模型地址与模型名，点击「测试视觉模型」或从本地服务自动发现模型。
3. 「搜索与抓取」：调整超时、每引擎上限、抓取页数、改写变体数。
4. 「引擎凭证」：可填百度 Cookie 与 GitHub Token。
5. 底部「测试连接」「保存」「取消」；配置写入程序同目录 `zsearch.config.json`。

![ZSearch Studio 主界面浅色主题](images/zsearch-studio-light.jpg)

![ZSearch Studio 主界面深色主题](images/zsearch-studio-dark.jpg)

![AI 找图回答页（本地视觉模型识图 + 百度识图同款 + 带引用回答）](images/zsearch-ai-image-answer.jpg)

![AI 找图详情页（图片预览与同款商品）](images/zsearch-ai-image-detail.jpg)

## 3. 14 个自研搜索插件

| 插件 | 类型 | 入口 | 说明 | 当前网络实测 |
| --- | --- | --- | --- | --- |
| bing | web | cn.bing.com | 必应网页搜索 | 可用 |
| so360 | web | www.so.com | 360 搜索 | 可用 |
| quark | web | m.sm.cn | 夸克 / UC 移动搜索 | 可用 |
| baidu | web | www.baidu.com | 百度网页搜索 | 匿名常触发安全验证，需 Cookie |
| duckduckgo | web | html.duckduckgo.com | DuckDuckGo HTML（默认不勾选） | 国内网络超时，海外可用 |
| github | api | api.github.com | GitHub 仓库搜索 | 可用，可填 Token 提速 |
| arxiv | api | export.arxiv.org | arXiv 论文 API | 可用 |
| hackernews | api | hn.algolia.com | Hacker News 搜索 | 可用 |
| stackoverflow | api | api.stackexchange.com | Stack Overflow 搜索 | 可用 |
| limetorrents | magnet | www.limetorrents.fun | 磁力结果页 + 详情页 magnet | 可用 |
| magnet_meta | magnet | www.limetorrents.fun | 磁力镜像聚合（做种排序） | 可用 |
| baidu_image | image | image.baidu.com | 百度图片搜索（JSON 解析） | 可用 |
| bing_image | image | cn.bing.com/images | 必应图片搜索（异步 JSON） | 可用 |
| baidu_shitu | image | graph.baidu.com | 百度识图：上传图片、解析同款商品与相似图 | 可用 |

说明：

- 桌面端全部插件位于 `src/zsearch.engines.pas` 并由 `EngineCatalog` 注册；`Kind` 分为 `web`、`api`、`magnet`、`image`。
- `baidu`、`duckduckgo` 保留但标注未验证；配置对应 Cookie 或在可访问网络下即可使用；图片模式会自动跳过 DuckDuckGo，避免单次约 20 秒的连接超时拖慢找图。
- 勾选多个插件时按插件**并行**抓取（每引擎独立线程），结果按统一条目结构进入过滤与排序；首轮失败且 0 条的引擎在后续检索式变体中自动跳过。
- 图片模式不调用额外查询改写，直接使用视觉模型给出的最多 3 条检索式；跳过 `api` / `magnet` 引擎，只跑网页与图片插件（`baidu_shitu` 仅首轮运行一次）。

## 4. 反馈信息过滤器

过滤器分两层，先规则后 AI，所有分数与拦截原因都显示在结果卡片与详情中。

| 步骤 | 作用 |
| --- | --- |
| 意图分类 | 按结果类型关键词判定信息/文档/文件/电影/视频/软件 |
| 词法打分 | 统计词覆盖、意图证据词、标题/摘要权重 |
| 硬条件 | 必须包含词未命中即拦截，命中排除词即拦截 |
| 最低分 | 低于阈值的条目拦截 |
| AI 二次判定 | 计算源可用时逐条给出保留/拦截意见（图片模式最多复核 4 条） |
| 反馈学习 | 「有用」「不相关」写入 `zsearch.feedback.json` 影响后续排序 |

- 图片模式下，`baidu_shitu` 条目有 0.82 保底分，其他 `Kind='image'` 条目有 0.62 保底分，确保同款商品与相似图不会被规则阈值误杀。
- 「重新过滤」不重新联网，复用已有条目按新词表与反馈重算；图片模式同步保留图片保底分规则。
- 拦截状态示例：`命中排除词`、`低分过滤`、`AI 判定不相关`。

## 5. AI 找图 / 以图搜图流程

1. **选图与预处理**：`OpenImageDialog` 只选常见图片格式；`PrepareUploadImage` 对超过 2MB 或非 jpg/png 的图片用 `TJPicture/TJPEGImage` 缩放并压缩为 JPEG。
2. **视觉识图**：`TAnalyzeThread` 在后台把图片以 base64 data URL 发送到 `vision_base_url + /chat/completions`，系统提示要求模型只输出 JSON：
   `summary`（一句概述）、`subject`（主体）、`scene`（场景）、`ocr`（图中文字）、`style`（风格线索）、`keywords`（4–8 个关键词）、`queries`（2–4 条检索式）。
3. **容错解析**：`ParseVisionAnalysis` 支持 JSON 或散文化回复，修复缺失 `Ok` 与空 `Queries` 越界问题；失败时在日志与回答区给出可执行的修复提示（检查视觉模型地址/服务/模型名）。
4. **多引擎搜索**：`HandleAnalyzeDone` 自动勾选 `baidu_image`、`bing_image`、`baidu_shitu`，并把全部识图关键词与上下文传入流水线；流水线日志记录视觉模型给出的检索式。
5. **抓取与过滤**：并行召回网页、图片、百度识图；图片条目保留图片直链；结果经规则 + AI 二次判定过滤；`CacheImageThumbs` 用 4 秒超时下载最多 6 张非 WebP 缩略图到 `%TEMP%\zsearch_thumbs`。
6. **展示与回答**：结果卡片显示图片标签与摘要；详情页 `ImagePreview` 显示缩略图并列出图片直链；AI 回答先复述图片内容，再给出同款购买、出处与相似图建议，保留 `[1]` 引用。
7. **百度识图直连**：`baidu_shitu` 以 WinHTTP 二进制 POST 上传图片（multipart），解析返回 HTML 中的 `window.cardData` 与 `pcsimi` AJAX 结果，得到同款商品标题、价格、来源与相似图片 URL。

> 合规说明：图片仅发送到用户配置的**本地**视觉模型服务；若用户手动把视觉地址改为在线服务，则由用户自行承担图片外发风险。

## 6. 边搜边爬与磁力提取

- 每个插件先返回结果列表，再按「抓取页数」并发抓取排名靠前的详情页，抽取正文形成摘要。
- 摘要会与原始标题、来源一起进入过滤打分；结果详情页显示摘要、链接、磁力与打分理由。
- 磁力插件从详情页提取 `magnet:?xt=urn:btih:...`，解析 infohash、文件名与大小。
- 指定站点时，检索式自动附加 `site:` 限定，用于站内深搜。

![ZSearch Studio 结果详情](images/zsearch-studio-detail.jpg)

![ZSearch Studio 运行日志](images/zsearch-studio-log.jpg)

![ZSearch Studio 设置窗体](images/zsearch-studio-settings.jpg)

## 7. 计算源与视觉模型配置

| 模式 | 配置项 | 行为 |
| --- | --- | --- |
| 本地文本模型 | `local_base_url` / `local_model` | 本地 OpenAI 兼容接口 |
| DeepSeek | Key / 模型 / 地址 | 官方 OpenAI 兼容接口 |
| 不使用模型 | 无 | 仅规则、反馈与抓取 |
| 视觉模型 | `vision_base_url` / `vision_model` | AI 找图专用本地接口 |

- 本地文本模型默认 `http://127.0.0.1:1234/v1` + `qwen3-4b-instruct-2507`；视觉模型默认同地址 + `qwen3-vl-4b-instruct`。

- Key 只写入本机 `zsearch.config.json`，不随仓库分发。
- 文本模型不可用时自动降级为纯规则模式，并在运行日志与状态栏提示；视觉模型不可用时仅影响 AI 找图，不影响文本搜索。
- 引导器 `runtime/bootstrap.py` 会自动部署 Z-AgentHub、检查/下载文本模型与视觉模型（含 mmproj 投影文件）、启动本地文本与视觉推理服务并写入配置；`ZSEARCH_MODEL_PATH`、`ZSEARCH_VISION_MODEL_PATH`、`ZSEARCH_VISION_MMPROJ_PATH` 可复用本机已有模型文件。

## 8. 命令行模式

同一可执行文件同时提供 GUI、冒烟测试、自检与命令行：

```bat
bin\zsearch.exe
bin\zsearch.exe --cli --query="Lazarus FPC 教程" --provider=off --engines=bing,so360 --out=result.json
bin\zsearch.exe --selftest --out=selftest.txt
bin\zsearch.exe --smoke --out=smoke.json --shotdir=shots --bootlog=boot.log
bin\zsearch.exe --live="Lazarus FPC 教程" --shot=live.bmp --theme=dark --tab=answer
bin\zsearch.exe --auto-image=cup.jpg --shot=find.bmp --theme=light --tab=detail
```

`--cli` 常用参数：`--query`、`--site`、`--provider=local|deepseek|off`、`--engines=a,b`、
`--include`、`--exclude`、`--min-score`、`--fetch-topn`、`--max-per-engine`、`--variants`、
`--timeout`、`--intent`、`--no-ai-filter`、`--no-feedback`、`--no-ai`、`--out`。

JSON 输出包含：`ok`、`query`、`intent`、`variants`、`raw`、`kept`、`answer_by_ai`、
`answer_error`、`engines`、`answer`、`log`、`items`。

## 9. 构建与安装

```powershell
lazbuild --build-all src\zsearch.lpi
lazbuild --build-all launcher\zsearch.launcher.lpi
```

- 工程文件：`src/zsearch.lpi`（主程序）与 `launcher/zsearch.launcher.lpi`（启动器）。
- 主程序产物 `bin\zsearch.exe`，启动器产物 `bin\zsearch-launcher.exe`。
- 改动 `.lfm` 后需全量重建：`lazbuild --build-all src\zsearch.lpi`。
- 源码位于 `src`，界面采用 `.lfm + .pas` 成对设计，见 [UI_DESIGN](UI_DESIGN.md)。
- 安装包由 `tools/build_installer.ps1 -Version 1.1.0` 生成 `ZSearchStudio-Setup-1.1.0.exe`，安装脚本写入卸载注册表项 `DisplayVersion=1.1.0`。

## 10. 实跑验证记录（1.1.0）

| 项目 | 结果 |
| --- | --- |
| 编译 | 主程序与启动器全量编译成功 |
| `--selftest` | 全部 PASS，`RESULT OK` |
| `--smoke` | 23 / 23 PASS，输出 5 张界面截图 |
| 真实 AI 找图 | 识图约 3 秒，整链约 13 秒 |
| 图片详情页 | 自动选中图片结果并显示缩略图 |
| 引导器视觉配置 | `--download-only` 复用模型通过 |
| 限制 | 百度匿名需验证；DuckDuckGo 国内超时 |

- 补充：本地视觉模型 `qwen3-vl-4b-instruct` 实跑召回 114 条、保留 57 条，命中百度识图同款商品（￥5 / ￥26 马克杯）与相似图片；摘要无重复关键词；干净机器约 3.2GB 视觉模型首次下载仅真实首次安装触发。

## 11. 合规与边界

- 工具只做公开网页检索、正文抓取与公开图片搜索，不破解登录、不绕过验证码。
- 「脱敏 / 绕着弯子搜」指查询改写、同义词、多引擎多路召回与本地模型过滤，不提供违法内容获取。
- 磁力插件只索引公开磁力元数据，不托管、不传输文件内容。
- 抓取频率受每引擎上限、超时与抓取页数限制，请遵守目标站点条款。

## 12. 相关文档

- [AI 搜索子系统指南](SEARCH_GUIDE.md)（Python `core/` 命令行内核）
- [UI 设计说明](UI_DESIGN.md)
- 仓库根目录 `README.md` / `README_en.md`