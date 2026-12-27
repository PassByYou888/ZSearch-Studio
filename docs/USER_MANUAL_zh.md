# ZSearch Studio 使用手册（1.4.0）

> 完整图文版：打开 `docs/USER_MANUAL_zh.pdf` 或 `docs/USER_MANUAL_zh.html`。安装后可从开始菜单「ZSearch Studio 使用手册」直接打开 PDF。
>
> **一句话：** 为自由而搜 —— AI 时代的个人深度搜索台。输入你要找的东西，Agent 自动选搜索引擎与改写检索式，边搜边爬，经本地模型与反馈过滤后，按结果形态交付文件、文档、磁力、图片与带引用的回答。

![ZSearch Studio 主视觉](../assets/branding/zsearch-studio-hero-1600x900.png)

## 1. 核心能力

- **对话联动**：顶栏「对话联动」把当前输入带入 Z-AgentChat；对话中由联网开关决定是否调用 ZSearch 的 CLI、引擎池、爬虫与过滤链，并把编号引用回注回答。
- **Agent 自动搜索**：识别意图与期望结果形态，自主选择引擎与检索式，首轮覆盖不足时复盘补搜；模型不可用时自动回退规则规划。
- **14 个自研搜索插件**：`bing`、`so360`、`quark`、`baidu`、`duckduckgo`（默认关闭）、`github`、`arxiv`、`hackernews`、`stackoverflow`、`limetorrents`、`magnet_meta`、`baidu_image`、`bing_image`、`baidu_shitu`。
- **本地模型优先**：安装包自带 Z-AgentHub 运行环境与 llama-server，默认本地文本模型 `qwen3-4b-instruct-2507` 与视觉模型 `qwen3-vl-4b-instruct`；也可在设置中切换 DeepSeek 或纯规则模式。
- **边搜边爬 + 反馈过滤**：多引擎召回 → 并发抓正文 → BM25 / 向量重排 → 意图与词覆盖 → 必须/排除词 → 最低分 → AI 二次判定 → 有用/不相关反馈学习。
- **11 类结果形态**：文档、文件、纯文本、URL、列表、图片、视频、磁力、代码、论文、网页。
- **AI 找图 / 以图搜图**：本地视觉模型把图片拆成概述、主体、场景、图中文字、风格、关键词与检索式，再跨引擎找同款与相似图。
- **原生桌面 UI**：Lazarus 4.8 + FPC 3.2.2（LCL）开发，`.lfm + .pas` 成对维护，Ember & Slate 浅色/深色双主题；编译时通过 `src\zsearch.res` 和 launcher 资源内嵌品牌图标。

## 2. 安装与首次启动

1. 运行 `ZSearchStudio-Setup-1.4.0.exe`（Inno Setup 7 向导，默认安装到 `%LOCALAPPDATA%\Programs\ZSearch Studio`，无需管理员权限）。
2. 桌面 / 开始菜单的「ZSearch Studio」、开始菜单「ZSearch Studio 使用手册」、开始菜单「卸载 ZSearch Studio」以及「应用和功能」中的卸载项，均显示统一的青绿色放大镜 + AI 星芒图标；版本登记为 `1.4.0`。
3. 首次启动打开 Ember & Slate 启动向导，先选择模型配置，再点击「开始并进入 ZSearch」：
   - **标准模式（文本 + 视觉，推荐）**：下载 Qwen3-4B 文本模型（约 4.0 GB）与 Qwen3-VL 视觉模型（约 2.5 GB + 0.8 GB 投影文件），启用完整 AI 搜索、Agent 自动规划与 AI 找图；
   - **仅文本模式**：只下载文本模型（约 4.0 GB），AI 找图可稍后在设置中补配视觉模型；
   - **纯规则模式**：零下载、立即进入，使用内置规则规划与 14 个搜索插件，可随时到设置里切换为本地模型。
4. 启动向导按所选配置部署内置 Z-AgentHub 运行环境、下载对应模型（支持断点续传）、启动本地推理服务并写入 `app\zsearch.config.json`，就绪后自动打开主界面。首次下载需要网络，之后本地推理可离线；搜索引擎与抓取本身仍需联网。

