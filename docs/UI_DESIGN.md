# ZSearch Studio 1.4 界面设计说明（Lazarus + FPC / LCL）

本文记录 ZSearch Studio 1.4 的界面工艺与控件台账，遵循 Z 系 LCL 现行标准与 `92_TOOL_PRODUCT_DESIGN`
工具即产品体系：文本 `.lfm` 窗体文件与 `.pas` 成对保存，禁止纯代码拼全部控件，正文不小于 12pt，
自绘控件只在 `TZSPanel` / `TZSButton` 中扩展，所有视觉结论以真实截图复验为准。

## 1. 视觉语言与布局原则

- 视觉体系：Ember & Slate 双主题（与 Z-AgentChat 3.1 共用；浅色暖羊皮纸背景、暖白卡片、余烬橙强调色；深色暖黑背景、深灰卡片、余烬橙强调色），取代 1.2 的 Z-Studio 2.12 青绿色板。
- 布局：左侧固定 256px 导航栏 + 右侧主工作区；工作区自上而下为顶栏、Hero 搜索卡、图片卡（AI 找图时出现）、过滤条、左右分栏（结果卡片列表 + AI 回答/结果详情/运行日志）与底部操作栏。
- 工具定位：不是一次性 Demo，而是可独立传播的桌面产品；主操作「开始搜索 / AI 找图 / 重新过滤」始终在视线内，搜索框占位提示使用叠放的 `LblQueryHint`，避免输入区出现大片空白。
- 按钮语义：`TZSButton.ButtonKind` 0 主按钮、1 次按钮、2 幽灵按钮、3 柔和按钮、4 危险按钮、5 页签；自绘时先填父背景再绘圆角，`DoubleBuffered=True`，消除深色主题白边与白角。

## 2. 窗体与源码对应

| 窗体 | 设计文件 | 代码文件 | 用途 |
| --- | --- | --- | --- |
| 主窗体 | `src\zsearch.main.lfm` | `src\zsearch.main.pas` | Agent 自动/手动搜索、AI 找图、结果列表、形态筛选、回答、详情、日志、导出 |
| 设置窗体 | `src\zsearch.settingsform.lfm` | `src\zsearch.settingsform.pas` | 计算源、视觉模型、搜索与抓取、引擎凭证 |
| 启动器窗体 | `launcher\zsearch.launcherform.lfm` | `launcher\zsearch.launcherform.pas` | 首次启动部署运行时、下载文本与视觉模型、打开主程序 |

- 主窗体根类名 `TSearchMainForm`（1360×900），设置窗体根类名 `TSettingsForm`（860×840）。
- 自绘控件单元 `src\zsearch.ui.pas` 提供 `TZSPanel` 圆角卡片与 `TZSButton` 自绘按钮；主题单元 `src\zsearch.theme.pas` 提供浅深语义色板与父背景查询。
- Agent 规划单元 `src\zsearch.agent.pas` 提供 Agent 计划结构、模型规划与规则回退、补充检索规划、11 类结果形态分类与统计。
- 视觉分析单元 `src\zsearch.image.pas` 提供 `TAnalyzeResult`、`TAnalyzeThread`、`AnalyzeImage`、`ParseVisionAnalysis`、`AnalysisToText/Context/KeywordsText`、`TestVisionModel`、`DiscoverVisionModel`。

## 3. 主窗体控件台账

