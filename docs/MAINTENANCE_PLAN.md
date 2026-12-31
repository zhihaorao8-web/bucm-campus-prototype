# 工程优化计划与审核

2026-11-15用户确认按审查方案实施；每阶段完成对应检查、提交推送后停止，用户审核通过再进入下一阶段。当前状态只在[开发进度](DEVELOPMENT_PLAN.md)维护，实际检查只在[STATUS](STATUS.md)记录。本轮不增加业务模块，版本仍由根Manifest管理。

本页是A–F本轮台账；2026-11-16起，后续所有任务严格执行[长期项目管理流程](PROJECT_MANAGEMENT.md)，不因本轮结束而失效。具体测试、组件和发布标准仍由各自唯一入口维护。

## 阶段与交付

| 阶段 | 工作与交付 | 必要检查/完成标准 |
|---|---|---|
| A 文档入口与职责 | 统一生效需求、当前进度与证据入口；修正已确认冲突和失效链接；重写架构/复用索引，列出清理对象 | 本地Markdown目标存在、文档差异核对、描述与源码引用一致；本阶段不删运行时代码 |
| B 分层测试入口 | 扩展现有check脚本，按schedule/storage/classroom/player/ui/adapter选择；增加变更映射、dry-run和未知改动保守回退 | 模块命令执行选定测试；直取define显式处理；失败退出码、漏映射和报告可复核 |
| C 组件与交互 | 以DESIGN为唯一规范，形成场景/组件/行为/验证表；集中视觉令牌和材质/动效策略，按页面迁移 | 对应组件/手势回归及浅深色、小屏大字、减少动画、高对比度合成预览 |
| D 公共逻辑与配置 | 集中业务参数、路径/标识；抽原子文件操作；逐项拆课堂连接、导入与播放准备 | 保持存储兼容、身份/权限边界、取消和迟到回调、失败保留数据；跑受影响模块 |
| E 清理与文档精简 | 按下表解除旧引用、迁移有效测试后删旧实现；合并旧接续/专项重复内容 | 源码/资产/测试/文档引用检查；运行受影响模块；保留唯一历史证据与有效规则 |
| F 分支与发布工具 | 变更检查、预览构建、发布验证分工；完善分支规范和发布包核验脚本 | 按精确SHA检验任务选择、双包顺序构建及签名/版本/摘要；仓库规则设置另记实际状态 |

每项独立功能/UI改动完成对应检查后立即提交并普通推送，再开始下一项。阶段内未做的检查保持未测；文档通过不能替代构建、模拟器、学校验证。阶段结束不自动合入main、改版本、打标签或发布。

## E阶段清理台账

| 对象 | 清理结果 | 验证与保留边界 |
|---|---|---|
| 旧Flutter浏览页 | E1已删除无应用入口的classroom_browser.dart | 小屏手动访问与离页后探测断言迁到当前恢复页测试；保留纯路径探测测试 |
| 旧单课程关联 | E1已删除classroom_links.dart及仅服务该实现的测试 | 当前页停止bind/注入/无用错误提示；旧文件不读取或迁移，清除学校会话/目录时按固定路径清理，合成测试覆盖其他数据保留 |
| 旧Java页面/提醒 | E2已删除根MainActivity、ReminderReceiver及RestoreReceiver；共享核心保留 | 根Manifest仅保留原版本元数据，实际Flutter宿主权限未改变；Java合成及prepare检查 |
| 原型构建及资源 | E2已删除build.py及专用res，JDK定位迁至scripts/java_tools.py | 检查入口已解除依赖，历史原型分支/标签继续保留 |
| 旧接续/已完成专项文档 | E3删除20份旧接续/专项/重复历史文档，STATUS按链路归并 | 有效规则保留在需求/设计/架构，协议与来源归CLASSROOM/PLAYER，独有UI采样归UI_VALIDATION；学校样本、失败及未验范围留STATUS，不另复制失效档案 |

保留7个Java共享核心、classroom-player.js、目录API适配器、根Manifest版本来源、图标/字形生成工具与许可。目录API适配器已从scripts/research迁至assets/recording-api.cjs，更新prepare、Node测试和变更选择；仅移动，协议内容不变。删除判断须同时查源码、构建复制、测试和文档。

## 文档定位与后续整理规则

