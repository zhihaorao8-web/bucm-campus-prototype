# 项目文档管理与知识沉淀规范

生效：2026-12-30。本文与[项目架构设计规范](ARCHITECTURE_STANDARDS.md)配套，定义本仓库的文档分层、单一真相源边界、新功能同步建档流程，以及调研结论与开发经验的沉淀方式。阶段授权与多 Agent 协作见[项目管理规范](PROJECT_MANAGEMENT.md)，全量入口见[文档索引](../README.md#文档索引)。本文不扩大业务、认证或发布授权。

## 核心原则

1. **单一真相源（SSOT）+ 链接引用。** 每条规则、协议、配置清单和版本基线只在唯一归口文档写细则；其他文档仅保留一句话摘要并链接到归口文档，**禁止在多份文档整段复述同一套细则**，避免后续演进时出现规则漂移或自相矛盾。
2. **随代码同步形成，不做滞后补写。** 新功能、协议变更、故障定位结论和架构重构须在同一分项或阶段内完成对应文档更新；无文档同步的新模块或跨层变更不得视为完成验收。
3. **结论沉淀与流水账分离。** 长期有效的约束、契约、设计取舍和排查路径写入对应现行文档；具体提交号、一次性的测试数字、设备采样条件和临时阻塞留在 [STATUS](STATUS.md)，随版本归档至 `docs/archive/`。
4. **脱敏与防膨胀。** 文档严禁写入账号密码、验证码、二维码原图、Cookie/令牌、真实课表、个人设备标识、HAR 原文或签名密钥；单份模块指南保持精炼（参考 `CAMPUS_LOGIN.md`、`LIBRARY.md`），不建无维护责任人的空模板，确保新会话可维持在[按需读取](PROJECT_MANAGEMENT.md#短会话与按需读取)预算内。

## 文档分层与唯一归口

| 层次 | 归口位置 | 唯一职责（只写什么） |
|---|---|---|
| **总控与协作规则** | [AGENTS](../AGENTS.md)、[PROJECT_MANAGEMENT](PROJECT_MANAGEMENT.md)、本文、[STITCH_LOOP](STITCH_LOOP.md) | 安全底线、Agent 分工、阶段停审、Git 同步、文档生命周期与巡检规则 |
| **产品范围与决策** | [PROJECT_BRIEF](PROJECT_BRIEF.md)、[COURSE_TIME_RULES](COURSE_TIME_RULES.md) | 生效需求、开放与禁止边界、历史冲突决策、用户确认的业务规则 |
| **架构与视觉规范** | [ARCHITECTURE_STANDARDS](ARCHITECTURE_STANDARDS.md)、[ARCHITECTURE](ARCHITECTURE.md)、[DESIGN](../DESIGN.md)、[ICON_SYSTEM](ICON_SYSTEM.md) | 分层职责、提交/清理规范、公共能力/配置/大文件索引、UI 组件与降级标准 |
| **模块维护指南** | `docs/<MODULE>.md`（如 [CAMPUS_LOGIN](CAMPUS_LOGIN.md)、[CLASSROOM](CLASSROOM.md)、[PLAYER](PLAYER.md)、[LIBRARY](LIBRARY.md)、[APP_UPDATE](APP_UPDATE.md)） | 单一复杂模块的入口地图、校方/系统协议契约、保护红线、故障分流与最小回归 |
| **工程与质量体系** | [DEVELOPMENT](DEVELOPMENT.md)、[FLUTTER](FLUTTER.md)、[TESTING](TESTING.md)、[TEST_DIAGNOSTICS](TEST_DIAGNOSTICS.md)、[BUILD_VARIANTS](BUILD_VARIANTS.md)、[VERSIONING](VERSIONING.md)、[THIRD_PARTY](THIRD_PARTY.md) | 开发准备、Android 专项验证、分层检查、诊断事件字典、双包构建、发布与许可 |
| **调研与技术决策** | `docs/research/<TOPIC>.md`（如 [CAMPUS_LOGIN_RESEARCH](research/CAMPUS_LOGIN_RESEARCH.md)、[TEACHING_QUERIES](research/TEACHING_QUERIES.md)） | 调研样本、同类方案对照、反例、**放弃方案与停止理由**、独立验收方法 |
| **活跃进度与证据** | [HANDOFF](HANDOFF.md)、[DEVELOPMENT_PLAN](DEVELOPMENT_PLAN.md)、[STATUS](STATUS.md) | 当前分支最小交接、进行中阶段与待验清单、当前及最近公开版本的验证证据 |
| **版本与历史归档** | [CHANGELOG](../CHANGELOG.md)、`docs/releases/`、`docs/archive/`（总索引见 [INDEX](archive/INDEX.md)） | 历版发布说明与复盘、已合入历史阶段与早期证据（原文无损保留） |

## 新功能与变更的文档同步门禁

开发新功能、新增校园业务或进行跨模块重构时，按阶段同步产出文档：

| 开发阶段 | 必须同步的文档动作 | 完成标志 |
|---|---|---|
| **1. 调研与方案** | 涉及新校方页面、协议或方案取舍时，先在 `docs/research/<TOPIC>.md` 记录实测入口、样本条件、对比结论、限制及不采用方案的理由；需确认的范围与阶段拆解写入 [DEVELOPMENT_PLAN](DEVELOPMENT_PLAN.md) | 方案有可追溯依据，未验证假设与现行规则明确区分 |
| **2. 需求确认** | 经用户确认的新业务范围、认证/隐私边界或用户可见行为更新至 [PROJECT_BRIEF](PROJECT_BRIEF.md) | 需求与授权边界有唯一依据，不依赖聊天记录追溯 |
| **3. 实现与分项提交** | 同次变更同步更新：① [ARCHITECTURE](ARCHITECTURE.md)（新增公共能力、配置项、网页脚本、原生通道或测试入口）；② 对应模块维护指南 `docs/<MODULE>.md`（满足下方新建条件时新建）；③ 涉界面改 [DESIGN](../DESIGN.md) / [ICON_SYSTEM](ICON_SYSTEM.md)；④ 新增白名单诊断事件改 [TEST_DIAGNOSTICS](TEST_DIAGNOSTICS.md)；⑤ 新增测试或调试流改 [TESTING](TESTING.md)；⑥ 当次检查与缺口记入 [STATUS](STATUS.md) | 代码、脚本、测试注册表与现行说明四者一致 |
| **4. 阶段收尾与 PR** | 复核跨文档一致性（用 `git grep` 查旧口径），更新 [HANDOFF](HANDOFF.md)，按 [PR 模板](../.github/PULL_REQUEST_TEMPLATE.md) 勾选文档与经验沉淀项；新增独立文档时同步登记到 [README 文档索引](../README.md#文档索引) 与 [ARCHITECTURE](ARCHITECTURE.md) 顶部入口 | `python scripts/check.py --module docs` 与 `git diff --check` 零错误 |
| **5. 合并与发版收尾** | 发版后同步更新 [PROJECT_BRIEF](PROJECT_BRIEF.md) 最新版本、[README](../README.md)（含 `docs/showcase/*.svg`）、[CHANGELOG](../CHANGELOG.md)、`docs/releases/<ver>.md`、[STATUS](STATUS.md) 与 [archive/INDEX](archive/INDEX.md)；将已合入且无剩余开发项的阶段从 [DEVELOPMENT_PLAN](DEVELOPMENT_PLAN.md) 原文迁入 [DEVELOPMENT_PLAN_HISTORY](archive/DEVELOPMENT_PLAN_HISTORY.md)；已完成的历史任务单在顶部标注归档并移出活跃导航 | 活跃入口不含已过时基线或已完结待办，历史链接零失效 |

## 三类核心文档的沉淀模板

### 1. 模块维护指南（`docs/<MODULE>.md`）

**新建条件**：模块满足以下任一条件时建立独立指南，否则登记在 [ARCHITECTURE](ARCHITECTURE.md) 即可：① 接入独立校方系统/网页脚本或自定义通信协议；② 拥有独立的 Android 原生通道、Media3/Keystore/文件边界或状态机；③ 存在多阶段失败分类、恢复策略或需要专项排障路径。

**固定 4 节结构**（保持 50–150 行为宜）：

1. **模块入口与职责**：分层表（配置 / 领域 / 应用 / 平台与脚本 / 原生 / UI）及各文件源码链接。
2. **协议、数据与状态契约**：固定入口、字段校验、错误分类、回退与不可变红线（标注维护源与同步脚本）。
3. **生命周期与恢复边界**：缓存、超时、取消、退后台、并发与退出清理规则。
4. **故障定位与最小回归**：按「用户现象 → 优先核对 → 回归测试入口与命令」表格组织，明确标注宿主合成与真实设备/校方验证的边界。

### 2. 调研与技术决策报告（`docs/research/<TOPIC>.md`）

用于沉淀开发前的技术调研、外部协议逆向、竞品/同类项目对照及架构实验，防止后续重复试错：

1. **背景与样本条件**：调研日期、代码基线 SHA、环境（宿主/模拟器/真机/网络）及明确未覆盖范围。
2. **核心发现与证据**：官方入口、接口/DOM/日志行为、实测数据与可复现反例（仅脱敏结构与计数）。
3. **方案对比与最终取舍**：备选方案、采用理由，以及**明确放弃的方案与停止理由**（写清重开前提，避免后人无故重启已终止研究）。
4. **落地后状态转化**：功能合入主线后，在调研稿顶部标明「现行实现与维护请见 `docs/<MODULE>.md` / `ARCHITECTURE.md`」，将原开发建议小节标记为历史参考，不再把调研稿当作现行维护入口。

### 3. 开发经验与踩坑沉淀去向

遇到真实踩坑、难复现缺陷、校方页面异常或构建/性能经验时，**不另建零散的“经验杂谈”文件**，按性质直接沉淀到唯一归口：

| 经验类型 | 唯一沉淀位置 | 沉淀写法 |
|---|---|---|
| 跨模块设计教训、竞态/泄漏/代次反模式 | [ARCHITECTURE_STANDARDS](ARCHITECTURE_STANDARDS.md) | 提炼为一条可执行的约束 + 1 句评审反例（如乱序回包、超时未释放） |
| 单模块校方接口怪癖、失败分流顺序、边界陷阱 | 对应 `docs/<MODULE>.md` 的「故障定位」节 | 按「现象 → 根因与核对顺序 → 最小回归用例」写入表格，注明发布包与主线差异 |
| 界面适配、材质降级、大字/高对比/焦点经验 | [DESIGN](../DESIGN.md) | 更新对应组件/特例条目与代表验收测试，不复制到业务页注释 |
| 构建工具链、Gradle/R8、签名、CI 与发布踩坑 | [FLUTTER](FLUTTER.md)、[VERSIONING](VERSIONING.md) 或 `docs/releases/<ver>-retrospective.md` | 写明触发条件、精确修复命令与防复发检查项 |
| 本次验证的精确 SHA、命令、计数、设备结果与缺口 | [STATUS](STATUS.md) | 仅记事实证据，发版整理时按版本区间无损归档至 `docs/archive/STATUS_*.md` |

## 审查、校验与定期维护

- **每次改文档必跑**：`python scripts/check.py --module docs`（校验全部本地路径与 Markdown 标题锚点）与 `git diff --check`。
- **修改核心规则必查引用**：改动认证授权、存储格式、配置入口、诊断事件或公开版本时，执行 `git grep -n` 检索旧口径、旧版本号或旧文件名，逐处同步或改为链接归口文档。
- **定期归档触发点**：每完成一次公开版本发布或一轮大型跨阶段合入，集中执行一次「归档与索引复核」——迁移已合入阶段、刷新 [ARCHITECTURE](ARCHITECTURE.md#结构边界与遗留大文件) 中的体量统计、确认 [archive/INDEX](archive/INDEX.md) 与 [README 文档索引](../README.md#文档索引) 指向准确。
