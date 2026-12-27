# ZSearch Studio 1.2：可独立传播的 Agent 自动 AI 深度搜索与 AI 找图桌面工具

ZSearch Studio 是独立的原生桌面搜索工具（Lazarus + FPC / LCL）。
它把「计算源 → 多引擎搜索 → 边搜边爬 → 反馈信息过滤器 → 按结果类型输出」做成闭环，
1.2 起文本搜索升级为「Agent 自动搜索」：用户只输入需求，本地或 DeepSeek 模型自主判断意图与期望结果形态、选择搜索来源、改写检索式、复盘补充检索并组织为带引用的结果；同时保留「AI 找图 / 以图搜图」：本地视觉模型把图片拆成文字与检索式，再驱动多引擎与百度识图找同款、出处与相似图。
工具由 GitHub Release 的 Windows 安装程序安装，首次启动自动部署运行环境、下载本地文本与视觉模型；源码位于本仓库 `src/` 与 `core/`。

## 1. 定位与闭环

```mermaid
flowchart LR
    Q["只输入需求 / 可选站点 / 图片"] --> A{"Agent 自动规划<br/>（本地或 DeepSeek 模型）"}
    Q --> V["本地视觉模型拆图（图片模式）"]
    A --> P["意图 + 期望结果形态<br/>来源池调度 + 检索式步骤"]
    P --> E["14 个自研搜索插件（按步并行召回）"]
    V --> E
    E --> F["抓取正文与磁力 / 缓存缩略图"]
    F --> G["反馈信息过滤器（规则 + AI 二次判定）"]
    G --> RV{"覆盖复盘<br/>缺少类型 / 结果过少？"}
    RV -->|"是"| P2["补充检索式（最多 2 条）"] --> E
    RV -->|"否"| O["按结果形态组织 AI 回答<br/>类型徽章 + 查看建议 + 形态筛选 + 导出"]
    O -->|"有用 / 不相关"| FB["反馈学习库"]
    FB --> G
```

- **计算源三选一**：本地模型（OpenAI 兼容地址）、DeepSeek、不使用模型（纯规则）。
- **视觉计算源独立配置**：默认 `http://127.0.0.1:1234/v1` + `qwen3-vl-4b-instruct`，只在本机处理图片。
- **14 个自研搜索插件**：桌面端全部用 Pascal 实现 HTTP 直连，不依赖第三方搜索 SDK 或外部程序；`core/` 中的 Python 内核保留 11 个文本插件供命令行与二次开发使用。
- **反馈信息过滤器**在工具内部完成二次过滤，不把原始结果直接丢给用户。
- **结果形态（1.2）**：文档、文件、纯文本、URL、列表、图片、视频、磁力、代码、论文、网页共 11 类；每条结果带类型徽章与查看建议，过滤条可按形态筛选，回答按形态组织。
- **Agent 自动搜索（1.2）**：默认开启，可随时取消「Agent 自动规划」回到手动选择类型、来源与改写变体的模式；图片模式仍走视觉拆图 + 图片引擎。

## 2. 界面与点击路径

主窗体（`bin\zsearch.exe`，1360×900，Z-Studio 2.12 视觉语言）：

1. 在 Hero 搜索卡输入需求（占位提示「只输入你要找的东西，Agent 自动选择搜索引擎并找结果…」），默认保持「Agent 自动规划」勾选；此时「类型」下拉锁定为自动识别，只需按需填写「站点」或切换「计算源」。
2. 点击「Agent 搜索」或按 Enter：Agent 先规划（日志与回答头部显示意图、调度来源、检索式、抓取页数、预期形态），随后按步骤并行调用 14 个自研插件并边搜边爬；搜索中可点「停止」。
3. 左侧「Agent 来源池 · 14 个自研（可排除）」仍可勾选/取消来源；取消「Agent 自动规划」后恢复手动模式：可手动选类型、逐个勾选引擎并使用固定改写变体。
4. 在过滤条填写「包含词」「排除词」，调整最低分、抓取页数、AI 二次判定、反馈学习，并用「形态」下拉按文档/文件/纯文本/URL/列表/图片/视频/磁力/代码/论文/网页筛选已召回结果。
5. 在结果卡片列表选中条目（卡片显示保留/拦截、形态与引擎），右侧切换「AI 回答 / 结果详情 / 运行日志」页签；详情页显示【内容类型】与【查看建议】；双击打开链接。
6. 底部操作栏：打开链接、复制链接、复制磁力、有用 +、不相关 −、导出报告、复制正文。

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

