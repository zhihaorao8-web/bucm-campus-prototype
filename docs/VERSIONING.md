# 版本与协作规范

更新于 2026-12-30。源码版本以根 [AndroidManifest.xml](../AndroidManifest.xml) 为准，`prepare_flutter.py` 同步 Flutter 版本。最新公开版本见[当前基线](DEVELOPMENT_PLAN.md#当前基线)，历版附件和验证结果见[发布说明](releases/)及[验证记录](STATUS.md)。

## 当前协作规则

- main保存已经检查的主线，日常工作使用独立工作分支（推荐 `codex/` 前缀以在 push 时自动触发变更 CI；其他独立分支通过 PR 触发 CI），通过PR说明变更和验证后按授权合入。旧原型固定保留在codex/legacy-java-prototype（611ec8e）；不在日常分支重启旧产品范围。
- 提交使用fix/feat/docs/test/chore等前缀；一个提交围绕一个目的。每个独立功能/UI分项检查后立即提交并普通推送，再开始下一项，只暂存相关内容。
- 推送失败保留本地提交、报告未同步；不强推、不自动合并main、不改写发布标签或附件。同步不等于发布。
- 工程优化阶段完成后停审。F1已实现下表分工，CI选择复用本地check_plan；实际运行结果记录精确SHA，不能把源码配置写成远端已通过。
- 真正合入main、修改版本及创建Release依照用户对应授权；旧版本的一次授权不自动用于下一版本。

## 分支与CI分工

| 分支/触发 | 检查与构建 | 职责 |
|---|---|---|
| `codex/**` 工作分支 push | 与origin/main的共同祖先比较整条分支；按变更检查，默认不构建APK（其他命名分支通过 PR 触发检查） | 单项开发/修复/文档，不在main堆未验改动；前次运行被取消也不漏掉较早改动 |
| PR | 按PR基线SHA选择；检查精确head SHA，不构建APK | 评审功能与验证；此检查不是merge提交的集成验证 |
| main push | 仅文档与展示图改动跑 `docs` 检查；其余改动跑全量宿主检查，不默认构建 APK，且不取消在途 `main` 检查 | 经授权合入的稳定集成线；双包预览收口到发布候选或显式 `preview` |
| codex/release/<版本> push | 全量宿主检查及双包预览（常规发版唯一自动 CI 双包点） | 冻结候选、只做发布修复，不自动创建标签/Release |
| workflow_dispatch | changed（默认）/full（全量无APK）/preview（全量＋双包） | 显式复核当前选择ref的精确提交，不复用旧提交CI |
| codex/legacy-java-prototype | 历史保留，不主动触发新工作 | 不在该分支推进Flutter功能或修改已发布历史 |

quality固定为唯一质量任务名；先保存source/base精确SHA及测试计划，再安装所需工具，避免CI锁文件源地址归一化使测试选择误扩大。仅在按变更选测（或 `main` push 相对 `before` 且 `before` 为祖先）且整个比较范围只有 Markdown 及 `docs/showcase/*.svg|.png` 时，文档检查无需 Flutter/JDK。按变更选测中，经 Git diff 确认为纯版本号递增的 `AndroidManifest.xml` 与 `mobile/pubspec.yaml` 仅选 `tooling` 并保留 L4 提醒；任何非纯版本改动仍保守回退全量。工作分支上早先的代码改动仍会参与选测。双包任务仅在 `codex/release/*` 或显式 `preview` 执行，未知共享配置保守全量。分流不跳过必要L3设备或发布验证；检查/详细构建日志在失败时仍上传，工作流仅contents:read，无自动发布权限。

2026-12-03 通过 GitHub API 复核，`main` 分支保护**已启用**（`protected=true`，强制要求 GitHub Actions 的 `quality` 检查通过，且对包括管理员在内的所有角色生效）。模板仍保留于[main 保护模板](../.github/main-protection.json)，用户审核与合入授权继续按项目流程执行。[GitHub 保护 API](https://docs.github.com/en/rest/branches/branch-protection)

## 版本与包身份

- versionName按用户指定使用两段或三段数字；pubspec由prepare规范化为三段SemVer加code。Android versionCode每次可安装发布严格递增，同次debug/release共用一个code。
- 页面从实际包信息读取版本、构建类型和源码标识；含未提交修改必须明确显示，未知Git身份不补造。
- 新标签为v加Android版本名；已有标签和附件不可移动、覆盖。早于Git基线的本地迭代不伪造历史。
- GitHub Release继续标记Pre-release。正常包与debug测试包的模式、开关、包名、兼容签名及附件要求见[BUILD_VARIANTS](BUILD_VARIANTS.md)。
- 当前使用兼容开发签名，正式生产签名尚未建立。CI临时签名只用于预览，不能替代可信本机的可升级附件。
- 真实课程、学校会话、截图/HAR、设备标识和密钥不进入任何分支或Git历史；误提交时先停止推送并评估处置。

## 发布前检查

下次发布或工具链改动先读[发布复盘](releases/0.1-retrospective.md)，核对Windows长路径、pub源码与项目同盘、官方CI依赖源、锁文件完整性和精确SDK SHA。

1. 若候选冻结提交相对已通过全量 `quality` 的 `main` 基线仅改动版本号和发布文档，本机执行 `docs`/`tooling` 快速检查即可，全量宿主检查由候选 CI 执行一次；涉及代码改动时先在本地跑完对应合成检查。L3 隔离 Android 验证按 `python scripts/check.py --changed --base v<上一公开版> --dry-run` 仅对实际改动涉及的链路执行（方法通道 / 原生媒体 / R8 压缩 XLS），未改动对应原生链路时不盲目全套重跑。
2. 对精确候选SHA等待CI结果；旧提交通过不能替代候选提交。新修复须重新核对身份。
3. 从同一干净源码顺序构建debug与release，不并发刷新插件注册表；隔离测试后重建正常包名最终附件。日常功能阶段收尾除非需真机提前安装预览包，否则不额外打预览双包。
4. 使用BUILD_VARIANTS的顺序构建/verify_apks.py核对根Manifest版本、包名、实际模式、可信签名、ZIP完整性、许可、测试夹具排除、SHA-256及构建元数据；发布候选还要求精确SHA的quality/dual-preview成功。静态包核验不替代设备或运行时诊断检查。
5. 候选期先更新CHANGELOG、验证状态和发布说明；`README` 公开徽标与 `docs/showcase/*.svg` 留到正式公开发布后一次更新。经对应发布授权才新增标签/Pre-release，上传后核对远端大小与摘要，并在发布收尾通过单个 PR 合并文档回 `main`，不移动发布标签。
6. 同步 CNB 时按[正式镜像操作顺序](APP_UPDATE.md#u5-正式镜像操作顺序)上传原始双包，签发两条清单，先回读附件再切换清单，最后匿名验签并在对应构建中手动检查。记录实际网络与设备覆盖范围。

构建无新输出先查详细日志末行与时间戳；API不能下载运行中日志则看网页实时日志。保留真实退出码与失败日志，区分已确认原因、推测与未测，不能凭耗时盲目重启。

0.3的729663f远端Actions因当时账户计费限制未执行，用户明确授权以本地核验发布，详见STATUS和发布说明。这只是该次例外，不构成未来跳过CI的默认规则。

GitHub触发/输出条件参考[工作流语法](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)及[事件语义](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows)；实现状态仍以本仓库及精确运行证据为准。