- 侧栏：`SidebarPanel` 品牌区（`ShapeBrandMark`/`LblBrand`/`LblBrandSub` 本地 Agent 自主 AI 搜索）；`BtnNewSearch` 新搜索；`ListHistory` 最近搜索；`ChkListEngines` 14 个自研插件复选清单（标题「Agent 来源池 · 14 个自研（可排除）」），配 `BtnAllEngines`/`BtnNoEngines`；底部 `LblSideCardTitle`/`LblSideTip`/`LblSideFooter`（1.3 版本）说明搜索流程。
- 顶栏：`HeaderPanel` 内 `LblPageTitle`/`LblTagline` 与 `BtnChat`「对话联动」、`BtnGuide`、`BtnTheme`、`BtnSettings`；`BtnChat` 打开 Z-AgentChat 并携带当前输入作为 `--prefill`。
- Hero 搜索卡：`HeroCard` 内 `EditQuery` 输入需求，`LblQueryHint` 叠层占位提示（编辑或点击即隐藏）；`BtnSearch`（Agent 模式文案「Agent 搜索」）/`BtnImageSearch`/`BtnStop` 三个主操作；`ComboIntent` 类型（Agent 模式锁定自动识别）、`EditSite` 站点、`ComboProvider` 计算源、`ChkAgentAuto`「Agent 自动规划」开关；右下 `LblShortcut` 提示「Enter 搜索 · 双击打开」。
- 图片卡：`ImageHost` + `ImageCard`，仅在 AI 找图时显示；`ImageThumb` 本地缩略图、`LblImageName` 文件名、`LblImageSummary` 识图摘要；`BtnAnalyzeAgain` 重新识图、`BtnClearImage` 清除图片。
- 过滤条：`FilterCard` 内 `EditInclude` 包含词、`EditExclude` 排除词（`RefreshFilterHints` 恢复占位提示）、`ComboMinScore` 最低分、`ComboFetchTopN` 抓取页数、`ChkAiFilter` AI 二次判定、`ChkFeedback` 反馈学习、`LblKind` + `ComboKind` 结果形态筛选（全部类型 + 11 类）、`BtnRefilter` 重新过滤；下方 `LblFilterStatus` 显示过滤统计、耗时与形态统计。
- 结果列：`ListResults` 用 `OnDrawItem` 自绘结果卡片（标题、来源与评分、摘要、保留/拦截标签、内容类型徽章、图片槽位）；`EmptyPanel` 及 `LblEmptyTitle`/`LblEmptyDesc`/`LblEmptyTags` 显示空状态与修复建议；`LblResultsTitle`/`LblResultsMeta` 显示计数。
- 右侧栏：`TabBar` 内 `LblTabAnswer`/`LblTabDetail`/`LblTabLog` 三个自绘页签；`MainPages`（`ShowTabs=False`）承载 `MemoAnswer` AI 回答、`TabDetail`（`ImagePreview` 图片预览 + `MemoDetail` 详情）、`MemoLog` 运行日志。
- 底栏：`BottomPanel` 内 `BtnOpenUrl`/`BtnCopyUrl`/`BtnCopyMagnet`/`BtnUp`/`BtnDown`/`BtnExport`/`BtnCopyText`（复制正文），以及 `LblPhase` 阶段与 `ProgressSearch` 进度条。
- 对话框：`OpenImageDialog` 选择图片，`ExportDialog` 导出报告。

## 4. 设置窗体控件台账

- 计算源（文本模型）：`ComboProvider`、`EditLocalUrl`、`EditLocalModel`、`EditDsKey`、`EditDsModel`、`EditDsBase`、`LblDsHint`；`LblDsHint` 关闭 `AutoSize` 并换行，修复右侧截断。
- 视觉模型（AI 找图/以图搜图）：`EditVisionUrl`、`EditVisionModel`、`LblVisionHint`、`BtnTestVision`，支持测试连接与自动发现模型。
- 搜索与抓取：`EditTimeout`、`EditFetchTimeout`、`EditMaxPerEngine`、`EditFetchTopN`、`EditMaxVariants`、`LblRuntimeHint`。
- 引擎凭证：`EditBaiduCookie`、`EditGithubToken`，仅写入本机配置。
- 底栏：`LblTestResult`、`BtnTestProvider`、`BtnSave`、`BtnCancel`。

## 5. 主题与交互约定

- `zsearch.theme.pas` 统一管理浅色/深色两套语义色；切换主题后遍历控件重设颜色，并刷新自绘列表、页签高亮与底栏。
- 字体：正文不小于 12pt，中文使用微软雅黑优先；搜索框、过滤框、摘要与详情正文保持一致行距。
- 回车开始搜索；搜索在后台线程执行，主线程仅通过定时器更新状态、卡片列表与详情，避免界面假死。
- 选择图片后先压缩（超过 2MB 或非 jpg/png 时用 `TJPicture/TJPEGImage` 缩到最长边 1280、质量 88），再在后台调用本地视觉模型；识图完成后自动勾选图片插件并发起多引擎搜索。
- 图片模式下：跳过 API/磁力等无关引擎与 DuckDuckGo，最多使用 3 条视觉检索式；规则过滤保留 `Kind='image'` 条目并给出 `baidu_shitu` 0.82 / 其他图片 0.62 的保底分；完成后优先选中带本地缩略图的图片结果，直接在详情页显示预览图。
- 「重新过滤」只走规则与反馈，不重新联网，不调用 AI；重新过滤后保留当前形态筛选，若某形态为空则显示空状态。
- Agent 自动模式：勾选 `ChkAgentAuto` 时锁定类型下拉、按钮改为「Agent 搜索」，搜索中在回答区与日志显示 Agent 规划；取消勾选恢复手动来源/类型；搜索后台线程结束后统一刷新卡片、详情与状态。
- 关闭窗体时若正在搜索，弹出确认并安全停止后台任务。
- 设置窗体打开时回填当前配置，保存后立即生效并写回配置文件。