![Agent 自动搜索实跑回答页](images/zsearch-agent-answer.jpg)

![Agent 自动搜索详情页（内容类型与查看建议）](images/zsearch-agent-detail.jpg)

![ZSearch Studio 主界面浅色主题](images/zsearch-studio-light.jpg)

![ZSearch Studio 主界面深色主题](images/zsearch-studio-dark.jpg)

![AI 找图回答页（本地视觉模型识图 + 百度识图同款 + 带引用回答）](images/zsearch-ai-image-answer.jpg)

![AI 找图详情页（图片预览与同款商品）](images/zsearch-ai-image-detail.jpg)

## 3. Agent 自动搜索与结果形态（1.2 核心）

**决策流程**（`src/zsearch.agent.pas`）：

1. **规划（`PlanAgentSearch`）**：调用当前计算源，系统提示要求模型只从来源池中选择引擎，并返回 JSON：`intent`、`result_types`、`rationale`、`fetch_top_n`、`site`、`steps`（1–3 条，每条含 `query` / `engines` / `purpose`）、`fallback_steps`（0–2 条）。解析时严格过滤来源池之外的引擎，每步最多 5 个来源；原始需求始终作为首条检索式（若模型未包含则自动前插）。
2. **规则回退（`RulePlan`）**：计算源为「不使用模型」、模型不可用或返回无法解析时，按关键词与意图生成确定性的来源与检索式计划，仍保证原始需求作为首步，搜索不会中断。
3. **按步并行召回**：流水线把每个步骤展开为「检索式 + 引擎子集」，每步内多引擎并行，跨步顺序执行并去重；首轮失败且 0 条的引擎在后续步骤自动跳过。若用户填写了站点，或 Agent 规划了站点，则每步追加 `site:` 限定。
4. **覆盖复盘（`PlanFollowUp`）**：首轮后若缺少用户期望的结果形态，或原始召回不足 6 条，则优先使用模型预留的 `FallbackSteps`，否则按缺失形态生成补充检索式（权重 0.82）再跑一轮；日志记录「Agent 复盘：缺少 X，准备补充检索」。
5. **结果形态分类（`EnsureItemResultType`）**：结合 URL 扩展名、来源插件、host、标题与摘要关键词，把每条结果归入 11 类之一：文档、文件、纯文本、URL、列表、图片、视频、磁力、代码、论文、网页。卡片、详情、报告与 JSON 输出均带类型键、中文标签与查看建议。
6. **按形态输出**：AI 回答系统提示会按用户期望形态组织内容（文档/文件列名称、类型与链接；清单/URL 整理成列表；纯文本先给结论；保留 `[编号]` 引用）；回答头部固定显示「【Agent 决策】意图 · 调度来源 · N 条检索式 · 抓取 N 页 · 输出 形态」。
7. **UI 呈现**：`ChkAgentAuto` 控制自动/手动模式；`ComboKind` 按形态筛选；`BtnCopyText` 复制回答正文；状态栏与过滤状态显示 Agent 规划方式及形态统计；「重新过滤」后形态筛选仍生效。

**结果形态对照**：

| 形态 | 判定线索示例 | 查看建议 |
| --- | --- | --- |
| 文档 | `.pdf/.doc/.md/.epub`、标题含手册/规范/教程 | 打开链接在线阅读或下载文档 |
| 文件 | `.zip/.rar/.7z/.exe/.iso`、网盘/下载 | 打开链接确认文件类型与大小后下载 |
| 纯文本 | 短摘要、无明确资源扩展名 | 直接阅读摘要或打开原文 |
| URL | 无正文摘要的链接条目 | 打开链接查看目标页面 |
| 列表 | 标题含清单/合集/排行/盘点 | 打开链接浏览清单并逐项核对 |
| 图片 | 图片引擎、`Kind=image`、图片扩展名 | 在详情页查看预览与图片直链 |
| 视频 | `.mp4/.mkv`、视频平台、Kind=video | 打开链接在线播放或查看详情 |
| 磁力 | `Kind=magnet`、magnet 链接 | 点击「复制磁力」使用磁力链接 |
| 代码 | GitHub、Stack Overflow、仓库/源码关键词 | 打开仓库或问答页查看源码与文档 |
| 论文 | arXiv、论文/paper 关键词 | 打开论文页查看摘要与 PDF |
| 网页 | 其它普通网页结果 | 打开链接阅读正文摘录 |

