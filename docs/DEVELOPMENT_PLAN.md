# 当前开发进度与下一步

更新：2026-12-30。本页仅维护当前基线、进行中/待审核阶段与独立待验事项。已合入历史阶段见[历史开发归档](archive/DEVELOPMENT_PLAN_HISTORY.md)，近期验证证据见[STATUS](STATUS.md)，全部历史索引见[归档总索引](archive/INDEX.md)，发布记录见[Releases](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases)，生效规则见[PROJECT_BRIEF](PROJECT_BRIEF.md)。

## 校园登录优化 V2

**2026-12-30 用户授权连续推进 S2、S3，三阶段统一待审。** S1 已整合，S2 宿主验收与 S3 自动化、双包检查通过，现场未验。独立分支沿用 `codex/login-v2-s1`。设备与学校访问、合入和发布仍须另行授权。 以 `22f2ae9` 为计划基线。目标是少登录、少操作、少等待，正常关闭、切后台或认证后仍能继续使用。仅 S1、S2、S3 三阶段，按项验收和提交推送，本次在 S3 后统一停审。执行[问题准入与停止条件](PROJECT_MANAGEMENT.md#问题准入与停止条件)，已有能力达标就直接验收，不派生阶段。

已整理[登录维护指南](CAMPUS_LOGIN.md)与[调研决策](research/CAMPUS_LOGIN_RESEARCH.md)。本次仅同步文档，不改变 S3 现场验收范围。

### S1 主线整合与能力确认

- 独立分支 `codex/login-v2-s1` 起于远端 `main@9659179`（0.67），保留来源分支 `codex/architecture-optimization@4c1f82e`（0.64）。[差异与整合依据](STATUS.md#校园登录-v2-计划切换)。
- 用户确认沿用主线的教务单独授权。默认关闭，仅限本人主动前台直连考试、成绩或体测，登录后只准备可选学期。其他授权冲突先报告。
- 验收包括差异表、受影响的登录和凭据、课表、教务、录播、直播、图书馆及设置退出分层回归、无已知重复实现冲突、独立分支同步和剩余体验问题清单。禁止顺带重构、实验接入、新认证方式、合入 main、改版或发布。

- 登录、凭据与教务单独授权已整合并完成[宿主回归](STATUS.md#s1-登录凭据与教务)。[图书馆复用与查单](STATUS.md#s1-图书馆复用与查单)通过宿主检查。[课堂整合与全阶段宿主回归](STATUS.md#s1-课堂整合与阶段复核)通过。未发现重复认证入口或重复轮询机制冲突。仅在独立分支交付，不合入或发布。

### S2 日常登录体验优化

仅处理下表四项。按[生效需求](PROJECT_BRIEF.md)先用业务会话，再复用统一认证，仅在业务已有授权且官方表单就绪时允许一次前台补登，必要时由本人验证后继续。保留 TLS、域名、凭据加密、取消和退出保护，不后台重登或保活。

| 项目 | 允许改动与验收 |
|---|---|
| S2-1 P0 减少多余登录 | 通用登录后图书馆能复用时直接显示业务内容，教务进入查询准备，录播进入目录。确需本人认证才提示登录，网络错误不触发误登录。不要求所有方向互通。 |
| S2-2 P0 连接与加载 | 删除已确认的重复探测，保留有效数据，解决可复现的加载不结束、失败后无法重试。已有数据尽快显示，有效会话正常网络下 1–3 秒为参考，校方耗时不作硬指标。禁止新网络框架、后台预连接、长期轮询和毫秒级专项重构。 |
| S2-3 P0 重复认证 | 正常关闭重开后有效会话可复用，重启后保存的凭据可按授权使用。一次恢复最多自动提交一次，短信由本人完成，成功不重复登录。仅处理正常操作可复现的本地丢失，不承诺免短信或固定有效期。 |
| S2-4 P1 原任务恢复 | 录播继续目录或原课程，图书馆恢复原查询，教务准备查询，课表由本人再点刷新。切出去看短信后可继续，预约及取消只查单不重放。不新增全局任务恢复。 |

逐项报告正常路径、必要安全回归和未覆盖项。[S2 宿主验收](STATUS.md#s2-日常登录体验)通过。已移除未保存密码时复用图书馆会话所需的额外点击，其他路径复用现有实现。本次按用户指示直接接续 S3。

### S3 日常使用验收与收尾

[应用源码 70e7d53 的集成证据](STATUS.md#s3-集成检查与日常验收)已登记。本次只完成宿主检查和本地双包核验。以下真机路径和日常观察均未覆盖，不以历史样本推定通过。

- 原则上一台物理手机、一份正常包。本人授权并认证，检查首次登录、教务准备、图书馆免多点、课表导入后取得录播来源、关闭重开、切换短信、自然失效恢复、主动退出清理。退出可用独立环境，不破坏需保留的会话。
- 建议随日常使用观察 3–7 天，只统计手输账密、短信验证、多余登录提示、长时间等待和恢复失败次数。不固定打点、不主动制造失效、不记录敏感数据、不阻塞其他开发。未发生记未覆盖。
- 主要业务可用，无已确认的重复认证或无限加载缺陷，正常恢复及安全边界通过检查。按项目规范完成自动化、集成构建与双包检查，列明限制和未验项，经用户最终审核后转正常维护。合入和发布另行授权。

### 旧计划处置

P1、P2、P4.1 基础及 N/O、T5b、T9b 冻结，P3 仅补日常验收。P4.1-P 归档，Q 按研究结论结束，不接入登录成功显式 flush。P4.2 结束，P4.3 只保留 S2 常用路径，P5 暂缓。取消极限并发、永久挂起与人工重复回调专项、跨业务全排列、多模拟器长期对照、精确寿命和固定 24/72 小时及 7 天采样、认证方式长期比较。不得改名重启或继续抽象登录架构。真实安全风险单独评估。[历史证据](STATUS.md#校园登录-v2-计划切换)保留。

## 开发会话与上下文用量

1. **阶段一，已审核通过（`08f6237`）。** 已落实[会话切换和按需读取](PROJECT_MANAGEMENT.md#短会话与按需读取)、[交接模板](PROJECT_MANAGEMENT.md#完成时的最小交接)和[当前摘要](HANDOFF.md)，验收见[阶段一证据](STATUS.md#开发会话交接阶段一)。
2. **阶段二，已审核通过（`827e24b`）。** 已将 `STATUS.md`（0.66 发布前记录）与 `DEVELOPMENT_PLAN.md`（已合入历史阶段）原文归档至 `docs/archive/`，建立[归档总索引](archive/INDEX.md)并在[文档分工](PROJECT_MANAGEMENT.md#文档与证据分工)中明确归档边界，验收见[阶段二证据](STATUS.md#开发会话交接阶段二)。
3. **阶段三，已审核通过（`2cc7134`）。** 已在[自动新开会话交接](PROJECT_MANAGEMENT.md#orca-自动新开会话交接)与[维护说明](../AGENTS.md)写入 Orca 自动新开会话规则（阶段收尾推送后自动打开只读待审新窗口 + 中途上下文过长或切模块时可自动换新窗），实测 `orca agent launch` 接续并整理前后文档与会话上下文对比口径，见[阶段三证据](STATUS.md#开发会话交接阶段三)。用户已审核通过并授权三阶段成果合入 `main`。

## DeepSeek 与 Stitch Loop 协作接入

阶段 1 [接入核查](STATUS.md#2026-12-22-协作接入阶段-1)与[本机适配器修复](STATUS.md#2026-12-22-dsh-适配器修复)均已审核通过。

阶段 2 [协作规范](STATUS.md#2026-12-22-协作接入阶段-2)已审核通过。[共同分工和 DeepSeek 派单](PROJECT_MANAGEMENT.md#共同分工)、[Stitch Loop 巡检](STITCH_LOOP.md)及验收边界已写入长期规范。

阶段 3 [六个专项配置](STITCH_LOOP.md#专项目标与定期汇总)已审核通过。配置回读与分析覆盖范围见[验证记录](STATUS.md#2026-12-22-协作接入阶段-3)。

阶段 4 [首批 18 项审查与优化顺序](research/STITCH_LOOP_REVIEW.md)已审核通过。[源码与主机合成复核](STATUS.md#2026-12-22-协作接入阶段-4)发现高对比座位图状态难辨，另建议验证星期栏键盘操作。

阶段 5 [单项协作试运行](research/STITCH_LOOP_REVIEW.md#后续顺序与阶段-5-提案)已审核通过。系统高对比或应用内中、高对比度均启用五种座位标记与文字图例。[主机回归与模拟器合成目检](STATUS.md#2026-12-22-协作接入阶段-5)通过，真机 TalkBack 和实际帧耗时待验。

阶段 6 [定期巡检与效果评估](STITCH_LOOP.md#每周巡检)已审核通过。本机 Orca 每周五北京时间 18:00 在现有工作区运行只读周报。[首次汇总及核验](STATUS.md#2026-12-22-协作接入阶段-6)以 48 条建议为基准。首次定时触发和无人值守交付待验。后续修复由用户另行选择。

## 短信二次验证提示分类（2026-12-20）

已修复，待审核。账号密码登录后的短信挑战区分发送回执、输入提示、明确错误和提交前后的未知提示。主机合成 DOM、界面回归与认证专项通过，[检查记录](STATUS.md)。未触发真实短信，真机效果待后续自然验证。

## 教务前台恢复（2026-12-18–2026-12-20）

1. **P1 授权与校验，已审核通过（`db748a8`）。** 隐私与数据单独授权，默认关闭。授权仅对应本次保存的账密，限定三种直连查询。Flutter 恢复状态、平台通道和 Android 存储已增加校验。主机合成检查与 Android 编译通过，[验证边界见 STATUS](STATUS.md)。
2. **P2 业务接入，已审核通过（`8d19f6a`）。** 三项教务查询已接入本人前台主动直连连接，优先复用会话，每次最多恢复一次，登录后仅准备学期且不自动查询。固定页预建、未授权状态、课表导入、通用登录和 WebVPN 均不触发。主机合成检查与远端 `quality` CI 通过，[验证边界见 STATUS](STATUS.md)。
3. **P3 集成与真机对照，已审核通过（`9d713b3`）。** 基于精确提交 `8d19f6a`（`0.66 / code26` Release 预览，物理 Android 17 手机保留数据覆盖安装）已完成 Keystore 单独授权写入/回读/撤销验证，以及距起点约 31.9 小时（`2026-12-20 00:05–00:11` UTC+8）冷启动后的自然隔夜失效复测：进入「考试安排查询」自动单次提交已保存账密（手输账密 0 次）、本人完成 6 位短信验证后自动返回并仅准备 67 个可选学期（0 次自动查询），授权状态未失效。其余教务项自然失效未覆盖，后续按 V2 自然观察，详见 [STATUS](STATUS.md) 与 [会话采样](research/SESSION_LONGEVITY_TEST.md)。本阶段不合并、不改版本、不发布。

## 录播读取卡顿专项（2026-12-18，已审核）

已限制 WebView 脚本等待、合并同一文档的读取请求、保留阶段计数，失败停止轮询并保留原目录。目录直取期间仍可识别认证跳转。只在已有测试诊断中记录固定类别和数值。不改变认证策略、播放权限或界面。课堂模块合成检查、移动网络下真机单门目录更新、校园网下同门课程刷新及返回均通过。隔夜教务登录及验证边界见 [STATUS](STATUS.md)。本阶段不合并、不发布。

## 当前基线

- **课堂直播四阶段优化**已通过 [PR #38](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/38) 合入 `main@827c945`，随 [0.66 预发布](releases/0.66.md)交付。

- **最新公开发布**为 Android 预发布 **小杏er `0.67 / code27`**（`v0.67@f202c87`，Flutter `0.67.0+27`）。[GitHub](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.67) · [CNB](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.67) · [精确提交 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52253995630)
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
| 学校认证与 WebVPN | 模拟器已有 WebVPN 课表回跳与录播原任务回跳样本；待补门户直连回跳、上游故障、录播自然失效恢复、直连 CAS 真机扫码/手机号，跨天按 S3 自然观察。[课表恢复](archive/STATUS_0.41_0.42.md#2026-11-23-课表完整学期与-webvpn-恢复验收) · [录播恢复](archive/STATUS_0.41_0.42.md#2026-11-23-录播-webvpn-回跳验收) · [会话采样](research/SESSION_LONGEVITY_TEST.md) |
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
| Android 应用更新（CNB U0–U5） | `v0.65` / [PR #36](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/36) | [Android 应用更新（CNB）](archive/DEVELOPMENT_PLAN_HISTORY.md#android-应用更新cnb) |
| 架构优化 AO-1–AO-7 与文档治理 | `main@0b53669` / [PR #35](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/35) | [架构优化协作看板](archive/DEVELOPMENT_PLAN_HISTORY.md#架构优化协作看板) · [项目文档治理](archive/DEVELOPMENT_PLAN_HISTORY.md#项目文档治理) |
| 0.64、Glisse 液态玻璃底栏（LG-1–LG-4）与直播首版 | `v0.64` / [PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) · [PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32) | [底栏液态玻璃重构](archive/DEVELOPMENT_PLAN_HISTORY.md#底栏液态玻璃重构glisse-光学升级已合入-main14673cb) · [直播历史实施记录](archive/DEVELOPMENT_PLAN_HISTORY.md#轻新课堂直播历史实施记录) |
| 0.63 与两轮性能优化 | `main@6f0451b` / [PR #28](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/28) · [PR #29](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/29) | [性能优化第二轮](archive/DEVELOPMENT_PLAN_HISTORY.md#性能优化第二轮已合入-main6f0451b) · [性能优化首轮](archive/DEVELOPMENT_PLAN_HISTORY.md#性能优化首轮已合入-main494bca3) |
| 底栏实看调整与代码结构优化（1–4B） | `main@70a459d` / [PR #24](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/24) · [PR #26](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/26) | [底栏实看调整](archive/DEVELOPMENT_PLAN_HISTORY.md#底栏实看调整已合入-main70a459d) · [代码结构优化与精简](archive/DEVELOPMENT_PLAN_HISTORY.md#代码结构优化与精简已完成并合入-main7114dc1) |
