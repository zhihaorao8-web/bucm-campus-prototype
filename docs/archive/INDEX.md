# 历史进度与验证证据归档索引

更新：2026-12-30。本目录保存从 [DEVELOPMENT_PLAN](../DEVELOPMENT_PLAN.md) 与 [STATUS](../STATUS.md) 迁出的历史开发阶段与验证证据。所有归档保留原始日期、源码 SHA、APK 摘要、命令与验证缺口，仅调整相对路径以保持本地链接有效；历史记录中的“待审核/未合入/未发布”等当时用语不覆盖当前基线，也不授予新的开发或发布权限。

日常新会话按[短会话与按需读取](../PROJECT_MANAGEMENT.md#短会话与按需读取)优先读取现行入口，仅在需要追溯具体版本或历史证据时按下方索引打开对应单份归档文件。

## 归档文件一览

| 归档文件 | 来源 | 版本与时间范围 | 核心内容 |
|---|---|---|---|
| [DEVELOPMENT_PLAN_HISTORY.md](DEVELOPMENT_PLAN_HISTORY.md) | `docs/DEVELOPMENT_PLAN.md` | 0.6–0.67（已合入阶段） | 开发会话交接、DeepSeek/Stitch Loop 协作接入、教务前台恢复 P1–P3、短信二次验证分类、录播读取卡顿、CNB 应用更新 U0–U5、文档治理、架构优化看板 AO-1–AO-7、0.64/Glisse 底栏 LG-1–LG-4、轻新课堂直播历史实施表、0.63 与两轮性能优化、底栏实看与代码结构优化 1–4B |
| [STATUS_0.65_0.66.md](STATUS_0.65_0.66.md) | `docs/STATUS.md` | 0.65–0.66（2026-12-12 至 2026-12-14） | 直播优化阶段 1–4、0.65 发布验证、CNB 发布文档与更新 U1–U5、架构优化合并准备、项目文档治理、架构设计规范、AO-1–AO-7、2026-12-12 架构审查 |
| [0.64 直播分支补录](STATUS_0.64_live.md) | `a4de685` 的 `docs/STATUS.md` | 0.64 发布后（2026-12-09） | 诊断包 qxkt2 三路首帧与回到实时、校时及界面验证 |
| [STATUS_0.61_0.64.md](STATUS_0.61_0.64.md) | `docs/STATUS.md` | 0.61–0.64（2026-12-03 至 2026-12-08） | 0.64 发布验证、轻新课堂直播首版阶段 0–4 与合入全量、Glisse 液态玻璃底栏 LG-1–LG-4、0.63 发布验证、性能优化第二轮与首轮（含 Android 17 真机对照）、0.61 发布验证 |
| [STATUS_0.5_0.6.md](STATUS_0.5_0.6.md) | `docs/STATUS.md` | 0.5–0.6（2026-11-30 至 2026-12-03） | 代码结构优化 1–4B、底栏实看与可自选常用入口、0.6 发布验证、本科教务与体测查询双线核验、背景动效与 12 套主题、0.5.1/0.5.2/0.5 发布验证、轻新课堂直播底层实现与桌面调研 |
| [STATUS_0.41_0.42.md](STATUS_0.41_0.42.md) | `docs/STATUS.md` | 0.41–0.42（2026-11-22 至 2026-11-30） | 原生校园登录阶段 1–5（含首次真机认证与隔夜复测）、Orca 派单与工作树、0.42 发布验证、0.3–0.41.1 历史验证汇总、0.41 与液态玻璃阶段 1–3 及黑块修复、课表/录播 WebVPN 回跳验收、T3 Code 协作准备、设置页重排 1–3 |
| [STATUS_0.1_0.4.md](STATUS_0.1_0.4.md) | `docs/STATUS.md` | 0.1–0.4（2026-11-09 至 2026-11-21） | 校园账号登录阶段 1–3、0.4 发布与标签核验、图书馆三级空间选座阶段 7–8 与原生真实验收、长期项目管理规范、工程优化 A–F、按链路归并历史证据与 R1–R14 本机测试包身份 |

## 按主题快速定位

| 主题 | 现行入口 | 历史归档定位 |
|---|---|---|
| 当前进行中与 0.67 / 0.66 发布 | [STATUS](../STATUS.md) · [DEVELOPMENT_PLAN](../DEVELOPMENT_PLAN.md) | — |
| 开发会话交接与协作接入（已合入） | [PROJECT_MANAGEMENT](../PROJECT_MANAGEMENT.md) · [STITCH_LOOP](../STITCH_LOOP.md) | [开发会话交接](DEVELOPMENT_PLAN_HISTORY.md#开发会话与上下文用量) · [协作接入 1–6](DEVELOPMENT_PLAN_HISTORY.md#deepseek-与-stitch-loop-协作接入) |
| 教务前台恢复、短信分类与录播卡顿（已随 0.67 发布） | [CAMPUS_LOGIN](../CAMPUS_LOGIN.md) · [TEST_DIAGNOSTICS](../TEST_DIAGNOSTICS.md) | [教务前台恢复](DEVELOPMENT_PLAN_HISTORY.md#教务前台恢复2026-12-182026-12-20) · [短信提示分类](DEVELOPMENT_PLAN_HISTORY.md#短信二次验证提示分类2026-12-20) · [录播读取卡顿](DEVELOPMENT_PLAN_HISTORY.md#录播读取卡顿专项2026-12-18已审核) |
| 轻新课堂直播（首版与四阶段优化） | [DEVELOPMENT_PLAN#轻新课堂直播](../DEVELOPMENT_PLAN.md#轻新课堂直播) · [CLASSROOM](../CLASSROOM.md) · [PLAYER](../PLAYER.md) | [直播优化 1–4](STATUS_0.65_0.66.md#直播状态同步第四阶段) · [直播首版 0–4](STATUS_0.61_0.64.md#2026-12-08-轻新课堂直播合入-main-全量验证) · [直播调研](STATUS_0.5_0.6.md#2026-11-30-轻新课堂直播调研) · [历史实施表](DEVELOPMENT_PLAN_HISTORY.md#轻新课堂直播历史实施记录) |
| Android 应用更新（CNB U1–U5） | [APP_UPDATE](../APP_UPDATE.md) | [U1–U5 与 0.65 验证](STATUS_0.65_0.66.md#065-发布验证) · [历史进度](DEVELOPMENT_PLAN_HISTORY.md#android-应用更新cnb) |
| 架构优化（AO-1–AO-7）与代码结构整理 | [ARCHITECTURE_STANDARDS](../ARCHITECTURE_STANDARDS.md) · [ARCHITECTURE](../ARCHITECTURE.md) | [AO-1–AO-7 证据](STATUS_0.65_0.66.md#架构优化合并准备) · [代码结构 1–4B](STATUS_0.5_0.6.md#2026-12-03-代码结构优化阶段-4b) · [历史架构看板](DEVELOPMENT_PLAN_HISTORY.md#架构优化协作看板) |
| 性能优化（首轮、第二轮与真机对照） | [README 指标概览](../../README.md#验证状态概览) | [第二轮与首轮完整证据](STATUS_0.61_0.64.md#性能优化第二轮真机合并验收) · [历史阶段表](DEVELOPMENT_PLAN_HISTORY.md#性能优化第二轮已合入-main6f0451b) |
| 底栏液态玻璃（Glisse LG-1–LG-4）与背景主题 | [DESIGN](../../DESIGN.md) | [LG-1–LG-4 真机与模拟器验收](STATUS_0.61_0.64.md#2026-12-08-底栏液态玻璃重构-lg-4) · [12 套主题与动效](STATUS_0.5_0.6.md#2026-12-01-各页统一持续背景动效) · [0.41 早期液态玻璃](STATUS_0.41_0.42.md#2026-11-24-液态玻璃转场黑块修复) |
| 本科教务查询与原生校园登录 | [PROJECT_BRIEF](../PROJECT_BRIEF.md#本科教务查询规则) · [SESSION_LONGEVITY_TEST](../research/SESSION_LONGEVITY_TEST.md) | [教务查询双线验收](STATUS_0.5_0.6.md#2026-12-01-本科教务查询验收汇总) · [原生登录 1–5](STATUS_0.41_0.42.md#2026-11-30-阶段-5-真机隔夜复测) · [早期校园登录 1–3](STATUS_0.1_0.4.md#2026-11-21-校园账号登录阶段-3-用户验收) |
| 课表、录播与图书馆早期验收 | [PROJECT_BRIEF](../PROJECT_BRIEF.md#课表规则) · [PLAYER_ACCEPTANCE](../research/PLAYER_ACCEPTANCE.md) | [课表/录播 WebVPN 验收](STATUS_0.41_0.42.md#2026-11-23-课表读取修复) · [图书馆真实验收](STATUS_0.1_0.4.md#2026-11-20-图书馆座位预约真实验收) · [按链路归并历史](STATUS_0.1_0.4.md#历史证据按链路归并) · [R1–R14 本机测试包身份](STATUS_0.1_0.4.md#上表本机测试包身份) |
| 工程优化 A–F 与早期发布（0.1–0.42） | [MAINTENANCE_PLAN](../MAINTENANCE_PLAN.md) · [releases](../releases/) | [0.3–0.41.1 汇总](STATUS_0.41_0.42.md#历史验证汇总030411-与工程优化-af) · [工程优化 A–F](STATUS_0.1_0.4.md#2026-11-16-工程优化f分项) |

## 归档维护边界

- `docs/STATUS.md` 仅保留当前进行中工作、最近一个公开版本（及其后新增记录）与归档索引；更早记录在阶段归档或版本发布整理时按版本区间原文迁入 `docs/archive/STATUS_*.md`。
- `docs/DEVELOPMENT_PLAN.md` 仅保留当前基线、进行中/待审核任务、独立待验与待确认事项及历史归档表；已合入且无剩余开发项的阶段明细原文迁入 `docs/archive/DEVELOPMENT_PLAN_HISTORY.md`。
- 迁入或移动归档后，必须同步更新本索引与仓库内受影响的本地链接，并运行 `python scripts/check.py --module docs` 确认全部路径与标题锚点有效。