## 4. 14 个自研搜索插件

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

## 5. 反馈信息过滤器

过滤器分两层，先规则后 AI，所有分数与拦截原因都显示在结果卡片与详情中。

| 步骤 | 作用 |
| --- | --- |
| 意图分类 | 按关键词判定信息/文档/文件/电影/视频/软件；Agent 模式下同时给出期望结果形态 |
| 形态归类 | 规则 + AI 过滤完成后为每条结果标注 11 类内容形态，用于卡片徽章、详情建议与「形态」筛选 |
| 词法打分 | 统计词覆盖、意图证据词、标题/摘要权重 |
| 硬条件 | 必须包含词未命中即拦截，命中排除词即拦截 |
| 最低分 | 低于阈值的条目拦截 |
| AI 二次判定 | 计算源可用时逐条给出保留/拦截意见（图片模式最多复核 4 条） |
| 反馈学习 | 「有用」「不相关」写入 `zsearch.feedback.json` 影响后续排序 |

- 图片模式下，`baidu_shitu` 条目有 0.82 保底分，其他 `Kind='image'` 条目有 0.62 保底分，确保同款商品与相似图不会被规则阈值误杀。
- 「重新过滤」不重新联网，复用已有条目按新词表与反馈重算；图片模式同步保留图片保底分规则。
- 拦截状态示例：`命中排除词`、`低分过滤`、`AI 判定不相关`。

## 6. AI 找图 / 以图搜图流程

1. **选图与预处理**：`OpenImageDialog` 只选常见图片格式；`PrepareUploadImage` 对超过 2MB 或非 jpg/png 的图片用 `TJPicture/TJPEGImage` 缩放并压缩为 JPEG。
2. **视觉识图**：`TAnalyzeThread` 在后台把图片以 base64 data URL 发送到 `vision_base_url + /chat/completions`，系统提示要求模型只输出 JSON：
   `summary`（一句概述）、`subject`（主体）、`scene`（场景）、`ocr`（图中文字）、`style`（风格线索）、`keywords`（4–8 个关键词）、`queries`（2–4 条检索式）。
3. **容错解析**：`ParseVisionAnalysis` 支持 JSON 或散文化回复，修复缺失 `Ok` 与空 `Queries` 越界问题；失败时在日志与回答区给出可执行的修复提示（检查视觉模型地址/服务/模型名）。
4. **多引擎搜索**：`HandleAnalyzeDone` 自动勾选 `baidu_image`、`bing_image`、`baidu_shitu`，并把全部识图关键词与上下文传入流水线；流水线日志记录视觉模型给出的检索式。
5. **抓取与过滤**：并行召回网页、图片、百度识图；图片条目保留图片直链；结果经规则 + AI 二次判定过滤；`CacheImageThumbs` 用 4 秒超时下载最多 6 张非 WebP 缩略图到 `%TEMP%\zsearch_thumbs`。
6. **展示与回答**：结果卡片显示图片标签与摘要；详情页 `ImagePreview` 显示缩略图并列出图片直链；AI 回答先复述图片内容，再给出同款购买、出处与相似图建议，保留 `[1]` 引用。
7. **百度识图直连**：`baidu_shitu` 以 WinHTTP 二进制 POST 上传图片（multipart），解析返回 HTML 中的 `window.cardData` 与 `pcsimi` AJAX 结果，得到同款商品标题、价格、来源与相似图片 URL。

> 合规说明：图片仅发送到用户配置的**本地**视觉模型服务；若用户手动把视觉地址改为在线服务，则由用户自行承担图片外发风险。

## 7. 边搜边爬与磁力提取

- 每个插件先返回结果列表，再按「抓取页数」并发抓取排名靠前的详情页，抽取正文形成摘要。
- 摘要会与原始标题、来源一起进入过滤打分；结果详情页显示摘要、链接、磁力与打分理由。
- 磁力插件从详情页提取 `magnet:?xt=urn:btih:...`，解析 infohash、文件名与大小。
- 指定站点时，检索式自动附加 `site:` 限定，用于站内深搜。