| 入口 | 唯一职责 |
|---|---|
| [AGENTS](../AGENTS.md) | 协作、安全、阶段审核、Git同步规则 |
| [PROJECT_MANAGEMENT](PROJECT_MANAGEMENT.md) / [DOCUMENTATION_STANDARDS](DOCUMENTATION_STANDARDS.md) / [STITCH_LOOP](STITCH_LOOP.md) | 长期工作顺序与分工 / 文档生命周期与知识沉淀规范 / Stitch Loop 巡检规则 |
| [README](../README.md) | 产品、安装、开发与全量文档导航 |
| [HANDOFF](HANDOFF.md) | 当前分支最小会话交接摘要 |
| [PROJECT_BRIEF](PROJECT_BRIEF.md) / [COURSE_TIME_RULES](COURSE_TIME_RULES.md) | 生效需求与冲突决策 / 用户确认的作息与校历规则 |
| [DEVELOPMENT_PLAN](DEVELOPMENT_PLAN.md) / [STATUS](STATUS.md) | 当前待办与基线 / 当前与最近公开版本验证证据 |
| [归档索引](archive/INDEX.md) | 已合入历史阶段（`DEVELOPMENT_PLAN_HISTORY.md`）与早期验证证据（`STATUS_*.md`）的按版本/主题检索入口 |
| [DESIGN](../DESIGN.md) / [ICON_SYSTEM](ICON_SYSTEM.md) | 交互、组件与视觉唯一规范 / IconMCP 离线图标体系 |
| [ARCHITECTURE_STANDARDS](ARCHITECTURE_STANDARDS.md) / [ARCHITECTURE](ARCHITECTURE.md) | 跨模块职责与提交规范 / 公共能力、配置与大文件索引 |
| [CAMPUS_LOGIN](CAMPUS_LOGIN.md) / [CLASSROOM](CLASSROOM.md) / [PLAYER](PLAYER.md) / [LIBRARY](LIBRARY.md) | 校园登录与凭据恢复 / 录播与直播协议及排障 / 播放所有权与媒体边界 / 图书馆读写契约与排障 |
| [DEVELOPMENT](DEVELOPMENT.md) / [FLUTTER](FLUTTER.md) | 开发入口 / Android专项操作 |
| [VERSIONING](VERSIONING.md) / [BUILD_VARIANTS](BUILD_VARIANTS.md) / [APP_UPDATE](APP_UPDATE.md) / [THIRD_PARTY](THIRD_PARTY.md) | 版本与同步 / 双包差异与核验 / CNB 应用更新协议与发布流程 / 第三方依赖与许可 |
| [TESTING](TESTING.md) / [TEST_DIAGNOSTICS](TEST_DIAGNOSTICS.md) | 分层测试、改动映射、调试入口 / 测试版白名单诊断事件解读 |
| [播放器验收](research/PLAYER_ACCEPTANCE.md) / [会话测试](research/SESSION_LONGEVITY_TEST.md) / [教务调研](research/TEACHING_QUERIES.md) / [登录调研](research/CAMPUS_LOGIN_RESEARCH.md) / [UI验证](research/UI_VALIDATION.md) | 听音与完整课时方法 / 自然观察方法 / 本科教务查询协议记录 / 登录方案调研与决策 / 0.3 前模拟器 UI 采样证据 |

当前规则不追加阶段流水账。历史证据保持日期、构建身份、验证对象和缺口；旧“当前/下一步”不能重新授权开发。原始提示词、第三方许可、发布说明及关键复盘继续保留；失效过程可查Git历史，不另复制整套归档。

## F阶段工具入口

- [.github/workflows/flutter.yml](../.github/workflows/flutter.yml)与[ci_plan.py](../scripts/ci_plan.py)：工作分支/PR按变更，main/候选全量，双包预览受门禁；固定源码与比较基线SHA。
- [build_flutter_previews.ps1](../scripts/build_flutter_previews.ps1)与[verify_apks.py](../scripts/verify_apks.py)：顺序双包、失败日志/退出码、静态身份/签名/模式/资源核验，发布候选额外CI门禁；不自动安装/发布。
- [check.py](../scripts/check.py)的--flow：五条合成调试场景，具体范围见TESTING；共用Runner，不能替代变更/全量及设备检查。
- [main保护模板](../.github/main-protection.json)在 F 阶段完成时公开 API 实查尚未生效，当时按规范不写成已配置；现已启用 `main` 的 `quality` 必过保护，最新状态以[VERSIONING](VERSIONING.md)为准。
