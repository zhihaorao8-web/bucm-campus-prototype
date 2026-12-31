# 架构优化协作任务单（历史归档）

> **状态说明**：本任务单对应的 AO-1 至 AO-7 已全部完成并通过 [PR #35](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/35) 合入 `main@0b53669`；本文仅作为历史分工与验收记录保留以维持归档锚点有效，**不再作为新任务开工入口或使用旧分支 `codex/architecture-optimization`**。现行架构规则与公共索引见[项目架构设计规范](ARCHITECTURE_STANDARDS.md)与[架构索引](ARCHITECTURE.md)。

[开发看板](archive/DEVELOPMENT_PLAN_HISTORY.md#架构优化协作看板) 是授权、认领和审核状态的唯一入口。[审查记录](archive/STATUS_0.65_0.66.md#2026-12-12-架构审查) 保存修复前证据。这里定义分工、交付和验收。执行前按 [AGENTS](../AGENTS.md)、[项目管理](PROJECT_MANAGEMENT.md)、[生效需求](PROJECT_BRIEF.md)、[架构索引](ARCHITECTURE.md) 与 [测试规范](TESTING.md) 核对当前实现。

## 开工与交接

1. **核对基线。** 在仓库根目录运行 `git status -sb`、`git branch --show-current` 和 `git rev-parse HEAD`。集成分支为 `codex/architecture-optimization`。派单使用该分支当时已提交的完整 SHA，后续任务不要反复从最初的 `23f200a` 起步。独立工作树也从派单 SHA 起步，成果先交回本分支。不要在旧功能分支或 main 上直接改动。
2. **先锁定写入范围。** Codex 主 Agent 负责接口、业务与平台、集成、看板和最终审核。可把同阶段独立测试和只读审查分给其他 Agent。涉及页面、前端交互或视觉时按项目规范交给 Antigravity，先读 [DESIGN](../DESIGN.md)。同一文件同时只有一名写入者。测试助手、通道协议、公共组件和文档变动先约定归属。
3. **验证后逐项交付。** 每项先做受影响测试。跨模块先用 `python scripts/check.py --changed --base <派单SHA> --dry-run` 查范围，分支整体对照 `origin/main`。同一 Flutter 目录的准备和构建、同一设备的操作串行。子 Agent 回传差异和证据，不自行推送。集成负责人复核基线及差异，更新看板、STATUS 与受影响的复用索引，按独立分项普通提交并推送本分支，核对对应 SHA 的 CI，阶段结束停审。
4. **保护既有行为。** 除 AO-2 已列明的错误反馈外，保持布局、交互、转场、键、语义、路由、存储格式和旧键兼容。不扩大认证用途或自动重试，不放宽 TLS、来源和媒体限制。只使用合成数据，真实设备与学校会话另按授权验证。保留 Riverpod、现有仓库与共享 Java 核心，不附带框架迁移。

### 可复制的派单模板

```text
阶段 / 分项 / 已确认范围：
集成分支：codex/architecture-optimization
本次基线 SHA / 工作树 / 已有改动保护范围：
负责人 / 依赖交付 / 接口与不可改变的行为：
独占可写文件 / 只读文件 / 其他 Agent 正在修改的文件：
最小检查 / 设备或构建占用人 / 停止点：
交回：变更清单、测试命令与结果、未验项、风险、待集成差异或提交 SHA
```

以下路径相对仓库根目录。表内测试名省略 `mobile/test/` 和 `_test.dart`。模块与场景通过 `python scripts/check.py` 运行。任务单列出建议边界，实际写入文件以本次派单为准。

## AO-1

**录播播放组的释放与交接。** 目标是让已取得会话 ID 的每次准备操作都有明确释放方。

| 分项 | 责任与文件 | 交付及验证 |
|---|---|---|
| 1A 故障回归 | 测试 Agent 独占 [classroom_preparation_test](../mobile/test/classroom_preparation_test.dart) | 复用合成快照，固定有效 ID 加无效画面列表的失败用例。覆盖迟到成功、重复清理、交接后退出及新旧请求交错。先记录修复前失败 |
| 1B 修复 | Codex 负责 [准备器](../mobile/lib/application/classroom_playback_preparation.dart) 与 [播放器状态](../mobile/lib/platform/classroom_player.dart)。路由交接如需修改，由前端负责人单独接手 [课程页](../mobile/lib/ui/classroom/classroom_course_page.dart) | 解码前保存本次有效 ID，交接前失败按 ID 释放一次，成功后仅播放器释放。参考 [直播控制器](../mobile/lib/application/classroom_live_controller.dart)，保留录播和直播各自的认证与续播规则 |
| 1C 复核 | 审查 Agent 只读核对 Android 的 `cancel`、`dispose` 与当前播放组关系 | 执行 `--module player`，另跑 `classroom_live_entry`。确认旧回包不能关闭新会话。按 [播放器规范](PLAYER.md) 单列隔离 Android 合成媒体、音频及纹理释放验证 |

1A 与原生只读审查可并行。1B 以失败用例为准。若需改变原生协议，先说明影响和新增验收范围。

## AO-2

**退出学校会话的部分失败与安全重试。** 先锁定行为，跨模块职责迁移留给 AO-4。

- **2A 业务与测试。** Codex 核对 [SchoolAdapter](../mobile/lib/platform/school_adapter.dart)、原生清理回执及目录、进度仓库。测试负责人在 `settings`、`campus_login_native` 和相关存储测试中分别模拟本地失败、原生失败和重复退出。保留先使旧请求失效的顺序，已删除数据不得写回。未提供分项回执的结果保留未知。
- **2B 页面反馈。** 前端负责人独占 [隐私页](../mobile/lib/ui/settings/privacy_data_page.dart)，按 2A 结果区分完整成功和部分失败，重新核对凭据状态。退出失败时不再承诺原有数据全部保留。仅清凭据、仅清课表与退出保持独立确认。
- **验收。** `--module storage`、`--flow auth-recovery` 及 `settings`。验证清理失败可重试、旧回调不写回、退出保留离线课表。另列设备上网页会话和原生凭据回执验证，不操作用户真实数据制造故障。

## AO-3

**隔离测试助手，防止新增依赖环。** 可独立排期，不提前改动其他阶段的测试文件。

- **3A 测试负责人。** 将 [schedule_test](../mobile/test/schedule_test.dart) 的 `sample` 和 `MemoryRepository` 移到 `mobile/test/support/`，更新所有引用。先按当前分支重新列出引用方，统一认领该批测试文件。保留原断言与真正跨模块的场景。
- **3B 工具负责人。** 在 [check_plan.py](../scripts/check_plan.py) 和 [工具测试](../tests/test_check.py) 复用依赖图。按 Dart 库识别 `part`，增加领域层反向依赖、文件导入环和测试入口互引的正反例。已有跨业务依赖建立基线，仅限制新增项。
- **验收。** 两项可并行设计，先落 3A 再锁定 3B 基线。执行 `--module tooling`、受影响 Flutter 测试，在相同输入下比较周视图、课表控制器与课表领域模型的选测清单。核对测试总数、预览套件和直取配置，不能通过删除测试来缩减范围。

## AO-4

**解耦学校适配器与全局会话。** Codex 先定义应用层退出结果和独立代次源，再分派消费者迁移。将 [守卫](../mobile/lib/platform/session_epoch_guard.dart) 与 XLS/DOM 适配器解耦，应用层协调诊断、WebView 缓存、录播目录、进度及原生清理。课程页、录播标记、退出流程应使用同一组仓库实例。

保留会话、凭据、页面文档与单次操作各自的失效条件。原生权限与各用途验证仍独立执行。先复跑 AO-2 故障矩阵，再执行 `--flow auth-recovery`、`--flow schedule-import`、`--module storage` 及受影响的教务、图书馆、录播测试。核对旧回调、注销重入与独立清除三项操作。

## AO-5

**以教务查询试点分离业务状态和页面。** Codex 负责 [TeachingQuerySession](../mobile/lib/platform/teaching_query_session.dart) 与应用层查询状态，前端负责人独占 [TeachingQueryView](../mobile/lib/ui/teaching/teaching_query_view.dart)。先约定线路、学期、请求标识、来源状态和结果的绑定条件。平台层管理网页和请求，应用层决定结果有效性，页面负责选择、滚动、菜单和展示。

测试负责人覆盖考试、成绩和体测的 `teaching_*_session` 与 `teaching_*_page` 六套测试，另查 `navigation_motion`。切学期、切线、离页或退出后不显示旧结果。固定页不得自动联网，考试部分成功和成绩按视口构建保持不变。设备嵌入页验收见 `mobile/integration_test/pinned_dock_teaching_test.dart`。

## AO-6

**逐个业务迁移，分项独立交付。** 每项先固定测试和接口，再由业务与前端负责人分文件交接。以下分项可单独审核，授权其中一项不扩展到其余项。

| 分项 | 主要边界 | 最小检查及验收 |
|---|---|---|
| 6A 课堂 | 从课程页及其两个 `part` 提取待播放请求、来源分页、认证次数与代次，保留已有队列和独占 WebView 缓存 | `--module classroom --direct-catalog`、`--flow playback-resume`。完整分页原子保存，权限重验，移除页面后正确释放 |
| 6B 登录 | 先从 [登录页](../mobile/lib/ui/auth/campus_login_page.dart) 提取单次恢复的纯判断，保持表单和短期输入由页面持有 | `--flow auth-recovery`、`campus_login_forms`。仅原授权的前台录播和图书馆场景最多尝试一次，短信和扫码由用户完成 |
| 6C 图书馆 | 在 [查询控制器](../mobile/lib/application/library_seat_queries.dart) 区分恢复读请求与写后查单，确认时核对座位、日期、时段及会话 | `--module adapter`、`library_seat_queries`。确认一次最多写一次，结果不明或认证中断仅查单，不重发预约或取消 |
| 6D 课表 | 从 [导入页](../mobile/lib/ui/schedule/import_page.dart) 提取轮询、取消、导入步骤与学期默认值策略 | `--flow schedule-import`、`--module schedule`。XLS 优先、DOM 备用，未知学期本人确认，登录返回后重新点击，失败保留旧课表 |
| 6E 跨页与主壳 | 由组合入口提供打开课程的动作，复用的分段控件归公共层。覆盖冷启动、拖动中换固定项后，再处理 [主壳](../mobile/lib/ui/shell/app_shell.dart) 构建期的同步副作用 | `--module ui`、`schedule_search`、`classroom_live_entry`。保持课程身份、返回、转场、键、语义和材质降级 |

6A 与 6E 共享课程页，必须串行。6B 若改变公共登录接口，先集成并更新 6C、6D 的派单基线。独立测试可按文件并行。

## AO-7

**原生通道与资源契约。** 原生负责人按通道逐项从 [MainActivity](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/MainActivity.java) 提取处理器，保留宿主生命周期、权限回调及现有通道名。工具负责人核对 [prepare_flutter.py](../scripts/prepare_flutter.py)、pubspec、Dart 资源配置和选测映射，优先做缺项检测。当前为 15 份 Flutter 脚本、1 份 Android 播放器脚本及 7 个根目录共享 Java 核心，新增时按用途更新清单。

最小检查为 `--module tooling --module adapter --module player` 及受影响的桥接契约测试。按 [Flutter 构建规范](FLUTTER.md) 补原生通道、合成媒体或隔离 R8 XLS 验证。最终集成核对 `--all`、精确提交 CI、未验设备项与回退点。合入 main、发布及签名操作另行授权。