![ZSearch Studio 结果详情](images/zsearch-studio-detail.jpg)

![ZSearch Studio 运行日志](images/zsearch-studio-log.jpg)

![ZSearch Studio 设置窗体](images/zsearch-studio-settings.jpg)

## 8. 计算源与视觉模型配置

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

## 9. 命令行模式

同一可执行文件同时提供 GUI、冒烟测试、自检与命令行：

```bat
bin\zsearch.exe
bin\zsearch.exe --cli --query="Lazarus FPC 教程" --provider=off --out=result.json
bin\zsearch.exe --cli --query="开源 AI 搜索工具 文档" --provider=local --manual --engines=bing,so360 --out=result.json
bin\zsearch.exe --selftest --out=selftest.txt
bin\zsearch.exe --smoke --out=smoke.json --shotdir=shots --bootlog=boot.log
bin\zsearch.exe --live="Lazarus FPC 教程" --shot=live.bmp --theme=dark --tab=answer
bin\zsearch.exe --auto-image=cup.jpg --shot=find.bmp --theme=light --tab=detail
```

`--cli` 常用参数：`--query`、`--site`、`--provider=local|deepseek|off`、`--engines=a,b`、
`--include`、`--exclude`、`--min-score`、`--fetch-topn`、`--max-per-engine`、`--variants`、
`--timeout`、`--intent`、`--no-ai-filter`、`--no-feedback`、`--no-ai`、`--manual`、`--agent`、`--out`。桌面 CLI 默认启用 Agent 模式，`--manual` 切回手动来源/类型，`--agent` 强制开启。

JSON 输出包含：`ok`、`query`、`intent`、`variants`、`raw`、`kept`、`answer_by_ai`、
`answer_error`、`engines`、`answer`、`log`、`items`。

## 10. 构建与安装

```powershell
lazbuild --build-all src\zsearch.lpi
lazbuild --build-all launcher\zsearch.launcher.lpi
```

- 工程文件：`src/zsearch.lpi`（主程序）与 `launcher/zsearch.launcher.lpi`（启动器）。
- 主程序产物 `bin\zsearch.exe`，启动器产物 `bin\zsearch-launcher.exe`。
- 改动 `.lfm` 后需全量重建：`lazbuild --build-all src\zsearch.lpi`。
- 源码位于 `src`，界面采用 `.lfm + .pas` 成对设计，见 [UI_DESIGN](UI_DESIGN.md)。
- 安装包由 `tools/build_installer.ps1 -Version 1.4.0 -Iscc <ISCC.exe>` 调用 `installer/ZSearchStudio.iss` 生成 `ZSearchStudio-Setup-1.4.0.exe`；Inno Setup 自动写入卸载注册表项 `DisplayVersion=1.4.0`、`DisplayIcon`，并创建桌面/开始菜单/卸载与使用手册快捷方式。

## 11. 实跑验证记录（1.2.0）

- **编译**：主程序（含 `zsearch.agent.pas`）与启动器全量编译成功。
- **`--selftest`**：48 / 48 PASS，`RESULT OK`（新增 Agent 规则规划、LLM 计划解析过滤、形态分类与统计、形态筛选等断言）。
- **`--smoke`**：33 / 33 PASS，输出 5 张界面截图（新增 Agent 开关、形态下拉、复制正文、演示答案 Agent 决策与类型筛选检查）。
- **本地模型 Agent CLI 实跑**：`qwen3-4b-instruct-2507` 自主规划 GitHub/Stack Overflow/百度/360，识别缺少文档后执行补充检索，输出代码/文档/网页并生成带引用回答（原始召回 23 条 → 保留 5 条）。
- **Agent UI 实跑**：输入「找一部 2024 年科幻电影 4K 磁力下载」：Agent 调度 LimeTorrents/磁力镜像、自动复盘补充检索，15 条保留、形态=磁力，详情显示内容类型与查看建议。
- **1.1 回归**：本地视觉模型 AI 找图、图片详情预览仍通过（识图约 3 秒、整链约 13 秒）。
- **限制**：百度匿名需验证；DuckDuckGo 国内超时；GitHub 仓库页抓取较慢，Agent 整链可能耗时 1–3 分钟。

- 说明：Agent 规划由本地模型完成时单次约需数十秒；若模型未按期返回，规划会回退确定性规则并继续搜索。