安装目录包含 `app\`、`docs\`（含本手册 PDF）、`assets\branding\`（图标与宣传图）、`runtime\`、`vendor\z-agenthub\`；应用数据位于 `%LOCALAPPDATA%\ZSearchStudio`。

## 2.1 对话联动（Z-AgentChat 3.2 兼容）

- 在 ZSearch Studio 输入需求后点击顶栏「对话联动」，会打开 Z-AgentChat 并把当前输入作为 `--prefill` 带入输入框（不会自动发送，按 Enter 发送）。ZSearch Studio 独立运行，不依赖 Z-AgentChat；没有安装 ZSearch Studio 时，Z-AgentChat 直接进行纯文字对话。ZSearch Studio 独立运行，不依赖 Z-AgentChat；没有安装 ZSearch Studio 时，Z-AgentChat 直接进行纯文字对话。
- Z-AgentChat 顶栏的「联网·自动 / 总是 / 关闭」胶囊控制搜索：自动模式由对话模型判断是否需要联网；需要时后台调用本机 `zsearch.exe --cli`，按当前问题规划多引擎检索、抓取和过滤，回答卡片显示「已联网搜索 · N 条来源」徽标与 `[1][2]` 引用。
- 点击回答卡片上的搜索徽标，会反向打开 ZSearch Studio 并带入当前检索词，方便继续深挖。
- Z-AgentChat 的「设置 → ZSearch 联动…」可配置 ZSearch 可执行文件路径、联网模式、引擎覆盖与超时；命令面板 `Ctrl K` 也提供「ZSearch 联动设置…」「打开 ZSearch Studio」。

## 3. 界面导览

![主界面](images/zsearch-agent-answer.jpg)

- **左侧栏**：「新搜索」「最近搜索」「Agent 来源池 · 14 个自研」（全选/清空/单独勾选来源）、「Z 系爬虫 · 增强抓取」（启用总开关 + 六个爬虫勾选 + 「爬虫条件（深度/页数/探测）」按钮）与简短说明。
- **顶部输入条**：输入需求，点「搜索」或按 Enter；右侧有「Agent 搜索」「AI 找图」「停止」。
- **搜索选项行**：类型、站点、计算源、Agent 自动规划；支持指定域名深搜与切换模型来源。
- **过滤条**：包含词、排除词、广告过滤、最低分、抓页数、AI 二次判定、反馈学习、形态筛选与「重新过滤」。
- **搜索结果**：标题、摘要、来源、内容类型徽章、评分、磁力/直链；双击打开链接，单击看详情。
- **右侧标签页**：「AI 回答」带 `[编号]` 引用的报告；「结果详情」摘录、类型、查看建议、链接与缩略图；「运行日志」Agent 决策与抓取过程。
- **底部操作栏**：打开链接、复制链接、复制磁力、有用 +、不相关 -、导出报告、复制正文。

主题：右上角一键切换浅色 / 深色；设置入口为右上角「设置」。

## 4. 五种典型用法

1. **直接输入需求（Agent 自动搜索）**：保持「Agent 自动规划」勾选，输入如「找一部 2024 年科幻电影 4K 磁力下载」，点「搜索」。查看 AI 回答、搜索结果与运行日志。
2. **找文档 / 文件 / 磁力**：输入「找一份 PDF 规范文档」或电影名 + 清晰度 + 磁力；按「形态」筛选，选中条目点「复制磁力」「打开链接」或「复制正文」。
3. **指定站点深搜**：在「站点」填写 `github.com`、`docs.python.org` 等域名；只保留想用的来源可在左侧来源池取消其他勾选；取消「Agent 自动规划」可回到手动模式。
4. **AI 找图**：点「AI 找图」选照片或截图，可点「重新识图」「清除图片」；视觉模型拆图后自动勾选图片插件，多源找同款与相似图，详情页预览缩略图与直链。
5. **过滤与反馈学习**：修改包含词/排除词/最低分/抓页数后点「重新过滤」；点「有用 +」或「不相关 -」让反馈学习记住偏好。

## 5. Agent 的工作方式

1. 理解需求：识别意图与期望形态，原始需求始终保留为第一条检索式。
2. 规划来源与改写：模型给出每一步检索式、目标引擎与目的；不可用时回退规则规划。
3. 并发召回与抓取：多引擎并行搜索并抓取高分网页正文。
4. 反馈过滤：BM25 + 可选向量重排，再做词覆盖、必须/排除词、最低分与 AI 二次判定。
5. 复盘补搜：首轮覆盖不足时自动追加补充检索并合并结果。
6. 组织输出：按结果形态生成带引用回答与清单，回答头部显示 Agent 调度摘要。

结果形态：文档、文件、纯文本、URL、列表、图片、视频、磁力、代码、论文、网页；过滤条「形态」可筛选，详情显示内容类型与查看建议。

## 6. 本地模型、DeepSeek 与脱敏绕搜

- **本地模型（默认）**：OpenAI 兼容接口，默认 `http://127.0.0.1:1234/v1`，默认模型 `qwen3-4b-instruct-2507`；支持 LM Studio / llama-server / Ollama。
- **DeepSeek**：在设置中填写 API Key、模型与接口地址；Key 只保存在本机 `zsearch.config.json`。
- **不使用模型**：全部流程走规则改写、BM25 与反馈过滤。

“脱敏绕搜”指把原始意图留在本机，由本地模型改写成搜索引擎更容易接受的中性描述、同义词、拆词、英文术语或分步关键词，并配合多轮检索式、站点定向与本地过滤，减少固定关键词被拒答或搜不到结果的情况；不是破解网站或绕过法律限制。请遵守当地法律与目标网站条款，不搜索、下载或传播违法内容；使用 DeepSeek 时查询与抓取内容会发送给该服务。

## 7. 搜索设置

![搜索设置](images/zsearch-studio-settings.jpg)