## 6. 截图与视觉复验

- 桌面不可见会话下采用 `WM_PRINT`（含子控件与擦除背景）绘制到内存位图，按窗口矩形裁剪客户区保存 BMP，再转 JPG 入库 `docs/images`。
- 已验证并入库的截图：
  - `zsearch-studio-light.jpg`：1.2 浅色主窗体（Agent 自动规划开关、形态筛选、复制正文、Agent 决策演示）。
  - `zsearch-studio-dark.jpg`：1.2 深色主窗体（按钮无白边，文字对比度正常）。
  - `zsearch-studio-settings.jpg`：设置窗体（860×840，视觉模型卡片与 DeepSeek 提示完整）。
  - `zsearch-studio-detail.jpg` / `zsearch-studio-log.jpg`：演示数据的结果详情页与运行日志页。
  - `zsearch-agent-answer.jpg` / `zsearch-agent-detail.jpg`：1.2 真实本地模型 Agent 搜索实跑（2024 科幻电影 4K 磁力 → Agent 调度磁力来源并自动补充检索 → 回答页 Agent 决策与详情页内容类型/查看建议）。
  - `zsearch-ai-image-answer.jpg` / `zsearch-ai-image-detail.jpg`：真实本地视觉模型 AI 找图实跑（马克杯照片 → 百度识图同款商品与相似图 → 详情页图片预览）。
- 冒烟测试 `--smoke` 共 33 项检查（含主窗/设置窗矩形、深色主题、过滤基线、引擎列表、Agent 开关、形态下拉、复制正文、演示答案 Agent 决策、类型辅助函数、离线规则规划、LLM 计划 JSON 解析、形态筛选隔离与恢复等），全部 PASS；截图输出到独立测试目录，不进入仓库。
- 视觉验收点：无白条/白角、无乱码、文字不截断、按钮对齐、弹窗完整不裁切、深浅主题对比度一致。

## 7. 首次启动向导窗体（1.4 Ember & Slate）

- `TForm` · `LauncherForm`：900×720 首启向导弹窗，浅色 Ember & Slate 主题
- `TZSPanel` · `HeaderPanel`：顶部品牌区：`ShapeBrand` 余烬橙竖条、`LblBrand`、`LblTitle`、`LblSubtitle`
- `TZSPanel` · `CardStandard / CardText / CardNone`：三张圆角模型配置卡片，选中态用余烬橙边框与浅橙底
- `TRadioButton` · `RbStandard / RbText / RbNone`：三选一：标准（文本+视觉）/ 仅文本 / 纯规则（零下载）
- `TLabel` · `LblStep / LblStandardDesc / LblTextDesc / LblNoneDesc`：步骤标题与各配置说明
- `TLabel` · `LblStatus`：当前状态（强调色表示进行中、红色失败、绿色就绪）
- `TProgressBar` · `ProgressBar`：按 `PROGRESS n msg` 更新
- `TMemo` · `MemoLog`：等宽日志区，自动脱敏本地路径
- `TZSButton` · `BtnStart / BtnRetry / BtnOpenDir / BtnExit`：主操作「开始并进入 ZSearch」、重新检查、打开目录、退出/取消

- 窗体文件：`launcher/zsearch.launcherform.lfm` 与 `.pas` 成对维护，工程搜索路径包含 `..\src` 以复用 `zsearch.theme` 与 `zsearch.ui` 的 `TZSPanel` / `TZSButton`。
- 首次启动不再自动下载：用户先选择配置，点击「开始并进入 ZSearch」后启动器调用 `bootstrap.py --profile <standard|text|none>`，再解析 `PROGRESS` / `LOG` / `READY` 输出；成功自动拉起主程序。
- 视觉验收：`docs/images/zsearch-launcher.png` 为真实窗口 PrintWindow 截图，三张卡片、说明文字、日志与按钮均完整无截断。

## 8. 相关文档

- [ZSearch Studio 使用说明](ZSEARCH_STUDIO.md)
- [AI 搜索子系统指南](SEARCH_GUIDE.md)（Python `core/` 命令行内核）
- 知识库：`91_LAZARUS_UI/LCL/control-accumulation.md`、`92_TOOL_PRODUCT_DESIGN/`、`00_刚性红线_UI必须先设计文件后代码.md`