## 12. 合规与边界

- 工具只做公开网页检索、正文抓取与公开图片搜索，不破解登录、不绕过验证码。
- 「脱敏 / 绕着弯子搜」指查询改写、同义词、多引擎多路召回与本地模型过滤，不提供违法内容获取。
- 磁力插件只索引公开磁力元数据，不托管、不传输文件内容。
- 抓取频率受每引擎上限、超时与抓取页数限制，请遵守目标站点条款。

## 13. 相关文档

- [AI 搜索子系统指南](SEARCH_GUIDE.md)（Python `core/` 命令行内核）
- [UI 设计说明](UI_DESIGN.md)
- 仓库根目录 `README.md` / `README_en.md`

## 12. 1.3.0 品牌图标、安装器与使用手册

- **品牌图标**：`assets/branding/zsearch-studio.ico`（16/20/24/32/40/48/64/128/256）、`zsearch-studio-512.png`、`zsearch-studio-256.png`、`zsearch-studio-icon-sheet.png`，由 `tools/make_brand_assets.py` 纯代码绘制。
- **宣传图**：`assets/branding/zsearch-studio-hero-1600x900.png`、`zsearch-studio-promo-1200x630.png`，由 `tools/make_brand_promo.py` 生成，截图来自真实界面。
- **编译期图标与版本资源**：先运行 `powershell -ExecutionPolicy Bypass -File tools\build_resources.ps1` 生成 `src\zsearch.res` 与 `launcher\zsearch.launcher.res`；主程序 lpr 使用 `{$R 'zsearch.res'}`，启动器保留 `{$R *.res}` 并在 lpi 关闭自动清单（`UseWindowsManifest=False`、`UseXPManifest=False`）避免覆盖自有资源。
- **安装包品牌化**：`installer/ZSearchStudio.iss` 通过 `SetupIconFile` / `UninstallDisplayIcon` 与 `[Icons]` 为安装程序、桌面/开始菜单/卸载与使用手册快捷方式统一设置品牌图标；Inno Setup 自动写入卸载注册表项并创建 `docs\USER_MANUAL_zh.pdf` 入口，不再使用 7z SFX 与 `rcedit`。
- **使用手册**：`docs/USER_MANUAL_zh.pdf`（Edge 无头打印自 `docs/USER_MANUAL_zh.html`）与 `docs/USER_MANUAL_zh.md`，安装包内置。

## 1.3 Highlights

- Ember & Slate dual themes shared with Z-AgentChat.
- Top-bar `对话联动` button opens Z-AgentChat with `--prefill`; Z-AgentChat can call `zsearch.exe --cli` for automatic web search.
- Public Release ships installer only (`ZSearchStudio-Setup-1.3.0.exe`), no portable archive.


## 1.4.0 首启模型选择向导与统一安装器

- **首启向导（Ember & Slate）**：`launcher/zsearch.launcherform.lfm/.pas` 改用 `TZSPanel` 卡片 + `TZSButton` 按钮并应用 `zsearch.theme` 浅色主题；提供三张模型配置卡片：`标准模式（文本 + 视觉）`、`仅文本模式`、`纯规则模式`，选择后才启动引导脚本。
- **按配置自动下载**：`runtime/bootstrap.py` 新增 `--profile standard|text|none`；`none` 跳过模型下载/推理并把配置写为 `provider: "off"`，`text` 只下载并启动文本模型，`standard` 同时启动视觉模型。原 `--profile` 缺省为 `standard`，兼容旧调用。
- **统一安装器**：`installer/ZSearchStudio.iss`（Inno Setup 7，AppId `2F6D6B4A-9C1E-4A73-B5D8-7E1C3A9F4B21`）与 Z-AgentChat `ZAgentChat.iss` 采用同一套现代向导、当前用户安装、品牌图标、快捷方式与卸载风格；`tools/build_installer.ps1` 改为组装 stage 后调用 `ISCC.exe`，不再打包 7z SFX。
- **独立运行与兼容联动**：ZSearch Studio 继续保持独立安装与运行；Z-AgentChat 3.2 安装程序将 ZSearch 作为可选组件（完整安装默认勾选，轻量安装不内置），并继续自动发现外部独立安装的 ZSearch Studio，未找到时纯文字对话。
- **验证（1.4.0）**：ZSearch Inno 安装包静默试装成功，卸载项 `DisplayVersion=1.4.0`、`DisplayIcon` 正确；已安装副本 `--selftest` / `--smoke` 退出码 0；`--profile none` 实测写入 `provider: "off"` 并跳过模型下载；Z-AgentChat 3.2 完整/轻量两种静默安装与 `--smoke` 119/119 均通过。

