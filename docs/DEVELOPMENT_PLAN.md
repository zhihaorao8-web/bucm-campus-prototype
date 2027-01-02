# 当前开发进度与下一步

更新：2027-01-02。本页仅维护当前基线、进行中/待审核阶段与独立待验事项。已合入历史阶段见[历史开发归档](archive/DEVELOPMENT_PLAN_HISTORY.md)，近期验证证据见[STATUS](STATUS.md)，全部历史索引见[归档总索引](archive/INDEX.md)，发布记录见[Releases](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases)，生效规则见[PROJECT_BRIEF](PROJECT_BRIEF.md)。

## 0.7 发布

用户已授权发布 0.7。基于 `main@4fe9ff7` 冻结候选，执行候选 CI、双包及升级核验，按[发布流程](VERSIONING.md#发布前检查)核对 GitHub、CNB 和两条更新清单。见[验证记录](STATUS.md#07-发布验证)。

## 课表换周与学期入口

基于 `0c795c6` 已修复换周引起的日期折行与布局跳动，移除课表顶栏和正文的学期选择。保留今日选学期和学期内找课。[合成验证](STATUS.md#课表换周与学期入口)通过。用户已审核通过并授权通过 [PR #59](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/59) 合入 `main`，不涉及发布。

## 课表与设置界面合入

2027-01-02，用户确认将 `codex/schedule-layout-01` 从 `08ea15f` 到 `9143c19` 的六个界面提交一并合入 `main`。下列五项为同一批次，含周表和日表各一次提交。今日 B 和时间轴对齐已在基线内。见[集成验证](STATUS.md#课表与设置界面合入)，合并和主线检查结果以对应 PR 与 GitHub Actions 为准。未发布。

## 项目信息 04

按 Pen 组合稿 04 在 Flutter 调整品牌区、更新与构建分组、开发者、四款工具标志和仓库入口。沿用现有更新流程及外链权限。[离线资产、合成预览和变更范围检查](STATUS.md#项目信息-04)通过。

## 亚克力材质 02

用户选定 Pen 02，优先滚动性能。同步 [材质分级](../DESIGN.md#材质动效与降级)、公共卡片、今日、课表和更多账号卡。列表复用弥散背景，周表底板及课程格不加滤镜。[本地验证](STATUS.md#亚克力材质-02)通过，真机帧耗待测。

## 外观设置精简

按用户确认同步更新 Pen、[设计及验收规范](../DESIGN.md#开发顺序与参数来源)和 Flutter。移除手动对比度设置，用「背景」控制背景主题与纹理，保留旧版其他偏好。见[本地验证](STATUS.md#外观设置精简)。`7c6f64c` 已通过用户审核。

## 更多布局 03

在 `0ba0e3d` 上按 Pen 第三版接入 01 账号卡、四格校园服务与课表录播双操作。登录状态只用于本次运行的界面展示，退出复用设置页确认和清理。见[本地验证](STATUS.md#更多布局-03)。更多页已通过用户审核。

## 课表布局 01

从 `08ea15f` 按 Pen「01 · 周课表 · 工作日」调整课表顶栏、周导航和五列周表，随后在 `d10e0f6` 上补齐同组「03 · 日课表 · 周三」的七日日期条、当日课数和课程卡片。保留学期切换、找课、录播、冲突和详情入口。见[本地验证](STATUS.md#课表布局-01)，课表方案已通过用户审核。

## 骨架屏与录播分页合入

2027-01-01，用户授权将截至 `a1c5c62` 的教务、图书馆、单课录播、今日直播骨架和录播分页修复合入 `main`。合入前补齐录播骨架测试登记，合并与检查状态以 GitHub PR 和主线记录为准。见[集成检查](STATUS.md#骨架屏与录播分页合入)。

## 今日直播骨架屏第四批

按用户确认的 A 版，仅在查询今日直播场次时展示信息占位。核对查询取消、打开课程中心、无匹配、认证、播放准备与减动效，完成后待审核。见[验证记录](STATUS.md#今日直播骨架屏第四批)。

## 录播分页大字号修复

修复 320dp、两倍字号下本次课回放分页按钮溢出，复核课程回放共用分页栏、翻页动作和常规字号布局。见[验证记录](STATUS.md#录播分页大字号修复)。

## 单课录播骨架屏第三批

用户确认 A 版，范围为课程回放与本次课回放首次读取目录。复用公共流光组件，保留已有目录、认证、汇总和直播原有行为。核对两入口、窄屏大字、减少动画与学校页面入口，完成后待审核。见[验证记录](STATUS.md#单课录播骨架屏第三批)。

## 图书馆骨架屏第二批

用户确认 A 版后，已在独立页和底栏入口接入楼层列表、区域座位、我的预约三处流光骨架。保留刷新、认证和预约读写逻辑。见[验证记录](STATUS.md#图书馆骨架屏第二批)。

## 教务查询骨架屏第一批

基于 `afc33a9`，用户确认 A 方案。考试安排和体测成绩均已接入课程成绩页提取的公共流光组件，独立页与底栏入口同步生效。统一三页标题行，按用户反馈移除「正在读取…」，保留骨架与读屏播报，结果返回后条数靠右。保持现有结果内容、认证和请求行为。见[验证记录](STATUS.md#教务查询骨架屏第一批)。

## UI 专项合入

2027-01-01，用户审核通过 `fd2a14c` 的 Debug 预览并授权合入 `main`。范围为成绩查询骨架屏、三批 UI 优化及今日首页方案 B。集成时保留主线 [#54](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/54) 的学校网页退场修复。见[预览与集成验证](STATUS.md#ui-专项合入)。本次不改版本、不发布。

## UI 专项第三批次

以 `00835ce` 为基线，保留今日页方案 B。按用户授权由 Codex 负责本批界面和集成，分组覆盖课表与课次（06、08、09）、服务入口与教务（10–12）、图书馆（13–14）、课堂与播放器（15–17）、设置与更新（18–20）。保留默认五列，排除 07、21。沿用公共组件和零解释性文案规范，保持认证、写入、播放与更新边界。已完成 14 项界面调整、受影响模块回归和 30 组中文合成前后对照，见[验证记录](STATUS.md#ui-专项第三批次)。用户已审核通过。

## 今日首页方案 B

以 `4db420f` 为基线，按已确认的 Pen 方案 B 调整今日顶栏、日期与教学周、引文、焦点卡和时间线。保留切换学期、课表导入、详情和录播入口。已用合成课表核对普通宽度、窄屏大字、深色和高对比度，相关主机检查通过，详见[验证记录](STATUS.md#今日首页方案-b)。按反馈修正时间线圆点随课程卡高度居中的布局。此项独立交付。

## UI 专项第二批次（01–05）与零解释文案原则

基于 `f81c388`，完成第二批次 5 项核心界面优化（`01` 今日页大字首屏与一言后移、`02` 登录与隐私「默认不保存密码」口径统一、`03` 教务查询分状态唯一主操作与错误恢复、`04` 批量录播导入进度态与结果态分离、`05` 图书馆预约核对与提交分离及待核对引导），并按用户要求落实「零解释性文案原则」（删除页面冗余解释段、流程旁白与汇总废话，必要合规与授权边界统一收进就近 `(i)` `AppInfoDisclosure` 轻浮层或压缩为单行短词，并为登录勾选项补齐独立读屏语义动作），同步写入 [DESIGN.md](../DESIGN.md#文案分级与合规零解释性文案原则) 与 [AGENTS.md](../AGENTS.md)。成绩骨架屏 A（`teaching_grade_skeleton.dart`）及全部认证、保存条件、教务只准备学期与预约零自动重发红线均保持不变。主机全量受影响测试与 5 张修改前后真实 Flutter 对比图视觉审查均已通过，详见[验证记录](STATUS.md#ui-专项第二批次0105与零解释文案精简)。第二批次用户审核通过。

## UI 专项第一批次公共底座与 320dp 顶栏

基于 `a0de19c`，按五大设计原则完成第一批次（`F1–F5` 公共底座 + 320dp 大字公共顶栏修复）：建立三层 `AppSemanticColors` 语义令牌与 5 个高频公共组件（`AppInlineAlert`、`AppKeyValueRow` / `AppKeyValueGroup`、`AppInfoDisclosure`、`AppSheetHeader`、`AppRouteSelector` + 通用 `showAppAnchoredMenu`），收敛 4 倍数间距与窄屏 `AppLayout.pageHorizontalInset`，基于 Flutter 3.47.9 原生 `RoundedSuperellipseBorder` / `ClipRSuperellipse` 建立 `AppShape` 连续圆角与 `AppRadius.concentric` 等距内缩并统一 28dp 抽屉顶角，新增 `AppHeaderLayout` + `AppAdaptiveTopBar` 与课堂 `QuietSliverAppBar` 2.0× 大字适配，同步写入[界面与交互开发规范](../DESIGN.md) Do / Don't 与合规文案红线。主机合成测试与修改前后高清视觉对比复验均已通过，详见[验证记录](STATUS.md#ui-专项第一批次公共底座与-320dp-顶栏)。第一批次用户审核通过。

## 课程成绩查询骨架屏

基于 `58083c0`，已在独立页和底栏入口接入本人手动查询时的流光骨架屏，保留取消和学校页面入口，减少动画时静态显示。连接、登录、其他教务查询和数据处理不变。见[合成验证与待验项](STATUS.md#课程成绩查询骨架屏)。随本次 UI 专项合入。

## 学校网页退场闪现

2026-12-31，用户反馈修复版真机测试未再发现闪现，已同意合入主线。共用网页层保留实例、隐藏时不绘制，直播登录中转保持遮挡，教务、图书馆、课表和录播在退出后拦截迟到的网页显示请求。保留主动查看、网页历史返回、必要认证与既有会话策略。详见[回归、模拟器检查和真机反馈](STATUS.md#学校网页退场闪现)。

## 0.68 发布

[小杏er 0.68](releases/0.68.md) 已公开预发布。双包和序号 5 清单已上线，正常版完成模拟器应用内升级。详见[发布验证](STATUS.md#068-发布验证)。

## 校园登录优化 V2

S1–S3 已于 2026-12-30 随 [PR #47](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/47) 合入 `main@897a766`。本项以 `22f2ae9` 为计划基线，目标是减少重复登录和等待，并在重新打开应用、切换前后台或完成认证后继续原任务。仅设 S1–S3 三阶段，遵守[问题准入与停止条件](PROJECT_MANAGEMENT.md#问题准入与停止条件)。现行实现与排障见[登录维护指南](CAMPUS_LOGIN.md)，历史取舍见[调研决策](research/CAMPUS_LOGIN_RESEARCH.md)。

### S1 主线整合与能力确认

- 独立分支 `codex/login-v2-s1` 起于远端 `main@9659179`（0.67），整合来源分支 `codex/architecture-optimization@4c1f82e`（0.64）。[差异与整合依据](STATUS.md#校园登录-v2-计划切换)。
- 沿用主线的教务单独授权：默认关闭，仅限本人主动前台直连考试、成绩或体测，登录后只准备可选学期。
- 登录、凭据与教务单独授权已完成[宿主回归](STATUS.md#s1-登录凭据与教务)，[图书馆复用与查单](STATUS.md#s1-图书馆复用与查单)与[课堂整合与全阶段宿主回归](STATUS.md#s1-课堂整合与阶段复核)通过，未发现重复认证入口或重复轮询冲突，已随 [PR #47](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/47) 合入 `main`。

### S2 日常登录体验优化

仅处理下表四项。按[生效需求](PROJECT_BRIEF.md)先用业务会话，再复用统一认证，仅在业务已有授权且官方表单就绪时允许一次前台补登，必要时由本人验证后继续。保留 TLS、域名、凭据加密、取消和退出保护，不后台重登或保活。

| 项目 | 允许改动与验收 |
|---|---|
| S2-1 P0 减少多余登录 | 通用登录后图书馆能复用时直接显示业务内容，教务进入查询准备，录播进入目录。确需本人认证才提示登录，网络错误不触发误登录。不要求所有方向互通。 |
| S2-2 P0 连接与加载 | 删除已确认的重复探测，保留有效数据，解决可复现的加载不结束、失败后无法重试。已有数据尽快显示，有效会话正常网络下 1–3 秒为参考，校方耗时不作硬指标。禁止新网络框架、后台预连接、长期轮询和毫秒级专项重构。 |
| S2-3 P0 重复认证 | 正常关闭重开后有效会话可复用，重启后保存的凭据可按授权使用。一次恢复最多自动提交一次，短信由本人完成，成功不重复登录。仅处理正常操作可复现的本地丢失，不承诺免短信或固定有效期。 |
| S2-4 P1 原任务恢复 | 录播继续目录或原课程，图书馆恢复原查询，教务准备查询，课表由本人再点刷新。切出去看短信后可继续，预约及取消只查单不重放。不新增全局任务恢复。 |

[S2 宿主验收](STATUS.md#s2-日常登录体验)通过，并已随 [PR #47](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/47) 合入 `main`。已移除未保存密码时复用图书馆会话所需的额外点击，其他路径复用现有实现。

### S3 日常使用验收与收尾

集成代码 `70e7d53` 已完成[宿主检查与本地双包核验](STATUS.md#s3-集成检查与日常验收)。[0.68 候选验证](STATUS.md#068-候选验证)补充了隔离 Android 方法通道、原生媒体、压缩 XLS 和同类型覆盖升级检查。本轮暂缓真机登录、短信切换、关闭重开及自然失效恢复，以下现场路径与日常观察仍待验证。

- 原则上一台物理手机、一份正常包。本人授权并认证，检查首次登录、教务准备、图书馆免多点、课表导入后取得录播来源、关闭重开、切换短信、自然失效恢复、主动退出清理。退出可用独立环境，不破坏需保留的会话。
- 建议随日常使用观察 3–7 天，只统计手输账密、短信验证、多余登录提示、长时间等待和恢复失败次数。不固定打点、不主动制造失效、不记录敏感数据、不阻塞其他开发。未发生记未覆盖。
- 后续真机与校方验收须另获授权。补齐日常观察或确认结项后转正常维护。

### 旧计划处置

P1、P2、P4.1 基础及 N/O、T5b、T9b 冻结，P3 仅补日常验收。P4.1-P 归档，Q 按研究结论结束，不接入登录成功显式 flush。P4.2 结束，P4.3 只保留 S2 常用路径，P5 暂缓。取消极限并发、永久挂起与人工重复回调专项、跨业务全排列、多模拟器长期对照、精确寿命和固定 24/72 小时及 7 天采样、认证方式长期比较。不得改名重启或继续抽象登录架构。真实安全风险单独评估。[历史证据](STATUS.md#校园登录-v2-计划切换)保留。

## 当前基线

- **最新公开发布**为 Android 预发布 **小杏er `0.68 / code28`**（`v0.68@aed895c`，Flutter `0.68.0+28`）。本版改进图书馆会话复用、录播恢复和前台补登保护。[GitHub](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.68) · [CNB](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.68) · [精确提交 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52701649752)
- **0.67 后主线已合入**：[PR #47](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/47)（`main@897a766`，校园登录优化 V2 S1–S3 集成与[登录指南](CAMPUS_LOGIN.md)）、[PR #48](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/48)（`main@c34ce36`，[直播故障定位](CLASSROOM.md#直播故障定位)）、[PR #49](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/49)（`main@b413998`，模块维护文档校准与[文档管理规范](DOCUMENTATION_STANDARDS.md)）、[PR #50](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/50)（`main@a79be8f`，[0.64 直播诊断包证据归档](archive/STATUS_0.64_live.md)）。
- **课堂直播四阶段优化**已通过 [PR #38](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/38) 合入 `main@827c945`，随 [0.66 预发布](releases/0.66.md)交付。
- **0.64 的主线起点**为 `main@a44b0fc`，已合入 Glisse 液态玻璃底栏及轻新课堂直播。[PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) · [PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32)
- **0.63 的主线起点**为 `main@6f0451b`，已合入首轮及第二轮性能优化。[PR #28](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/28) · [PR #29](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/29)
- **主线包含的既有改动**
  - [PR #23](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/23)（`main@2d17f72`）：默认 3 席底栏（「今日／课表／更多」）、可选 1 项固定常用入口（图书馆 / 考试 / 成绩 / 体测）与顶栏独立「应用设置」。
  - [PR #24](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/24)（`main@7114dc1`）：代码结构优化阶段 1–4B（消除循环导入、统一受限 WebView 与会话代次守卫、瘦身 `AppShell`、拆解图书馆 UI 与 `ClassroomCoursePage`、`mobile/lib/ui/` 79 个文件按域归档为 8 个子目录）。
  - [PR #26](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/26)（`main@70a459d`）：校园登录集中在「更多」，功能页顶栏图钉、图书馆透明顶栏及教务线路控件等实看调整。
- **分支保护**要求 GitHub `main` 的 `quality` 检查通过。正式生产签名与后续版本发布均待用户对应授权。

## 轻新课堂直播

- **2026-12-30 旧分支归档。** [补录 0.64 诊断包验证](archive/STATUS_0.64_live.md)，按原文比对和文档检查核验。保留三个提交的归档标签，核对远端后清理旧分支，不改变发布版本。

- **2026-12-30 维护文档。** 汇总[直播故障定位](CLASSROOM.md#直播故障定位)和最小回归路径，对照 0.67 与主线认证差异。仅核对源码、合成用例与文档链接，[检查记录](STATUS.md#直播维护文档核对)完成后停审。

- **已交付基线。** HTTPS 直连直播首版已随 [0.64 预发布](releases/0.64.md)合入 `main@a44b0fc`（[PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32)），四阶段直播优化已随 [0.66 预发布](releases/0.66.md)合入 `main@827c945`（[PR #38](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/38)）。[已确认范围](PROJECT_BRIEF.md#轻新课堂规则) · [会话与媒体契约](CLASSROOM.md#直播接入契约) · [直播播放底层](PLAYER.md#直播播放底层) · [历史实施明细](archive/DEVELOPMENT_PLAN_HISTORY.md#轻新课堂直播历史实施记录)
- **[0.67 预发布](releases/0.67.md)。** 已完成直播会话恢复、四节点校验、双路校时与播放器界面适配。[模拟器校方实播复测](STATUS.md#模拟器校方实播复测)及用户反馈的真机测试通过。未逐项核实断网恢复、自然下播与人工听音。

## 原生校园登录阶段 5：真机联调与自然跨天验收（历史）

阶段 1–4（原生账号密码、短信二次验证、Android Keystore 加密保存、企业微信扫码显式存相册、手机号登录及录播/图书馆前台单次自动提交）均已获用户审核通过并随 `0.5`/`0.6` 发布。旧版记录如下，后续观察遵循 V2。

- **已完成真机样本（2026-11-30）**：原生账号密码 + 短信验证 + 本机保存通过；课表经 WebVPN 回跳后本人再次点击刷新成功；约 11 小时间隔录播刷新直接复用会话；图书馆切回校园网后未手输账密，完成短信挑战后自动恢复楼层目录。[首次真机认证](archive/STATUS_0.41_0.42.md#2026-11-30-阶段-5-真机校园登录与保存) · [隔夜复测](archive/STATUS_0.41_0.42.md#2026-11-30-阶段-5-真机隔夜复测)
- **阶段 5 剩余待验**：录播自然会话失效后的账密单次恢复、直连 CAS 真机扫码（含微信/企业微信识别与客户端唤起）及手机号登录、相册写入实测。固定时间采样已取消。

### 真机跨天记录口径

以下用于解释历史样本。日常观察不更改系统回填或校方记住选项，无法区分回填来源时记为未知。详见[会话采样方法](research/SESSION_LONGEVITY_TEST.md)。

| 次日观察 | 验收结论 |
|---|---|
| 业务会话有效，或经学校单点登录直接恢复 | 记为会话复用成功；自然过期后的账密恢复仍待独立采样。 |
| 查看录播课程或图书馆座位时出现官方直连密码表单 | App 回填并提交 1 次，手输账号和密码各 0 次；遇短信挑战时记录原生验证页出现、本人验证及原查询恢复结果。 |
| 打开课表并手动刷新 | 打开即读离线课表；联网刷新由本人点击，遇重登回跳后再由本人点击刷新，全程读取已保存账密 0 次。 |
| 断网、超时、无权限、取消或改密 | 验证分类提示与原操作结束状态；改密/错密/换号使用合成账号覆盖。 |

## 独立待验与待确认事项

| 项目 | 剩余事项 |
|---|---|
| 课表 | 修复版已通过本学期独立官方 XLS 对照和模拟器 DOM 切换保护测试。「无课表课程」独立列表待产品确认。[课表验收](archive/STATUS_0.41_0.42.md#2026-11-23-课表读取修复) |
| 本科教务查询 | 三项查询已在模拟器与真机完成双线路验收并随 `0.6` 发布。剩余真实学校样本待验：期末考试非空记录、真实多页课程成绩分页、体测有值单项的单位/补测/免测标记。[教务验收汇总](archive/STATUS_0.5_0.6.md#2026-12-01-本科教务查询验收汇总) |
| 学校认证与 WebVPN | 模拟器已有 WebVPN 课表回跳与录播原任务回跳样本；本轮 0.68 暂缓真机登录、短信切换、关闭重开及自然失效恢复，另待补门户直连回跳、上游故障、录播自然失效恢复、直连 CAS 真机扫码/手机号，跨天按 [S3](#s3-日常使用验收与收尾) 自然观察。[课表恢复](archive/STATUS_0.41_0.42.md#2026-11-23-课表完整学期与-webvpn-恢复验收) · [录播恢复](archive/STATUS_0.41_0.42.md#2026-11-23-录播-webvpn-回跳验收) · [会话采样](research/SESSION_LONGEVITY_TEST.md) |
| 录播 | 人工实际听音质量与完整课时播放已获用户真机验证通过（无需重验）。剩余待验：启用水印的画面组合、不同媒体节点/网络组合及真实中断后的同步恢复。[播放器验收表](research/PLAYER_ACCEPTANCE.md) |
| 图书馆 | 物理真机上的真实提交、查单与取消，按学校回执核对（模拟器已有真实端到端样本）。[真实验收记录](archive/STATUS_0.1_0.4.md#2026-11-20-图书馆座位预约真实验收) |
| Android 真机与无障碍 | 「更多」、「应用设置」及功能页固定入口真机目检、真机性能与功耗（`FrameTiming`）、完整 TalkBack、预测返回预览与取消、物理键盘反向遍历。[UI 验证记录](research/UI_VALIDATION.md) |
| 分支保护与发布 | `main` 已启用 `quality` 必过保护。正式生产签名待建立，后续版本待对应发布授权。[版本与发布规范](VERSIONING.md) |
| 结构整理 | 阶段 1–4B 已合入 `main@7114dc1`，架构优化 AO-1–AO-7 已通过 [PR #35](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/35) 合入 `main@0b53669`（见[历史架构看板](archive/DEVELOPMENT_PLAN_HISTORY.md#架构优化协作看板)）。播放器等[大页面](ARCHITECTURE.md#结构边界与遗留大文件)的进一步拆解尚未排期。 |

学校观看记录、图书馆其他业务、提醒、社区、下载、后台播放及 iOS/Windows 均需另行确认。[课堂直播首版](#轻新课堂直播)仍待物理真机整版实播。上述待验事项由用户确认阶段后安排。

## 已合入历史阶段归档

下列阶段均已完成并合入 `main`，详细实施表与分阶段证据链接已原文移入[历史开发归档](archive/DEVELOPMENT_PLAN_HISTORY.md)；完整历史检索见[归档总索引](archive/INDEX.md)。

| 历史主题 | 合入 / 发布基线 | 归档入口 |
|---|---|---|
| 开发会话交接（阶段 1–3）与 DeepSeek / Stitch Loop 协作接入（阶段 1–6） | `main@f409973` / [PR #44](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/44) | [开发会话与上下文用量](archive/DEVELOPMENT_PLAN_HISTORY.md#开发会话与上下文用量) · [DeepSeek 与 Stitch Loop 协作接入](archive/DEVELOPMENT_PLAN_HISTORY.md#deepseek-与-stitch-loop-协作接入) |
| 教务前台恢复（P1–P3）、短信二次验证提示分类与录播读取卡顿专项 | `v0.67` / [PR #45](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/45) | [短信二次验证提示分类](archive/DEVELOPMENT_PLAN_HISTORY.md#短信二次验证提示分类2026-12-20) · [教务前台恢复](archive/DEVELOPMENT_PLAN_HISTORY.md#教务前台恢复2026-12-182026-12-20) · [录播读取卡顿专项](archive/DEVELOPMENT_PLAN_HISTORY.md#录播读取卡顿专项2026-12-18已审核) |
| Android 应用更新（CNB U0–U5） | `v0.65` / [PR #36](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/36) | [Android 应用更新（CNB）](archive/DEVELOPMENT_PLAN_HISTORY.md#android-应用更新cnb) |
| 架构优化 AO-1–AO-7 与文档治理 | `main@0b53669` / [PR #35](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/35) | [架构优化协作看板](archive/DEVELOPMENT_PLAN_HISTORY.md#架构优化协作看板) · [项目文档治理](archive/DEVELOPMENT_PLAN_HISTORY.md#项目文档治理) |
| 0.64、Glisse 液态玻璃底栏（LG-1–LG-4）与直播首版 | `v0.64` / [PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) · [PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32) | [底栏液态玻璃重构](archive/DEVELOPMENT_PLAN_HISTORY.md#底栏液态玻璃重构glisse-光学升级已合入-main14673cb) · [直播历史实施记录](archive/DEVELOPMENT_PLAN_HISTORY.md#轻新课堂直播历史实施记录) |
| 0.63 与两轮性能优化 | `main@6f0451b` / [PR #28](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/28) · [PR #29](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/29) | [性能优化第二轮](archive/DEVELOPMENT_PLAN_HISTORY.md#性能优化第二轮已合入-main6f0451b) · [性能优化首轮](archive/DEVELOPMENT_PLAN_HISTORY.md#性能优化首轮已合入-main494bca3) |
| 底栏实看调整与代码结构优化（1–4B） | `main@70a459d` / [PR #24](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/24) · [PR #26](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/26) | [底栏实看调整](archive/DEVELOPMENT_PLAN_HISTORY.md#底栏实看调整已合入-main70a459d) · [代码结构优化与精简](archive/DEVELOPMENT_PLAN_HISTORY.md#代码结构优化与精简已完成并合入-main7114dc1) |