- **计算源（文本模型）**：计算源类型（本地 / DeepSeek / 不使用模型）、本地模型地址与模型名、DeepSeek Key / 模型 / 地址；可点「测试计算源」。
- **视觉模型**：视觉模型地址与模型名，可点「测试视觉」；默认 `http://127.0.0.1:1234/v1` 与 `qwen3-vl-4b-instruct`。
- **搜索与抓取**：请求超时 3–120 秒、抓取超时、每引擎上限 1–30 条、抓取正文页数 0–10 页、改写变体数 1–5 条。
- **引擎凭证（可选）**：百度 Cookie、GitHub Token，留空即匿名。

保存后写入程序同目录 `zsearch.config.json`。

### 7.1 Z 系爬虫增强抓取

主界面左侧栏「Z 系爬虫 · 增强抓取」可随时开关和选择参与抓取的爬虫：

1. 勾选「启用爬虫（按搜索目的自动调度）」（总开关）；下方勾选要允许的爬虫：zCrawl（Scrapy 深度抓取）、zScrapling（页面抓取/反爬）、zTrafilatura（正文抽取）、zYtDlp（视频站解析与搜索）、zColly（站内多页抓取）、zKatana（链接/端点发现）。
2. 点「爬虫条件（深度/页数/探测）」打开条件对话框：可设爬取深度（1–2 级）、最大页数（2–30）、每爬虫超时（5–90 秒）、是否校验可下载性（直链 HTTP 探测、磁力直接标记可下载）、爬虫目录与 Python 解释器；点「探测爬虫环境」可查看六个爬虫是否可用及版本，点「保存」写入配置并回到主界面。
3. 正常搜索即可：搜索召回后会自动从高分结果页出发，按搜索目的（搜电影找片源/磁力、找文档抽正文、找图提图片链接、找软件/文件找下载等）选择已勾选的爬虫抓取一级页面，并对候选链接做二级追搜；找到的磁力与可下载直链会标注「✔ 可下载：…」或「磁力链接（可直接交给下载器）」并合并到结果里。外部调用方（如 Z-AgentChat 通过 CLI 调用）无需任何改动，只看到增强后的搜索结果。
4. 关闭总开关后完全不启动爬虫；某个爬虫缺失或失败只在运行日志中记录并跳过，不阻塞搜索。爬虫目录与 Python 默认自动探测，也可在对话框中手动填写。

## 8. 常见问题

- **首次启动一直在下载模型**：确认网络可用；模型支持断点续传；只想立即使用可在启动向导选「纯规则模式」，或用环境变量 `ZSEARCH_MODEL_PATH` / `ZSEARCH_VISION_MODEL_PATH` / `ZSEARCH_VISION_MMPROJ_PATH` 复用已有模型。
- **本地模型未连接**：确认 llama-server / LM Studio 正在监听 `127.0.0.1:1234`，在设置中「测试计算源」；模型不可用时会自动降级规则模式。
- **某个引擎无结果**：查看「运行日志」；百度网页与部分磁力镜像可能受网络与安全验证影响，单引擎失败不影响其他引擎。
- **关键词被搜索引擎拒绝**：保持 Agent 自动规划让本地模型改写；尝试站点定向、英文术语或垂直来源。
- **AI 找图无识别**：在设置中「测试视觉」，确认模型名与地址；首次加载需数秒，稍后点「重新识图」。
- **卸载**：开始菜单「卸载 ZSearch Studio」或 Windows「应用和功能」；卸载程序会移除应用与运行环境，已下载模型与应用数据位于 `%LOCALAPPDATA%\ZSearchStudio`，如需彻底清理可手动删除该目录。

## 9. 命令行与构建

```powershell
zsearch.exe --selftest
zsearch.exe --smoke
zsearch.exe --cli --query="开源 AI 搜索工具" --provider=local --out=result.json
zsearch.exe --cli --query="流浪地球 1080P 下载" --intent=movie --crawler --crawlers=zcrawl,zcolly --crawler-depth=2 --crawler-pages=6 --out=result.json
zsearch.exe --cli --query="开源 AI 搜索工具" --no-crawler --out=result.json
zsearch.exe --auto-image=photo.jpg --shot=find.bmp --tab=detail

# 开发者：先生成图标资源，再编译与打包
powershell -ExecutionPolicy Bypass -File tools\build_resources.ps1
lazbuild --build-all src\zsearch.lpi
lazbuild --build-all launcher\zsearch.launcher.lpi
powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1 -Version 1.4.0 -PythonZip <zip> -LlamaDir <dir> -Iscc "ISCC.exe"
```

- 仓库：<https://github.com/PassByYou888/ZSearch-Studio> / <https://gitee.com/passbyyou888/ZSearch-Studio>
- 项目页：<https://zpascal.net/project.html?id=zsearch-studio>
- 许可证：MIT
- 版本：1.4.0（Ember & Slate 首启模型选择向导、Inno Setup 统一安装器、与 Z-AgentChat 3.2 联动兼容）