## 1.5+ Z 系爬虫增强抓取（六爬虫集成）

- **集成范围**：把 Z 系全部 6 个爬虫项目接入 ZSearch Studio——`zCrawl-LF`（Scrapy）、`zScrapling-LF`、`zTrafilatura-LF`、`zYtDlp-LF`、`zColly-LF`、`zKatana-LF`；由 `core/zcrawler_bridge.py`（纯标准库，`--probe` / `--request ... --out ...`）以子进程统一编排，Pascal 侧 `src/zsearch.crawlers.pas` 负责开关解析、请求 JSON 构造、超时/取消与结果回读。
- **自动调度**：`src/zsearch.pipeline.pas` 在 Agent 复盘后、召回为空判断前加入「3c 爬虫阶段」：按查询意图与结果形态推断目标（movie/video/file/software/doc/image/info），挑取得分最高的 http 种子，按爬虫分工并发调度（zTrafilatura 抽正文、zColly 站内多页、zKatana 端点/链接发现、zCrawl/zScrapling 抓 HTML 并扫描 magnet/ed2k/下载扩展名、zYtDlp 解析视频站），一级结果中的候选链接再合并做二级追搜；直链用 HTTP HEAD/Range 探测（HTTP 200/206 且非 text/html 才标记「✔ 可下载：...」并注明大小/类型），磁力项标 `kind=magnet`、`downloadable=True`；产出以 `AddUnique(..., 1.20)` 合并、保留块在 ApplyRules 后为「Z 系爬虫确认的下载/资源」抬分保底。
- **透明性**：Z-AgentChat 或 CLI 等外部调用方只看到增强后的 `items` 与 `engines`（如 `Z 系爬虫 · zColly：✓ 3 条 · 2643ms`），无需感知内部爬虫调度；日志中记录目标、计划、各爬虫产出与二级追踪数量。
- **开关/条件**：主窗体侧栏 `ChkCrawlerOn`（启用总开关）+ `ChkListCrawlers`（六爬虫勾选）+ `BtnCrawlerCfg` 打开 `ZSearch.CrawlerForm`（`zsearch.crawlerform.lfm/.pas`：总开关、六爬虫、深度 1–2、最大页数 2–30、超时 5–90 秒、下载探测、爬虫目录、Python 路径、探测环境按钮与结果文本）。配置持久化键：`crawler_enabled`、`crawlers`、`crawler_depth`、`crawler_max_pages`、`crawler_timeout_sec`、`crawler_download_probe`、`crawler_root`、`crawler_python`（默认启用、全部 6 个、深度 2、6 页、20 秒、开启下载探测）。
- **CLI**：`--crawler` / `--no-crawler`、`--crawlers=...`、`--crawler-depth`、`--crawler-pages`、`--crawler-timeout`、`--download-probe` / `--no-download-probe`、`--crawler-root`、`--crawler-python`；输出 JSON 增加 `crawler_enabled`、`crawlers_cfg`、`crawler_depth`、`crawler_max_pages`、`crawler_timeout_sec`、`crawler_download_probe` 与爬虫引擎统计。
- **验证记录（本机实跑）**：`lazbuild --build-all src/zsearch.lpi` 编译通过；`zsearch.exe --smoke` 34/34 PASS（新增「crawler conditions dialog builds with 6 crawlers」）；CLI 实跑「流浪地球 1080P 下载」启用爬虫：zColly/zScrapling 等产出并入结果、`engines` 列出各爬虫统计并显示「爬虫阶段到达总时限」容错；`--no-crawler` 时 `crawler_enabled=false` 且不调度任何爬虫（2.9 秒返回）；`--probe` 六爬虫全部可用（scrapy 2.20.0、scrapling 0.5.4、trafilatura 2.4.0、yt-dlp 2026.12.12、gocolly v2.3.0、katana v1.9.0）；本地夹具电影页实测命中磁力 + 可下载 mkv（HTTP 200 · 5.0 MB · video/x-matroska）。
