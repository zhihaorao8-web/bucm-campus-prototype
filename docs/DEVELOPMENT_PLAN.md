# 当前开发进度与下一步

更新：2026-12-23。本页维护当前基线、进行中阶段与独立待验事项。历史分项证据见[STATUS](STATUS.md)、[发布记录](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases)及 Git 历史，生效规则见[PROJECT_BRIEF](PROJECT_BRIEF.md)。

## 当前基线

- **2026-12-23 · [Blackboard 刷题](#blackboard-刷题-p2)** P2–P5、P6.1 含补充验证及 P6.2 已审核通过。[P6.3](STATUS.md#blackboard-p63-会话与入口核实) 已接入正式应用，当前仅核对说明页。普通复习的未做测验目录仍只读。

- **课堂直播四阶段优化**已通过 [PR #38](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/38) 合入 `main@827c945`，随 [0.66 预发布](releases/0.66.md)交付。

- **最新公开发布**为 Android 预发布 **小杏er `0.66 / code26`**（`v0.66@225bb13`，Flutter `0.66.0+26`）。[GitHub](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.66) · [CNB](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.66) · [精确提交 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49274933332)
- **0.64 的主线起点**为 `main@a44b0fc`，已合入 Glisse 液态玻璃底栏及轻新课堂直播。[PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) · [PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32)
- **0.63 的主线起点**为 `main@6f0451b`，已合入首轮及第二轮性能优化。[PR #28](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/28) · [PR #29](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/29)
- **主线包含的既有改动**
  - [PR #23](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/23)（`main@2d17f72`）：默认 3 席底栏（「今日／课表／更多」）、可选 1 项固定常用入口（图书馆 / 考试 / 成绩 / 体测）与顶栏独立「应用设置」。
  - [PR #24](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/24)（`main@7114dc1`）：代码结构优化阶段 1–4B（消除循环导入、统一受限 WebView 与会话代次守卫、瘦身 `AppShell`、拆解图书馆 UI 与 `ClassroomCoursePage`、`mobile/lib/ui/` 79 个文件按域归档为 8 个子目录）。
  - [PR #26](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/26)（`main@70a459d`）：校园登录集中在「更多」，功能页顶栏图钉、图书馆透明顶栏及教务线路控件等实看调整。
- **分支保护**要求 GitHub `main` 的 `quality` 检查通过。正式生产签名与后续版本发布均待用户对应授权。

## Blackboard P6 未做测验练习模式

依据[桌面抽样](STATUS.md#blackboard-p6-前期验证)，首版拟支持本人在学校官方页面主动开始或继续后，将当前页完整可见的单选题读入本机练习。目录无法判断是否首次尝试。校方可能记录开始、计时和自动保存，退出本机练习不会撤销尝试。应用不替本人开始、重试、填写、保存或交卷。

| 阶段 | 范围和交付物 | 最小检查与审核条件 |
|---|---|---|
| P6.1 验证 Android 路径 | 在独立调试工具验证目录、说明页、现有尝试与作答页的跳转，检查新窗口、重定向、表单和自动保存行为。普通复习保留原拦截规则。 | 先用合成 WebView 逐项验证。真实验证优先由本人继续已有尝试。若无法区分开始、保存和交卷，或必须新开尝试，停下说明原因，不扩大放行范围。 |
| P6.1 补充验证 | 在独立调试包验证本人触发进入已有页、单次读取、移除并销毁网页后才交付只读副本。 | 对照同址 POST、自动跳转、迟到结果及退出，核对本机改选没有产生网页请求。真实入口无可靠证据时不试点、不重放，停审。 |
| P6.2 读取与校验 | 平台层只读可见题号、题干、标签和控件类型。领域层单独表示无答案的题目，保留原序。缺失、歧义、复杂媒体和未验证题型按题提示跳过，分页只处理当前页。 | 用合成 30 题、150 选项及异常样本验证对应关系。缺项不拼凑，零道可练时不给出开始入口。不读隐藏答案、控件取值和原有作答，不自动翻页。 |
| P6.3 正式入口与会话 | 在「更多 → 刷题」增加独立入口，提示可能消耗次数并确认。普通目录保持只读。本人在官方页选测验、核对说明，规则符合时手动开始或继续，再点「读取本页」。 | 首版只支持允许多次、可稍后继续、无计时和截止限制的自我测验。限次、限时、强制完成、禁止回退、已过期或规则不明时停止。双击、重定向、认证过期、后台和导航切换不得自动重放开始动作或接收过期内容。 |
| P6.4 本机练习 | 复用现有练习布局、题目导航和确认弹层。单独维护本轮选择，支持顺序或随机、改选、跳过、标记待看和答题卡。结束显示已答、未答和待看数量，另列无法读取的题号。 | 常驻「仅本机练习，不判分，不回填或提交学校」。不接收藏或错题记录。手动返回时确认清除本轮选择并回到官方页。断开、注销和切换模式时立即清除。验证 320dp 双倍字号、浅深色、高对比和减少动效。 |
| P6.5 集成复核 | 静态分析、刷题专项、原有已交复习与独立题库回归、隔离模拟器及本人授权的学校验证。同步需求、设计、架构和验收记录。 | 合成页核对本机作答前后网页选项不变、无新增保存或提交动作。分别记录模拟器、真实学校和物理真机结果。真实页面只记录匿名计数。 |

**P6.2 已审核通过。** [读取与校验](TESTING.md#p62-当前页单选题读取)仅在隔离样例中调用。支持当前页连续或非起始题号，保留原序，冲突题和缺失题号不进入练习。无可用题目时 `canPractice` 为假。未接入真实学校或新增正式入口。

**P6.3 正式入口待审核。** 「更多 → 刷题 → 进入未做测验」须先确认风险。本人在官方页选课并打开测验说明，点「读取本页」核对规则后关闭本次网页。独立调试包此前只证实允许稍后继续和多次尝试，仍不能确定次数上限、计时、截止、回退或是否扣次。当前入口到说明页为止，禁止进入真实作答页。表中的开始、继续及读题仍待完整规则验证，P6.4 未启动。详见[证据](STATUS.md#blackboard-p63-会话与入口核实)。

仅凭 GET、点击手势或按钮文案无法判定是否消耗次数。销毁网页无法撤回已发出的保存。若采用销毁方案，P6.4 的返回目标应改为断开状态，不能自动重载原页，需在实施前确认。P6.4 及以后未实施。多选、跨页合并、跨次存档和答案匹配不在首版范围内。

## Blackboard 刷题 P2

2026-12-20 本人授权连续推进至 P5 并统一审核。[验证记录](STATUS.md#blackboard-p2-验证)区分校方抽样、合成回归与隔离模拟器验收。

- P2.1–P2.2 已实现课程、已评分项目、多次提交及复查读取。独立工具在模拟器登录后可定位 3 条课程和 5 条已评分项目。含答案样本 20/20 题可对应原选与标记，其中 7 题有多选作答记录。学校没有明示题型，不能把其余 13 题判为单选。另一份 20/20 题仅可回顾题干和分数。
- P2.3–P2.5 已接入「更多 → 刷题」。本人前台连接并在官方页完成所需认证，主动读取可重复复查的已交记录。选项和答案标记完整的题目可在本机顺序或随机练习、核对和错题重练。未向学校提交。
- P3 本机记录按材料主动启用。收藏、练习统计和最近答错的题需再次打开材料匹配。学校提交标识无法唯一确定时仅支持内存练习。
- P4 未做测验评估止于目录。已知链接会进入启动流程，尚无不消耗次数即可预览题目的证据。仅显示标题和数量，不开放未做题练习。
- P5 [独立题库](TESTING.md#独立题库)可离线粘贴自有 JSON，校验后复用本机练习与记录。题库原文不持久化。

待验项包括主应用本人认证后的原生列表跳转、真实提交标识覆盖、整套复习与本机记录匹配，以及物理真机表现。

## Blackboard 刷题 P1

2026-12-19 选择已交复习、未做练习和独立题库方向。仅批准 P1 技术验证，使用独立 Android 调试包，不接入正式入口。验证 HTTPS 统一认证、本人可见课程与测验目录、已交复查的选项及答案标记覆盖，仅回传匿名计数。未做测验止于目录，不创建尝试。独立题库仅验证合成输入，不导入真实内容。

**P1 抽样验证通过，2026-12-20 已审核。** [桌面和 Android 模拟器的真实学校样本](STATUS.md#blackboard-p1-验证)均能区分两类已交复查。模拟器已验证扫码回跳、课程与测验目录、已评分列表及两份复查。独立题库仅通过合成验证，物理真机未验。

## Android 应用更新（CNB）

- U0 已验证测试仓库的匿名清单、分段下载与正常版逐字节回读，限当时电脑网络。旧清单未签名，不作为客户端可信输入。
- **U1 已审核通过**（`dd1975a`）。完成[清单协议](APP_UPDATE.md)、生成与验签、重放判断、版本兼容性、来源及双包隔离。[验证范围](STATUS.md#应用更新-u1)。
- **U2 已审核通过（`c5853a8`）**。前台检测、独立存储与身份核验（`37d6cc1`），主壳安全提醒、项目信息手动检查、开关、跳过与恢复、浏览器发布页已接入。宿主与隔离模拟器通道合成检查通过。[验证范围](STATUS.md#应用更新-u2)。默认构建未配置长期公钥，未启用在线更新。
- **U3 已审核通过（`e4a2694`）**。前台下载、断点续传、取消清理与 APK 校验（`9b384d5`）已接入更新抽屉和设置页，保留浏览器下载。合成测试、窄屏预览与隔离模拟器 CNB 续传的[验证范围](STATUS.md#应用更新-u3)已记录。默认构建未启用在线更新。
- **U4 已审核通过（`2c64ca8`）**。安装前复验、系统授权与确认（`7e8303e`）已接入项目信息和更新抽屉。隔离包与正常包名各自完成[模拟器升级验证](STATUS.md#应用更新-u4)。默认构建暂未启用在线更新。
- **U5 已审核通过（`7970813`）**。已在 [CNB](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.64) 镜像 GitHub 0.64 原始双包并上线两份独立签名清单。校园网和运营商直连均完成[电脑端回读与验签](STATUS.md#应用更新-u5)。
- **[0.65 已发布](releases/0.65.md)**。双包接入正式公钥，完成 0.64 覆盖升级模拟器验证。CNB 双通道均已切换至序号 2，已通过 [PR #36](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/36) 合入主线，详见[发布验证](STATUS.md#065-发布验证)。
- **发布与更新流程文档**。整理[维护者发布流程](APP_UPDATE.md#u5-正式镜像操作顺序)和[用户更新步骤](../README.md#应用内更新)，核对命令、清单与失败处理。仅做文档和本地示例验证，推送后停审。

## 项目文档治理

**已审核通过。** 已更新[文档索引](../README.md#文档索引)，统一现行需求、构建及验收说明，并将本地标题链接检查和人工复核纳入[长期维护流程](PROJECT_MANAGEMENT.md#文档与证据分工)。[治理与验证记录](STATUS.md#项目文档治理)列出核对范围和限制。保留历版发布说明、需求来源及分阶段证据。

## 架构优化协作看板

长期维护见[项目架构设计规范](ARCHITECTURE_STANDARDS.md)。[规范整理与核对](STATUS.md#项目架构设计规范)仅涉及文档，保留各阶段已有审核状态。

**AO-1 至 AO-7 已集成，进入合并准备。** `codex/architecture-optimization` 以 `main@23f200a`（0.64 / code24）为基线。[合并前复核](STATUS.md#架构优化合并准备)覆盖全量宿主回归、集成测试静态分析、设备证据与回退点。以 PR 核对最终提交、双预览包及必需的 `quality` 检查，准备完成后停审。实际合入、改版本和发布另行确认。

[任务单、分工与交接模板](ARCHITECTURE_PLAN.md) · [审查证据与验证缺口](STATUS.md#2026-12-12-架构审查) · [协作规范](PROJECT_MANAGEMENT.md)

| 阶段 | 交付目标 | 前置 | 负责人 / 在办分项 | 当前状态 |
|---|---|---|---|---|
| [AO-1](ARCHITECTURE_PLAN.md#ao-1) | 录播准备异常时释放原生会话 | 计划已通过 | Codex 集成与修复 | [已实现](STATUS.md#ao-1-录播会话释放)，`6b417b1` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48929807401) |
| [AO-2](ARCHITECTURE_PLAN.md#ao-2) | 退出部分失败的反馈与重试 | 用户已指定处理 | Codex 负责清理逻辑、隐私页与验证 | [已审核通过](STATUS.md#ao-2-退出学校会话)，`9d0cc04` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48931803025) |
| [AO-3](ARCHITECTURE_PLAN.md#ao-3) | 测试助手隔离与依赖检查 | AO-2 审核通过 | Codex 负责测试与工具 | [已审核通过](STATUS.md#ao-3-测试助手与依赖检查)，`e24b00b` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48934342160) |
| [AO-4](ARCHITECTURE_PLAN.md#ao-4) | 会话代次、清理协调与适配器解耦 | AO-2 的失败回归已锁定 | Codex 负责会话、录播仓库接入与验证 | [已审核通过](STATUS.md#ao-4-会话代次与清理协调)，`e44e805` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48938035630) |
| [AO-5](ARCHITECTURE_PLAN.md#ao-5) | 教务查询结果绑定试点 | AO-4 已审核通过 | Codex 负责平台、应用层与页面接入 | [已审核通过](STATUS.md#ao-5-教务查询结果绑定)，`c64897b` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48940257937) |
| [AO-6A](ARCHITECTURE_PLAN.md#ao-6) | 课堂点播请求、来源分页与认证次数 | AO-5 已审核通过 | Codex 负责应用层、课程页接入与验证 | [已审核通过](STATUS.md#ao-6a-课堂点播与来源分页)，`b89268d` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48943353210) |
| [AO-6B](ARCHITECTURE_PLAN.md#ao-6) | 校园登录单次恢复判断 | AO-6A 已审核通过 | Codex 负责应用层、登录页接入与验证 | [已审核通过](STATUS.md#ao-6b-校园登录单次恢复)，`a85769a` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48956185565) |
| [AO-6C](ARCHITECTURE_PLAN.md#ao-6) | 图书馆预约、取消确认与写后查单 | AO-6B 已审核通过 | Codex 负责控制器、页面接入与验证 | [已审核通过](STATUS.md#ao-6c-图书馆确认与写后查单)，`2b59351` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48958011897) |
| [AO-6D](ARCHITECTURE_PLAN.md#ao-6) | 课表导入步骤、轮询取消与学期起点 | AO-6C 已审核通过 | Codex 负责协调器、页面接入与验证 | [已审核通过](STATUS.md#ao-6d-课表导入与学期起点)，`00dcc80` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48963200263) |
| [AO-6E](ARCHITECTURE_PLAN.md#ao-6) | 课程跳转、共用分段控件与主壳固定入口同步 | AO-6D 已审核通过 | Codex 负责组合入口、共享控件、导航与验证 | [已审核通过](STATUS.md#ao-6e-跨页与主壳)，`111b7c4` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48965743426) |
| [AO-7](ARCHITECTURE_PLAN.md#ao-7) | 原生通道职责与构建资源检查 | AO-6E 已审核通过 | Codex 负责清单、原生处理器与验证 | [已实现并纳入合并准备](STATUS.md#ao-7-原生通道与构建资源)，`5edb9fc` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48968874734) |

由集成负责人维护此表。按序逐阶段确认，前置条件满足不代表获准开工。派单时填写实际负责人和分项，完成后附 [STATUS](STATUS.md) 证据链接、提交及审核结论。已有真机跨天等独立待验事项仍按原计划跟踪。

## 0.64 发布与主线同步

- `codex/release/0.64` 基于 `main@a44b0fc` 准备 Android `0.64 / code24`、Flutter `0.64.0+24`、README 与发布文档。[Glisse 底栏 PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) · [轻新课堂直播 PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32)
- `v0.64` 已公开预发布。本地全量检查、精确候选提交的 `quality` 与 `dual-preview`、兼容开发签名双包及四份附件回读均已通过。发布文档通过单独 PR 同步主线。[发布说明](releases/0.64.md) · [发布验证](STATUS.md#064-发布验证)

## 底栏液态玻璃重构（Glisse 光学升级，已合入 main@14673cb）

Glisse 底栏经用户审核及远端 `quality` 验证，已按授权合入。[PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31)

| 阶段 | 范围与验证依据 | 状态 |
|---|---|---|
| LG-1 | 升级 `mobile/shaders/liquid_glass.frag`、`LiquidGlassSurface` 和 `AppLiquidGlass` 光学令牌，扩展 `mobile/test/liquid_glass_test.dart` 的单元、回退及 Impeller 滤镜缓存测试，在 `docs/THIRD_PARTY.md` 登记 MIT 来源。[LG-1 验证记录](STATUS.md#2026-12-07-底栏液态玻璃重构-lg-1) | 已审核通过（e0d9f0c） |
| LG-2 | 接入 `GlassNavigation` Glisse 双状态底栏。静止时使用单个 `BackdropFilter`、`alongTopBottom` 边缘高光和零内层模糊选区。按压或拖动时，单个 Ticker 按闭式弹簧解连续跟踪变化的目标，抬起带零模糊放大、折射、色散和双带高光的 `liftedLens`。垂直移出取消选择，减少动画时静音标签 Ticker。覆盖交互、无障碍、材质降级、遮蔽暂停和 Impeller 测试。[LG-2 验证记录](STATUS.md#2026-12-07-底栏液态玻璃重构-lg-2) | 已审核通过（8fc9b6d） |
| LG-3 | 在 `Pixel_8_API_36` 模拟器（Android 16 / Impeller OpenGLES）定位并修复偏心 `BackdropFilter` 控件坐标空间（`u_originPx`、`u_dpr`、`BackdropFilter.filterConfig`、`LiquidGlassCaptureScope`）及抬升透镜内部自阴影（`_OuterRRectShadowPainter`），调优深色静止胶囊与活跃页签对比度。Stage 2B 串行通过 `liquid_glass*_test.dart` 四套 Android 集成测试。Stage 2C 复跑 Android 控件套件、默认宿主 8 套和 Windows Impeller 2 套回归并通过。v3 合成截屏目检 92/100（满屏 95/100），已同步更新 `DESIGN.md`。物理真机 `25102RKBEC`（Android 17 / 120 Hz Impeller Vulkan）完成 A1/B1/B2/A2 配对基准和 10 张 PNG 的视觉验收（94/100，0 P0 / 0 P1）。[LG-3 验证记录](STATUS.md#2026-12-07-底栏液态玻璃重构-lg-3) | 已审核通过（84f51ac / 479ddbb） |
| LG-4 | 在 `app_tokens.dart` 与 `glass_navigation.dart` 完成四项 P2 调整，包括移除抬升态按压蒙层、增强浅色静止胶囊对比度、柔化浅色抬升透镜边框及贴合微阴影，以及按拖动目标切换页签前景高亮。通过单测及控件测试回归，默认宿主 142/6/0、Windows Impeller 47/0/0（通过／跳过／失败），`Pixel_8_API_36` 两次均为 2/2（`LG3_LABEL_INK` 浅 407/408、深 419–420/421）。12 张合成截屏独立目检 95/100，0 P0 / 0 P1。[LG-4 验证记录](STATUS.md#2026-12-08-底栏液态玻璃重构-lg-4) | 已审核通过（b6b5273） |

## 轻新课堂直播

**直播优化。** `codex/live-window-phase1` 的[第一阶段](STATUS.md#直播移动窗口第一阶段)（`ec719a0`）、[第二阶段](STATUS.md#直播查询第二阶段)（`8c08a6e`）和[第三阶段](STATUS.md#多路直播第三阶段)（`cd2f13a`）已审核通过，分别完成直播窗口与录播时间轴分离、前台受限课程中心复用及查询失败分类、[单路重试与故障切换](PLAYER.md#多路直播容错)。

[第四阶段](STATUS.md#直播状态同步第四阶段)（`de5995d`）已审核通过。直播由 Media3 事件触发状态同步，保留双路校时、缓冲移交和录播进度。宿主检查和隔离模拟器 14 项媒体测试通过。合成双路稳定播放 30 秒期间新增状态回包由 75 次降至 0 次。正常 Debug 包已重建并核验，覆盖安装受限。本阶段未复测校方实播和物理真机。

实施分支 `zhihaorao8-web/research-qingxin-live-integration` 已按授权合入 `main@a44b0fc`。[PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32)。调研以 `4ef8eb6` 为基线，开发从文档提交 `9bd0700` 接续，并在阶段 0 同步至 0.63 基线。下表保留实施分工与验收目标。课程入口和原生播放已随 [0.64 预发布](releases/0.64.md)交付。[已确认范围](PROJECT_BRIEF.md#轻新课堂规则) · [会话与媒体契约](CLASSROOM.md#直播接入契约) · [桌面实测](STATUS.md#2026-11-30-轻新课堂直播调研)

| 实施顺序 | 负责方与交付 | 可复核结果 |
|---|---|---|
| 1. 课时、权限和认证 | Codex 实现 HTTPS 直连的受限读取、直播场次匹配与连接状态。复用 [classroom.dart](../mobile/lib/domain/classroom.dart)、[classroom_page_scripts.dart](../mobile/lib/platform/classroom_page_scripts.dart) 和现有校园会话导航。按北京时间、同学期、对应日期和授课时段关联课程，使用规范化全名、教师、教室判断有无唯一匹配。点击观看时重新查询，核对原 `courseCode + roomId + timetableId` 和学生权限。 | 合成覆盖跨学期、同名、连堂、歧义、未开播、已结束、无权限、失败与空列表、认证取消、换账号及异步回跳竞态。登录完成后只继续当前场次一次，切页、退出会话或退后台使在途请求失效。 |
| 2. 原生媒体与生命周期 | Codex 复用 Media3、纹理及音频焦点管理，先核对 [ClassroomPlayerGroup](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/ClassroomPlayerGroup.java) 与 [ClassroomMediaTransport](../src/cn/bucm/campusprobe/ClassroomMediaTransport.java)。直播使用经证实的独立来源规则、实时起播与有界恢复。按学校配置处理水印，保持媒体地址临时有效。 | 合成覆盖陌生主机、错误端口或路径、重定向越界、缺路、直播窗口滚动、清单停更、重连、下播和资源释放，并运行录播传输及进度回归。 |
| 3. 课堂入口和观看交互 | Codex 先给出查询、观看、重新认证、重试、打开官方课程中心及关闭的动作与状态契约。Antigravity 按 [Orca 派单流程](PROJECT_MANAGEMENT.md#orca-多-agent-协作) 实现及验证前端，复用 [AppSectionSwitch](../mobile/lib/ui/common/app_section_switch.dart) 和现有播放器组件，交付相应界面代码与测试。 | 页面能区分可进入、连接中、正在播放、暂不可播和已结束。用户可切换三类可用画面，任一时刻只出一路音频。保留小屏、深浅色、字号和系统返回的既有验收要求。[组件规范](../DESIGN.md) |
| 4. 整版验收 | Codex 集成后按 [分层测试](TESTING.md) 先用 `--changed --dry-run` 核对影响范围，再执行受影响的课堂、播放器与认证回归。用同一明确提交构建 Android 候选，真机由本人在有效校方会话观看一场直连直播。 | 分别记录合成检查、Android 运行时和真实校方结果。真机核对「今日／课表」点入、首帧和听音、画面切换、断线恢复、下播与返回或退后台停止；记录源码 SHA、模式、版本、APK 摘要及样本边界。整版结果供用户审核，合入和发布另按授权执行。 |

- **分项 1–2 已实现。** [ClassroomLiveController](../mobile/lib/application/classroom_live_controller.dart) 提供 `phase`、`refresh`、`watch`、`cancel` 与 `dispose`。课程页注入可见认证回调，持有并释放 `watch` 返回的原生播放器会话。可消费的实时状态见[直播播放底层](PLAYER.md#直播播放底层)。
- **阶段 0 合并复核。** 以 `origin/main@07a3f73`（0.63 / code23）同步直播分支。分项 1–2 宿主检查、Flutter 资产准备及正常和隔离 Android Java 编译通过，设备运行待验。合并已提交并推送。[合并验证](STATUS.md#2026-12-07-轻新课堂直播阶段-0-合并验证)
- **阶段 3A 已审核通过。** 直播读取器与控制器已对齐 0.63 的受限 WebView 和会话代次守卫。`ClassroomPlayerPage` 已加入直播模式和浅色主题下的全屏控件对比度修正，新增 19 项播放器 Widget 测试，宿主检查通过。[实现与验证](STATUS.md#2026-12-07-轻新课堂直播阶段-3a-实现与验证)
- **阶段 3B 已审核通过（`419fd1aac2b0cfe9738559b4d458f13d44ca86be`）。** 课程页「直播」页签接入按需查询、手动认证、HTTPS 直连官方课程中心与原生播放器。[实现与验证](STATUS.md#2026-12-07-轻新课堂直播阶段-3b-入口集成)
- **分项 4 已推进至阶段 4A/4B，模拟器与预览包验收完成。** 在 `419fd1aac2b0cfe9738559b4d458f13d44ca86be` 上完成 `check.py --changed --dry-run`，Android 16 `Pixel_8_API_36`（`emulator-5554`）8/8 隔离原生媒体检查（`check_native_media.py`），正常包（`cn.bucm.campus_schedule`，Android `0.63 / code23`）双预览 APK 构建与 `verify_apks.py`，以及 `emulator-5554` 上的只读真实校方非直播核验（直播页签查询、刷新、HTTPS 直连官方课程中心打开与返回、浅／深色布局，0 崩溃、0 Flutter 异常）。[阶段 4A/4B 验证](STATUS.md#2026-12-07-轻新课堂直播阶段-4-模拟器与预览包验收)
- **分项 4 部分通过。** 模拟器真实场次通过媒体与水印配置读取、首帧状态、三路切换与单路音频计数。人工听音、断线恢复、自然下播和物理 Android 真机整版验收仍待验证。合并树的 `--all` 全量检查已通过。[合并验证](STATUS.md#2026-12-08-轻新课堂直播合入-main-全量验证)。[底层实现记录](STATUS.md#2026-11-30-轻新课堂直播底层实现)

## 0.63 发布与主线同步

- `v0.63` 已公开预发布。开发签名双包与校验文件已逐项比对 GitHub 回读结果。[发布说明](releases/0.63.md) · [发布验证](STATUS.md#063-发布验证)
- 主线同步涵盖 Android `0.63 / code23` 与 Flutter `0.63.0+23` 的版本源、变更记录、README 和发布文档。`codex/release/0.63` 至 `main` 的 PR 须通过精确 HEAD 的 `quality` 检查。

## 性能优化第二轮（已合入 `main@6f0451b`）

工作分支 `codex/perf-round2-optimization` 已通过 PR #29 合入。合并前的 `a28ee8d` 已通过 27 个全量宿主步骤，并与 `494bca3` 完成隔离 Release 真机对照。29 轮采样及设备恢复均已核对。切周 UI p99 降低，Raster p95 和超预算占比上升。Phase 1C 的视觉连续性待验。[真机合并验收](STATUS.md#性能优化第二轮真机合并验收) · [Phase 1C 真机复测](STATUS.md#phase-1c-的-120-hz-真机复测)

| 阶段 | 范围与验证依据 | 状态 |
|---|---|---|
| Phase 0 | 隔离 Release 真机基线，覆盖切周、冷启动分段与空 WebView 驻留，回读确认设备已恢复。 | 已完成 |
| Phase 1A-1 | Horizon 背景改用 2D simplex 噪声，核对 Dart uniform 绑定、受影响宿主检查及 Android 着色器编译，真机对照画面和 GPU 开销。[验证记录](STATUS.md#性能优化第二轮-phase-1a-1-horizon-着色器) | 宿主通过。合并候选版的 120 Hz 同档样本中，Horizon GPU 均频降低 60.6%，Raster p95 从 6.90 升至 11.21 ms，视觉连续性待验。 |
| Phase 1A-2 | 背景、上课波浪与加载环改用稳态 Timer。核对真实重绘、相位连续、交互切换与生命周期降级。[验证记录](STATUS.md#性能优化第二轮-phase-1a-2-持续动效调度) | 宿主通过。真机四轮共 20 次底栏切页均检测到 Boost，候选同档切页帧时仍超过 8.33 ms 帧预算。 |
| Phase 1B | 采用 1/4 离屏渲染，按相同场景对照绘制、真机帧时和开销。[验证记录](STATUS.md#性能优化第二轮-phase-1b-离屏背景) | `0a32115` 已推送，宿主通过。真机四轮采样完成，A2 应用 60 Hz。前三轮为应用端 120 Hz，稳态 GPU 均频下降，Raster p95 退化，设备恢复通过。 |
| Phase 1C | 同一 Dart Zone 的稳态时钟共享 33 ms 脉冲，离屏贴图以 `FilterQuality.low` 放大。验证时钟生命周期、滤镜和真机帧时。[验证记录](STATUS.md#性能优化第二轮-phase-1c-共享脉冲与离屏采样) | `26c0a3c` 宿主通过。真机四轮及设备恢复完成。相对 Phase 1B，稳态帧率从约 60.7 降至 30.3 FPS，稳态 Raster p95 降低，切页 Raster p95 升高。视觉连续性待验。 |
| Phase 2A | 大课表及录播档案的编码、解析和校验下沉至 Worker Isolate，录播角标复用内存索引。[验证记录](STATUS.md#性能优化第二轮-phase-2a-大档案读写与录播索引) | 宿主定向 73 项、模块默认 176 项和直取 23 项、恢复流程 68 项、受影响消费者补跑 424 项通过。Android 真机五个大档案操作的最长帧间隔降至约 8.33 ms，4,200 门课表加载的墙钟中位数从 72.81 升至 116.71 ms。 |
| Phase 3 | 3A 精简公共卡片，成绩列表共享布局并复用列表实例，顶栏复用操作列表。3B 缓存液态玻璃滤镜，移除底栏透镜内层模糊。[宿主报告及计数](STATUS.md#性能优化第二轮-phase-3-固定底栏与成绩列表) | 宿主定向 93 项、Windows Impeller 11 项、按变更默认 562 项及直取 23 项通过。120 Hz 真机固定底栏 400 条成绩滚动 Raster p95 从 8.80 降至 7.32 ms，最大值从 17.41 升至 22.08 ms。90 Hz 待测。 |
| Phase 4A | 周网格共用卡片材质与录播角标订阅，课程按压动画按需初始化。[宿主验证](STATUS.md#性能优化第二轮-phase-4a-课表切周减负) | 宿主定向 63 项、按变更默认 476 项及直取 23 项通过。120 Hz 真机冷、热切周 UI p99 分别从 53.75 / 51.35 降至 44.07 / 42.42 ms，Raster p95 分别从 8.48 / 8.57 升至 20.07 / 21.41 ms。60 / 90 Hz 同档冷切及 16 / 11 ms 门槛待复核。 |
| Phase 4B | 首次使用前在 Android 主线程禁用 WebView 调试。3 个无头入口、6 个可见入口及原生清会话、下载均受守卫约束。[验证记录](STATUS.md#性能优化第二轮-phase-4b-webview-延迟初始化) | 宿主回归及 Release Java 编译通过。真机冷启动关联 Renderer 每轮 1 → 0，总 PSS 中位数 223.54 → 171.39 MiB，空页守卫回调顺序通过。首次真实学校页面打开待验。 |
| Phase 4C | 图书馆座位邻接空间分桶，录播时间线与学期找课缓存派生数据，考试和体测结果按需构建。[验证记录](STATUS.md#性能优化第二轮-phase-4c-局部计算与结果列表) | 宿主定向 127 项、按变更默认 472 项及直取 23 项通过。 |

P7 已封档。原生与插件空页销毁后均可复现系统 WebView 平台保活，Phase 4B 聚焦启动时提前触发的初始化。

## 性能优化首轮（已合入 `main@494bca3`）

- 用户已审核通过 Phase 3，基线 `e0f0fe8`。[各分项检查与真机待验](STATUS.md#性能优化分支)
- Phase 4A `ad5a874` 在主辅画面互换时更新轨道约束与纹理尺寸。Phase 4B `d5cb066` 在空闲、退后台和低内存时回收图书馆 WebView，保护在途请求与学校会话隔离。
- 用户已审核通过 Phase 4。隔离 AndroidX 运行器已对齐，Android 模拟器验证通过双路播放、实际高清升档及原生 WebView 回收。Android 17 真机完成 `e0f0fe8` 与 `6bccb78` 的六段 Release 双路对照，当前版小窗确认降档，整机放电功耗均值低约 2.0%，中位数在配对间有波动。[Release 播放功耗对照](STATUS.md#android-真机-release-双路功耗对照)
- Android 17 真机完成 `e0f0fe8` 与 `b01f1ce` 的 Release WebView 长时驻留对照。当前版空闲和后台销毁及重新打开均成功，关联 renderer 仍驻留，前台 5 分钟和后台 3 分钟的合计 PSS 未见优势。[Release WebView 对照](STATUS.md#android-真机-release-webview-长时驻留对照) · [设备对照口径](STATUS.md#性能优化全分支收尾)
- Phase 3B 隔离 R8 XLS 运行时测试已在首轮提交 `9c42098` 的裁剪包上补跑通过（Android 16 模拟器 1/1），本地普通 Release 产物已恢复并核验。[构建与运行验证](STATUS.md#phase-3b-android-release)
- 已用同一台 Android 17 真机对照 `8b525e9` 与 `e067d7d` 的 Release 界面和大档案性能。60 Hz、90 Hz 均观察到首页 Raster 和座位图缩放 UI p95 改善、切周 UI p99 升高，以及两种大档案的最长帧间隔缩短。90 Hz 首页 GPU 时间加权平均频率为 786.6 → 633.0 MHz。120 Hz 试跑时面板保持 120 Hz，两版应用均回落到 60 Hz。其他场景 GPU 驻留和单独功耗仍待测。[60 Hz 对照](STATUS.md#android-真机-release-界面与大档案对照) · [高刷新率补测](STATUS.md#android-真机-release-高刷新率补测)
- 切周首帧补修已移除日期更新引发的隐藏「今日」页重建，切周和回到「本周」的回归检查通过。60 Hz 模拟器 Release 对照的切周 UI p99 为 40.0 → 28.9 ms，帧间隔 p99 两版均为 50.0 ms。第二轮已采到当前基线的 120 Hz 真机数据，60 / 90 Hz 尾部耗时待同档复测。[切周首帧补修](STATUS.md#切周首帧补修) · [Phase 0 真机证据](STATUS.md#性能优化第二轮-phase-0-基线补采)
- 后续补修把日表的课程筛选和冲突行计算推迟到进入日模式，退出动画期间沿用离开前的日表，转场结束释放子树，再进入时恢复滚动位置。宿主具名检查 83 项通过，按改动选中的 444 项默认用例及 23 项直取用例通过。用户已审核通过，两次切周补修后的全量宿主回归通过。真机周／日切换实看待验。[周模式隐藏日表补修](STATUS.md#周模式隐藏日表补修)

- 最近访问周布局缓存已审核通过，课表页最多保留三个布局。首次、往返、淘汰及快照替换的宿主检查通过，第二轮已按生产缓存命中状态补采 120 Hz 冷、热切周基线。[缓存验证](STATUS.md#最近访问周布局缓存) · [Phase 0 真机证据](STATUS.md#性能优化第二轮-phase-0-基线补采)

- 录播进度存盘去重已审核通过，同一会话暂停且位置和时长稳定时，一分钟新增保存调用为零。拖动后退出仍保存最终位置。[验证记录](STATUS.md#录播进度存盘去重)

- 录播播放器的位置更新优化已审核通过，原生状态每 400 ms 采样，位置变化由进度条和时间文本单独响应。真机 CPU 耗时待测。[验证记录](STATUS.md#录播播放器收窄状态更新)

- 今日焦点的单项课程查询已审核通过，各课程实例复用解析后的周次。合成测试核对分段、单双周、重叠、同刻选择和跨天。真机耗时待测。[验证记录](STATUS.md#今日焦点课程查询)

- 大课表覆盖保存优化已审核通过，备份复用已校验的旧文件字节。宿主合成样本完成四轮对照，真机耗时及峰值内存待测。[验证记录](STATUS.md#课表覆盖保存复用备份字节)

- 大录播目录保存优化已审核通过，匹配入口复用校验后的归档序列化结果。宿主已核对多入口更新、损坏目录保全及在途保存期间的账号清除，并量化逐条旧档校验成本。[验证记录](STATUS.md#大录播目录保存复用序列化)

- 持续背景动效基线已审核通过。宿主验证了稳态回调与实际绘制频率，60 Hz Android 模拟器补采首页主线程及 Raster CPU 时间。合成测量结果供评估按需调度，真机 CPU 与功耗收益待验证。[验证记录](STATUS.md#持续背景动效调度测量)

- 全部学期成绩列表已完成宿主与 60 Hz Android Release 模拟器的规模对照。首帧构建全部成绩卡片，长列表的首帧和滚动帧耗时均随记录数增加。测量和实施已审核通过。独立和嵌入成绩页按视口构建课程卡片。独立成绩页的 60、90、120 Hz Android Release 真机对照已审核通过。固定底栏成绩页的 60、90、120 Hz 真机配对测量已完成。120 Hz 初始回落随隔离包名复现，换用已验证的隔离包名完成同档补测。[测量基线](STATUS.md#全部学期成绩长列表测量) · [实现验证](STATUS.md#成绩列表按需构建) · [真机对照](STATUS.md#android-真机-release-成绩列表对照) · [固定底栏真机对照](STATUS.md#android-真机-release-固定底栏成绩列表对照)

## 底栏实看调整（已合入 `main@70a459d`）

- 「更多」首卡集中校园登录，图书馆与教务页面可直接用顶栏图钉固定。独立图书馆页顶栏透明，课表顶栏保留找课与同步，录播导入入口在「更多」。
- 项目信息使用透明卡片与官方品牌标志，教务访问线路在顶栏采用近透明紧凑胶囊。[验证记录](STATUS.md#2026-12-02-底栏实看调整) · [PR #26](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/26)

## 代码结构优化与精简（已完成并合入 `main@7114dc1`）

| 阶段 | 交付与影响范围 | 审核与验证结论 |
|---|---|---|
| 1．零行为风险快赢 | 解除 `app_palette.dart`↔`backdrop_styles.dart` 与 `classroom_course_page.dart`↔`course_widgets.dart` 循环导入；合并图书馆时间换算并回流硬编码色值/动效时长；迁出 `data/appearance_repository.dart` 与 `data/local_files.dart` 薄工具；收拢 `platform/restricted_webview.dart` 与 `platform/session_epoch_guard.dart`。 | **已审核通过并合入。** 提交 `60d3098`，0 循环/0 反向依赖，静态分析 0 问题，默认 537 通过/9 跳过，直取 23 通过。[阶段 1 验证](STATUS.md#2026-12-02-代码结构优化阶段-1) |
| 2．瘦身 `AppShell` | 抽出 `application/recording_badge_provider.dart`、`TodayTabPage`、`ScheduleTabPage`、`MoreTabPage` 与 `shell_common.dart`（`app_shell.dart` 1,603 → 1,060 行）。 | **已审核通过并合入。** 提交 `bd893b6`，26 处 Key 全量保留，静态分析 0 问题，默认 542 通过/9 跳过，直取 23 通过。[阶段 2 验证](STATUS.md#2026-12-03-代码结构优化阶段-2) |
| 3．拆解图书馆 UI | 下沉时段归一化/空闲区间、楼层分组/分区与座位筛选/预约分层至纯 Dart `domain/`；拆分 `library_floor_overview.dart`、`library_seat_sheets.dart` 与 `library_seat_query_page.dart`（2,607 → 1,519 行）。 | **已审核通过并合入。** 提交 `137d7f0`，47 处 Key 全量保留，双静态分析 0 问题，默认 546 通过/9 跳过，直取 23 通过。[阶段 3 验证](STATUS.md#2026-12-03-代码结构优化阶段-3) |
| 4A．拆解 `ClassroomCoursePage` | 拆出纯 Dart `classroom_bulk_import_queue.dart`、`classroom_webview_shell.dart`、`classroom_native_view.dart`、`classroom_bulk_import_view.dart` 与两份私有协调分片（`classroom_course_page.dart` 2,810 → 1,483 行）。 | **已审核通过并合入。** 提交 `3b987cf`，静态分析 0 问题，默认 548 通过/9 跳过，直取 23 通过，补充课堂测试 7 通过。[阶段 4A 验证](STATUS.md#2026-12-03-代码结构优化阶段-4a) |
| 4B．UI 目录按域归档 | 将 `mobile/lib/ui/` 全部 79 个平铺文件归档为 8 个域子目录（`common/`、`shell/`、`schedule/`、`classroom/`、`library/`、`teaching/`、`auth/`、`settings/`），同步单测、5 份涉及 UI 的集成测试、生成脚本与文档链接。 | **已审核通过并合入。** 提交 `a631736`/`fea157a`，PR #24 精确 HEAD `quality` CI 通过，全量默认 65 套 579 通过/9 跳过、直取 23 通过、Java 5 套、Node 14 套、工具 37 项与 466 文档目标全通过。[阶段 4B 验证](STATUS.md#2026-12-03-代码结构优化阶段-4b) |

## 原生校园登录阶段 5：真机联调与自然跨天验收（进行中）

阶段 1–4（原生账号密码、短信二次验证、Android Keystore 加密保存、企业微信扫码显式存相册、手机号登录及录播/图书馆前台单次自动提交）均已获用户审核通过并随 `0.5`/`0.6` 发布。当前在本人授权真机上继续收集自然跨天与真实校方样本：

- **已完成真机样本（2026-11-30）**：原生账号密码 + 短信验证 + 本机保存通过；课表经 WebVPN 回跳后本人再次点击刷新成功；约 11 小时间隔录播刷新直接复用会话；图书馆切回校园网后未手输账密，完成短信挑战后自动恢复楼层目录。[首次真机认证](STATUS.md#2026-11-30-阶段-5-真机校园登录与保存) · [隔夜复测](STATUS.md#2026-11-30-阶段-5-真机隔夜复测)
- **阶段 5 剩余待验**：录播自然会话失效后的账密单次恢复、直连 CAS 真机扫码（含微信/企业微信识别与客户端唤起）及手机号登录、相册写入实测、以及 24h / 72h / 7 天自然跨天会话样本。

### 真机跨天记录口径

测试前记录构建身份、登录时间、是否勾选保存，并关闭校方「记住账号密码」与系统密码管理器回填以确认回填来自 App；记录只保留类别与计数，不保留凭据或真实课表。详见[会话采样方法](research/SESSION_LONGEVITY_TEST.md)。

| 次日观察 | 验收结论 |
|---|---|
| 业务会话有效，或经学校单点登录直接恢复 | 记为会话复用成功；自然过期后的账密恢复仍待独立采样。 |
| 查看录播课程或图书馆座位时出现官方直连密码表单 | App 回填并提交 1 次，手输账号和密码各 0 次；遇短信挑战时记录原生验证页出现、本人验证及原查询恢复结果。 |
| 打开课表并手动刷新 | 打开即读离线课表；联网刷新由本人点击，遇重登回跳后再由本人点击刷新，全程读取已保存账密 0 次。 |
| 断网、超时、无权限、取消或改密 | 验证分类提示与原操作结束状态；改密/错密/换号使用合成账号覆盖。 |

## 独立待验与待确认事项

| 项目 | 剩余事项 |
|---|---|
| 课表 | 修复版已通过本学期独立官方 XLS 对照和模拟器 DOM 切换保护测试。「无课表课程」独立列表待产品确认。[课表验收](STATUS.md#2026-11-23-课表读取修复) |
| 本科教务查询 | 三项查询已在模拟器与真机完成双线路验收并随 `0.6` 发布。剩余真实学校样本待验：期末考试非空记录、真实多页课程成绩分页、体测有值单项的单位/补测/免测标记。[教务验收汇总](STATUS.md#2026-12-01-本科教务查询验收汇总) |
| 学校认证与 WebVPN | 模拟器已有 WebVPN 课表回跳与录播原任务回跳样本；待补门户直连回跳、上游故障、录播自然失效恢复、直连 CAS 真机扫码/手机号，以及 7 天自然跨天会话复用。[课表恢复](STATUS.md#2026-11-23-课表完整学期与-webvpn-恢复验收) · [录播恢复](STATUS.md#2026-11-23-录播-webvpn-回跳验收) · [会话采样](research/SESSION_LONGEVITY_TEST.md) |
| 录播 | 人工实际听音质量与完整课时播放已获用户真机验证通过（无需重验）。剩余待验：启用水印的画面组合、不同媒体节点/网络组合及真实中断后的同步恢复。[播放器验收表](research/PLAYER_ACCEPTANCE.md) |
| 图书馆 | 物理真机上的真实提交、查单与取消，按学校回执核对（模拟器已有真实端到端样本）。[真实验收记录](STATUS.md#2026-11-20-图书馆座位预约真实验收) |
| Android 真机与无障碍 | 「更多」、「应用设置」及功能页固定入口真机目检、真机性能与功耗（`FrameTiming`）、完整 TalkBack、预测返回预览与取消、物理键盘反向遍历。[UI 验证记录](research/UI_VALIDATION.md) |
| 分支保护与发布 | `main` 已启用 `quality` 必过保护。正式生产签名待建立，后续版本待对应发布授权。[版本与发布规范](VERSIONING.md) |
| 结构整理 | 阶段 1–4B 已合入 `main@7114dc1`。本分支已提取教务结果绑定、校园登录恢复判断与课表导入协调逻辑，见[架构优化协作看板](#架构优化协作看板)的 AO-5、AO-6B、AO-6D。上述分支改动尚未合入。播放器等[大页面](ARCHITECTURE.md#结构边界与遗留大文件)的进一步拆解尚未排期。 |

学校观看记录、图书馆其他业务、提醒、社区、下载、后台播放及 iOS/Windows 均需另行确认。[课堂直播首版](#轻新课堂直播)仍待物理真机整版实播。上述待验事项由用户确认阶段后安排。
