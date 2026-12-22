# 当前验证概览

更新：2026-12-22。当前任务见[开发进度](DEVELOPMENT_PLAN.md)，业务规则见[PROJECT_BRIEF](PROJECT_BRIEF.md)。下方按日期保留的实施记录只说明当时状态；“待审核/未合入/未发布”等历史用语不覆盖本概览。

## 当前总览

### 2026-12-22 协作接入阶段 5

基线 `915817c`。阶段 4 已审核通过。本次只处理[首批审查第 15 项](research/STITCH_LOOP_REVIEW.md#界面与无障碍)中高对比座位平面图的五态辨识。焦点自动跟随、平移替代、时间段和第 06 项缓存优化均未纳入。

**系统高对比入口与五态图形（`ad9ab22`）**

- **协作。** 开工时 Loop MCP 直连读取失败，单次沿用系统代理后匹配到六个专项及原有 18 条建议，第 15 项仍为 P1、活动状态，未注明覆盖基线。未修改云端。DeepSeek Flash 通过官方通道只读核对五态、过滤和选中条件。Antigravity（Gemini 4 Neon · high）实现状态图形、图例和测试，结合模拟器合成画面调整窄格座号与焦点描边。Codex 核对差异、状态映射和验证结果。
- **新旧对照。** 将同一份格式化后的测试放入基线隔离副本，运行 `flutter test --no-pub -r expanded test/library_seat_queries_test.dart --plain-name "high-contrast floor map"`。旧版同位置、同座号的五个状态只得到一种非文字绘制形状，预期断言失败。当前工作树用 `flutter test --no-pub -r expanded test/library_seat_queries_test.dart test/library_seat_navigation_test.dart` 通过 80 项。覆盖浅深高对比、普通模式、320 dp、2 倍字号图例、缩放、座号与图形分区、选中与隐藏、点击和语义。

- **分层检查。** `python scripts/check.py --changed --base HEAD --dry-run` 选出 22 个 Flutter 测试文件。按相同范围指定项目 Flutter SDK 执行，文档链接和静态分析通过，355 项通过、1 项按平台条件跳过（主机不支持的 Impeller 底栏着色器测试）。与上面的具名测试有重叠。
- **绘制成本。** Windows Flutter 调试测试运行器中，用仓库外同一探针绘制 25 列 × 12 行合成座位，宽 320 dp，五态各 60 席，均可见、未选、无座号显示。记录 `paint` 至 `PictureRecorder.endRecording`，预热 10 次，取 51 次中位数及 P95。高对比模式绘制指令 600 → 900，中位数 0.327 → 0.548 ms，P95 0.696 → 1.021 ms。普通模式均为 600 条，中位数 0.323 → 0.311 ms，P95 0.612 → 0.624 ms。只测画布指令录制，未测整页布局、GPU 或设备帧耗时。
- **模拟器合成目检。** Android 16 x86_64 只读模拟器，仓库外独立 Debug 测试包复用实际组件，应用内注入高对比和字号。320 dp 宽，15 席浅深色及 300 席密集图的五态、选中、虚线占位、Tab 焦点移动和双倍字号图例已检查。225% 放大后座号与标记分区，第二轮收窄内框后可读空间增大。普通模式无新增图例。测试包 SHA-256 `e910dc218e7430a212a6c7024b55918e9879a960cadc4e2188666ed91750b1fa` 与安装包一致，组件文件与工作树逐字节一致，模拟器已关闭。未验证物理真机 TalkBack、外接键盘、真实校方或整版发布包。

**应用内对比度入口**

- **推送后复核。** `ad9ab22` 推送后，Loop 回读 48 条，原 18 条均未变化。新增 30 条中有一条提示部分界面未应用统一对比度策略。建议更新时间早于本次推送，云端未注明覆盖该提交。对照 `AppVisualPolicy` 和实际调用发现，地图只读系统设置。模拟器关闭系统高对比、单独启用应用内高对比时，`ad9ab22` 仍只显示普通配色，缺少五态标记和图例。

- **修复与对照。** Antigravity 沿用 Gemini 4 Neon · high，将地图接入 `AppVisualPolicy`，仅在地图内部同步增强对比度。未改网格、筛选和预约逻辑。关闭系统高对比后，浅深两种主题分别切换应用内 0、0.5、1.0 三档。新测试 `app contrast floor map` 在 `ad9ab22` 隔离副本的 0.5 档如期失败，补丁版座位查询和导航共 81 项通过，包含布局缓存、图例、五态绘制及选中色板检查。
- **模拟器补验。** 在相同隔离环境给实际组件注入系统和应用内设置。仅开应用内高对比时，浅色 300 席小格、Tab 聚焦双框、225% 放大及深色 15 席均能辨认标记。仅开应用内中对比度时，深色双倍字号图例换行完整。仅开系统高对比及普通模式的合成画面分别与上一轮一致。最终测试包 SHA-256 `bc8230a90fb07a186186840c846bd862e529fe81f9155c5e41bbd59b5cccb70c` 与安装包一致。已关闭模拟器，未操作系统全局设置、用户安装包或真实学校会话。

- **最终分层回归。** 在 `ad9ab22` 工作树再次按 `--changed --base HEAD` 预览并执行检查。文档与 Flutter 静态分析通过，22 个测试文件中 356 项通过，1 项按主机着色器能力跳过。单独运行的 81 项有重复覆盖，未累加。

### 2026-12-22 协作接入阶段 4

基线 `dc11c0e`。阶段 3 已审核通过。阶段 4 完成[18 项审查与单项试运行提案](research/STITCH_LOOP_REVIEW.md)，待审核。

- **来源与分工。** 开工只读核对工作区、六个专项及未截断的 18 条活动建议，原标识全部保留，云端覆盖提交未知。DeepSeek Flash 在基线导出的隔离源码中分三组只读检查课表与原生队列、录播、预约与直播，共 8 项。Antigravity 经 Orca 以 Gemini 4 Neon · high 只读评审 11 项，其中课表扫描与 Flash 交叉复核。Codex 核对代码、反例与等级并执行检查。
- **主机检查。** `python scripts/check.py --changed --base HEAD --dry-run` 仅选文档。为复核建议，另用项目 Flutter SDK 执行 `python scripts/check.py --module schedule --module classroom --module adapter --module player --direct-catalog --flutter <Flutter路径>`。Java 编译与 5 组测试、16 组 Node 检查通过，静态分析无问题，Flutter 默认 494 通过、9 跳过，直取 24 通过。在 `mobile/` 用 `flutter test --no-pub -r expanded` 补跑 navigation_motion、quiet_design、campus_login_forms、settings、course_interaction、liquid_glass 六个测试文件，118 通过、6 跳过。各次结果分列，不相加计算覆盖率。
- **补充复核。** 仓库外 6 个临时用例覆盖课表扫描、录播轮询、进度保存、课程配色、周表索引和座位状态。另用 `javap -c` 核对 POI 5.5.1 合并区列表实现。样本和限制见[主机合成复核](research/STITCH_LOOP_REVIEW.md#主机合成复核)。未改应用、云端配置或建议状态，未构建 APK、运行模拟器、物理真机或访问校方服务。

- **文档检查。** `python scripts/check.py --module docs` 与 `git diff --check` 通过。该工作分支的普通推送不触发默认分支或 `codex/**` 的推送检查。

### 2026-12-22 协作接入阶段 3

基线 `3e81728`。阶段 2 已审核通过。阶段 3 仅配置[六个专项](STITCH_LOOP.md#专项目标与定期汇总)并更新文档，待审核。

- **准备。** Loop MCP 核对工作区与 Git 远端唯一匹配，原有三个 Loop、18 条建议，列表未截断。原配置与建议标识仅在仓库外备份。官方 DeepSeek Flash 只读复核五项非界面说明，Codex 明确冷启动和首次播放、后台占用与写入正确性的分工。无障碍专项沿用现行界面规范，未开展界面设计或验收。
- **配置。** 六项均经 MCP 预演。应用性能、安全与隐私、无障碍与适配仅更新说明，保留原 ID、标题与目标。另以中文目标新建资源与续航、架构与可维护性、业务可靠性。未改工作区技能、接入数据源、启动修复、创建 PR 或设置定期汇总。
- **回读。** 逐项写入后重新连接，使用列表与单项详情比对。忽略 Markdown 下划线转义后，六项说明与预演一致，均为 `CREATE_SUGGESTIONS`、`isBlocked=false`，旧建议标识 18/18 保留。新增三项目标已返回，首次回读无独立标题。尚无首轮分析完成或覆盖本分支 SHA 的证据。未进入逐条建议核查。
- **本地检查。** `python scripts/check.py --module docs` 与 `git diff --check` 通过。未修改应用、运行设备测试或访问学校服务。

### 2026-12-22 协作接入阶段 2

基线 `aed2c3e`。阶段 1 追加修复已审核通过。阶段 2 仅更新[协作规范](PROJECT_MANAGEMENT.md#共同分工)、[巡检流程](STITCH_LOOP.md)及相关入口，待审核。

- **职责复核。** 经 DSH Adapter 指定官方 `deepseek-flash`，以新规则片段核对未授权界面建议、写入超时、未知分析基线、已授权字段映射四个假设场景。模型完成只读审阅，无工具调用。Codex 复核并明确选模仅影响对应角色，写入交接前须确认原任务终止并核对差异。
- **巡检。** 使用已注册的 Loop MCP 只读查询工作区、Loop 与建议，核对仓库匹配且列表未截断。三个 Loop 均为 `CREATE_SUGGESTIONS`，18 条建议标题未见直接涉及本阶段协作规范的条目。未取得当前分支分析 SHA，云端覆盖待复核。此次未逐条判定建议或改变云端设置。
- **检查范围。** `python scripts/check.py --module docs` 与 `git diff --check` 通过。未修改应用、执行设备测试或访问学校服务。

### 2026-12-22 DSH 适配器修复

基线 `d52c66c`。阶段 1 核查已审核通过。以下为本机配置与合成联通性复测，仓库仅记录结果。

- **Hub 鉴权。** 备份原插件、配置与锁文件，经 DSH 桌面配置的插件管理命令从 0.2.14 升到 0.2.34 并重启 Harness。适配器自带鉴权访问本机 Hub 从 HTTP 401 恢复到 HTTP 200，响应服务为 `dsh-adapter-hub`。保留 Hub 模式，运行时须保持 Harness 可用。
- **模型选择。** 更新 ACP 配置后，Orca 重新探测的默认模型为 `deepseek-official / deepseek-flash`。适配器默认档位为 Flash，取消强制所有任务走 Flash 的限制，显式 Pro 绑定 `deepseek-v4-pro`，关闭失败自动升级。两档的 `dsh_worker_probe` 均验证工具调用成功。
- **回传。** 当前 MCP 的默认任务与显式 Pro 任务均完成。按 Codex 配置新启独立 MCP 进程，握手版本 0.2.34，默认任务再次完成。三次合成短句均准确返回，DSH 请求记录依次为官方 Flash、Pro、Flash，均无审批事件。此前 Orca 原生 Worker 调用 `worker_done` 遇到的是本机运行时访问限制，未放宽沙箱权限，原生路径仍可能要求审批。未验证长任务或全部历史报错。

### 2026-12-22 协作接入阶段 1

基线 `6f3b1f8`。本机工具核查使用合成短句，只记录模型、状态和计数，不涉及校方会话或应用验收。

- **官方 API。** 模型列表返回 `deepseek-flash` 和 `deepseek-v4-pro`。分别以 `deepseek-flash`、旧名 `deepseek-v4-flash` 请求短回复，均为 HTTP 200，响应模型均为 `deepseek-flash`。另一次 Flash 合成工具请求返回 `tool_calls`，未执行外部动作。未测试 Pro 推理。
- **原生派单。** DSH Headless 只读请求成功。Orca 的模型目录仍将旧名列为默认项，明确指定 `["deepseek-official","deepseek-flash"]` 启动 `dsh` 后，经过一次本机回传权限批准，收到 `FLASH_ROUTE_OK`，`worker-show` 为 `succeeded`。两次 DSH 的请求上下文均记录 `deepseek-official / deepseek-flash`。未验证无人值守回传。
- **Codex 适配器阻塞。** 本机 `ds-flash` 与 `ds-pro` 的外层模型为 `gpt-5.4-mini`，职责是转交 DSH。适配器启用 `flash-only`，两个档位均绑定官方 Flash。启动桌面端后，0.2.14 适配器自带鉴权的本机 Hub 健康检查仍返回 HTTP 401，`dsh_worker_probe` 报 `hub_unavailable`，未完成模型调用。12 月 19 日也出现过 Hub 不可用记录。DSH CLI 为 0.3.0-rc.4，新版适配器 0.2.34 已增加 0.3 路由鉴权适配，尚未升级或复测，无法归因全部历史错误。
- **Stitch。** 通过已注册的 `stitch_loop` 启动命令独立完成 MCP 握手，返回 8 个工具。只读核对工作区绑定与 Git 远端一致，性能、安全、无障碍三个 Loop 均为 `CREATE_SUGGESTIONS`。原设计 MCP 只读请求成功。未修改云端配置。

### 2026-12-20 短信二次验证提示分类修复

- **复现与修复。** 合成 DOM 运行应用内探测脚本，旧代码在普通提示框显示“短信验证码已发送”时返回通用错误且丢失发送状态。现区分发送回执、输入提示与错误，明确的过期、限流、发送失败和错码优先。首次遇到未知提示时引导查看学校官方页，提交验证码后遇到未知错误仍提示核对重试。沿用原提交、取消、验证和保存流程。
- **主机检查。** `--flow auth-recovery` 通过（Flutter 默认 153、直取 24）。补充带“若未收到，请稍后再试”的发送回执用例后，`--changed --base HEAD --direct-catalog` 通过（工具测试 63、Java 5 组、Node 16 组、静态分析无问题、Flutter 默认 854 通过和 16 跳过、直取 24 通过）。新增用例覆盖提示和错误同时出现、隐藏错误、首次未知提示、提交后重复加载、取消、无自动提交验证码和无凭据写入。
- **验证边界。** 本次没有连接学校或覆盖手机安装。合成复现不能确认下方 P3 真机当时的页面结构，修复后的真实表现待自然遇到短信挑战时复核。

### 2026-12-20 教务前台恢复 P3 24h+ 自然失效真机复测

- **环境与构建核对。** 同一物理 Android 17 手机继续运行 `8d19f6a` 的 `0.66 / code26` Release 预览，核对设备端 `base.apk` SHA-256 仍为 `61e6eed2389956fe2935810d151ee6e0e1ce64c92b8f5e3d9506befd439fa3e6`，`firstInstallTime=2026-11-21 13:33:05`、`lastUpdateTime=2026-12-18 16:01:59` 未变。复测时间 UTC+8 `2026-12-20 00:05–00:11`，距 `2026-12-18 16:12` 观测起点约 31 小时 53 分钟（已过 24 小时检查点并跨两夜）。默认网络为蜂窝移动网络（另存在 `CELLULAR|VPN` 网络接口）。
- **冷启动授权持久化。** 冷启动应用（`LaunchState: COLD`）后进入「应用设置 → 隐私与数据」，确认「清除已保存的校园账号密码」仍可用，且「教务查询单独授权」在冷启动及超过 31 小时后仍保持开启。
- **自然失效后的教务单次恢复与短信接续。** 返回「更多」时首次操作因坐标偏差误入「图书馆座位预约」，观察到其同样在自然失效后触发了短信二次验证，已点击「取消」返回（未完成登录，学校会话仍保持失效态）。随后正确进入「考试安排查询」（直连），App 在 2 秒内自动拉起「校园账号登录（登录后返回考试安排查询 · 教务系统）」，使用本机 Android Keystore 绑定账密自动提交一次（手输账号与密码各 0 次），并稳定停留在校方「短信二次验证」界面（T+2s / T+5s / T+9s 采样均无重复提交）。初始短信页出现通用错误提示「学校未通过短信验证，请核对验证码后重试。」（可能与短间隔连续触发校方短信提示解析归类有关）。本人手动输入 6 位短信验证码并点击「验证」后，登录页自动关闭并返回「考试安排查询」，显示「已就绪 · 2026-2027-1 学期」（从校园网直连获取 67 个可选学期），**0 次自动提交考试查询**。恢复完成后复查「隐私与数据」，「教务查询单独授权」仍保持开启且未触发账密重写。
- **验证边界与后续跟踪。** 本次证实物理真机在 24h+ 自然隔夜失效后，真实 Android Keystore 单独授权、教务前台单次自动提交、本人短信接续及返回仅准备学期整条链路可用。未覆盖无短信挑战直通、课程成绩/体测各自自然失效独立恢复样本，以及 72h / 7 天自然跨天检查点（以本次 `2026-12-20 00:10` UTC+8 认证完成作为新的观察参考点，见[会话采样方法](research/SESSION_LONGEVITY_TEST.md)）。

### 2026-12-18 教务前台恢复 P3 真机初验

- **CI、集成分析与双包核验。** P2 提交 `8d19f6a` 的 [CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/50251723737) 中 `quality` 通过、`dual-preview` 按分支策略跳过；`flutter analyze --no-pub integration_test/pinned_dock_teaching_test.dart integration_test/school_adapter_test.dart` 通过。基于精确源码 `8d19f6a9f58be13f01cc9441900b1ead85235cd3` 顺序构建 0.66（code26）双预览包并通过 `verify_apks.py`（包名 `cn.bucm.campus_schedule`，不含正式更新公钥；Release SHA-256 `61e6eed2389956fe2935810d151ee6e0e1ce64c92b8f5e3d9506befd439fa3e6`，Debug SHA-256 `ea1b98788bf2ccfba8f7dba9519f88f093b461923f60bc9c06a04aa8ffaa2639`）。
- **物理真机覆盖安装与 Keystore 实机验证。** 在物理 Android 17 手机上保留数据覆盖安装上述 Release 预览包，核对设备端安装包摘要与本地产物一致，首次安装时间 `2026-11-21 13:33:05` 未变。在本人授权会话下核对「应用设置 → 隐私与数据」：原有已保存账密保留（「清除已保存的校园账号密码」可用），旧安装升级后「教务查询单独授权」默认关闭；点击开关弹出确认框，点「取消」保持关闭；点「确认授权」提示开启成功，退出重进仍回读为开启（验证真实 Android Keystore `TeachingConsent` 密文绑定写入与回读）；关闭开关立即提示撤销成功且保留已保存账密；随后重新开启供自然跨天观察。
- **校园网会话复用对照。** 校园 Wi-Fi 环境下依次连接考试安排（未授权时，67 个可选学期）、课程成绩（开启授权后，68 个可选学期）和体测成绩（开启授权后，9 个可选学期），三项均直接复用当前有效学校会话进入「已就绪」，均未弹出登录页、均未自动提交查询。
- **未验证边界与观测起点。** 观察期间手机现有教务会话处于有效态，未主动清除会话制造过期。真实学校会话自然隔夜失效后的教务单次自动提交（及可能触发的短信二次验证）和 24h / 72h / 7 天跨天样本，以 UTC+8 `2026-12-18 16:12`（教务查询单独授权开启、沿用现有会话，不冒充签发时间）为观测起点另行采样，见[会话采样方法](research/SESSION_LONGEVITY_TEST.md)。

### 2026-12-18 教务前台恢复 P2

- **前台主动连接接入。** [teaching_query_view.dart](../mobile/lib/ui/teaching/teaching_query_view.dart) 已接入考试安排、课程成绩、体测查询的本人前台主动直连连接，并新增非阻塞元数据读取 `CampusNativeLogin.teachingConsentForRecovery`。连接优先复用有效会话（有效时零授权查询、零取密）；仅在直连连接返回 `TeachingQueryStatus.login` 且页面处于前台活动路由、Android 平台且独立授权有效时自动打开 `CampusLoginPage` 尝试单次恢复；登录返回后仅重新连接准备可选学期，不自动提交查询，且不再触发二次恢复。取消、撤销授权、切换嵌入页签、退后台、路由遮挡、清除会话与官方页返回均不会触发自动恢复。
- **范围隔离与文案同步。** 固定页预建/恢复/切入、未授权或未保存账密、WebVPN 线路、查询期失效、课表导入和「更多 → 校园账号登录」均保持零自动恢复、零借用教务授权。已同步「隐私与数据」开关及确认弹窗与登录表单勾选说明，移除 P1 临时「尚未接入自动登录」占位文案。
- **本机检查。** `python scripts/check.py --changed --base HEAD --direct-catalog` 通过：文档检查（760 个本地路径、276 个标题链接）、工具测试 63 项、Java 5 组、Node 15 组、Flutter 静态分析无问题、默认 853 通过 / 16 跳过、直取 24 通过。新增 [teaching_recovery_test.dart](../mobile/test/teaching_recovery_test.dart)（6 组综合用例）并登记至 `scripts/check_plan.py`（`ui` 与 `auth-recovery`）。另通过 `python scripts/check.py --flow auth-recovery` 与最终 `python scripts/check.py --module docs` 检查。本阶段未修改 Android 原生 Java/Gradle 代码。
- **待验证。** 未构建或安装 P2 APK，未在模拟器/真机上验证 Android Keystore 与真实学校会话自然失效及跨天恢复；集成真机对照与跨天记录留到 P3。

### 2026-12-18 教务前台恢复 P1

- **独立授权。** 「隐私与数据 → 学校会话」新增教务查询单独授权，默认关闭，开启需确认，关闭保留账密。授权绑定本次保存的加密文件。旧安装不会自动获得授权，重存、换号、清除或退出后需重新确认。明文账密不进入授权设置页。授权状态异常或迟到时拒绝恢复。
- **业务边界。** 教务专用授权要求明确的考试安排、课程成绩或体测用途，限定对应的直连 CAS 入口。P1 未把任何实际查询接入自动提交。通用校园登录、课表、WebVPN、固定页预建仍不能触发教务取密。
- **本机检查。** `python scripts/check.py --changed --base HEAD --direct-catalog` 在提交前通过。工具测试 63 项，含 JDK 合成密文绑定、错误密钥、损坏记录与用途限制。Flutter 分析通过，默认 847 通过、16 跳过，直取 24 通过。另在格式化后复跑设置、登录与三项教务页面和会话，136 项通过（与前述检查有重叠），`python scripts/check.py --flow auth-recovery`（分析通过、默认 146 通过、直取 24 通过、Node 5 组通过）与 `python scripts/check.py --module docs` 通过。覆盖撤销时迟到响应、授权回执丢失、取消、退出重试及 320dp 大字和语义。Android 离线 `:app:compileDebugJavaWithJavac` 通过。
- **待验证。** 未安装 P1 包，未用真实凭据或服务验证。主机 JDK 测试不覆盖 Android Keystore 实机行为。真实前台恢复与跨天体验留到后续阶段。

### 2026-12-18 录播读取卡顿

0.66 真机曾在单门录播加载时持续高占用、页面无法响应。合成环境复现了脚本无返回、回调密集时轮询被推迟或重置的问题，尚不能据此认定真机主线程高占用的原因。

修复分支给页面脚本设置 6 秒时限，目录接口仍用独立时限。合成检查 `python scripts/check.py --module classroom --direct-catalog` 通过，含 5 组 Node、Flutter 静态分析、默认 170 通过及 8 跳过、直取 24 通过。覆盖脚本悬挂、密集通知、迟到返回、新文档恢复及认证中断。

- 修复提交 `1e184f2` 的 [CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/50236914261) 中 quality 通过、dual-preview 跳过。本地双包核验通过。以同签名 0.66 正常预览包覆盖安装，核对手机安装包摘要与本机产物一致，保留数据。预览包不含正式更新公钥。
- 真机移动网络，打开此前卡顿的同一门课，18 秒采样后看到目录更新完成，更新时间匹配本轮，返回后课表出现本地录播标记。主线程 CPU 首个样本约 52%，末段 5% 至 7%，页面可响应。
- 切回校园网后，在同一门课已有本地目录的情况下刷新一次。20 秒采样后显示导入完成，取得 1 个学校来源，未匹配 0 组、失败 0 组，主线程 CPU 末段 2% 至 4%。返回课程页核对更新时间后正常回到课表。两次均未播放、未批量导入。校园网下未覆盖无本地目录的首次加载，不能据此排除所有卡顿。
- 隔夜对照在覆盖安装前进行。原发布包中本机仍显示已保存账密，考试安排入口提示需要登录，官方教务页显示登录选项。更新录播后复查教务仍需登录。录播未要求人工登录，无法据此区分复用旧会话和前台自动恢复，也不能推断具体过期时间。

### 公开版本

| 维度 | 当前状态 |
|---|---|
| 最新公开发布 | Android 预发布 **小杏er `0.66 / code26`**（`v0.66@225bb13`）。[GitHub](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.66) · [CNB](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.66) · [精确提交 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49274933332) |
| 0.64 的主线起点 | `main@a44b0fc` 包含 Glisse 液态玻璃底栏和轻新课堂直播。[PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) · [PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32) |
| 0.63 的主线起点 | `main@6f0451b` 已合入首轮及第二轮性能优化，包含既有的自选底栏、代码结构整理及教务顶栏调整。[PR #28](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/28) · [PR #29](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/29) |
| 分支保护与签发 | GitHub `main` 已启用分支保护（`protected=true`，强制 `quality` 检查通过）；正式生产签名与后续发布待用户对应授权 |

## 0.66 发布验证

2026-12-14，直播优化经 [PR #38](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/38) 合入 `main@827c945`。合并后的文件树与审核分支一致，[主线全量宿主检查](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49272315200) 28 步通过。

- **构建与检查**。`python scripts/check.py --all` 通过，Python 62 项、Java 5 组、Node 15 组通过。Flutter 静态分析无问题，默认 830 通过、16 跳过，直取专项 24 通过。模拟器上 Media3 合成测试 14 项、R8 压缩后的 XLS 解析测试 1 项通过。发布提交 `225bb13` 的 [quality 和 dual-preview](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49274933332) 均通过。从同一干净提交顺序重建正常版和测试版，复核报告与归档逐字节一致。
- **发布与更新源**。GitHub 标签 `v0.66` 指向发布提交，四份附件与[发布记录](releases/0.66.md#验证范围)的大小和 SHA-256 一致。CNB 两个 APK 均经匿名分段下载（206 + 206）拼接核验，摘要与 GitHub 一致。随后分别切换[正常版清单](https://cnb.cool/xiaoxinger/releases/-/commit/be21a8c86a9dc52abb6a9a89a7fac7bf35beabbb)和[测试版清单](https://cnb.cool/xiaoxinger/releases/-/commit/4c7dc5471462e9fc44fa1f1d3ba6f328a0320950)至序号 3，匿名回读与本地签名文件逐字节一致。客户端验签及版本判断覆盖发现新版、已是最新、降级、重放和类型不匹配。
- **模拟器覆盖升级**。两个独立模拟器分别从 0.65 原包覆盖到同类型的 0.66。安装包摘要、首次安装时间、深色偏好和启动结果均符合预期。切换更新源后，两种构建手动检查均显示「当前已是最新版本」。
- **正常版应用内升级**。独立模拟器上的 0.65 从 CNB 发现并下载 0.66，完成大小、摘要和证书校验。首次确认后进入系统授权，返回应用后需再次确认才调起 Android 安装器。系统升级完成后核实版本码为 26，APK 摘要与公开正常版一致，首次安装时间不变，应用正常启动。已撤回测试时授予的安装权限。
- **下载暂停与恢复**。另一台隔离模拟器上的 0.65 正常版两次切到后台，再返回时分别显示「下载已暂停」并保留 11% 和 55% 的进度。两次手动继续后，67.8 MB 安装包通过大小、摘要和证书校验，停留在「确认安装」。

校方实播范围见下方各阶段记录。公开双包未另做完整课时、跨网络或物理真机验收。

## 直播状态同步第四阶段

2026-12-14，直播优化四阶段已全部审核通过。[第四阶段 `de5995d` 的分支检查](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49258516730)通过。第四阶段将直播的 400 毫秒定时查询改为[按状态变化通知](PLAYER.md#直播状态同步)。稳定时只保留一个等待，播放器操作独立返回。双路校时和缓冲移交仍在 Android 端执行，录播保留进度轮询。

**模拟器对照。** 在 Android 16 x86_64 的隔离 Debug 包中，使用本地合成 HLS 双路媒体，让播放列表每 2 秒滚动一次，窗口长 12 秒。通过真实 Flutter 控制器、方法通道和 Media3 播放组，分别运行第三阶段和第四阶段各一轮。进入播放后预热 400 毫秒，再统计各时段新增的状态请求、回包和控制器通知，不计初始等待和主动操作。下表每格按上述顺序列出三项次数。

| 观察时段 | 第三阶段 | 第四阶段 |
|---|---|---|
| 稳定播放 30 秒 | 75 / 75 / 75 | 0 / 0 / 0 |
| 暂停 5 秒 | 12 / 12 / 12 | 0 / 0 / 0 |

同一合成链路还验证了恢复播放、切至单路教师画面、回到实时及退出。模拟 Activity 退后台再返回时，原生播放组已释放，Flutter 保留后台停播提示。计数来自临时隔离测试入口，未加入正常包。结果仅反映状态通信和通知次数，未测 CPU、耗电或首帧改善。

- **宿主检查。** 变更预检选中全量检查。在比对 8 个代码、测试及脚本文件一致的隔离副本执行 `python scripts/check.py --all` 通过。Python 62 项、Java 5 组和 Node 15 组通过。Flutter 静态分析无问题，默认组 830 通过、16 跳过，直连组 24 通过。新增回归包括迟到回包、重复等待、异常状态、前后台时序及录播进度。
- **原生媒体。** 隔离模拟器 `scripts/check_native_media.py` 14 项全部通过。事件驱动用例等待首帧、主画面故障切换、缓冲移交和清单结束时，断言循环不调用快照来推进播放器。双路正常推进时无重复通知，暂停取消周期检查，释放时结束等待。隔离包已移除。
- **普通包。** 比对本轮四阶段涉及的 12 个生产源码文件后，重建正常包名 0.65（25）x86_64 Debug，SHA-256 为 `3a23a9c4e0b5634bfe4d7617d603fb590c9a7d5b1cd99f4e720ab646132eb1e4`。包名、版本、签名和合成媒体排除检查通过，与原包签名一致。执行环境的自动审批拒绝覆盖安装和启动，未验证该候选的正常入口。模拟器已安装原包摘要未变，音视频资源计数为零。
- **验收边界。** 第四阶段测试时该课时已结束，未用本阶段代码验证校方实播。第三阶段的实播短测仅适用于当时的候选。整节课、物理真机及人工听音仍待验收。

## 多路直播第三阶段

2026-12-14，第二阶段 `8c08a6e` 已审核通过。继续在 `codex/live-window-phase1` 实现[多路直播容错](PLAYER.md#多路直播容错)。仅在已经打开的画面之间恢复或切换，不自动打开第三路，不改变登录、验权、水印、来源限制或状态轮询间隔。

- **真实课堂短测。** Android 16 x86_64 模拟器保留本人课表及会话。第三阶段首个 Debug 候选包 SHA-256 为 `7bfaaa68e217d37c713e9783a22fd6e140461224f79351adad28747b1cb21075`，安装后核对一致。由今日进入进行中课程，确认 PPT 主画面和教师小窗。交换主辅后仍显示“正在直播”，两路视频、一路活动音频。关闭小窗并回到实时后保留教师主画面和单路音频。返回课程后音视频资源计数归零。
- **实测边界。** 首个候选包之后补充缓冲时钟移交、终止错误停止加载及过期菜单保护。准备本地模拟单路失败时本节课已结束，没有在学校直播上触发故障。自动切换、网络重试和拒绝权限的证据来自隔离合成测试。未完成真实断网、自然下播、人工听音、完整课时和物理真机验收。
- **回归排查。** 隔离测试曾在教师流重试恢复后出现两路已就绪但播放意图被清除，日志中短时间内连续请求音频焦点。仅过滤旧回调后仍能复现。改为短暂重试不切换音频归属，持续缓冲达到 2 秒且另一路可播放时才移交，先释放旧焦点，再由新时钟接管。合成测试分别检查迟到与当前焦点丢失回调。另修复录播媒体先失败时迟到播放命令重新置位的问题，并保留正常播完后重播。
- **最终隔离验证。** `scripts/check_native_media.py --device … --offline` 在同一模拟器使用独立包名，13 项 Media3 仪器测试全部通过。覆盖主流缺失时提升小窗、小窗提前结束、延迟加载后收回音频、按画面各重试一次、权限拒绝后两路进入空闲状态及录播回归。复用该次隔离 APK 再连续运行重试和延迟加载两项各 3 轮，6 次均通过，测试包已卸载。网络错误和拒绝通过 Media3 监听器注入，素材为本地合成 HLS。
- **宿主检查。** `--changed --base HEAD --dry-run` 因原生播放组、仪器测试和检查脚本选中全量检查。在核对 5 个变更代码、测试及脚本文件一致的隔离副本执行 `python scripts/check.py --all` 通过。Python 62 项、Java 5 组、Node 15 组通过，Flutter 分析无问题，默认组 822 通过、16 跳过，直连组 24 通过。Widget 回归覆盖单路画面、旧菜单和横屏抽屉。
- **普通包复核。** 隔离检查后重新构建 0.65（25）x86_64 Debug，核对正常包名并排除合成媒体。覆盖安装后 SHA-256 为 `fe2bd98bd3bf0bcf99ee1693c2e118e0cd19ccb22564df3dd62eec68cafff569`，启动进入今日页，此时无进行中课时。已保留数据恢复测试前的原版 Debug 包并核对摘要，课表可见，音视频资源计数为零。

## 直播查询第二阶段

2026-12-14，第一阶段 `ec719a0` 已审核通过。第二阶段沿用 `codex/live-window-phase1`，仅优化[前台查询与准备](CLASSROOM.md#直播接入契约)。保留首次切入才查询、登录由本人完成、点击观看重新验权、媒体来源校验和水印要求。

- **真实会话对照。** Android 16 x86_64 模拟器，同一活跃场次，两个临时 Debug 包仅在读取器记录创建、复用、关闭和耗时。基线为第一阶段，第二阶段采样在补充前台刷新、文档地址复核和准备返回时段检查之前。每版依次冷启动进入、返回课程重新查询各一次，四次都达到正在直播。每轮从查询至播放准备创建的 WebView 由 2 个降至 1 个。基线两轮列表读取为 1165、655 ms，准备为 1173、952 ms。第二阶段列表为 1019、633 ms，准备为 797、214 ms。准备耗时指读取器调用至返回，含学校请求，不含原生起播和首帧。基线等待文档关闭，新版异步关闭。样本小且网络与缓存状态不固定，不能据此推算稳定提速比例。
- **失效路径。** 计时包上切回录播、退后台均关闭空闲文档。空闲超过 60 秒后先看到释放，再点击观看新建文档，准备 1216 ms 后成功起播。退后台还发现旧按钮未随控制器取消而刷新，回前台点击无效。
- **修复后实播。** 最终 0.65（25）x86_64 Debug 包不含计时代码，7 个变更的生产文件与工作树逐字节一致，安装后核对 APK SHA-256 为 `153ebf61fc04daee9f7c9ba89d020a36a39ba90adfa1a0e6ddf9c13af7c491ca`。就绪后退后台，再回前台显示“查询直播”。手动查询后重新出现“进入直播”，点击达到“正在直播”，观察到双路视频、单路活动音频。退出后音视频资源计数归零。已恢复原 0.65 Debug 包并核对摘要，原课表和学校会话可用。
- **宿主检查。** 变更预检因 `tests/classroom-live-test.cjs` 选中全量检查。在隔离副本核对 11 个变更的源码及测试文件后执行 `python scripts/check.py --all` 通过。Python 62 项、Java 5 组、Node 15 组通过，Flutter 静态分析无问题，默认测试 818 通过、16 跳过，直连测试 24 通过。合成回归覆盖复用与失效、场次变化、失败分类、前台恢复不自动请求及手动重查。
- **验证边界。** 未在真实会话中制造拒绝授权、登录失效、异常课时或水印失败。物理真机、网络中断恢复、人工听音、完整课时与自然下播仍待验证。未改版本或发布。

## 直播移动窗口第一阶段

2026-12-14，`codex/live-window-phase1` 基于 `main@b1e543c`。使用 Android 16 x86_64 模拟器和本人已有学校会话，按「今日 → 正在上课 → 直播」只读验证一场活跃直播。测试保留课表和登录数据，未采集课程内容、媒体地址或截图。

- **复现。** 0.65 Debug 原包出现“直播连接已中断”时仍有一路活跃音频。基于 `4770998` 的临时诊断包采样 110 次，92 次原生仍在播放但窗口位置为负，均被原解析器拒收。对同一批数据只把负位置归零，拒收次数为 0。另有首次权限请求失败、随后成功的现象，原因未定。
- **候选包。** 在主线导出目录只替换本项 [classroom_player.dart](../mobile/lib/platform/classroom_player.dart)，核对源码逐字节一致。正常包名、0.65 / code25、Debug x86_64，APK SHA-256 为 `905b0e76505e947ed8b63e41753b7f87182790f9f5e46f3b78b873c73f71db8a`。媒体和水印配置读取通过。PPT、教师、学生依次作为主画面，均达到原生首帧和正在播放状态，系统计数为两路视频资源、一路活跃音频。暂停后活跃音频为 0，继续及回到实时均恢复正在直播。退后台后音视频资源归零，回前台提示已停止。
- **回包对照。** 另在相同修复上只加临时汇总计数，切换三路主画面，前 150 次状态轮询中 79 次位置为负且原生仍在播放，播放器错误 0 次，轮询失败 0 次。两轮是不同时间段的实播样本。诊断代码未入库。退出后资源归零，已保留数据恢复 [0.65 Debug 原包](releases/0.65.md#发布与校验)，核对设备包摘要一致，启动后仍可查到可进入的场次。
- **宿主回归。** 依照 `python scripts/check.py --changed --base origin/main --dry-run` 的选择在隔离副本串行运行，Flutter 分析无问题，默认组 553 通过、9 跳过，直取组 24 通过。格式化后复跑直播控制器和播放器两套测试，32 项通过。覆盖准备和轮询的负位置、有效控件、真实错误提示、会话及模式变化、后台迟到结果和录播负进度拒收。文档检查和 `git diff --check` 通过。
- **边界。** 仅覆盖一场模拟器前台实播短样本，未人工听音、目检水印内容、验证断网重连、自然下播、完整课时或物理真机。本项未调整认证、媒体来源、原生多路同步或轮询频率，未发布。

## 0.65 发布验证

冻结前 `python scripts/check.py --all` 通过。Python 62 项、Java 5 组、Node 15 组通过，Flutter 静态分析无问题，默认 805 通过、16 跳过，直取专项 24 通过。已核对固定 SDK 提交、Windows 长路径、同盘 pub 缓存和 CI 锁文件约束。

2026-12-13，GitHub 从已审核的 `codex/release/0.65@4770998` 公开预发布，发布时尚未合并 main。[精确提交 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49002304039) 的 quality 与 dual-preview 成功。本机从同一干净提交顺序构建正式双包，复核报告与归档逐字节一致。发布前后逐项检查 GitHub 四份附件的名称、大小与 SHA-256，标签与[发布记录](releases/0.65.md#发布与校验)一致。

- R8 压缩后 XLS 解析验证 1 项、原生媒体合成验证 8 项通过。两个独立 API 36 x86_64 模拟器分别从 0.64 原始双包同类型覆盖到 0.65，设备 APK 摘要、首次安装时间、深色偏好、启动和诊断入口差异符合预期。
- CNB 下载仓库标签 `v0.65` 指向镜像快照 `cff46191`。电脑端匿名回读两包，各分两段，均返回 206，合并后长度与 SHA-256 匹配。未对本版分别复测校园网和运营商网络。
- 附件验收通过后上线 [latest.json](https://cnb.cool/xiaoxinger/releases/-/git/raw/main/android/latest.json)（`d2110c1`）与 [debug.json](https://cnb.cool/xiaoxinger/releases/-/git/raw/main/android/debug.json)（`32be4f23`）。均由 [U5 正式密钥](#应用更新-u5)签发，序号 2，源码指向 GitHub 的 `4770998`。匿名回读与本地签名原文一致，客户端验签和版本码 24、25、26 的可更新、当前版本、拒绝降级判断均通过。
- 线上切换前，两个模拟器均拒绝降级至 0.64。上线后分别核对安装包摘要并从「项目信息」手动检查，两个通道均显示「当前已是最新版本」。未验证本版物理真机、真实学校服务或安装更高版本。
- 后续通过 [PR #36](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/36) 合入 `main@3130ac8`，文件树与 `5866b5d` 一致。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49065398603) 的 quality、dual-preview 通过。发布标签仍指向 `4770998`。

## CNB 发布与更新流程文档

2026-12-13，基于 `main@3130ac8` 核对[发布流程](APP_UPDATE.md#u5-正式镜像操作顺序)和[用户更新步骤](../README.md#应用内更新)。用 PowerShell 解析签发与镜像检查示例，使用 0.65 归档 APK、报告、说明和公开配置离线复算。以已发布正文比对替代私钥签名，Release 970 字节、Debug 967 字节均逐字节一致。文档检查使用 `python scripts/check.py --module docs`。本次未重新签发、上传、切换线上清单或运行设备测试。

## 应用更新 U5

2026-12-13，基于 U4 的 `2c64ca8`。已核定正式清单密钥 ID `xiaoxinger-prod-01`，P-256 SPKI 的 SHA-256 为 `81d716c80ee5052932baee41f4b57343b48030c64e75ff89f6f302a6899df921`。Windows 当前用户保护后重开公钥一致，两份正式清单在本机签名自验通过。未修改 APK 签名或默认构建配置。

- 签名工具（`206dbcb`）变更后，Python 55 项、Flutter 静态分析及更新模块 29 项通过。合成测试不访问正式密钥。
- [GitHub 原始预发布](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.64) 指向源码 `7559828b865678378c1ce09e8588f92293ecef45`。匿名 GitHub API 限流后使用 gh 读取[同一运行](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/47893896417)及任务，quality 和 dual-preview 成功。重跑双包检查，生成报告与原始报告逐字节一致，原包、报告及 SHA256SUMS 与 GitHub 附件摘要一致。
- [CNB 预发布](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.64) 标签指向镜像仓库 `7415084b`，未移动 GitHub 标签。先回读两个附件，再依次提交 [latest.json](https://cnb.cool/xiaoxinger/releases/-/git/raw/main/android/latest.json)（`38fddf00`）及 [debug.json](https://cnb.cool/xiaoxinger/releases/-/git/raw/main/android/debug.json)（`cff46191`），均为 production、序号 1、0.64 / code24、minSdk 26。

| 通道 | 字节 | APK SHA-256 | 校园网 | 运营商 |
|---|---:|---|---:|---:|
| release | 70,463,740 | `67699e99c128c95fc3dd060eeddc20a2df92b707450aec30c9728cfbea6f3369` | 14.49 秒 | 14.78 秒 |
| debug | 184,790,976 | `141981b4d03c163dbef99ca6382c63d0bf9529705bbf92518a74b4c82aecdf01` | 35.81 秒 | 37.28 秒 |

- 用户确认网络类别并手动切换。两条电脑直连网络均匿名回读双包，各两段 206，摘要一致。两份清单与签名原件逐字节一致，均通过 Android 验签类的宿主 JVM 核验。另用 Dart 实际解析器读取两份线上清单，模拟 code23、24、25 分别得到可更新、当前版本、降级。耗时为各一次回读样本。
- 按 `--changed --base 2c64ca8` 执行宿主回归。Python 60 项、Java 5 组、Node 15 组、Flutter 静态分析通过，Flutter 默认 805 通过、16 跳过，直取专项 24 通过。未在物理手机上执行线上升级，0.64 本身没有应用内更新功能。

## 应用更新 U4

安装与复验逻辑见 `7e8303e`。已接入项目信息与更新抽屉，包含来源授权说明、拒绝与取消后的操作、浏览器入口，以及安装过程中防止重复操作和清理的保护。

- 以 `e4a2694` 为基线预览影响范围。Flutter 静态分析通过。关闭抽屉的测试改用有限帧等待路由移除，避免等待底层持续旋转的进度动画。按选测清单使用 `--concurrency=2`，默认 76 个文件共 805 通过、16 跳过，直取专项 24 通过。
- 精简窄屏授权和取消文案后，Flutter 静态分析及更新界面、设置回归 54 项通过。为九种安装状态生成 320dp 浅色 1.5 倍和深色 2 倍高对比、减少动画的合成预览，抽查确认安装、授权前后及取消状态，底部操作均可见。模拟器实测在此次文案调整前完成，未做物理手机 TalkBack 验收。

2026-12-13，`zhihaorao8-web/research-cn-in-app` 基于 `e4a2694` 的开发工作树。在全新 Android 36.1 x86_64 模拟器上，分别用隔离包名 Debug 和正常包名 R8 Release 验证[系统安装](APP_UPDATE.md#u4-系统安装)。仅在测试入口用临时构建参数模拟 0.63 / code23，目标为开发中的 0.64 / code24。仓库版本和公开附件均未改动。

| 样本 | 测试入口 SHA-256 | 目标与安装后 base.apk SHA-256 |
|---|---|---|
| 隔离 Debug | `74c8056ea955474b59eca0f43c952ddfebab0e9f173d696f0cbc8b2e5c586200` | `1ac983dba3ece0aaeac0906c56b775453bba2903af72f2051e7334a133dd2215` |
| 正常包名 Release | `a1872796b811bc44a1cb3f3f0983bb9a25eea2c75f7a297e228a9e6e1b444cb5` | `138b157fd85cdc9a7e9a8aaae443a6b71374e7f2a8856cdbef49be2ee055a50a` |

- 两组均使用本地临时 P-256 签名清单和预置目标文件，走缓存恢复、校验及真实系统安装器。隔离入口单独适配测试包名，正常包名入口使用应用身份校验。首次非紧凑 JSON 样本被拒绝，改为协议规定的编码后通过。软件渲染时模拟器进程意外退出，改用宿主显卡后完成验收。
- 两组均从项目信息确认安装，进入系统设置后不授权返回，核对拒绝提示。再授权返回后仍须手动确认。系统取消后确认文件保留并可继续安装，点系统更新后版本码变为 24，设备 APK 摘要与目标一致，冷启动成功。隔离包的更新记录仍在，正常包名下升级前选定的深色设置保留。随后两包的来源授权均已撤回并关闭模拟器。
- 离线宿主检查通过，含 Python 54 项、Java 5 组与 Node 15 组。安装控制器用例覆盖授权往返、重复操作、前后台切换、清单与文件复验失败及缓存清理。
- 以上为本地测试构建。未使用正式清单密钥，未开启默认构建的在线更新，未发布。未验证线上清单到安装的完整流程、真实用户数据、物理手机或不同厂商系统。

## 应用更新 U3

下载与校验实现见 `9b384d5`。已集成更新抽屉、进度与失败重试、设置摘要和校验完成提示。

- 对照 `c5853a8` 预览并执行影响检查。文档、工具、Python 54 项、Java 5 组、Node 15 组与 Flutter 静态分析通过。Windows 默认并发两轮在录播库大文件测试临时文件重命名时遇到拒绝访问（错误码 5），原因未确定。保留原用例，按同一清单用 `flutter test --no-pub --concurrency=2` 复验，默认 75 个文件共 795 通过、16 跳过，目录直取专项 24 通过。
- 窄屏标题及高对比配色调整后，更新界面、设置与录播库合计 70 项通过。目检 320dp 浅色 1.5 倍及深色 2 倍高对比、减少动画的合成预览，下载、校验、网络中断和就绪四态均可读，底部操作可见。未在物理手机或 TalkBack 下验证。

2026-12-12，`zhihaorao8-web/research-cn-in-app` 基于 U2 `c5853a8`。按[下载协议](APP_UPDATE.md#u3-前台下载)实现应用私有缓存、前台传输、暂停恢复、取消清理与 Android 安装包校验。

- `flutter test --no-pub test/update_download_test.dart test/app_update_controller_test.dart` 共 17 项通过。其中下载专项 8 项覆盖 206 续传、200 从头写入、断流、非法范围与跳转、压缩和超长数据、校验失败、缓存不可写、重启恢复、并发与迟到结果。
- 隔离 Android 36.1 x86_64 模拟器按[测试步骤](TESTING.md)实测两次。使用临时 P-256 清单、公开 0.64 正常版的原核验报告和本机网络，匿名读取 CNB 测试仓库附件。测试入口为 0.64 / code24 Debug，确认正常版不符合其升级条件，仅调用下载与校验模块。第二轮测试入口 APK SHA-256 为 `4d91aa0e91167a6c40485465d99bdf3b7f1786a913ebfb77fd48fad7580f37aa`。
- 首轮验证主动暂停后继续、校验与清理。第二轮进一步断言第二次响应起点与暂停后非零文件长度一致，完成 70,463,740 字节，SHA-256 `67699e99c128c95fc3dd060eeddc20a2df92b707450aec30c9728cfbea6f3369`。原生核验包名、版本、最低 SDK、构建类型、签名证书通过。等长改写一个字节后拒绝，取消清理通过。两次用例分别约 1 分 56 秒和 4 分 30 秒，含校验等操作，不能据此推断其他网络质量。
- 已关闭专用模拟器。没有安装下载的附件，未请求安装权限，未写线上清单、使用正式密钥或发布。尚未验证长期信任配置、正式仓库端到端升级、物理手机、校园网或多运营商。

## 应用更新 U2

- 检测与存储分项 `37d6cc1`。界面接入今日与更多的设置按钮、应用设置摘要和项目信息。Antigravity 完成界面及合成测试，Codex 复核。首轮静态检查发现首帧回调与异步上下文问题，界面测试发现顶栏语义、示例入口定位与生命周期序列问题，修复后 8 组通过。覆盖冷启与避让、退后台、过期抽屉、跳过恢复、手动重试、无公钥、浏览器失败及 320dp 浅色 1.5 倍和深色 2 倍高对比度减少动画。未在实体手机目检或验证 TalkBack。
- 集成工作树按 `python scripts/check.py --changed --base dd1975a --dry-run` 选中全部宿主模块，执行同范围通过。Python 54 项、Java 5 套、Node 15 套、Flutter analyze 无问题，默认 Flutter 782 通过 / 16 跳过，直取专项另跑 24 通过。本地报告 `build/checks/report-71dcf95bc0424f86b639df0ec9c85bed.json`。

2026-12-12，`zhihaorao8-web/research-cn-in-app` 基于 U1 `dd1975a`。检测逻辑 9 组及 U1 清单回归 6 组通过，含断网节流、手动检查、跳过恢复、解绑校园状态的独立文件、重启重验、重放、迟到结果、响应上限与拒绝清单重定向。

- 新建隔离 Android 36.1 x86_64 模拟器，运行[通道合成测试](TESTING.md)。Debug 0.64 / code24 测试入口 APK SHA-256 `a0af5852bdf6e2eed15707c4ddf7335e69cc0278d6c10ab3c1fffd04d1a643c7`。核对安装身份、临时公钥与签名成功，篡改签名、非法公钥、越界链接拒绝通过。已关闭专用模拟器。此次只验证通道，不代表真机、启动浏览器或生产网络验收。
- 未配置长期公钥、签发在线清单、上传附件或改版本。未访问学校服务，未增加安装权限。

## 应用更新 U1

2026-12-12，`zhihaorao8-web/research-cn-in-app` 基于 `0b53669`。[协议与使用说明](APP_UPDATE.md)。

- U0 电脑端匿名访问 CNB 测试仓库，通过两段 206 回读 70,463,740 字节，SHA-256 与 0.64 正常版相同且逐字节一致。U1 开发前另核对公开附件 302 跳转的域名和路径形状。U0 未签名清单不受信任，以上不代表运营商、校园网或客户端更新验收。
- 新增 `update` 模块。临时 P-256 密钥签名与 JDK 加载 Android 验签类的正反例通过，Dart 6 组覆盖校验后解析、非法输入、版本/SDK、序号回放、环境/双包和重定向。另用已公开的 0.64 release APK 与本地原报告只读运行生成器签名前核对，aapt2 / apksigner、源码版本、报告、摘要匹配，minSdk 26、code 24。未调用真实私钥。
- `python scripts/check.py --changed --base HEAD --dry-run` 在提交前选中全部宿主模块。按此范围运行通过，Python 54 项、Java 5 套、Node 15 套，Flutter analyze 无问题，默认 765 通过 / 16 跳过，直取专项另跑 24 通过。本机报告 `build/checks/report-31a95e9958d04539aff2052cf8f95dae.json`。Android 默认 Gradle 缓存缺少发行包，切换至项目现有缓存后 `:app:compileDebugJavaWithJavac --offline` 通过，日志 `build/checks/u1-android-compile.log`。
- Android 通道仅编译，未执行模拟器、真机或安装验收。公钥表为空，实际输入默认拒绝。未启用更新联网、密钥注册、持久化、下载、安装或正式分发。Antigravity 的只读交互评审留待 U2，无界面实现。

## 架构优化合并准备

2026-12-12，目标 `main@23f200a`，工作分支 `codex/architecture-optimization`。复核时远端与本地均为 `6704de2`，领先 17 个提交、落后 0 个。模拟合并树与该提交相同，`git diff --check` 通过。以下结果对应合并准备记录写入前的提交。最终提交与目标基线、合并状态、预览和 CI 以 PR 核对为准。

- **宿主回归**。对照 `origin/main` 预览选测，覆盖全部 8 个模块。运行 `python scripts/check.py --all`，文档、50 项工具测试、图标与样本、Java、Node、静态分析通过。Flutter 默认组 759 项通过、16 项跳过，目录直取专项另有 24 项通过。在 `mobile/` 运行 `flutter analyze --no-pub integration_test/` 无问题。
- **设备与构建**。沿用 [AO-7 隔离模拟器证据](#ao-7-原生通道与构建资源)。本次复核 `5edb9fc` 的正常包名预览双包，文件长度、来源和 SHA-256 与本地核验记录相符。该提交至 `6704de2` 仅涉及文档、检查脚本与测试，应用源码和版本未变。未重跑设备测试，未在设备模拟退出部分失败，未新增真机、学校会话或实播验收。
- **回退与停止点**。合入前保留工作分支，可在 PR 上暂停集成。若后续合入后需要整体撤回，以合入前主线为对照，按实际合入方式另提回退 PR，复核会话清理、播放、导入和 Android 通道。保留主线后续提交及已发布标签，不重写历史。

## 项目文档治理

2026-12-12，基线 `codex/architecture-optimization@f090ab7`。对照 [0.64 发布说明](releases/0.64.md)、发布附件元数据与课堂入口，区分直连直播已交付和[活跃场次、物理真机待验](DEVELOPMENT_PLAN.md#轻新课堂直播)。对照隐私页补齐退出部分失败与重试说明。按实际脚本和开关默认值核对双包参数、隔离测试与 CI 选测范围。历史发布、原始需求和既有验收证据保留原貌。

- [文档检查](../scripts/check.py)增加同页、跨文件标题链接校验。[合成用例](../tests/test_check.py)覆盖中文编码、重复标题、父目录引用、失效锚点、代码围栏和外链跳过。首次运行因沙箱拒绝访问临时目录失败，随后在沙箱外重跑 `python scripts/check.py --module docs --module tooling`，文档、50 项工具测试、图标与示例检查通过。
- `--changed --base f090ab7 --dry-run` 在仅修改 Markdown 时选中 `docs`，加入共享检查脚本和测试后选择全部宿主检查。[`6704de2` 分支 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48971877292) 通过。未构建 APK，未操作设备、学校会话或逐一核验外部链接。

## 项目架构设计规范

2026-12-12，以 `codex/architecture-optimization@5edb9fc` 为源码基线。将现有分层、状态归属、异步提交与清理条件、认证和跨语言边界整理到[项目架构设计规范](ARCHITECTURE_STANDARDS.md)，并接入开发流程。保留[架构索引](ARCHITECTURE.md)作为实现和测试入口。仅更新文档，未改变业务、认证策略或阶段审核状态。

对照 Dart 依赖图、控制器和原生通道核对职责。`--changed --base 5edb9fc --dry-run` 仅选中文档，`python scripts/check.py --module docs` 和 `git diff --check` 通过。另核对本次新增或修改行的 68 处本地链接（含 9 个标题锚点）及规范中 4 张表的列数。本地未重跑应用或设备测试。推送后 [`f090ab7` 分支 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48970126607) 按整条分支的变更执行并通过。

## AO-7 原生通道与构建资源

2026-12-12，基线 `codex/architecture-optimization@111b7c4`。回退时按分项逆序撤销，保留根目录共享源码、现有通道名和版本。

- **资源契约**。[清单](../scripts/flutter_sources.py) 供准备脚本和选测共用。核对源文件、pubspec、Dart 配置、播放器加载路径和宿主测试映射。合成缺项及错配用例通过，实际 prepare 后 15 份 Flutter 脚本、1 份 Android 脚本、7 个共享 Java 核心与维护源逐字节一致。
- **资源分项检查**。对照 `111b7c4` 和 `origin/main` 预览选测。`--module tooling --module adapter --module player` 通过 48 项工具测试、Java、Node、静态分析和 252 项 Flutter 测试，1 项跳过。
- **通道拆分**。基线 `49b2151` [CI 通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48966979848)。[MainActivity](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/MainActivity.java) 保留引擎装配、权限回调及生命周期，分别委托应用信息、凭据、登录动作和学校通道。保持单线程队列、前台与凭据代次、域名检查和原有错误码。退出时先让旧凭据请求失效，清空播放后排队清除凭据，再清理网页会话。
- **Android 16 空白模拟器**。[方法通道集成测试](../mobile/integration_test/school_adapter_test.dart) 开启 `ISOLATED_LOGOUT_TEST`，4 项通过。验证应用信息、WebView 初始化、拒绝未知链接和客户端、无效图片、未知方法、Keystore 合成凭据的读取限制、重复退出、离线表单和合成 DOM 批次解析校验。
- **隔离媒体**。无窗口模拟器在第一项中途退出，ADB 丢失设备。改用同一专用模拟器的标准进程和主机图形加速，`check_native_media.py --offline` 重新完整通过 8/8，已核对新 JUnit 报告和源码指纹。
- **隔离 R8 XLS**。初次编译受 Debug 集成测试遗留的插件注册影响。`--no-pub` 未刷新注册表。按[构建规范](FLUTTER.md) 运行 `flutter build apk --release --config-only` 后核对测试插件已移除，未修改依赖锁。独立包的 `minifyReleaseWithR8` 与压缩后 XLS 仪器测试 1/1 通过，核对新报告中的合成教师、周次、地点与分段断言。已核对测试包回收并关闭专用模拟器。
- **最终宿主检查**。对照原生分项和阶段基线以及 `origin/main` 预览选测，`python scripts/check.py --all` 通过 48 项工具测试、Java、Node、资源及文档检查与静态分析。默认 Flutter 组 759 项通过、16 项跳过，目录直取另有 24 项通过。
- **验证边界**。通道、媒体和 R8 测试对应提交前的本地改动。未在设备上模拟凭据或 WebView 清理失败，未实测旧版 Android 相册授权、真实扫码、真机听音或学校服务。合成批次和工作簿不代表真实整学期准确性。

## AO-6E 跨页与主壳

2026-12-12，基线 `codex/architecture-optimization@00dcc80`。[主壳](../mobile/lib/ui/shell/app_shell.dart) 和搜索路由通过[同一打开动作](../mobile/lib/ui/shell/course_routes.dart)进入课程。课程信息抽屉与 [AppSectionSwitch](../mobile/lib/ui/common/app_section_switch.dart) 移至公共层，保留原键、语义和材质降级。依赖检查移除课表与课堂相互引用、图书馆引用课堂分段控件这三条例外。

- **改动前复现**。拖动中把考试换成图书馆，底栏松手后会误选新入口，减少动效时页面松手后会多切一页。固定项现在由主壳初始化读取并监听变更，构建时不再重排。重排会作废旧拖动，底栏也识别数量不变的入口替换。
- **导航回归**。[冷启动及拖动测试](../mobile/test/navigation_motion_test.dart) 4 项通过。延迟加载设置后仍停在更多并复用翻页控制器。底栏拖动、普通翻页和减少动效翻页中换项均未误读图书馆，主动点选后各读取一次。
- **跨页回归**。`schedule_search`、`classroom_live_entry`、`course_interaction`、`week_grid`、`navigation_motion` 和 `classroom_ui_polish` 合计 88 项通过、2 项跳过。核对同名课程的对象与日期、返回后搜索词、来源卡片的 Hero 标识和减少动效时跳过 Hero。
- **影响检查**。`python scripts/check.py --module ui` 通过 367 项、跳过 7 项。对照 `00dcc80` 和 `origin/main` 预览后，`--changed --base 00dcc80` 通过工具测试 45 项、静态分析和其余宿主检查。默认 71 个 Flutter 文件共 759 项通过、16 项跳过，目录直取单独运行 24 项通过。各组有重叠。
- **验收边界**。仅做宿主合成验证。`liquid_glass_controls_test.dart` 随共用控件迁移并通过静态分析，未在模拟器或真机运行。未连接学校服务、构建 APK 或验证设备材质效果。

## AO-6D 课表导入与学期起点

2026-12-12，基线 `codex/architecture-optimization@2b59351`。[导入协调器](../mobile/lib/application/schedule_import_coordinator.dart) 管理导航轮询、取消、等待官方 XLS、主动选择的 DOM 备用读取、学期起点及校验后保存。页面保留 WebView、登录回跳、表格和学期对话框，登录后仍须再次点击。保留原有 120 次轮询上限及时间配置。

- **改动前复现**。模拟 WebView 在暂停、清除学校会话、等待超时及再次遇到认证后送达迟到下载，4 项断言均失败，每项调用了一次模拟下载通道。改动后这 4 条路径均未下载。用户在可见学校网页重新操作后，仍可手动导出。
- **合成回归**。覆盖先于脚本结果到达的下载、重复回调、文档替换、轮询上限、取消后重新开始、未知学期与多表选择，以及校验、保存失败保留旧数据。已在 `schedule-import` 与 `schedule` 注册 [导入专项](../mobile/test/schedule_import_test.dart)。
- **具名检查**。`python scripts/check.py --flow schedule-import` 的 Java、Node、静态分析和 43 项 Flutter 测试通过。`python scripts/check.py --module schedule` 的合成示例检查、Java、静态分析和 77 项 Flutter 测试通过。两组有重叠。
- **影响检查**。对照 `2b59351` 和 `origin/main` 预览范围，因更新测试清单而选中全部宿主检查。`python scripts/check.py --changed --base 2b59351` 通过，含工具测试 44 项、静态分析、默认 71 个文件的 755 项通过及 16 项跳过（7 项目录直取、6 项着色器支持、3 项可选截图），另开目录直取 24 项通过。默认组包含登录返回后两种导入方式都需再次点击的页面回归。
- **验收边界**。仅使用宿主合成数据、模拟 WebView 和模拟通道。未构建 APK，未在模拟器、真机或真实学校会话中验证页面可读性、DOM 提取、官方 XLS 或整学期逐项准确性。

## AO-6C 图书馆确认与写后查单

2026-12-12，基线 `codex/architecture-optimization@a85769a`。[查询控制器](../mobile/lib/application/library_seat_queries.dart) 将预约与取消确认绑定到当前查询和学校会话，接受一次确认即使旧确认失效。页面保留选座、确认抽屉和导航。普通目录、座位查询与写后查单分别恢复。结果不明时只读查单，仍保留不确定提示。认证中断后，预约查请求所在周第一页，取消查原日期范围和原页，不自动重发写请求。

- **改动前复现**。图书馆专项 63 通过、6 失败。确认期间退出、超过预约开始时间、同 ID 座位名称改变及取消日期范围不符时，模拟写入接口各被调用一次。预约返回结果不明或抛出超时异常时均未查单。修复后同组 69 项通过。
- **扩展回归**。补测余位复核期间改变选择、会话、时间或规则，以及同编号不同座位或时段、读请求失效、查单再次中断、取消后翻页与复用旧确认。单跑 `library_seat_queries_test.dart` 77 项通过。`python scripts/check.py --module adapter` 通过，Flutter 静态分析无问题，152 项测试通过，含图书馆专项。
- **影响检查**。分别对照 `a85769a` 与 `origin/main` 预览范围。`python scripts/check.py --changed --base a85769a` 文档检查、静态分析通过，21 个测试文件共 335 项通过、1 项 Impeller 测试跳过。与模块检查有重叠。
- **验收边界**。仅使用宿主合成数据与模拟学校接口。未构建 APK，未进行模拟器、真机、真实学校登录、预约或取消验收。

## AO-6B 校园登录单次恢复

2026-12-12，基线 `codex/architecture-optimization@b89268d`。[单次恢复判断](../mobile/lib/application/campus_login_recovery.dart) 仅在前台录播或图书馆座位明确请求恢复、官方直连密码表单就绪时允许尝试一次。提交前复核读取请求、目标、凭据代次、文档及前台状态。登录页继续持有表单和短期输入，短信及扫码由用户完成。登录入口和平台校验保持不变。

- **回归对照**。先补入凭据读取排队超时、密码错误后重载的页面断言，确认回到手动表单后不会再次读取或自动提交。改动前登录契约、原生登录、表单三组共 50 项通过。提取后增加两项直接调用生产判断的测试，覆盖目标限制、中断时机、过期请求及同目标同代次的不同请求，三组共 52 项通过。
- **具名检查**。`python scripts/check.py --flow auth-recovery` 的 Node 检查和 Flutter 静态分析通过，默认 129 项、目录直取 24 项通过。单跑 `campus_login_forms_test.dart` 13 项通过。各组有重叠。
- **影响检查**。对照 `b89268d` 和 `origin/main` 预览选测范围。`python scripts/check.py --changed --base b89268d` 的文档和静态分析通过。Windows 默认并发下，两次在录播冷读和批量角标用例中遇到临时文件重命名被拒绝（错误码 5），切换临时目录仍能复现，原因未确定。单跑两组 29 项通过。按同一选测清单用 `flutter test --concurrency=2` 复验，默认 35 个文件共 492 通过、8 跳过（7 项直取和 1 项 Impeller），直取专项 24 通过。
- **验收边界**。仅使用宿主合成数据、模拟 WebView 和原生通道。未构建 APK，未进行模拟器、真机或真实学校认证验收。

## AO-6A 课堂点播与来源分页

2026-12-12，基线 `codex/architecture-optimization@c64897b`。[课程控制器](../mobile/lib/application/classroom_course_controller.dart) 接管点播请求、认证次数和准备器生命周期。[导入协调器](../mobile/lib/application/classroom_import_coordinator.dart) 选择下一来源或分页，并在整组完整后提交。保留批量队列、独占 WebView 缓存、原生权限检查、续播键、路由和布局。

- **改动前复现**。四套定向测试加入新断言后 47 通过、5 失败。收集器能接受错误来源，重试时新增的来源排在已完成来源之前会导致重复读取。准备成功、失败和中途离页三种场景均观察到重复发送原生 `cancel`。改动后同组 52 项通过。
- **扩展回归**。验证多来源分页完整后只保存一次、同一录播再次点选使旧请求失效、登录回跳再次过期不重复登录、旧会话无法恢复播放。直取请求未返回时移除页面，验证独占句柄仅释放一次，迟到回包触发取消且无写入或重新缓存。
- **具名检查**。`python scripts/check.py --module classroom --direct-catalog` 默认 146 通过、8 跳过，另开目录直取 24 通过。`python scripts/check.py --flow playback-resume` 50 通过、1 跳过。默认跳过的项目包括 7 个需开启直取的用例和可选的时间线、播放器转场截图。
- **影响检查**。分别对照 `c64897b` 和 `origin/main` 预览选测范围。执行 `python scripts/check.py --changed --base c64897b`，文档、Flutter 静态分析通过。默认 33 个文件，453 通过、8 跳过（7 项直取和 1 项 Impeller），直取专项 24 通过。与具名检查有重叠。
- **验收边界**。仅使用合成来源、模拟 WebView 和原生通道。未构建 APK，未进行模拟器、真机、真实学校认证、实际媒体解码或完整课时验收。

## AO-5 教务查询结果绑定

2026-12-12，基线 `codex/architecture-optimization@e44e805`。考试、成绩、体测共用[应用层查询控制器](../mobile/lib/application/teaching_query_controller.dart)。结果列表和来源提示改为读取同一份快照。保留原有手动查询、登录及官方页回退、考试部分成功、成绩按视口构建和语义索引。未改变校方脚本、认证用途或网络白名单。

- **合成复现**。连续两次查询全部学期，再让合成会话发出第一次请求的结果，原页面显示了旧记录。新增成绩回归在改动前失败，改动后通过。另验证缺失学期不能代替全部学期、旧错误不能覆盖新成绩、旧考试来源不能撤下当前部分失败提示，以及取消连接立即废弃请求标识。
- **定向检查**。考试、成绩、体测的会话与页面六套加 `navigation_motion`，改动前 76 通过、1 跳过。迁移时六项 WebVPN 场景发现预设线路被忽略，恢复独立页的初始线路后重跑，77 通过、1 跳过。跳过项为依赖 Impeller 的底栏滤镜测试。Flutter 静态分析通过。
- **隔离模拟器**。在本阶段提交前的工作树构建 Debug 测试包，使用 Android 16 专用模拟器，开启飞行模式并确认无默认网络。`integration_test/pinned_dock_teaching_test.dart` 两项通过，覆盖 320dp 浅色 1.5 倍与深色 2 倍文字、固定和替换三个教务入口、切入零自动连接、手动连接与查询、离开后释放会话及移除。测试包已卸载，临时模拟器已回收。
- **影响检查**。变更包含集成测试，按 `e44e805` 和 `origin/main` 两个基线预览均选中全部宿主模块。执行 `python scripts/check.py --changed --base e44e805`，文档、Java、Node、工具测试 44 项及静态分析通过，Flutter 默认 717 通过、15 跳过，目录直取专项 23 通过。
- **验收边界**。未使用真实学校会话，未在真机或校方页面验证。合成通知能复现页面绑定问题，不能推断真实服务发生重复响应的频率。

## AO-4 会话代次与清理协调

2026-12-12，基线 `codex/architecture-optimization@e24b00b`。改动前复跑 AO-2 的校园登录、目录、进度和设置四个套件，106 项通过。[退出协调器](../mobile/lib/application/school_session_controller.dart) 接管退出操作，课表适配器仅处理下载、校验和 DOM 解析。保留原生通道、凭据队列、页面文档与单次操作的失效条件，未改动存储格式、登录用途或重试交互。

- **回归**。录播角标、观看进度、设置三个套件共 71 项通过。替换目录和进度仓库后，课程页仍读取正确来源的续播位置。退出立即清空角标，监听者重入和原生回执等待期间的重复调用共用同一次清理。模拟进度同步失败与网页清理失败并存，确认目录成功、其他两项失败且可再次退出。仅清凭据不改变学校会话代次，仅清课表不改变会话及凭据代次。
- **具名检查**。`auth-recovery` 默认 122 项、直取 23 项通过，`schedule-import` 28 项通过，`storage` 70 项通过。各套件有重叠。
- **影响检查**。`python scripts/check.py --changed --base e24b00b` 的文档与 Flutter 分析通过。默认 51 个文件覆盖教务、图书馆、录播、设置等，598 项通过、8 项跳过，另跑目录直取 23 项通过。对照 `origin/main` 的选测预览包含全部宿主模块。
- **验收边界**。仅用合成数据、临时目录和模拟通道。未执行设备、真实学校会话或 Keystore、Cookie、WebStorage 实际清理验收。

## AO-3 测试助手与依赖检查

2026-12-12，3A 基线 `codex/architecture-optimization@9d0cc04`。从 `schedule_test.dart` 分别移出 `sample` 和 `MemoryRepository`，更新全部 32 个引用方。逐文件与基线比对，71 个测试入口的测试正文和两个助手实现未变。测试入口之间的直接引用从 74 条降至 42 条，涉及的引用方从 46 个降至 30 个。

| 单文件变更输入 | 拆分前默认文件数 | 拆分后默认文件数 | 目录直取专项文件数 |
|---|---:|---:|---:|
| `ui/schedule/week_grid.dart` | 37 | 21 | 2 → 0 |
| `application/schedule_controller.dart` | 37 | 22 | 2 → 0 |
| `domain/schedule.dart` | 51 | 51 | 2 → 2 |

前两份新清单均为原清单的子集，领域模型清单逐项相同。默认 70 个测试文件、直取 2 个文件的注册清单均未改变。以上是选测范围，未测量耗时或覆盖率变化。

- **3A 检查**。`python scripts/check.py --changed --base 9d0cc04` 因修改了独立预览入口而回退全部宿主检查。工具测试 37 项通过，Flutter 分析无问题，默认 715 通过、15 跳过，直取 23 通过。单独加载 `preview_capture_test.dart` 成功，未启用截图开关，预览用例按配置跳过。
- **3B 依赖检查**。以 [3A 已通过 CI 的提交](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48932851314) `16635e7` 为基线，记录 42 条测试入口引用及 30 条跨 UI 目录引用（不含指向公共组件的引用）。逐一以 219 个 Dart 文件为单项变更输入，3B 与 3A 的反向选测清单完全一致。图中移除了 3 条 `part of` 产生的伪反向边，分片改动仍能选中所属库的测试。
- **3B 验证**。`--module tooling` 44 项通过，含 7 项新增合成检查。覆盖注释及字符串、条件导入与导出、分片归属、导入环、领域层反向依赖、测试入口互引和跨 UI 目录引用。`--changed --base 16635e7` 触发全部宿主检查，Java、Node、Flutter 分析通过，默认 715 通过、15 跳过，直取 23 通过。未改动应用源码，未进行设备或学校服务验收。

## AO-2 退出学校会话

2026-12-12，2A 基线 `codex/architecture-optimization@6b417b1`。沿用会话失效、录播仓库代次和凭据串行队列。等待目录、进度和原生结果后再报告失败，禁止从单项错误推断其他数据是否保留。Android 网页清理在发起和回调中发生异常时返回 `WEBVIEW_CLEAR`，不传递原始异常。凭据清理先入队再通知状态监听者。

- **合成回归**。修复前监听者在清理后仍读到旧的「已保存」状态，调整队列顺序后通过。`campus_login_native_test.dart` 覆盖凭据、网页初始化、网页清理、未知错误及再次退出，核对过期凭据保存被拒绝。`classroom_library_test.dart` 和 `classroom_playback_progress_test.dart` 使用临时目录检查原生失败后目录不被写回、本地路径不可用后能重试、旧进度不能恢复、离线课表保留。
- **2A 检查**。`python scripts/check.py --module storage` 70 项通过，`--flow auth-recovery` 默认 122 项、目录直取 23 项通过，Flutter 分析无问题。Android `:app:compileDebugJavaWithJavac --offline` 编译通过。`ab31628` 的 [quality 检查通过](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/48931108299)。
- **2B 隐私页**。退出操作等待凭据复查，失败时提示部分数据可能已清除，并在原入口保留原因和重试提示。`settings_test.dart` 37 项通过。退出场景连续模拟网页、凭据、未知回执、保存状态不可查、本地清理失败和重试成功，检查忙碌时三个入口均停用、取消不执行、离线课表保留、独立清课表不触发退出。
- **2B 影响检查**。`python scripts/check.py --changed --base ab31628` 的文档与静态分析通过，20 个 Flutter 测试文件共 311 通过、1 跳过、0 失败，包含设置套件。跳过项为需 Impeller 的底栏滤镜合成场景。
- **设备待验**。合成通道和临时文件无法确认设备上的 Cookie、WebStorage 和 Keystore 实际结果。未使用真实学校会话、凭据或课表制造故障。

## AO-1 录播会话释放

2026-12-12，基线 `codex/architecture-optimization@e7f8b65`。课程页沿用原有 `finally` 清理和播放器交接。准备器在解析快照前取得有效 ID，重复释放共用一次清理，超时后仍处理迟到回包。Android 的 `dispose` 仅关闭匹配 ID 的播放组，`cancel` 则作用于当前准备。旧操作在等待释放返回后也要重新核对通道归属。未改原生协议、认证、续播或界面。

- **合成回归**。修复前 `classroom_preparation_test.dart` 7 通过、5 失败。有效 ID 配空画面列表时只发送了 `cancel`，另复现重复释放、超时后漏释放、旧请求与失活请求仍交回状态。修复后 12 项通过。补充旧组释放等待期间新请求开始、旧组返回 `EXPIRED` 的场景后，准备器 13 项与 `classroom_live_entry_test.dart` 12 项全通过。
- **宿主检查**。`python scripts/check.py --module player` 的 Java 媒体传输、Node 播放元数据、Flutter 分析通过。Flutter 99 通过、1 跳过（可选 `CAPTURE_PLAYBACK` 截图）、0 失败，包含上述准备器测试。
- **Android 隔离合成媒体**。`scripts/check_native_media.py --offline` 在无界面模拟器进程崩溃后改用标准进程、主机图形加速重新完整执行。Android 16 模拟器 8/8 通过，已核对新 JUnit 报告、源码指纹及隔离包回收。覆盖解码器回收、播放组清空与重开、单路音频及焦点恢复等。`Stream.close()` 调用播放器和纹理释放已通过源码复核，未单独测量纹理释放次数或资源残留。异常回包由 Flutter 合成测试覆盖，未进行真机、学校服务或人工听音验收。

## 2026-12-12 架构审查

基线为 `main@23f200ac0e14cf4b6d6937ab43b318f7b39c6d3a`。已建立 [架构优化任务单](ARCHITECTURE_PLAN.md)，授权与进度见[开发看板](DEVELOPMENT_PLAN.md#架构优化协作看板)。下列证据记录修复前的行为。

- **AO-1 合成复现。** Dart 3.13.7 隔离运行主线的播放准备器和快照解析，替换通道和诊断依赖。未交接时，正常合成快照产生 `begin → prepare → dispose → cancel`。保留有效会话 ID、仅清空可用画面列表，得到 `begin → prepare → FormatException → cancel`。原生 [ClassroomPlayback](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/ClassroomPlayback.java) 将取消准备和按 ID 关闭播放组分开处理。只证实此路径漏发释放指令，未实测资源残留或发生频率。
- **AO-2 合成复现。** 隔离运行 [clearSession](../mobile/lib/platform/school_adapter.dart) 与[隐私页错误处理](../mobile/lib/ui/settings/privacy_data_page.dart)，模拟本地清理成功、原生清理抛错。会话代次从 0 变为 1，缓存、目录和进度清理均已调用，仍提示“操作未完成，原有数据保留，请重试”。没有清理真实数据。
- **AO-3 静态基线。** 142 个生产 Dart 文件，9 个领域文件未引入 Flutter。排除同库 `part of` 声明后未发现文件导入环。71 个测试入口含 1 个可选预览，46 个入口直接引用其他测试入口，共 74 条引用。32 个入口引用 `schedule_test.dart`。按[现有选测算法](../scripts/check_plan.py)模拟提取两个助手后，单改 `week_grid.dart` 关联默认测试文件 37 → 21，`schedule_controller.dart` 37 → 22，`domain/schedule.dart` 51 → 51。未实测耗时或覆盖率。

本次为静态审查及临时合成实验，尚未将故障用例纳入仓库测试，未执行应用全量回归、Android 构建、设备或真实学校验收。

## 0.64 发布验证

- GitHub 预发布 `v0.64` 指向 `7559828b865678378c1ce09e8588f92293ecef45`，其父提交为 `a44b0fc8ae54261be4fa6a34ab8d7cf19698844b`。Android 为 `0.64 / code24`，Flutter 为 `0.64.0+24`。[0.64 发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.64)
- 版本同步后运行本地 `python scripts/check.py --all`，28 个宿主步骤全部退出 0。Flutter 默认组 705 通过、15 条件跳过、0 失败，目录直取组 23 通过、0 失败。`flutter analyze --no-pub` 与 `flutter analyze --no-pub integration_test/` 均为 0 问题，484 个 Markdown 本地文件链接目标通过。报告为 `build/checks/report-24ab89cac7574fdeab756bbd68a7776d.json`。
- 精确源码的 `quality` 和 `dual-preview` 均通过，`verify_apks.py ci` 复核成功。按兼容开发签名顺序构建的两个 APK 通过完整发布核验，包名、版本、构建号、模式、签名及内嵌源码标识均已核对。[精确提交 CI 47893896417](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/47893896417)
- GitHub 回读 `v0.64` 为公开预发布，四份附件名称、字节数和 SHA-256 均与本地验签结果一致。[发布说明](releases/0.64.md#发布与校验)

| 附件 | 大小（字节） | SHA-256 |
|---|---:|---|
| `campus-schedule-0.64-android-release.apk` | 70463740 | `67699e99c128c95fc3dd060eeddc20a2df92b707450aec30c9728cfbea6f3369` |
| `campus-schedule-0.64-android-debug.apk` | 184790976 | `141981b4d03c163dbef99ca6382c63d0bf9529705bbf92518a74b4c82aecdf01` |
| `SHA256SUMS.txt` | 214 | `d5c64234714ac761e9541b9fbc0fb2bfca556b64ff1931e47fc6f2e00402f1d0` |
| `build-metadata.json` | 1720 | `5de296e782210c1c4cfdb27bce093b1e8389cb7f36605b3a1ae56985a8098b4e` |

## 2026-12-08 轻新课堂直播合入 main 全量验证

- 合并候选 `a7a9c922f0da25a07bbd2bedcbb752732dc14428` 同步了直播分支 `zhihaorao8-web/research-qingxin-live-integration@0efba89` 与 `origin/main@14673cb`。Glisse 底栏已按授权通过 [PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) 合入 `main@14673cb`。
- 在干净候选上执行 `python scripts/check.py --all --flutter C:/studentsAPP/build/toolchain/flutter/bin/flutter.bat`，28 个宿主步骤，全部退出 0。Flutter 默认组 705 通过 / 15 跳过 / 0 失败（70 套），目录直取组 23 通过 / 0 跳过 / 0 失败（2 套）；Java 编译及 5 套、Node 15 套、Python 37 项、50 个离线 SVG 图标、1 个显式合成 JSON 示例和 473 个 Markdown 本地文件链接目标全部通过。`flutter analyze --no-pub` 与另行执行的 `flutter analyze --no-pub integration_test/` 均为 0 问题。全量报告为 `build/checks/report-78dc68166c5b4020841c52b5654fef62.json`，验证后工作树干净。
- Android 版本保持 `0.63 / code23`，Flutter 版本为 `0.63.0+23`。真实校方活跃直播的 `queryVideoInfo`、`getWaterMarkStatus(type=1)`、首帧与听音、三路切换、断线恢复、自然下播及物理 Android 真机整版验收，待有真实直播课时验证。阶段 4A/4B 的模拟器与预览包证据见下文。

## 2026-12-08 底栏液态玻璃重构全量验证与 PR 准备

- 工作分支 `codex/glisse-liquid-glass-dock` 的 LG-1（`e0d9f0c`）、LG-2（`8fc9b6d`）、LG-3（`84f51ac` / `479ddbb`）和 LG-4（`b6b5273`）均已获用户审核通过。远端 `zhihaorao8-web/research-qingxin-live-integration` 维持 `0efba89`。
- 在 `b6b5273` 使用 Flutter `3.47.9` 执行 `python scripts/check.py --all`，27 个宿主步骤全部通过，0 失败。`flutter analyze --no-pub` 和另行执行的 `flutter analyze --no-pub integration_test/` 均为 0 问题。默认 Flutter 套件 656 通过 / 15 跳过 / 0 失败，启用目录直取专项 23 通过 / 0 跳过 / 0 失败。Java 编译及 5 套测试、Node 14 套测试、Python 37 项工具测试、图标校验和合成样本标记检查全部通过，Markdown 444 个本地文件链接目标通过、0 错误。本地报告为 `build/checks/report-1e60e0a9b7c9483dbf89f51a6c65d4bc.json`，验证后工作树干净。
- 版本保持 `0.63 / code23`。[PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) 的精确 HEAD 通过远端 `quality` 检查，已按授权合入 `main@14673cb`。真实学校认证会话手工验证及后续版本发布均待用户对应授权。

## 2026-12-08 底栏液态玻璃重构 LG-4

- 工作分支为 `codex/glisse-liquid-glass-dock`。LG-3（`84f51ac` / `479ddbb`）已获用户审核通过，`zhihaorao8-web/research-qingxin-live-integration` 保持在 `0efba89`。
- 在 `mobile/lib/design/app_tokens.dart` 与 `mobile/lib/ui/shell/glass_navigation.dart` 完成四项 P2 调整。
  1. 抬升玻璃模式由 `_DockGlassTabTarget` 接管页签目标，消除 `MiuixPressable` 原有的 `0.10` 按压蒙层，保留点击光标、键盘焦点框和 `Enter`、`Space`、`NumpadEnter` 激活。不透明、普通模糊与减少动画模式继续使用 `MiuixPressable(feedbackType: MiuixPressFeedbackType.none)`。
  2. 浅色静止选中胶囊由黑色 `0.09` 调为 `0.115`，深色保持白色 `0.16`。
  3. 浅色抬升透镜的外边框与贴合微阴影由 `.08` 和 `.06` 分别降至 `.045`。浅色外投影维持 `.16`，深色外边框与外投影保持 `.22` 和 `.34`。
  4. 用 `ValueNotifier<int?>` `_previewIndex` 在指针目标跨席时刷新图标与文字配色，并将预览页签的字重设为 `w600`。页签行位于 `_lensMotion` 的静态子树，120 Hz 弹簧推进不会逐帧重建。`Semantics.selected` 跟随已提交选项。横向拖动中竖向移出会取消拖动、收回透镜、清除预览高亮，选择回调为零。
- 使用项目锁定的 Flutter `3.47.9`（framework `c197ca5199`、engine `89c39edfdf`）和 Dart `3.13.7`。`mobile/test/liquid_glass_test.dart` 与 `mobile/test/navigation_motion_test.dart` 补齐令牌、输入、材质回退和拖动预览断言。4 个源码与测试文件的 `dart format --output=none --set-exit-if-changed` 通过（`0 changed`），定向及全包 `flutter analyze --no-pub` 均为零问题。
  - 默认宿主渲染器覆盖 `liquid_glass`、`navigation_motion`、`course_interaction`、`quiet_design`、`atmosphere`、`ui`、`artistic_title`、`settings` 共 8 套，**142 通过 / 6 按着色器能力跳过 / 0 失败**，包含本轮单独复跑通过的两项定向用例。Windows Impeller 运行 `--enable-impeller test/liquid_glass_test.dart test/navigation_motion_test.dart`，**47 通过 / 0 跳过 / 0 失败**。
  - `Pixel_8_API_36`（`emulator-5554`，无头运行，1080×2400，Android 16 / API 36）运行 `flutter test --no-pub integration_test/liquid_glass_controls_test.dart -d emulator-5554`，取图复跑增加 `--no-uninstall`。两次均为 **2 通过 / 0 跳过 / 0 失败**，浅／深色各 1.0x 和 2.0x 四组控件均达到 `lift=1.000`。`LG3_LABEL_INK` 浅色两次均为 `407/408`，深色首次 `419/421`、取图复跑 `420/421`。本轮未操作物理真机 `8560efd2`。
  - 独立目检覆盖全部 12 张合成截屏（8 张 640×880 控件图及 4 张 780×1688 满屏背景图，保存在仓库外本地 scratch 目录），**95/100 通过，0 P0 / 0 P1**，确认 P2-1 至 P2-4 均达到预期。3 项轻微观察均不阻塞验收。其中 `ClassroomSectionSwitch` 在 320 dp、2.0x 字号下预设「我的…」省略，320 dp、2.0x 字号下窄栏抬升透镜右缘微贴邻格，浅色静止胶囊在深色卡片滤镜底色上的对比度偏弱。取图后通过 `adb -s emulator-5554 emu kill` 关闭模拟器。
- 已同步 [DESIGN.md](../DESIGN.md)。`python scripts/check.py --module docs` 检查 **444** 个本地文件链接目标，零错误。`git diff --check` 通过。
- 本轮范围限于静态光学令牌与交互目标层。`liquid_glass.frag` 与离屏 `BackdropFilter` 采样结构沿用 LG-3 实现，真机 `25102RKBEC` 的 120 Hz Vulkan 性能与坐标采用 LG-3 验证基线。真实学校认证会话手测、`python scripts/check.py --all` 全量检查、PR 及版本发布待 LG-4 用户审核通过后按对应授权推进。

## 2026-12-07 底栏液态玻璃重构 LG-3

- 工作分支为 `codex/glisse-liquid-glass-dock`。LG-2（`8fc9b6d`）已获用户审核通过，`zhihaorao8-web/research-qingxin-live-integration` 保持在 `0efba89`。
- 在 `Pixel_8_API_36`（`emulator-5554`，x86_64，Android 16 / API 36，1080×2400、420 dpi、60 Hz，Flutter 3.47.9 Impeller OpenGLES）实测定位并修复以下问题。
  - 坐标探针证实 `BackdropFilter` 传入的 `FlutterFragCoord().xy` 是渲染目标像素坐标，`u_size` 是整画布输入纹理尺寸，模糊路径可包含扩边。着色器 `mobile/shaders/liquid_glass.frag` 新增 `u_originPx`（槽位 19–20）与 `u_dpr`（槽位 21）。`mobile/lib/ui/common/liquid_glass_surface.dart` 改用 `BackdropFilter.filterConfig` 在绘制期解析并缓存滤镜，通过 `LiquidGlassCaptureScope` 对齐离屏坐标，通过 `ScrollPosition` 标记重绘。对应单测与 4 套 Android 集成测试已更新。
  - 依据 v1/v2 截屏目检，改用 `_OuterRRectShadowPainter` 和 `PathFillType.evenOdd` 将投影裁剪到抬升透镜外，消除内部自阴影污染。深色静止胶囊使用白色 0.16，深色活跃页签图标与文字以 28% 权重向白色混合。`dockLiftedUnderThreshold` 下调至 0.35。大字号高度增量改为 `(scale(13) - 13) * 1.25` 并限制在 0–28 dp，2.0x 较上一公式增加约 3.25 dp。
  - v3 合成截屏目检评分 92/100（满屏静止与拖动 95/100，0 P0 / 0 P1）。截屏保存在仓库外本地 scratch 目录。抬升态「课表」标签高对比度边缘保留浅色 408/408、深色 421/421，深色由 v2 的 285/421 提升至 100%。四组控件场景均测得满抬升 `lift=1.000`。另记录 1 项可选 P2 优化，即静止长按首席时 `MiuixPressable` 默认 0.10 按压遮罩。
- Stage 2B 在着色器、公共底座及全部 4 套集成测试更新后，`impellerc.exe` 四目标（SkSL / GLES / GLES3 / Vulkan）均退出 0。Android Impeller 在 `Pixel_8_API_36` 串行通过 `liquid_glass_test.dart`（1/1）、`liquid_glass_controls_test.dart`（2/2）、`liquid_glass_focus_test.dart`（1/1）、`liquid_glass_library_test.dart`（1/1）。
- Stage 2C 最后更新外裁剪投影、暗色亮度、阈值和控件测试持帧后，`dart format --output=none --set-exit-if-changed` 通过，`flutter analyze --no-pub` 零问题。默认渲染器 8 套（92 通过 / 6 按着色器能力跳过 / 0 失败）、Windows Impeller 2 套（46 通过 / 0 跳过 / 0 失败）和 `Pixel_8_API_36` 的 `liquid_glass_controls_test.dart`（2/2）复跑通过。着色器、`liquid_glass_surface.dart` 与其余三套 Android 集成测试源码均沿用 Stage 2B 验证版本。
- Stage 2C 控件拖动窗口的 Debug `FrameTiming` 观测中，`dark=false` 记录 48 帧，UI p50/p95 为 2.31/3.42 ms，Raster p50/p95 为 7.48/16.78 ms。`dark=true` 记录 48 帧，UI p50/p95 为 2.28/3.12 ms，Raster p50/p95 为 9.02/17.52 ms。数据来自 x86_64 60 Hz Debug 模拟器，**不代表物理真机 120 Hz 性能**。
- 已同步更新 `DESIGN.md`。仓库根目录运行 `python scripts/check.py --module docs` 检查 442 个本地文件链接目标，零错误。`git diff --check` 通过。
- 在授权物理真机 `25102RKBEC`（`8560efd2`，Android 17 / API 37、HyperOS `OS4.0.8.0.XPMCNXM`、`1200×2608` @ `120.00001 Hz`）完成 **Impeller Vulkan** 合成对照。包级 `dumpsys gpu` 显示 `vulkanEngineNames: android framework, Impeller` 和 `createdVulkanSwapchain = 1`。
  - 基线 A（`main@07a3f73aaf266853ab1b6678b236f4ff2efb1ef3`）包名为 `cn.bucm.campus_schedule.gradebase`，仅 ARM64 Release，大小 `20,844,785 B`，SHA-256 为 `8c0cbe030a7ca088a16688aa7da5799b2223e806a7a00e3d26a18668c3907133`。
  - 候选 B（`codex/glisse-liquid-glass-dock@84f51ac01da10d5f7b1082571ab8da06d5789181`）包名为 `cn.bucm.campus_schedule.gradecurrent`，仅 ARM64 Release，大小 `20,849,265 B`，SHA-256 为 `402630f889bd20ffc9b699525bc6b7c8e055807f498a1e1ce9f82f8add23ac7b`。
  - HyperOS 以 `INSTALL_FAILED_USER_RESTRICTED` 拒绝 ADB 安装后，由用户从 `Download/lg3-phys/` 手动安装两包，随后复核装后 SHA-256。正式包 `cn.bucm.campus_schedule` 全程保留。
- 使用 400 张合成成绩卡片，按 **A1 → B1 → B2 → A2** 顺序配对，轮间冷却 15 s，电池温度为 `29.8–30.6 °C`。应用启动、滚动和浅深色拖动的 16 次 Flutter 读数均为 `120.00 Hz`，20 次 SurfaceFlinger 读数均为 `120.00001 Hz`。每轮从应用启动前实时采集 `flutter:I` 日志，计时窗口内无并行 `screencap`。桌面空闲时的 60 Hz 切回 120 Hz 后才开始冷启动采样。逐轮原始记录和图像文件清单见本地 `C:\studentsAPP\build\lg3-phys\results\lg3-phys-P2-report.md`。表中帧占比差值单位为百分点（pp）。

  **浅色滚动**

  | 指标 | A1 | B1 | B2 | A2 | A 均值 | B 均值 | B − A |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
  | UI p50（ms） | 0.466 | 0.457 | 0.429 | 0.461 | 0.4635 | 0.443 | -0.0205 |
  | UI p95（ms） | 1.847 | 1.661 | 1.466 | 1.676 | 1.7615 | 1.5635 | -0.1980 |
  | UI p99（ms） | 2.315 | 2.358 | 2.138 | 2.072 | 2.1935 | 2.248 | +0.0545 |
  | Raster p50（ms） | 2.581 | 2.442 | 2.428 | 2.515 | 2.548 | 2.435 | -0.113 |
  | Raster p95（ms） | 4.289 | 3.062 | 2.912 | 3.286 | 3.7875 | 2.987 | -0.8005 |
  | Raster p99（ms） | 9.755 | 6.988 | 6.231 | 7.154 | 8.4545 | 6.6095 | -1.8450 |
  | 超 8.333 ms 帧占比 | 1.114% | 0.831% | 0.831% | 0.831% | 0.973% | 0.831% | -0.142 pp |
  | 有效帧率（fps） | 119.09 | 119.79 | 119.77 | 119.79 | 119.44 | 119.78 | +0.34 |
  | 帧数 | 359 | 361 | 361 | 361 | 360 | 361 | +1 |

  **浅色拖动（`tab 0 → tab 2`，1,200 ms）**

  | 指标 | A1 | B1 | B2 | A2 | A 均值 | B 均值 | B − A |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
  | UI p50（ms） | 0.445 | 0.958 | 0.922 | 0.558 | 0.5015 | 0.940 | +0.4385 |
  | UI p95（ms） | 0.949 | 4.263 | 4.653 | 0.978 | 0.9635 | 4.458 | +3.4945 |
  | UI p99（ms） | 1.286 | 7.771 | 8.311 | 1.076 | 1.181 | 8.041 | +6.860 |
  | Raster p50（ms） | 2.597 | 2.657 | 2.628 | 2.587 | 2.592 | 2.6425 | +0.0505 |
  | Raster p95（ms） | 8.348 | 3.634 | 6.009 | 7.625 | 7.9865 | 4.8215 | -3.1650 |
  | Raster p99（ms） | 15.039 | 10.980 | 10.785 | 9.944 | 12.4915 | 10.8825 | -1.6090 |
  | 超 8.333 ms 帧占比 | 5.051% | 3.318% | 3.865% | 5.000% | 5.025% | 3.591% | -1.434 pp |
  | 有效帧率（fps） | 53.75 | 114.17 | 111.99 | 54.57 | 54.16 | 113.08 | +58.92 |
  | 帧数 | 99 | 211 | 207 | 100 | 99.5 | 209 | +109.5 |

  **深色拖动（`tab 0 → tab 2`，1,200 ms）**

  | 指标 | A1 | B1 | B2 | A2 | A 均值 | B 均值 | B − A |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
  | UI p50（ms） | 0.556 | 1.004 | 0.934 | 0.575 | 0.5655 | 0.969 | +0.4035 |
  | UI p95（ms） | 0.786 | 3.485 | 3.336 | 0.939 | 0.8625 | 3.4105 | +2.5480 |
  | UI p99（ms） | 0.948 | 7.533 | 4.147 | 0.983 | 0.9655 | 5.840 | +4.8745 |
  | Raster p50（ms） | 2.563 | 2.625 | 2.598 | 2.570 | 2.5665 | 2.6115 | +0.0450 |
  | Raster p95（ms） | 7.548 | 5.275 | 3.230 | 7.080 | 7.314 | 4.2525 | -3.0615 |
  | Raster p99（ms） | 10.189 | 10.863 | 10.375 | 10.237 | 10.213 | 10.619 | +0.406 |
  | 超 8.333 ms 帧占比 | 2.970% | 3.791% | 2.347% | 3.960% | 3.465% | 3.069% | -0.396 pp |
  | 有效帧率（fps） | 54.37 | 114.15 | 115.24 | 54.37 | 54.37 | 114.69 | +60.32 |
  | 帧数 | 101 | 211 | 213 | 101 | 101 | 212 | +111 |

- 同一滑动手势下，A 保持在 tab 0，拖动窗口产生 99–101 帧，帧间隔 p95 约 33.30 ms。B 通过弹簧逐帧更新 `liftedLens` 并切到 tab 2，产生 207–213 帧，帧间隔 p95 约 8.33 ms，有效帧率为 113.08–114.69 fps。有效帧率反映各自的绘制负载，两版面板均为 120 Hz。B 的浅色滚动 Raster p95 降低 21.1%，浅色和深色拖动分别降低 39.6% 和 41.9%。拖动 UI p95 增加约 2.55–3.49 ms，两种主题的 B 均值仍低于 8.33 ms。
- 10 张 `1200×2608` 真机 Vulkan PNG 均在仓库外保存并完成目检，评分 **94/100，通过（0 P0 / 0 P1 / 3 项轻微 P2 润色建议）**。在 `dpr=3.0` 下，采样与控件坐标 1:1 对齐，未见倒置、偏移或黑块裁切，候选截图消除了基线的文字渗漏。静止、抬升（tab 0）和中段悬停（tab 1）的文字与图标清晰。抬升与悬停透镜显示 `1.06x` 放大、边缘折射及外投影，未见内部自阴影。三项轻微 P2 建议为浅色静止胶囊右界偏柔、浅色抬升折射内环略有浅灰描边感，以及拖动悬停时目标页签尚未提前变蓝。
- 已卸载 `gradebase` 与 `gradecurrent` 并删除 `/sdcard/Download/lg3-phys`，`ls` 确认目录不存在，`pm list packages campus_schedule` 仅余 `cn.bucm.campus_schedule`。正式包路径 `/data/app/~~IQAgBwHp2K8IJwGuDXAAfQ==/cn.bucm.campus_schedule-5bYbjKRIiSNAQwFkf1oITg==/base.apk` 和 SHA-256 `997d4de0775b87eac362261fe6fd21bc0173a86363138980a3d9519000298ce4` 一致。固定显示设置复核一致，自动亮度由 `20` 随环境变化至 `18`，清理后面板仍为 `120.00001 Hz`。
- 模拟器与物理真机 `25102RKBEC`（120 Hz Impeller Vulkan）合成对照及视觉验收均已完成，当前等待用户审核。真实学校认证会话手工验证、可选 P2 润色（长按按压遮罩、浅色静止界线及抬升内环微调）、`--all` 全量检查、PR 与版本发布均待后续阶段及用户对应授权。

## 2026-12-07 底栏液态玻璃重构 LG-2

- 工作分支为 `codex/glisse-liquid-glass-dock`。LG-1（`e0d9f0c`）已获用户审核通过，`zhihaorao8-web/research-qingxin-live-integration` 保持在 `0efba89`。
- `mobile/lib/design/app_tokens.dart` 集中定义光学与弹簧参数，`mobile/lib/ui/shell/glass_navigation.dart` 接入双状态底栏。`mobile/test/course_interaction_test.dart` 和 `mobile/test/quiet_design_test.dart` 覆盖共享材质与降级，`mobile/test/navigation_motion_test.dart` 覆盖按压、三席与四席拖动、取消与单次提交、无障碍、遮蔽暂停及 Impeller 合成。
- 静止底栏用单个 `BackdropFilter` 绘制单 Pass `LiquidGlassSurface`，采用 `dockBlur = 11.0`、`alongTopBottom` 边缘高光及 0.5 逻辑像素描边。静止选区 `dock-lens` 为无 `BackdropFilter` 的胶囊。按压或拖动时，`liftedLens` 作为兄弟层绘制在标签行上方，模糊为 0，完全抬起时为 1.04 倍放大、折射 12、色散 0.16，并使用双带边缘高光、随指针位置变化的径向高光及零嵌套 `BackdropFilter`。
- `_DockSpring` 用单个持续运行的 Ticker 按闭式弹簧解推进位移与抬升。面向 60 Hz 或 120 Hz 连续拖动，重设目标时保留计时与速度，避开 `AnimationController.animateWith` 反复重启 Ticker 的问题。`_onPointerMove` 与 `_withinTrackHeight` 取消垂直移出，`BackdropSuspensionScope` 在遮蔽期间暂停滤镜，减少动画时 `TickerMode` 静音标签反馈，材质按 `AppVisualPolicy` 降级。
- 固定 SDK 对 5 个 Dart 文件的格式检查通过，`flutter analyze --no-pub` 零问题。默认渲染器 8 套共 92 项通过、5 项按着色器滤镜能力跳过、0 项失败。Windows Impeller 2 套共 45 项通过、0 项跳过、0 项失败。仓库根目录的 `python scripts/check.py --module docs` 检查 441 个本地文件链接目标，零错误。`git diff --check` 通过。
- LG-2 待用户审核。LG-3 的 `Pixel_8_API_36` 模拟器及经授权的 Android 真机视觉与 120 Hz 性能验收、`integration_test/liquid_glass*_test.dart`、`DESIGN.md` 同步，以及 `--all`、PR 和发布均待后续阶段及用户授权。

## 2026-12-07 底栏液态玻璃重构 LG-1

- 从 `origin/main@07a3f73aaf266853ab1b6678b236f4ff2efb1ef3` 创建 `codex/glisse-liquid-glass-dock`，保留 `v0.63` 发布基线。`zhihaorao8-web/research-qingxin-live-integration` 保持在 `0efba89`。
- 更新 `mobile/shaders/liquid_glass.frag` 的圆弧边缘折射、色散、色彩和高光，在 `mobile/lib/ui/common/liquid_glass_surface.dart` 绑定光学参数，在 `mobile/lib/design/app_tokens.dart` 添加底栏和抬升透镜令牌。`mobile/test/liquid_glass_test.dart` 覆盖参数、回退及 Impeller 滤镜缓存。[0kzh/glisse MIT 归属](THIRD_PARTY.md)
- Shader 的 19 个浮点槽位（0–18）依次为 `u_size`、`u_logicalSize`、`u_radius`、`u_depth`、`u_refraction`、`u_dispersion`、`u_saturation`、`u_gain`、`u_tint`、`u_rimLight`、`u_zoom`，采样器 `u_input` 使用索引 0。`LiquidGlassRimStyle` 支持 `diagonal`、`alongTopBottom`、`liftedLens`。`rimLighting` 用乘法和平方根规避移动 GPU 上零底数的 `pow` 路径，`_ShaderFilterKey` 覆盖所有光学 uniform。
- 固定 SDK 的 `impellerc` 编译 SkSL、GLES、GLES3 和 Vulkan 四个目标通过，三个 Dart 文件的 `dart format --output=none --set-exit-if-changed` 检查通过，`flutter analyze --no-pub` 零问题。默认渲染器下，`liquid_glass_test.dart`、`navigation_motion_test.dart`、`atmosphere_test.dart` 和 `ui_test.dart` 共 70 项通过、4 项按着色器滤镜能力跳过。Windows 用 `--enable-impeller test/liquid_glass_test.dart` 验证，19 项通过、0 项跳过。仓库根目录的 `python scripts/check.py --module docs` 和 `git diff --check` 通过。
- LG-1 待用户审核。LG-2 负责 `GlassNavigation` 底栏接入，LG-3 负责 Android 模拟器和经授权的真机视觉及 120 Hz 性能验收。`--all` 全量检查、创建 PR 和发布等待各自授权。

## 2026-12-07 轻新课堂直播阶段 4 模拟器与预览包验收

- **基线与变更范围**：基于干净提交 `419fd1aac2b0cfe9738559b4d458f13d44ca86be`（Android `0.63 / code23`，Flutter `0.63.0+23`）。`python scripts/check.py --changed --dry-run` 退出 0，选中 41 个变更路径对应的全部 8 个宿主模块（阶段 0–3B 已覆盖课堂、播放器、认证恢复、工具链及文档；与课堂无关的 4 组 Java 及 36 套默认 Flutter 套件本次未全量复跑）。
- **8 项隔离原生媒体运行验证**：在 `Pixel_8_API_36`（`emulator-5554`，宿主 GPU、关闭 Vulkan）运行 `python scripts/check_native_media.py --device emulator-5554 --offline` 通过（退出 0，摘要 `build/native-media-summary.json`，`122.76 s`，隔离包 `cn.bucm.campus_schedule.mediatest` 已清理），8/8 全部通过（含 `decodedVideoTracksFollowMainAndSmallRoles`、`liveStartsNearDefaultPositionAndEndsWhenPlaylistCloses` 及 6 项录播/焦点/异常回归）。
- **正常包名双预览包构建与核验**：隔离测试后通过 `pwsh -NoProfile -File scripts/build_flutter_previews.ps1 -ExpectedSourceSha 419fd1aac2b0cfe9738559b4d458f13d44ca86be -Kind preview` 顺序构建并经 `verify_apks.py` 退出 0 核验（输出于忽略目录 `build/flutter-previews/419fd1aa-bbd0bd0b798e45d48cd3a1f7f88900e5/`，统一开发签名 SHA-256 `4584a62b3daab61954f0842f65c4d7974f9cf9bb84155b150741b7d538faf40c`）：
  - `campus-schedule-0.63-android-debug.apk`：`184,744,332` 字节，SHA-256 `09442b8635892d2d6cdc936e5cd18a6929c5afecc28081a4234a715ce4e2a883`
  - `campus-schedule-0.63-android-release.apk`：`70,410,108` 字节，SHA-256 `d9d62182f39b22d102f4d25ce691b51dd4e4644e292b763de76970a29f2fb652`
- **模拟器安装与本人授权非直播真会话验证**：上述正常包名 Debug 预览包安装至 `emulator-5554`，设备端 base APK 摘要核对一致，冷启 `2848 ms` 进入前台。本人完成真实校园登录后，因当时无进行中的直播课，执行了只读非直播核验：从「今日」进入真实课程默认选中「录播」，切入「直播」及点击「重新查询」均稳定落至「今日暂无匹配直播」（零读取失败、零异常重登；短暂「正在查询今日直播」未采样捕捉）；「打开官方课程中心」以「轻新课堂 · HTTPS 直连」正常加载课程中心且隐藏录播访问方式与继续导入，「返回课程」后回到待查询并可再次「查询直播」；浅/深色下操作按钮均位于卡片与屏幕内无重叠且已恢复浅色；全程 0 崩溃、0 Flutter 异常、0 布局溢出。
- **仍待验证边界**：因当时无活跃直播课，真实校方 `queryVideoInfo`、`getWaterMarkStatus(type=1)` 参数返回、直播首帧与单路听音、三路画面切换、断线恢复、自然下播，以及物理真机整版验收仍待有真实直播场次时补测。

## 2026-12-07 轻新课堂直播阶段 3B 入口集成

- 阶段 3B 提交基于 `437956992cf1dbf069d8eaee071bd52a3aadf230`。首次切入直播才查询，示例课程零查询。可见校园登录关闭保存账密自动提交，回跳最多续接一次。切页、打开官方 HTTPS 直连课程中心或销毁页面会取消在途操作，迟到的原生会话释放一次。
- 新增 12 项直播入口 Widget 测试。使用固定 Flutter SDK 的工具快照运行课堂和播放器模块及直取专项，静态分析零问题，Flutter 默认组 232 项通过、8 项条件跳过，直取组 23 项通过；Java 媒体检查和六组 Node 检查通过。认证恢复链路的默认组 114 项和直取组 23 项通过，零跳过。
- 执行 `python scripts/check.py --module tooling` 退出码 0，37 项 Python 测试全部通过，图标和示例检查通过，报告为 `build/checks/report-9bbfc1b1b7aa47af868fe6dfaa5f0d8b.json`。工作进程的 `flutter.bat` 启动子 PowerShell 时被宿主沙箱拒绝，Flutter 检查使用同一固定 SDK 的 `dart.exe` 和 `flutter_tools.snapshot`。
- ADB 无在线设备。模拟器视觉实看、合并后运行 `check_native_media.py` 的八项 Android 媒体检查、真实校方直播和水印播放均留待分项 4 验证。

## 2026-12-07 轻新课堂直播阶段 3A 实现与验证

- `classroom_live_reader.dart` 使用 `ensureWebViewDebuggingDisabled` 和 `restrictedWebViewSettings`，准备失败时拒绝读取。`classroom_live_controller.dart` 监听 `schoolSessionEpoch`，通过只读 `currentSlot` 提供当前场次。`classroom_player.dart` 的 `stopLiveForBackground()` 停止轮询、忽略迟到结果并仅释放一次直播会话。`classroom_player_page.dart` 加入直播模式并修正浅色主题下的全屏控件对比度。
- `classroom_live_test.dart` 覆盖读取、会话和后台停止契约，`classroom_live_player_test.dart` 新增 19 项播放器 Widget 测试，`scripts/check_plan.py` 将新套件纳入 player 模块。
- 宿主检查通过。`dart format` 退出码 0，`flutter analyze --no-pub` 零问题。`python scripts/check.py --module player --module tooling` 退出码 0，37 项工具测试、`ClassroomMediaTest.java`、`classroom-player-test.cjs` 和 93 项 Flutter 播放器测试通过。两组直播 Dart 测试共 29 项通过、0 项跳过。加入播放器 Widget 测试前，含 `classroom_live_test.dart` 的播放器与 WebView 九文件回归为 79 项通过、0 项跳过。
- 课程页「直播」页签仍为占位，阶段 3B 负责接线。合并后 Android 模拟器的 `check_native_media.py` 八项运行检查、模拟器视觉实看和真实校方直播及水印播放均待验证。

## 2026-12-07 轻新课堂直播阶段 0 合并验证

- 核对阶段 0 合并提交的两个父提交，即直播分支 `8365831c5882da7d0196b47620d837c77be39a1f` 与 `origin/main@07a3f73aaf266853ab1b6678b236f4ff2efb1ef3`。`prepare_flutter.py` 通过，版本为 Android `0.63 / code23`、Flutter `0.63.0+23`。直播桥接脚本及共享 Java 媒体传输源与生成副本逐字节一致，依赖锁文件无需重建。合并已推送，等待用户审核。真实学校直播与水印仍待验证。
- `check.py --module classroom --module player --direct-catalog` 通过。宿主 Java 媒体传输及六组 Node 课堂/录播检查通过，Flutter 静态分析零问题，默认组 186 项通过、8 项条件跳过，直取组 23 项通过。干跑选出的其余九个 Node 文件通过（24 项），补跑课堂录播库、课堂界面和受限 WebView 的三组 Flutter 测试（48 项通过、1 项条件跳过）。
- 正常 Debug 的 `:app:compileDebugJavaWithJavac` 和 `-PcampusMediaTest=true` 下的 `:app:compileDebugAndroidTestJavaWithJavac` 均通过。ADB 无在线模拟器，合并后的八项隔离媒体运行测试和真实直播整版验收仍待执行。课堂直播入口仍为占位。

## 0.63 发布验证

- GitHub 预发布 `v0.63` 指向 `520c36fa7e5d6c73f6de7a308cba8c8d1e4fb5a3`，其父提交为 `6f0451b0a5bc871d5c9342104dc6b2bc816fcea9`。Android 为 `0.63 / code23`，Flutter 为 `0.63.0+23`。[0.63 发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.63)
- 版本同步后本地 `scripts/check.py --all` 通过 27 个宿主步骤，静态分析零问题，Flutter 默认 642 项通过、10 项条件跳过，直取专项 23 项通过。报告为 `build/checks/report-063f2ecd6c6d473fb58b30b535a59def.json`。
- 精确源码的 `quality` 与 `dual-preview` 均已通过。顺序构建的两个本地 APK 通过 `verify_apks.py` 的发布核验，包名、版本、构建号和内嵌源码标识一致，已分别核对构建模式与兼容开发签名。[精确提交 CI 47663037723](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/47663037723)
- GitHub 回读确认 `v0.63` 为预发布。正常版、测试版、`SHA256SUMS.txt` 与 `build-metadata.json` 的名称、大小和 SHA-256 均与本地文件一致。[四份附件的校验记录](releases/0.63.md#发布与校验)

## 性能优化第二轮真机合并验收

- 从 `494bca3126197be659ad88948833ae4129f98448`（A）和 `a28ee8d9e143cce2ded5af7c2bdd6420cbc725d4`（B）分别归档构建隔离 Release APK。两包均为 `0.61 / code21`、仅 ARM64、Dart AOT、R8 `8.11.18` 及同一专用开发证书的 v2 签名。本地验签包与手机暂存、安装后 APK 摘要一致。A 的 SHA-256 为 `a91198355f0064769ad10205850b6cbcab5e28408f5a384a427eb02700648f89`，B 为 `bac2ed2234761493ff4f17ffb4913c7da21ff4c5c4acdc041bbdabf353ad0b65`。
- 候选源码对应的 `python scripts/check.py --all` 已通过 27 个宿主步骤，静态分析零问题，Flutter 默认 642 项通过、10 项条件跳过，直取专项 23 项通过。本地宿主报告为 `build/checks/report-3f26959af30d48d0b0ed8c3bccc7c956.json`。
- Android 真机完成 29 轮。冷启动交替 A/B 各 6 轮，候选首次 WebView 验证 1 轮，冷切周、热切周、400 条成绩滚动及大档案各按 A/B/B/A 采样。面板、Android 应用及 Flutter 显示采样均为 120 Hz，探针均为浅色、窗口亮度 0.18，电池温度为 31.0–35.2 °C。数据均为合成夹具。

| 场景 | 同口径 A → B | 验证结论 |
|---|---|---|
| Phase 4B 冷启动 | `TotalTime` 441.50 → 383.50 ms，`WaitTime` 447.50 → 391.00 ms，`configureFlutterEngine` 55.67 → 2.70 ms，Dart TTID / TTFD 101.79 / 73.99 → 95.71 / 73.94 ms | 逐版取中位数。启动时同步禁用 WebView 调试由 52.81 ms 变为未调用。启动约 7.5 秒后，两版业务活 WebView 均为 0，关联 Renderer 每轮为 1 → 0。 |
| Phase 4B PSS 与首次守卫 | App / Renderer / 总 PSS 214.88 / 8.64 / 223.54 → 171.39 / 0.00 / 171.39 MiB，总 PSS 的配对差中位数为 −52.22 MiB | 候选 `prepareWebView` 在主线程完成，耗时 42.23 ms。创建回调在原生完成事件后 56.23 ms，受限视图加载本地空页并成功销毁。 |
| Phase 4A 冷切周 | UI p99 53.75 → 44.07 ms，Raster p95 8.48 → 20.07 ms，超 8.33 ms 帧占比 8.09% → 21.80% | 每版 48 次，从第 4 周到第 28 周，生产 LRU 首查询全部未命中。UI p99 降低，Raster p95 和超预算占比升高。 |
| Phase 4A 热切周 | UI p99 51.35 → 42.42 ms，Raster p95 8.57 → 21.41 ms，超 8.33 ms 帧占比 8.64% → 24.09% | 每版 48 次，预热第 4、5 周后往返，生产 LRU 首查询全部命中。UI p99 降低，Raster p95 和超预算占比升高。 |
| Phase 3 固定底栏成绩 | UI p99 5.44 → 5.42 ms，Raster p95 8.80 → 7.32 ms，Raster 超 8.33 ms 帧占比 5.22% → 2.79% | 四席浮动液态玻璃底栏，「全部学期」400 条，按帧起点计算的帧率约 111.54 → 112.44 FPS。Raster 最大值 17.41 → 22.08 ms。 |

Phase 2A 使用同一连续帧回调页。最长帧间隔取两轮最大值并包含跨操作边界的相邻帧对，UI 最大值取起点位于操作窗口内的帧。四轮覆盖保存均逐字节核对备份。录播冷查从新实例启动，保留系统文件页缓存。

| Phase 2A 操作 | 墙钟中位数（ms） | 最长帧间隔（ms） | UI 最大值（ms） |
|---|---:|---:|---:|
| 4,200 门课表加载 | 72.81 → 116.71 | 33.31 → 8.33 | 3.56 → 4.70 |
| 4,200 门课表覆盖保存 | 167.30 → 149.97 | 83.28 → 8.33 | 1.75 → 4.49 |
| 6,000 条录播冷查 | 62.65 → 63.02 | 33.30 → 8.33 | 0.26 → 1.71 |
| 6,000 条录播热查 10 次 | 526.10 → 16.28 | 33.31 → 8.33 | 0.37 → 0.24 |
| 录播逐门保存并查询 5 次 | 651.68 → 163.28 | 41.64 → 8.33 | 3.49 → 2.42 |

- 真机合并采样完成，待用户审核。冷启动 PSS 与大档案最长帧间隔下降，切周 Raster p95 及超预算占比上升，课表加载墙钟耗时增加 43.90 ms。该对照覆盖合并候选的整体表现。学校页面首次打开、Phase 1C 视觉连续性及其余刷新率档位的对照仍待验。
- 恢复时发现系统自动亮度数值漂移，写回初始值后复核匹配。刷新率设置、面板模式、亮度和主题均通过回读，两包及手机暂存文件已清理。手机普通安装包路径与 SHA-256、本机普通 Release APK SHA-256 均与采样前一致。逐轮明细及原始帧、配对汇总、签名核验和恢复回读保存在本地 `build/perf-round2-final/`。

## 性能优化第二轮 Phase 0 基线补采

- 在同一台 Android 17 真机用隔离 Release 探针采样，系统 WebView 为 `158.0.8127.92`。探针源码 `74f67bf` 与 `origin/main@494bca3` 的 Git 树一致。两包均启用 R8 `8.11.18` 和 Dart AOT，使用独立包名与探针签名，两次设备安装摘要均与目标 APK 相符。
- 切周与冷启动 APK SHA-256 为 `ec20ec3863487c23b7ca008538264e2d4f653dcb4bf1b68a874f674093db0922`，四组 WebView 对照 APK SHA-256 为 `1d3effa1c14ca041cc4794aef9c5be9a088a3ecd5cd5034f4296098dd463f64e`。

### 实验 0-1 课表切周

生产仓储读取 42 门合成课程，浅色主题，亮度参数为 0.18。冷切逐周从第 4 周前进至第 28 周，热切预热第 4、5 周后往返，每次均断言生产 LRU 的首次查询结果。两组面板及应用采样均为 120 Hz。UI 与 Raster 列为 p50 / p95 / p99 / 最大值，帧起点间隔为 p95 / p99 / 最大值，含动画停歇时的空闲间隔。UI 或 Raster 任一阶段超过 8.33 ms 计为超预算。

| 缓存 | 轮数 / 切周 / 帧 | UI（ms） | Raster（ms） | 帧起点间隔（ms） | 超预算 |
|---|---:|---:|---:|---:|---:|
| 冷 | 2 / 48 / 2302 | 0.18 / 2.47 / 63.94 / 126.46 | 6.59 / 11.44 / 22.64 / 30.29 | 16.66 / 74.95 / 149.84 | 473 / 2302（20.5%） |
| 热 | 2 / 48 / 2335 | 0.16 / 2.36 / 59.84 / 118.68 | 6.25 / 10.91 / 21.72 / 30.00 | 16.66 / 74.91 / 141.56 | 408 / 2335（17.5%） |

- 分别选 60 Hz、90 Hz 后，面板和应用实际均锁在 120 Hz。两档各四轮诊断及各三次切换固定档与窗口请求的补诊断均未形成对应档位的冷、热配对。`e067d7d` 的 205.08 / 191.43 ms 来自旧往返场景，Phase 4A 在 60 / 90 Hz 的 16 / 11 ms 门槛仍需同档冷切补测。120 Hz 冷、热切的 UI 尾部耗时支持 Phase 4A 立项。

### 实验 0-2 冷启动与空 WebView 驻留

- 10 轮均经 `am force-stop` 后用 `am start -W` 确认冷启。`TotalTime` / `WaitTime` 中位数为 489.50 / 494.50 ms。`configureFlutterEngine` 中位数为 54.49 ms，其中 `super.configureFlutterEngine` 为 2.13 ms、`setWebContentsDebuggingEnabled(false)` 为 51.61 ms（范围 45.03–55.11 ms）、同步读取 `classroom-player.js` 为 0.23 ms。
- 自 Dart `main()` 起，首帧 Raster 完成（TTID）、生产 `scheduleProvider` 发布合成课表（TTFD）、下一次课表绘制回调的中位数分别为 98.87、73.49、139.85 ms。从发起启动至少 7 秒后开始采样，App / 关联 Renderer PSS 中位数为 198.72 / 8.93 MiB。
- 以下 A–D 各三轮。每格为 App / 关联 Renderer PSS 中位数（MiB），销毁后两列采用目标时刻的精准 PSS。D 组空页显式禁止网络加载。

| 组别 | 创建前 | 打开 | 销毁约 10 s | 销毁约 60 s | 重开 |
|---|---:|---:|---:|---:|---:|
| A 从未调用 WebKit API | 182.78 / 0.00 | — | — | — | — |
| B 仅关闭 Web 调试 | 199.38 / 8.97 | — | — | — | — |
| C 原生空页 | 179.37 / 0.00 | 233.21 / 36.94 | 238.63 / 40.87 | 241.94 / 40.80 | 244.75 / 41.35 |
| D `flutter_inappwebview` 无头空页 | 182.48 / 0.00 | 227.48 / 42.56 | 231.39 / 47.62 | 230.25 / 49.53 | 232.39 / 50.21 |

- B 组活 View 和系统 WebView 计数均为零，已有一个关联 Renderer。B−A 的配对 PSS 中位差为 App `+16.12 MiB`、Renderer `+8.97 MiB`、合计 `+25.09 MiB`。冷启动的同步调用耗时超过 30 ms，App 和合计 PSS 配对差均超过 15 MiB，触发 Phase 4B 立项门槛。宿主 PID 过滤未取得 WebViewFactory/Chromium 初始化日志，归因依据为 WebView 计数、关联沙箱服务及 PSS。
- C、D 两组销毁后业务侧活 View 和系统 WebView 计数均归零，三轮均在打开、销毁后约 10 秒与 60 秒、重开的离散采样点观察到同一个关联 Renderer PID。原生空页已复现该行为，P7 归因于系统 WebView 平台驻留并封档。观察窗口覆盖销毁后约一分钟。
- `final-device-check.json` 回读确认已恢复原刷新率设置和面板模式，探针包与设备暂存 APK 已移除，设备正常安装包和本机普通 APK 摘要均与测试前一致。原始证据仅保存在本地 `build/perf-round2-phase0/`，包括 `report.md`、`summary.json` 和设备恢复回读。

## 性能优化第二轮 Phase 1A-1 Horizon 着色器

- 合入 `mobile/shaders/backdrop_horizon_gradient.frag`，将四个顶点的 3D simplex 噪声计算改为三个顶点的 2D simplex 噪声计算。振幅为 `0.048`，采样沿 x、y 方向分别以 `t * 0.24` 和 `t * 0.09` 移动。着色器源码与审阅文件逐字节一致，22 个浮点 uniform 槽位逐项对应 `quiet_backdrop.dart` 的 Horizon 绑定。
- 在 Windows 宿主用项目 Flutter SDK 的 `impellerc` 生成 Android 运行时 SkSL、GLES、GLES3 和 Vulkan 着色器包。单独编译的 Vulkan SPIR-V 1.3 产物通过 `spirv-val --target-env vulkan1.1`，反射结果与 Dart 槽位顺序一致。本地编译产物位于 `build/checks/round2-phase1a1-shader/`。
- `--changed --base origin/main --dry-run` 因共享着色器选择全部宿主检查。实际运行 27 个步骤全部通过。`flutter analyze --no-pub` 零问题，默认 Flutter 合成测试 610 项通过、9 项条件跳过，包含 `atmosphere_test.dart`。课堂直取专项 23 项通过，文档链接检查与 `git diff --check` 通过。宿主报告 `build/checks/report-81c047c813e044eea6f34e4817a4ff69.json`。
- Android 真机 Horizon 已取得一组应用端 120 Hz 的同档 GPU 与帧时对照。末轮基线应用回落至 60 Hz，重复同档结果和视觉连续性仍待验。[Phase 1 真机记录](#性能优化第二轮-phase-1-真机取样)

## 性能优化第二轮 Phase 1A-2 持续动效调度

- 基于 `7d8db41` 接入共享 `SteadyRepaintClock`。背景、上课波浪与加载环在稳态由 33 ms Timer 发出重绘信号，Painter 随新帧读取原始 vsync 时间戳。波浪在停用时冻结相位，加载环在减少动画或显式停用时使用静态相位 `0.18`。
- 五套定向 Flutter 测试 59 项通过，日志为 `build/checks/round2-phase1a2-targeted.log`。模拟 120 Hz 下，波浪和加载环各自仅靠 Timer 请求帧，一秒内各重绘 29–31 次。测试同时核对 `PictureLayer` 与像素变化、稳态 `transientCallbackCount` 为 0，以及加载环后台停表和前台续播。背景测试覆盖 400 ms 加速先于 560 ms 色场过渡结束、快速切页打断、横滑取消、前后台、减少动画和停用 `TickerMode`，相关 `pumpAndSettle` 均收敛。
- `--changed --base origin/main --dry-run` 因分支已有 Horizon 着色器选择全部宿主检查。实际通过 27 个步骤。静态分析零问题，默认 Flutter 合成测试 610 项通过、9 项条件跳过，课堂直取专项 23 项通过。宿主报告 `build/checks/report-aecab95177d6467d806d597de0054605.json`。
- Android 真机已取得合并候选版的帧时与 GPU 对照，候选两轮的稳态实际帧率约为 61 FPS，五次底栏切页每轮均检测到背景加速。重复同档对照与视觉连续性仍待验。[Phase 1 真机记录](#性能优化第二轮-phase-1-真机取样)

## 性能优化第二轮 Phase 1B 离屏背景

- `0a32115` 接入动态背景的低分辨率离屏绘制。大多数动态主题按物理宽高各 1/4 绘制，翡翠主题按 1/2 绘制，静态月相直接绘制，纸纹保留在原分辨率层。离屏尺寸下限为 1 px。集成前后 Phase 1A-2 的 Timer 和交接方法逐字节一致。
- `atmosphere_test.dart`、`appearance_test.dart`、`navigation_motion_test.dart` 共 49 项通过，覆盖离屏尺寸、亚像素布局、纸纹和纹理释放。按 `--changed --base origin/main` 选择的 27 个宿主步骤全部通过，静态分析零问题，默认 Flutter 612 项通过、9 项条件跳过，课堂直取专项 23 项通过。`git diff --check` 通过。日志为本地 `build/perf-round2-phase1/targeted.log` 和 `build/perf-round2-phase1/changed-report.json`。

## 性能优化第二轮 Phase 1C 共享脉冲与离屏采样

- 基于 `8f97c7c`，背景、上课波浪和加载环的稳态时钟在同一 Dart Zone 内共用一个 33 ms Timer。按时钟实例注册，同一回调可由多个时钟独立订阅，最后一个时钟停止时取消 Timer。离屏贴图放大改用 `FilterQuality.low` 双线性采样以避免 Impeller 为该贴图生成 mipmap。差异核对覆盖 Phase 1A-2 的 Timer／Ticker 交接及 Phase 1B 的缩放、纸纹和缓存释放路径。
- 五个定向 Flutter 测试文件以 `--no-pub` 运行，共 65 项通过，覆盖共用脉冲、相同回调独立停止、分发期间停止及实际放大滤镜。日志为 `build/checks/round2-phase1c-targeted.log`。
- `python scripts/check.py --changed --base 8f97c7c --dry-run` 选中静态分析、45 个默认测试文件和 2 个课堂直取专项文件。正式运行的 3 个宿主步骤全部通过，静态分析零问题，默认 508 项通过、9 项条件跳过，直取专项 23 项通过。报告为 `build/checks/report-f4d206886ed449ae8790b154cb602b45.json`。

### Phase 1C 的 120 Hz 真机复测

- 2026-12-06 在同一台 Android 17 真机，使用 `494bca3` 基线和 `26c0a3c` 候选的隔离 ARM64 Release。复用基线 APK，从候选的干净 Git 归档重建探针，核对内嵌源码、R8 8.11.18、Dart AOT、v2 签名和手机安装摘要。候选 APK SHA-256 为 `f4b27326655e489e00b7d2a9e8025ac66d89751277c936e4020164aa907b3971`。
- 浅色、窗口亮度 0.18、42 门合成课程，按 A1 → B1 → B2 → A2 完成 16 个场景和 20 次切页。每个场景均在清除对应探针数据后冷启动，每轮冷却 20 秒，电池报告 33.0–37.0 °C。面板、Android 应用、Flutter 的全部采样读数均为 120 Hz。
- 实测窗口为北京时间 16:53:40–17:01:12。A1、B1、B2 都在 15:30–17:00 上课窗口内，合成画面确认今日页显示波浪进度。A2 的 `diffusion` 跨过 17:00，其他三个场景处于课间。下表以课程状态一致的 A1 → B1 为主对照。

| 场景 | 实际 FPS | Raster p95（ms） | GPU 均频（MHz） | Android 主线程 CPU（ms） | Raster 线程 CPU（ms） |
|---|---:|---:|---:|---:|---:|
| `diffusion` | 119.99 → 30.33 | 6.87 → 8.43 | 827.05 → 195.63 | 640.33 → 484.04 | 46.06 → 15.29 |
| `grainGradient` | 120.09 → 30.30 | 6.85 → 8.83 | 1003.56 → 193.51 | 469.74 → 391.50 | 36.48 → 13.68 |
| `horizonGradient` | 119.89 → 30.40 | 6.85 → 10.84 | 916.25 → 191.91 | 531.64 → 410.94 | 38.80 → 14.91 |
| 五次底栏切页 | 106.92 → 72.63 | 13.51 → 17.62 | 774.53 → 497.07 | 785.24 → 761.48 | 17.31 → 11.71 |

- 相对上课窗口内的 Phase 1B 候选 `0a32115`，B1/B2 三种背景实际帧率从 60.58–60.70 降至 30.30–30.40 FPS，GPU 均频降低 44.2%–46.3%，六个稳态场景的 Raster p95 降低 0.2%–19.7%。候选三个背景在两轮中仍均超过 120 Hz 的 8.33 ms 帧预算。切页 Raster p95 相对 Phase 1B 从 15.84/14.79 升至 17.62/16.38 ms，视觉连续性仍待验。
- 松手约 140 ms 的 Boost 四轮均为 5/5 次。主对照松手后 250 ms 的实际帧率为 75.20 → 68.00 FPS，最长间隔为 33.29 → 49.93 ms。A2/B2 同档读数的课程状态有差异，逐次帧时和间隔见本地 `build/perf-round2-phase1/phase1c-paired-report.md`。
- `device-restored-phase1c.json` 逐值核对刷新率设置、面板、亮度和主题已恢复。两个隔离包、暂存 APK 和 Perfetto 文件均已移除，手机正常包路径和摘要、本机普通 Release 摘要均与测试前一致。构建核验见本地 `verified-package-provenance-phase1c.json`。

## 性能优化第二轮 Phase 1 真机取样

- 同一台 Android 17 真机以浅色主题、窗口亮度 0.18 和 42 门合成课程采样。隔离 ARM64 Release 的基线为 `494bca3`，候选为 `0a32115`。两版均核对内嵌源码 SHA、R8 8.11.18、Dart AOT 和专用开发签名。首批安装成功后，`adb logcat` 未返回探针记录。改用 Phase 0 的 ADB shell 只读结果通道后，两包安装摘要核对通过，并取得下列基线样本。
- 下表各为一次基线取样，面板和应用起止均为 120 Hz。UI 和 Raster 取 Flutter FrameTiming 的 p50 / p95 / p99。GPU 为稳态中间严格 6 秒的 `power/gpu_frequency` 时间加权均频。线程 CPU 为整个采样窗口内 Android 主线程和 Flutter Raster 线程的调度时间。

| 首页背景 | 窗口（秒） | 平均实际帧率 | UI（ms） | Raster（ms） | GPU（MHz） | 主线程 / Raster 线程 CPU（ms） |
|---|---:|---:|---:|---:|---:|---:|
| `diffusion` | 12 | 119.99 | 0.152 / 0.501 / 0.567 | 4.839 / 6.848 / 7.985 | 827.52 | 616.21 / 43.97 |
| `grainGradient` | 10 | 120.09 | 0.153 / 0.439 / 0.517 | 4.862 / 6.711 / 7.527 | 1002.85 | 493.69 / 39.81 |

- `horizonGradient` 两次早期基线试跑的面板为 120 Hz，应用起止均为 60 Hz，实际约 60 帧/秒。这两轮未纳入上表。随后复用此前取得过应用端 120 Hz 的隔离包名重新构建，两份 APK 的 SHA-256 分别为 `8a64e37d6a247838ee82e9ab18656ef46c66f21915386d446c3c7201df03ff47` 和 `61e83e834d562dbc1e8cddfe8b61fbeb5477658962a576b4a2f6baa6b2c35ef5`。当时 ADB 安装被系统拒绝，系统安装器等待基线确认超时。
- `build/perf-round2-phase1/` 保留原始帧时、Perfetto 轨迹、隔离构建身份、安装和恢复记录。`device-restored.json` 回读确认原刷新率设置、120 Hz 面板模式、自动亮度模式和系统主题已恢复，临时探针包和手机暂存 APK 已移除。设备正常安装包及本机普通 Release 产物的摘要均与测试前一致。

### A/B/B/A 真机复测

- 2026-12-06，用户在系统安装器确认后，读取两份已安装 APK 的摘要，与上方已验签的 APK 一致。按照 A1 → B1 → B2 → A2 采齐 16 个场景和 20 次底栏切页。每个场景冷启动前只重置对应探针包，每轮冷却 20 秒，电池报告 33.1–35.6 °C。
- 16 个场景的面板和 Flutter 均读到 120 Hz。A1、B1、B2 的 Android 应用起止均为 120 Hz。A2 的四个场景（含 `horizonGradient`）均为 Android 60 Hz，实际稳态约 60 FPS，五次底栏切页窗口约 57.28 FPS。各场景均取得一组 A1/B1 的 120 Hz 同档对照，A2/B2 为混合刷新率。下表采用 A1 → B1，四轮逐场数据及混合刷新率汇总见本地报告。

| 场景 | 实际 FPS | Raster p95（ms） | GPU 均频（MHz） | Android 主线程 CPU（ms） | Raster 线程 CPU（ms） |
|---|---:|---:|---:|---:|---:|
| `diffusion` | 120.14 → 60.66 | 6.96 → 10.50 | 826.84 → 350.87 | 633.89 → 596.19 | 47.38 → 26.79 |
| `grainGradient` | 120.09 → 60.70 | 6.25 → 10.45 | 1002.20 → 354.18 | 533.40 → 520.16 | 42.72 → 25.27 |
| `horizonGradient` | 120.19 → 60.60 | 6.90 → 11.21 | 906.79 → 357.05 | 539.09 → 508.67 | 39.85 → 24.91 |
| 五次底栏切页 | 107.94 → 77.28 | 13.08 → 15.84 | 787.56 → 514.27 | 777.12 → 774.66 | 15.31 → 12.10 |

- 同档取样中，三个稳态背景的 GPU 均频降低 57.6%–64.7%，切页降低 34.7%。三个稳态背景的候选 Raster p95 均超过 120 Hz 的 8.33 ms 帧预算。切页两版均超过预算，Raster 超预算帧占比从 14.53% 升至 30.19%，松手后 250 ms 实际帧率从 74.40 降至 65.60 FPS。两版在松手约 140 ms 均检测到 Boost，同档各 5/5 次，四轮合计 20/20 次。120 Hz 下的帧时目标和重复同档配对仍受限，视觉连续性待验。
- `build/perf-round2-phase1/paired-report.md` 记录全部逐轮帧时、GPU 驻留、线程 CPU、切页间隔和中止尝试的 60 Hz 应用数据。`device-restored-paired.json` 回读确认原刷新率设置、面板模式、亮度与主题已恢复，两个隔离包及手机暂存 APK、Perfetto 文件已移除。手机正常包路径和摘要、本机两个普通 Release 文件的摘要均与实测前一致。

## 性能优化第二轮 Phase 2A 大档案读写与录播索引

- 基于 `8032656`，课表大档案的领域对象构建、序列化和备份校验移至 Worker Isolate，覆盖保存保留通过校验的原始字节。录播目录大档案在 Worker Isolate 解析并建立精确键、同名组及可用状态索引，查询经文件大小、修改时间及账号代次校验后复用索引。保存完成后发布新索引，清除账号目录时递增代次并使索引失效。
- 合成回归覆盖 4,200 门课表往返、备份字节一致和损坏主档保留，60 门各 100 条录播的读取与同名匹配，两种热缓存外部损坏、保存清除竞态及角标实际发布。字段损坏用例保持文件大小，显式更新时间以避开文件系统时间粒度影响。角标测试使用真实临时文件和异步 IO，等待每批状态更新并核对零新增正文读盘。

| 宿主检查 | 结果 | 本地报告 |
|---|---|---|
| 6 个定向测试文件，含原子文件 | 73 项通过 | `build/checks/round2-phase2a-targeted.log` |
| `--module storage --module classroom --direct-catalog` | 静态分析零问题，4 套 Node 通过，Flutter 默认 176 项通过 / 7 项条件跳过，直取 23 项通过 | `build/checks/report-40cc579349db48d3b4b31fa6443be207.json` |
| `--flow storage-recovery` | 静态分析零问题，Flutter 68 项通过 | `build/checks/report-435cf10e5b504ea68d9c40cb0c61b3e0.json` |
| `--changed --base 8032656 --dry-run` 后补跑 | 选中 59 个默认文件及 2 个直取文件，补跑前述检查未覆盖的 37 个文件，424 项通过 / 2 项条件跳过 | `build/checks/round2-phase2a-uncovered.json`、`build/checks/round2-phase2a-uncovered.log` |
| `--module docs` 与 `git diff --check` | 421 个文档本地链接目标与差异检查通过 | `build/checks/round2-phase2a-docs.log` |

Windows 采用固定 Flutter 测试运行器，基线和 Phase 2A 各两轮，按 A/B/B/A 顺序采样。总耗时取中位数，主 Isolate 间隔以 2 ms 周期 Timer 测得并取两轮最长值，RSS 峰值取两轮较大值。录播冷态从新实例读取同一份 6,000 条合成数据。四轮课表覆盖保存均逐字节核对备份。逐轮耗时、结束时 RSS、空闲探针和测量脚本见本地 `build/perf-round2-phase2a/host-benchmark.md`。

| 负载 | 总耗时（ms） | 主 Isolate 最长间隔（ms） | 进程峰值 RSS（MiB） | 正文读取次数 |
|---|---:|---:|---:|---:|
| 4,200 门课表首次保存 | 56.20 → 76.35 | 18.91 → 5.67 | 152.67 → 154.41 | — |
| 4,200 门课表读取 | 116.96 → 112.99 | 90.19 → 4.66 | 169.50 → 166.38 | — |
| 4,200 门课表覆盖保存 | 246.91 → 209.53 | 80.39 → 11.84 | 169.50 → 173.50 | — |
| 60 门录播冷态查询 | 138.26 → 144.65 | 102.37 → 4.17 | 143.60 → 145.42 | 1 → 1 |
| 60 门录播热态查询 20 次 | 1947.61 → 14.25 | 97.45 → 3.02 | 163.41 → 145.42 | 20 → 0 |
| 录播逐门保存并查询 10 次 | 3769.65 → 467.04 | 174.54 → 6.23 | 169.30 → 164.15 | 20 → 0 |

宿主检查与合成量化已通过。课表首次保存及录播冷态查询的总耗时中位数上升，课表覆盖保存的进程峰值 RSS 增加约 4 MiB。Android 真机最长帧间隔见[真机合并验收](#性能优化第二轮真机合并验收)。

## 性能优化第二轮 Phase 3 固定底栏与成绩列表

- 基于 `ed2b27a` 集成 Phase 3A 与 3B。3A 移除 `QuietCard` 和 `CourseRow` 的透明 `MiuixCard`，`CourseSurface` 改为按需裁切。成绩结果由同一个 `SliverLayoutBuilder` 选择布局，滚动时复用当前布局的 `SliverList`。主壳按目的地复用顶栏操作列表，底栏入口列表移出翻页动画构建器。
- 3B 按尺寸和光学参数缓存液态玻璃滤镜。底栏透镜保留边缘折射并复用底栏模糊，内层模糊为 0。底栏前景设独立重绘边界。
- 合成回归覆盖卡片内边距和 `onSurface` 前景、成绩独立与嵌入双入口的按需构建和语义顺序、320 dp / 1.5 倍大字、顶栏多步变色时操作列表的实例复用，以及课表、今日和图书馆消费方的布局与交互。

| 宿主检查 | 结果 | 本地报告 |
|---|---|---|
| 9 个 Flutter 定向文件 | 93 项通过，1 项着色器用例在默认渲染器下条件跳过 | `build/checks/round2-phase3-targeted.log` |
| Windows `--enable-impeller test/liquid_glass_test.dart` | 11 项通过，含滤镜缓存复用及零内模糊的着色器直通 | `build/checks/round2-phase3-impeller.log` |
| `--changed --base ed2b27a`，先核对 `--dry-run` | 静态分析零问题。默认 52 个文件，562 项通过 / 10 项条件跳过。直取专项 2 个文件，23 项通过 | `build/checks/report-7cd486aaf934493fb2b08fe35746759c.json`、`build/checks/round2-phase3-changed.log` |
| `--module docs` 与 `git diff --check` | 422 个文档本地链接目标与差异检查通过 | `build/checks/round2-phase3-docs.log` |

Windows 宿主验证与 Android 真机 120 Hz 固定底栏 400 条成绩列表滚动已采集，90 Hz 复测待验。[真机合并验收](#性能优化第二轮真机合并验收)

## 性能优化第二轮 Phase 4A 课表切周减负

- 周网格在父级读取材质策略、字号和录播角标索引，卡片用共用装饰函数直接绘制，保留原卡片键。42 门合成课程覆盖七列和冲突抽屉，共渲染 41 张主卡。测试核对格内无 `CourseSurface`、带主卡键的 `Material` 与 `MiuixPressable`，以及角标索引更新和清除后的课程语义。
- 课程卡首次按下时才建立动画控制器，高光与内容共同缩放。宿主测试覆盖首按、拖拽和手势取消、Tab 聚焦后的 Enter 和 Space 激活、减少动画及详情路由。
- 6 个定向 Flutter 文件共 63 项通过，日志为 `build/checks/round2-phase4a-targeted.log`。
- 按 `--changed --base 2f4cf60 --dry-run` 选择的 4 个宿主步骤通过。静态分析零问题，默认 Flutter 42 个文件共 476 项通过、9 项条件跳过，直取专项 2 个文件共 23 项通过。见 `build/checks/round2-phase4a-changed.log` 和 `build/checks/report-9cb98533322147448e5b2f94d390e835.json`。
- `--module docs` 核对 424 个本地链接目标，`git diff --check` 通过。文档日志为 `build/checks/round2-phase4a-docs.log`。
- Android 真机 120 Hz 冷、热切周结果见[真机合并验收](#性能优化第二轮真机合并验收)。60 / 90 Hz 同档冷切配对仍需补采。

## 性能优化第二轮 Phase 4B WebView 延迟初始化

- 移除 `MainActivity.configureFlutterEngine()` 中同步触发 WebKit 初始化的调用。首次使用时由 Android 主线程在进程内完成禁用调试，`prepareWebView` 返回明确确认。在原生清理会话与课表下载触碰 CookieManager 或 WebStorage 之前也执行守卫。
- 静态复核发现 3 个无头入口和 6 个可见入口。无头入口等待确认后复核任务代次或取消状态，可见入口在确认后才构造 WebView。Dart 并发调用共用一次准备，通道出错或缺少肯定确认时保持关闭，重新打开可重试。录播原生取 Cookie 依附于已创建并完成官方页面校验的 WebView。
- Flutter 宿主测试使用合成平台与通道，覆盖首次调用、并发、准备完成后的首帧挂载、失败与重试，以及三个无头入口在准备期间取消的时序。
- 定向回归 150 项通过。按 `--changed --base 83ed9bf --dry-run` 选定的宿主检查通过，静态分析零问题，66 个默认 Flutter 测试文件合计 634 项通过、10 项条件跳过，直取专项 23 项通过。日志 `build/checks/phase4b-focused-final.log`、`build/checks/phase4b-changed.log`，报告 `build/checks/report-05e553bb15dd430daacbe1873154c645.json`。
- `:app:compileReleaseJavaWithJavac` 通过。为消除 `MainActivity` 原有的 `versionCode` 弃用警告，读取改用 AndroidX 兼容接口。启用 `-Xlint:deprecation` 复编后应用源码零错误、零警告，JDK 和 Gradle 工具链仍有提示。日志 `build/checks/phase4b-release-javac-final.log`。文档检查验证了 423 个本地链接目标，`git diff --check` 通过。
- Android 真机已完成离线冷启动分段、Renderer 与 PSS 及首次受限空页守卫采样。首次学校页面打开待验。[真机合并验收](#性能优化第二轮真机合并验收)

## 性能优化第二轮 Phase 4C 局部计算与结果列表

- 大座位区用空间哈希筛选可能发生碰撞的座位，最近距离搜索在稀疏区保留精确回退。对重合坐标作局部分离，并按实际间距缩小紧邻座位。新增 200 座合成回归，覆盖长条与远端孤点、密集区、坐标重合和极窄画布，逐对检查座位框零重叠。
- 录播时间线按归档复用排序结果，所选日期变化时更新分组，保留回放的来源身份。学期找课缓存学期课程、关键词匹配和按日排课，输入即时更新，数据或学期替换时失效，跨课程结束时间时重新排序。
- 考试和体测按需构建结果卡片，各自在列表级计算布局断点，宽度按旧卡片内边距扣减。考试部分失败横幅保留标题后的展示位置，并复用教务查询壳的官方页和登录回调。新增回归覆盖官方页打开时撤下旧结果、重复触发，以及嵌入式标签停用后丢弃登录结果。
- 8 个定向 Flutter 文件共 127 项通过、2 项条件跳过。日志为 `build/checks/round2-phase4c-targeted.log`。
- 按 `--changed --base 9743f44 --dry-run` 选择的 4 个宿主步骤通过。静态分析零问题，默认 Flutter 40 个文件共 472 项通过、9 项条件跳过，直取专项 2 个文件共 23 项通过。见 `build/checks/round2-phase4c-changed.log` 和 `build/checks/report-ab16d36e3fca457092181a5360333aea.json`。
- `--module docs` 核对 425 个本地链接目标，`git diff --check` 通过。文档日志为 `build/checks/round2-phase4c-docs.log`。

## 0.61 发布验证

- `v0.61` 指向干净候选 `16dd6a599f15d42efda247d58c2d91bb7551b7e1`，基于 `main@70a459d`。Android `0.61 / code21`，Flutter `0.61.0+21`。`quality` 和 `dual-preview` 均通过，Flutter 默认 579 通过 / 9 条件跳过，直取专项 23 通过。[精确提交 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/47037107182)
- 同一源码依次构建三架构 debug 与 R8 release。两包通过开发签名、模式、引擎与 ZIP 内容核验。正常包在 Pixel 8 API 36 模拟器从 0.6 覆盖升级，首次安装时间保留，设备 APK 摘要匹配且冷启动成功。本次验证范围为合成检查、构建和模拟器升级启动。
- 本机测试版改用官方 Gradle 仓库，仅为本次命令绕过失效的本地代理，并通过 `:app:assembleDebug` 构建。正常版使用标准 Flutter release 构建入口。两包均使用固定工具链，源码与依赖锁保持干净。
- GitHub 上的两份 APK、校验文件及构建元数据均已逐项核对大小与 SHA-256。[发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.61) · [附件摘要](releases/0.61.md#发布与校验)

## 性能优化分支

- Phase 1A `249dc63` 降低背景和上课波浪的稳态绘制频率，简化着色器并量化顶栏色罩。交接记录为 27 个宿主步骤通过，Flutter 默认 580 通过 / 9 条件跳过，直取专项 23 通过。
- Phase 1B `f5064b6` 缓存选座布局并合并到单画布绘制。交接记录为静态分析通过，Flutter 默认 582 通过 / 9 条件跳过，直取专项 23 通过，图书馆专项 58 通过。已核对 GitHub 分支包含上述基线。
- Phase 2A `d640fe2` 的 `--changed --base origin/main` 覆盖既有着色器，运行全量宿主检查。静态分析无问题，Flutter 默认 583 通过 / 9 条件跳过，直取专项 23 通过。新增合成断言核对跨日、退后台停表、回前台刷新，以及角标与取色更新的重建范围。报告 `report-4bb92e25edb149e88efc2555d50c6a87.json`。
- Phase 2B `6f65f86` 的周表、冲突、角标及动效专项 36 项通过，覆盖缓存命中与换周、周末列切换和课程替换时的失效。`--changed --base origin/main` 静态分析无问题，Flutter 默认 584 通过 / 9 条件跳过，直取专项 23 通过。报告 `report-8f4fe182dbb54f0ead758194b1179c2b.json`。
- Phase 2C 的楼层与加载视图专项 64 项通过。测试覆盖淡出时整图和其他区域无需重建，以及模拟 120 Hz 驱动下加载环约每秒绘制 30 次、减少动画和停用 ticker 时保持静态。用 `--changed --base 6f65f86` 检查组件的传递消费者，静态分析无问题，Flutter 默认 437 通过 / 6 条件跳过，直取专项 23 通过。报告 `report-c173bc80a00f47d5a56d117d46254f16.json`。
- Phase 3A `1c61f5a` 的 `--module storage --module classroom --direct-catalog` 静态分析无问题，Flutter 默认 164 通过 / 7 条件跳过，直取专项 23 通过。大体积合成样本覆盖 schema 1/2、UTF-8 实际字节上限、账号代次、课表备份及损坏副本。报告 `report-502be47027d548c3b998bfd84c72601c.json`。Windows Dart 合成计时中，约 1.64 MB 数据在调用 Isolate 编码和解码的中位耗时为 4.4 ms 和 7.4 ms，后台编码总耗时为 5.4 ms。约 13 KB 数据的后台编码总耗时为 0.32 ms，调用 Isolate 编码为 0.08 ms。该样本衡量宿主编解码，设备上的帧耗时和领域对象转换另计。
- 相对于 `8b525e9` 的全分支 Release 界面与大档案对照已有 60 Hz 真机数据。`f5064b6` 的 Phase 2 单阶段对照，以及窄屏大字、日课表前后台切换、楼层淡出等变体仍待验证。[真机 Release 界面与大档案对照](#android-真机-release-界面与大档案对照)

### Phase 3B Android Release

- 在干净源码 `1c61f5ad8ee312db4a91b7fb20df5a21ea779c1e` 上使用固定 Flutter `3.47.9`、Gradle `9.5.0`、AGP `8.11.1`、同盘 pub 缓存与现有开发签名构建。根级 `flutter build apk --release` 在 `:integration_test:extractReleaseAnnotations` 解析 `androidx.test:runner:1.3.0` 时失败。沿用 Flutter 生成的编译参数及官方依赖仓库，用 `:app:assembleRelease` 实际构建通用包，再加 `-Psplit-per-abi=true` 生成三个分包。两次退出码均为 0。
- 两次均执行 `minifyReleaseWithR8`（R8 `8.11.18`）、`convertShrunkResourcesToBinaryRelease` 和 `optimizeReleaseResources`。实际报告列出未用资源，映射显示类名混淆。生效的规则保留 `ExportWorkbook`、HSSF `BOFRecord` 和 `BoundSheetRecord`、`POIFSFileSystem` 及 Log4j `SimpleLoggerContextFactory`。隔离测试专用规则仅在隔离配置启用。
- 四份 APK 回读包名均为 `cn.bucm.campus_schedule`，版本名均为 `0.61`。验签、同签名、嵌入源码、Release 引擎、AOT、ZIP、公开资产和测试数据排除检查通过。摘要在本地 `build/phase-3b-artifacts/apk-audit.json`。分包版本码带偏移，后续版本码更低的通用包无法作为常规升级安装，现有双包入口继续产出通用 APK。

| APK | APK 内架构 | 版本码 | 体积 |
|---|---|---:|---:|
| 通用 | armeabi-v7a、arm64-v8a、x86_64 | 21 | 66.6 MiB |
| ARM 32 位 | armeabi-v7a | 1021 | 23.2 MiB |
| ARM 64 位 | arm64-v8a | 2021 | 25.2 MiB |
| x86 64 位 | x86_64 | 4021 | 26.7 MiB |

- `:app:connectedReleaseAndroidTest -PcampusReleaseParserTest=true --dry-run` 任务图通过。`--flow schedule-import` 的 Java/网页脚本合成检查、静态分析和 22 项 Flutter 测试通过，报告 `report-6df4c7d840cc4f759862b5def2eb0227.json`。本次无在线模拟器，压缩 APK 的 XLS 运行时验证待补。未执行设备安装和发布。
- 当前分支在干净源码 `9c4209897e90855296a7fc3bbf8cd58a16b3b1e6` 上补跑通过。使用 `-PcampusReleaseParserTest=true` 离线构建 `:app:assembleRelease` 和 `:app:assembleReleaseAndroidTest`，实际执行 R8 `8.11.18` 与资源裁剪。验签并核对目标包 `cn.bucm.campus_schedule.releasetest` 和嵌入源码后，仅在离线 Android 16 隔离模拟器运行 `ReleaseParserTest#optimizedBinaryXlsKeepsTeacherWeeksAndSegments`，1/1 通过。测试从合成二进制 XLS 读取学期、教师、周次、地点和无课表课程标记，并核对分段时间。测试后从同一源码恢复本地普通 Release `cn.bucm.campus_schedule`（`0.61 / code21`），签名、ZIP、AOT 及夹具排除检查通过。构建和运行日志在本地 `build/r8-xls-9c420989/`。

### Phase 4A HLS 小窗辅流

- `--module player` 静态分析及 Java/Node 合成检查通过，Flutter 71 通过 / 1 条件跳过。报告 `report-ca188cc101744d31a5a7ea5e1f5925b3.json`。正常包 `:app:compileReleaseJavaWithJavac` 通过。已编译应用类配合本机缓存，由 `javac` 复核隔离媒体测试的 3 份 Java 源码。
- 隔离 Android Gradle 编译先遇本机代理不可用，离线重试在 `integration_test` 解析严格约束的 `androidx.test:runner:1.3.0` 时失败。改动后的实际双路解码和主辅交换仍待 Android 验证。本次无在线模拟器，`check_native_media.py` 的六项设备测试及真机带宽、纹理内存、音画和高清恢复未验。
- Phase 4 审核后，隔离媒体 Gradle 配置在应用和 Flutter `integration_test` 插件的依赖图中统一使用 AndroidX Runner `1.6.2` 和 JUnit 扩展 `1.2.1`。使用本机缓存执行 `:app:compileDebugAndroidTestJavaWithJavac --offline -PcampusMediaTest=true` 通过。设备运行结果另记。
- 在离线 Android 16 专用模拟器的 OpenGL 模式运行 `check_native_media.py --offline`，七项合成 H.264/AAC HLS 检查全部通过。双档样本验证小窗选择 160×96、升为主画面后实际解码 960×540、降为小窗时选择低档并限制纹理尺寸。单一 960×540 档位的小窗继续解码和渲染。测试区分换位后已缓冲的高清帧与新选轨。首次软件图形模式运行期间模拟器离线。证据见本地 `build/native-media-summary.json` 和 `build/phase-4-device-media-final.log`。

#### Android 真机双路播放功耗

- 从 `5a47a87` 构建隔离 Debug 包，在同一台 Android 17 ARM64 真机用本地 10 fps H.264/AAC HLS 合成片源，运行生产 Media3 播放组与可见 Flutter 纹理。主画面固定 960×540，音频固定走主路。小窗分别用正常选轨约束得到 160×96，以及仅在隔离探针中解除选轨约束得到 960×540。帧统计窗口按单路、双路低档、双路高清、双路高清、双路低档、单路的顺序运行，各约 35 秒。六段实际解码分辨率与配置一致，各路每段渲染 349–353 帧，Media3 解码计数器未记录丢帧。
- Perfetto 的 SoC、CPU、GPU 等八条电源轨在 326 次采样中累计能量均为零。本轮以 USB 拔线后的电池电流与电压估算整机功耗，屏幕沿用自动亮度，采样期间电池报告为 29.8 °C。本机放电电流为正值，使用同期电荷计数在约 254 秒内下降 22 mAh 确认方向。功耗窗口剔除边界各两秒，首段另剔除插线样本与拔线后五秒，最终每段含 24–32 个放电样本。

| 播放配置 | 两段均值 (W) | 两段均值的平均 (W) | 两段中位数的平均 (W) |
|---|---:|---:|---:|
| 单路 960×540 | 1.059 / 1.028 | 1.044 | 1.036 |
| 主路 960×540 + 小窗 160×96 | 1.127 / 1.072 | 1.099 | 1.087 |
| 双路 960×540 | 1.142 / 1.357 | 1.249 | 1.126 |

- 本轮低档小窗相对于双路高清的两段均值平均低约 150 mW，两段中位数的平均低约 39 mW。第二段双高清的短时波动显著，单机两次采样不足以确认稳定节电幅度。这些读数覆盖屏幕与系统的整机放电。采样记录与原始 trace 仅保存在本机构建目录。

#### Android 真机 Release 双路功耗对照

- 2026-12-04 在同一台 Android 17 ARM64 真机对照 `e0f0fe8` 与 `6bccb78`。两份隔离 APK 均使用 R8 `8.11.18` 和 Flutter AOT。验签、已安装 APK 摘要、嵌入源码与 96 秒合成 H.264/AAC HLS 片源摘要均已核对。两版共用同一测试界面和原生播放器入口。测试窗口使用相同亮度参数 `0.18` 和固定画面区域，采样窗口两端均报告 60 Hz，电池报告 29.2–29.4 °C。
- 依次运行基线、当前、当前、基线、基线、当前。每段预热约 13 秒，再记录 69.72–70.35 秒。剔除边界各两秒后，每段保留 66–67 个拔线放电样本。全程电荷计数下降 37 mAh，确认该机报告的放电电流方向。Perfetto 八条电源轨在 541 次采样中累计能量均读零，表中功耗由电池电流和电压估算，覆盖整机。

| Release 版本 | 主路 / 小窗实际解码及纹理尺寸 | 三段整机均值 (mW) | 三段均值的平均 (mW) | 三段中位数的平均 (mW) |
|---|---|---:|---:|---:|
| `e0f0fe8` 基线 | 960×540 / 960×540 | 950.3 / 883.5 / 941.7 | 925.16 | 898.87 |
| `6bccb78` 当前版 | 960×540 / 160×96 | 913.6 / 879.5 / 926.6 | 906.57 | 890.04 |

- 当前版整机均值低 18.60 mW（约 2.0%）。三组相邻对照的均值分别下降 36.7、4.0、15.1 mW，中位数差分别为基线减当前版 `+36.6 / -8.1 / -2.0 mW`。六段实际选档符合预期，每路每段渲染 697–704 帧，Media3 解码计数器记录 0 丢帧。功耗收益仅代表本台设备和合成片源这一轮测试，且与段间波动同量级。真实学校录播、GPU 单独功耗和 UI/Raster 帧耗时仍待验证。原始数据与构建校验保存在本地 `build/release-power/`。

### Phase 4B 图书馆 WebView 回收

- 图书馆专项 62 项通过。通过 Headless 平台替身验证两分钟空闲释放、后台释放、内存压力延迟到并发读写完成、新操作重新打开、会话代次变化丢弃迟到结果且旧请求不阻碍新 WebView 回收。现有预约与取消中断用例覆盖无自动写入重试。
- `--changed --base origin/main` 静态分析通过，Flutter 默认 592 通过 / 9 条件跳过，直取专项 23 通过。报告 `report-28db5dfb8f6045e68dc9019400ac35a3.json`。
- Phase 4 审核后，在离线 Android 16 专用模拟器运行 `library_webview_lifecycle_test.dart`。隔离 APK 通过 `:app:assembleDebug --offline -PcampusMediaTest=true` 构建，验包名后用 `flutter drive --use-application-binary` 执行。实测两分钟空闲释放、在途读取期间内存压力延迟回收、Android Home 后释放及恢复前台重建，四个原生 WebView 均由 Android Flutter 插件创建和释放。所有站点响应来自测试拦截，前后台事件由 Android 实际切换。测试约 2 分 3 秒，日志 `build/phase-4-device-webview-prebuilt.log`。
- 恢复普通 APK 时复现同一 AndroidX 依赖冲突，随后将对齐范围补到 Flutter 测试插件和消费该插件的普通 Debug 配置。根任务 `assembleDebug --offline` 与隔离 `:app:compileDebugAndroidTestJavaWithJavac --offline -PcampusMediaTest=true` 均通过。普通 Debug 包回读为 `cn.bucm.campus_schedule`、版本 `0.61 / code21`，未包含测试素材。正常 Release 应用包已重建，最终 Release 运行时依赖图中无 `androidx.test:runner`。

#### Android 真机 WebView 内存驻留

- 基于 `5a47a87` 构建隔离 Debug 包，在 Android 17 ARM64 真机、Android System WebView `157.0.8103.50` 上运行合成座位请求。断言通过，覆盖两分钟空闲销毁、在途读取遇 Flutter 内存压力后延迟销毁、按系统 Home 后销毁、回到前台重新查询和最终 reset。应用及其关联 Chromium renderer 的 PSS 通过 `dumpsys meminfo` 采集，各阶段取三次样本的中位数，Home 前一行仅采一次。

| 采样阶段 | 应用 PSS (MiB) | 关联 renderer PSS (MiB) | 合计 PSS (MiB) |
|---|---:|---:|---:|
| 首次请求前 | 332.85 | 12.45 | 345.30 |
| 首次打开并复用 | 360.18 | 51.83 | 412.01 |
| 空闲销毁后 1–6 秒 | 372.93 | 55.86 | 428.79 |
| 内存压力触发销毁后 1–6 秒 | 374.04 | 57.54 | 431.57 |
| 按 Home 前 | 374.74 | 57.95 | 432.68 |
| 后台销毁后 2–10 秒 | 298.38 | 57.95 | 356.31 |
| 返回前台并重新打开 | 373.10 | 59.12 | 432.22 |
| 最终 reset 后 | 373.70 | 59.11 | 432.80 |

- 空闲销毁后总 PSS 未下降，采样中一直能看到一个关联的 renderer。退后台时总 PSS 下降 76.37 MiB，降幅来自应用进程，renderer PSS 基本持平。前后台状态同时改变，无法从本轮数据分离由 WebView 销毁带来的净内存收益。这是单台设备的一轮合成 Debug 测试，原始采样保存在本机构建目录。

#### Android 真机 Release WebView 长时驻留对照

- 2026-12-04 在同一台 Android 17 ARM64 真机、Android System WebView `157.0.8103.50` 上对照 `e0f0fe8` 与 `b01f1ce`。两份隔离包均启用 R8 `8.11.18` 和 Flutter AOT，已核对精确源码、签名及安装包摘要。通过同一探针调用各版本的 `LibrarySeatReader`，网页与查询响应均为本地合成数据。每版前台空闲观察 5 分钟，重新查询后用另一隔离包的原生窗口覆盖来触发同样的系统后台状态并保持亮屏，再观察 3 分钟。
- 使用 `dumpsys meminfo` 记录应用进程与可归因的 Chromium renderer。每版 14 个时间点，各取 3 次，共 84 次样本。表中各列分别取中位数，单位为 MiB。两版首次请求前的合计 PSS 已相差 6.77 MiB。

| 采样阶段 | 基线应用 | 基线 renderer | 基线合计 | 当前应用 | 当前 renderer | 当前合计 |
|---|---:|---:|---:|---:|---:|---:|
| 首次请求前 | 123.05 | 0.00 | 123.05 | 129.82 | 0.00 | 129.82 |
| 两次请求完成 | 147.40 | 40.29 | 187.68 | 153.70 | 40.23 | 193.93 |
| 前台空闲约 110 秒 | 146.88 | 40.36 | 187.24 | 154.33 | 41.54 | 195.87 |
| 前台空闲约 130 秒 | 146.86 | 40.37 | 187.23 | 155.85 | 43.04 | 198.89 |
| 前台空闲约 300 秒 | 147.66 | 41.65 | 189.31 | 155.99 | 42.56 | 198.55 |
| 退后台约 10 秒 | 97.37 | 40.77 | 138.14 | 100.03 | 44.88 | 144.91 |
| 退后台约 180 秒 | 98.40 | 41.88 | 140.28 | 100.12 | 42.28 | 142.40 |
| 回前台、重新请求前 | 152.94 | 44.10 | 197.04 | 161.44 | 42.28 | 203.72 |

- 当前版在第二次请求完成后约 120 秒销毁第一实例，并在系统进入 `PAUSED` 后销毁第二实例，两次重新查询均成功。基线四次查询均复用第一实例，最终由探针显式销毁。两版在所有首次打开后的采样点均有一个关联 renderer。当前版的合计 PSS 在空闲 5 分钟和后台 3 分钟时分别高 9.24 MiB 和 2.12 MiB，本轮没有观测到 PSS 优势。基线复用分别耗时 5 ms 和 16 ms，当前版重建分别耗时 80 ms 和 68 ms，各为一次合成请求。结果范围为一台设备的一轮 Release 对照，原始数据与构建记录保存在本地 `build/release-webview/`。

### 性能优化全分支收尾

- 四阶段覆盖持续背景与选座画布、主壳与周表的更新范围、大 JSON 与 Android Release 裁剪实证，以及 HLS 辅流与 WebView 生命周期。功能源码为 `d5cb0663ed458909f7ddf1a21b3fad5405c032f3`。
- 在干净的功能提交上运行 `python scripts/check.py --all --flutter C:/studentsAPP/build/toolchain/flutter/bin/flutter.bat`，27 个宿主步骤通过。静态分析无问题，Flutter 默认 592 通过 / 9 条件跳过，直取专项 23 通过。报告 `report-0884eebbcffa4753a666180bff4a9a03.json`。
- 整轮优化在真机对照 `8b525e9`，Phase 4 的独立对照使用 `e0f0fe8`。整轮界面和大档案已有 60 Hz 与 90 Hz 的同档对照，首页已补 90 Hz GPU 频率驻留。120 Hz 应用端对照、其他场景 GPU 驻留及单独 GPU 功耗仍待验证。[真机 Release 界面与大档案对照](#android-真机-release-界面与大档案对照) · [高刷新率补测](#android-真机-release-高刷新率补测)
- HLS 对照。先用隔离设备测试验证同步与播放控制，再用包含高低两档且由用户授权的样本核对辅流选档、主画面升档、单档回退，并比较双路解码帧耗时、带宽和纹理内存。图书馆在同一设备对比请求完成、空闲到期、退后台及重入后的进程 PSS 和响应时间，核对在途预约或取消的结果只处理一次。

#### Android 真机 Release 界面与大档案对照

- 2026-12-04 用同一台 Android 17 ARM64 真机对照 `8b525e9` 与 `e067d7d`。两份隔离包均启用 R8 `8.11.18` 和 Flutter AOT，精确源码、签名、安装摘要和探针源码一致性已核对。探针使用同一亮度参数 `0.18`、浅色主题和合成夹具。首页及课表使用真实 `CampusApp`，每轮通过课表按钮完成 24 次切周，座位平面图使用 256 个合成座位并完成 10 次双指手势。加载阶段使用生产加载组件。档案阶段调用各版本的课表仓储和录播档案仓储，在测试包私有目录对已有文件重复覆盖写入并回读，各 8 次。普通 Release 产物已恢复并验签。
- 三个请求档位共完成 12 套、72 个场景，采到 34,559 个 Flutter `FrameTiming`。下表主结果只取请求 60 Hz 的四套，顺序为基线、当前、当前、基线，各两轮，24 个场景的起止采样均为 60 Hz，电池报告温度为 33.0–33.6 °C。请求 90 Hz 的场景中，22 个起止均为 60 Hz、1 个均为 120 Hz、1 个由 120 Hz 变为 60 Hz。请求 120 Hz 的 24 个场景起止均为 60 Hz，因此这两组未形成可重复的高刷新率对照。

| 界面场景 | UI p50/p95/p99，基线 → 当前 (ms) | Raster p50/p95/p99，基线 → 当前 (ms) | UI 或 Raster 超 16.67 ms |
|---|---|---|---:|
| 首页稳态 | 0.32 / 0.76 / 1.55 → 0.32 / 0.79 / 1.86 | 13.00 / 20.13 / 22.71 → 8.12 / 15.96 / 17.67 | 27.6% → 2.3% |
| 课表切周 | 0.36 / 58.67 / 149.12 → 0.36 / 58.13 / 205.08 | 15.67 / 25.22 / 32.23 → 9.81 / 20.07 / 26.85 | 45.5% → 15.2% |
| 座位图双指缩放 | 21.75 / 49.18 / 57.34 → 1.65 / 3.59 / 7.98 | 5.37 / 15.61 / 24.24 → 6.85 / 15.79 / 19.32 | 71.6% → 3.7% |
| 加载动效 | 0.58 / 1.44 / 2.35 → 0.26 / 0.65 / 2.10 | 2.44 / 4.33 / 5.89 → 2.28 / 4.61 / 6.26 | 0% → 0% |

| 大档案场景 | JSON 字节 | 读取中位耗时 (ms) | 覆盖写入中位耗时 (ms) | 持续绘制期间的最长帧间隔 (ms) |
|---|---:|---:|---:|---:|
| 4,200 条课表记录 | 1,493,456 | 189.66 → 184.14 | 333.08 → 402.54 | 350.04 → 216.74 |
| 6,000 条录播记录 | 2,720,017 | 118.18 → 114.02 | 341.49 → 306.71 | 483.39 → 216.73 |

- 当前版的座位图缩放 UI p95 明显改善，首页和课表的 Raster p95 下降，切周 UI p99 由 149.12 ms 升至 205.08 ms。两个大档案场景的最长帧间隔缩短，课表覆盖写入的墙钟耗时增加。超预算比例按 Flutter 报告的帧统计，实际显示的掉帧和单独 GPU 功耗仍待测。原始逐帧数据、各档位汇总和构建证据保存在本地 `build/release-ui/`。

#### Android 真机 Release 高刷新率补测

- 2026-12-04 在同一台 Android 17 真机复用并重新核对 `8b525e9` 与 `e067d7d` 两份隔离 Release APK 的安装摘要。两版复用上述亮度、合成数据和场景。临时同步设备与厂商刷新率偏好，关闭动态切换并选择 90 Hz 固定模式。正式顺序为基线、当前、当前、基线，共 24 个场景、16,240 个 Flutter `FrameTiming`。每个场景的应用刷新率起止采样及启动后按约 1 秒间隔取得的 331 次面板模式采样均为 90 Hz。电池报告温度为 31.8–32.4 °C，测试结束后回读确认原显示偏好已恢复。

| 90 Hz 界面场景 | UI p95 / p99，基线 → 当前 (ms) | Raster p95 (ms) | UI 或 Raster 超 11.11 ms |
|---|---|---:|---:|
| 首页稳态 | 0.32 / 0.37 → 0.61 / 0.73 | 11.86 → 8.52 | 16.3% → 0.6% |
| 课表切周 | 6.88 / 95.72 → 8.23 / 191.43 | 21.47 → 16.75 | 57.7% → 18.9% |
| 座位图双指缩放 | 42.95 / 55.67 → 2.57 / 8.08 | 14.00 → 14.39 | 89.1% → 11.8% |
| 加载动效 | 0.68 / 0.79 → 0.43 / 0.50 | 2.65 → 2.55 | 0% → 0% |

| 90 Hz 大档案场景 | 读取中位耗时 (ms) | 覆盖写入中位耗时 (ms) | 持续绘制期间的最长帧间隔 (ms) |
|---|---:|---:|---:|
| 4,200 条课表记录 | 200.51 → 254.92 | 347.16 → 331.86 | 322.13 → 188.40 |
| 6,000 条录播记录 | 112.04 → 107.99 | 289.93 → 316.14 | 377.82 → 233.11 |

- 90 Hz 再次观察到座位图 UI 与首页 Raster 改善，切周 UI p99 升高。两种档案的最长帧间隔均缩短，课表读取和录播覆盖写入中位耗时增加。帧预算按 Flutter 报告的帧统计，实际呈现掉帧仍待核对。原始逐帧数据、面板模式采样及汇总保存在本地 `build/release-ui/`。
- 120 Hz 诊断短跑使用 `8b525e9` 与 `d552bbe` 重新构建隔离探针。`d552bbe` 相对 `e067d7d` 仅有文档变更，两份探针都显式向 Flutter 原生 Surface 请求 120 Hz。两版共 65 次面板模式采样都为 120 Hz。应用侧首页开始时为 120 Hz，结束时为 60 Hz，其余五个场景两端均为 60 Hz，加载动效实际报告帧率也约为每秒 60 帧。该条件未形成应用端 120 Hz 对照。两份原测试包随后恢复并核对安装摘要，普通 Release 产物恢复并验签。短跑证据保存在本地 `build/release-ui-120/`。[Android 应用与面板刷新率口径](https://android.googlesource.com/platform/frameworks/base/+/android-17.0.0_r1/services/core/java/com/android/server/display/DisplayManagerService.java)
- 90 Hz 首页另用原隔离包按基线、当前、当前、基线采集四轮 Perfetto `power/gpu_frequency`。每轮从同一 11 秒首页稳态场景中截取 6 秒窗口，按频率变化之间的时长累计驻留。应用和面板采样均保持 90 Hz。窗口内共 185 条频率变化事件，起止内核丢样计数无增加，电池报告温度为 31.0–32.2 °C。时间加权平均频率为 **786.6 → 633.0 MHz**，降低约 19.5%。基线两轮分别为 785.0、788.1 MHz，主要驻留 826 MHz。当前两轮分别为 636.3、629.8 MHz，主要驻留 646 MHz。这是四个首页短窗口内的整机 GPU 频率证据，单独 GPU 功耗与其他场景驻留仍待测。设备的原显示偏好已再次回读确认恢复。[Perfetto GPU 采样说明](https://perfetto.dev/docs/data-sources/gpu#gpu-frequency)

#### 切周首帧补修

- 复算既有真机样本，相邻 Flutter 帧起点间隔 p99 在 60 Hz 为 166.5 → 233.1 ms，在 90 Hz 为 111.0 → 210.8 ms。模拟器 Profile 里，`8b525e9` 与 `3735a46` 的最慢 24 帧均对应每次切周后的首帧，隐藏「今日」页的 `nextOccurrences` 分别出现在 63/301 和 64/297 个首帧 CPU 样本中。两版真机差距未在模拟器复现，真机额外尾部开销的来源待确认。
- 把周次与星期放入主壳持有且仅课表页订阅的日期状态。周次切换、星期选择和回到「本周」各自更新日期状态，学期与示例流程仍重置周次，周/日模式仍协调顶栏与滚动控制器。新增回归在 `3735a46` 的旧实现会重建隐藏「今日」页，修复后通过。精确旧提交也复现了浅深色顶栏用例点不到屏幕外「周二」的问题，测试现只滚动星期栏后命中周二，继续验证日视图顶栏变化。
- `python scripts/check.py --changed --base 3735a46 --flutter <本机 Flutter>` 的静态分析和 20 套合成测试通过，共 278 项。报告 `report-e1439bde64d4451fb9809c396a459768.json`。
- Android 16 Pixel 8 模拟器以 60 Hz、Impeller OpenGLES 运行隔离 Release 对照。旧包为 `e067d7d`，相对 `3735a46` 仅差文档。修复包从 `3735a46` 的隔离工作树构建，唯一应用源码差异为与本分支逐字节匹配的 `app_shell.dart`。两包复用同一探针，核对 R8、Dart AOT、签名和安装摘要。基线、修复、修复、基线各轮验证 24 次切周，共 2,763 个场景帧样本。UI p99 为 **40.0 → 28.9 ms**，最大 UI 耗时为 61.0 → 42.3 ms。相邻 Flutter 帧起点间隔 p99 均为 50.0 ms，最大值为 83.3 → 50.0 ms。原始帧数据保存在本地 `build/week-fix-release/`，补修后的真机 60/90 Hz 结果待复测。

#### 周模式隐藏日表补修

- `6a89ac3` 的 `ScheduleTabPage` 在构造周、日子树前已经筛选当前日课程，构造日子树时展开冲突行。`ScheduleModeTransition` 随后使用 `Offstage` 隐藏日表。基线合成夹具实际记录到选中日调用 `Course.occursOn` 两次、其余六天各一次。日志保存在本地 `build/schedule-hidden-day/baseline-scan.log`。
- 日模式才构造并更新日表。切回周模式时保留上次日表用于出场及滚动状态保持。再进入日模式时，首个可见帧使用选中日、课程和学校时钟的最新快照。周／日转场仍沿用公共时长、曲线和材质降级。
- 合成计数覆盖初始周模式、连续切周、回到本周及打开过日表后再次切周，每次均只记录周网格每个日期一次筛选。首帧断言覆盖最新日期、替换后的课程、当前时钟及冲突，另核对出场画面、点击与无障碍隔离、快速反向、减少动画和滚动位置。
- 用最终夹具在隔离的 `6a89ac3` 副本复跑三项新用例，重复扫描与常规动效下的首帧断言失败，减少动画用例通过。旧版首个可见帧内层课程淡入透明度约为 `0.089`，改后为 `1.0`，周／日外层转场继续负责淡入。基线日志 `build/schedule-hidden-day/baseline-final-fixture.log`。
- 具名运行 `schedule_motion`、`week_grid`、`week_stack`、`weekday_tabs`、`course_interaction`、`recording_badge`、`atmosphere` 七个 Flutter 测试文件，83 项通过。`python scripts/check.py --changed --base 6a89ac3 --flutter <本机 Flutter>` 的静态分析、42 套默认测试（444 通过、9 条件跳过）及两套直取测试（23 通过）通过，报告 `report-97f241136e93435f97925d7c6e12f221.json`。文档检查验证 403 个本地链接目标，`git diff --check` 通过。
- 主审复核了基线失败日志、影响集合报告与转场调用，并在当前工作树独立复跑 `schedule_motion_test.dart`，19 项通过。用户审核通过后，在干净的 `fa008e8` 上执行 `scripts/check.py --all`：静态分析无问题，Flutter 默认 596 项通过、9 项条件跳过，直取专项 23 项通过。报告 `report-42625c229c10414080eb12ccb175198c.json`。本次验证使用宿主合成数据。真机切周帧耗时、周／日切换实看及 TalkBack 待验。

- 后续生命周期返工：日表仅保留至出场动画结束，减少动态时同步释放。宿主回归同时检查旧元素卸载、周模式替换课表、再次进入及滚动恢复。在 ac27ecc 基线上复现失败，集成后课表动效 19 项通过。

#### 最近访问周布局缓存

- 课表页按课程快照隔离，按周一日期和显示天数缓存三个近期布局。复用原有冲突分组和相邻配色计算，课程列表替换即清空缓存，离场网格不能回填旧快照。
- 合成回归按日期统计筛选次数：首次访问七天各一次，命中时零次，被淘汰的周重新计算。另覆盖课程替换和五／七天切换。课表动效、网格及冲突堆叠三套共 35 项通过。首次与往返的真机帧耗时待测。

#### 录播进度存盘去重

- 每个播放会话绑定一条录播和仓储代次。成功保存后复用已写位置与时长，位置按有效时长截断；数值相同时跳过仓储调用。在途写入完成后重新检查最新变化，清除账号会话后旧代次无法回写。
- 合成计时器下，已保存两次后暂停一分钟，基线累计进入仓储 14 次，修复后保持 2 次。检查拖动、退出最终位置、时长变化、写失败以及清除会话时的在途写入。两项去重用例在基线上失败，修复后录播进度专项 23 项通过。该结果为宿主调用计数，真机 I/O 和功耗未测。

#### 录播播放器收窄状态更新

- 状态采样仍为 400 ms。纯位置更新驱动进度条，显示秒数变化时更新时间文本。页面按可见播放状态重建，画面抽屉独立监听画面列表与选中项，续播提示只响应续播状态变化。主画面滑动与十秒快进、快退在操作时读取最新位置。
- 带录播进度会话的合成测试在旧版复现了秒数相同时时间控件重建。修复后核对页面、纹理、操作按钮、手势组件和全屏画面抽屉在纯位置更新时保持原实例，并检查进度条、时间变化、快进和两次滑动跳转。主辅画面切换仍刷新抽屉。真机 CPU 时间和功耗待测。

- 录播进度、全屏、横滑和滑块预览专项 45 项通过。按改动检查中静态分析通过，默认测试 461 项通过、7 项条件跳过，直取专项 23 项通过。报告：report-a39cd52e9a204cdbb5f31a9d16984182.json。

#### 今日焦点课程查询

- 今日页直接查询最早尚未结束的课程分段，课程实例缓存已解析周次。遇到同刻最早的多个分段时沿用完整查询的排序结果。学期内找课、今日时间线和冲突计数沿用原入口。
- 四组课表专项共 48 项通过，覆盖分段结束、单双周、非顺序周次、同刻最早的长候选列表、跨北京时间午夜和学期边界。

- 独立生成的 960 次合成查询中，新旧查询的课程、分段和日期一致。一个 30 周、每周两个授课分段的样本在第一段刚结束时，结束时间读取次数从 60 降至 2。该计数反映查询工作量，真机耗时待测。

- 按改动检查中静态分析通过，默认测试 506 项通过、9 项条件跳过，直取专项 23 项通过。报告为 report-c70c7041000e4add842ec96b8ada385e.json。

#### 课表覆盖保存复用备份字节

- 旧课表按上限读取并解码，经过领域校验后用同一份原始字节原子写入备份。大文件沿用后台 Isolate 解码。原子文件和课表恢复专项 13 项通过，覆盖写入失败时保留原文件、schema 1 旧文件带 BOM 与换行时逐字节备份，以及损坏保全、备份恢复和清空。旧版的逐字节断言在 BOM 处失败。
- Windows Flutter 合成对照使用同一份 4,200 条课程、1,539,284 字节的课表。按基线、新版、新版、基线顺序启动四次测试进程，各热身 3 次后测 9 次覆盖保存。两次基线的中位耗时为 130.8、141.3 ms，新版为 126.1、117.5 ms。进程峰值 RSS 约为基线 267.2–267.3 MiB、新版 270.2–271.3 MiB，含 Flutter 测试进程开销。
- 分环节探针的两轮中位耗时范围如下。旧文件读取与解码为 25.0–33.3 → 25.2–32.5 ms，领域校验为 69.0–70.8 → 69.8–74.3 ms，备份读旧文件为 4.8–5.0 → 0 ms，备份写入为 7.5–11.4 → 5.0–32.1 ms，主文件写入为 22.3–23.1 → 18.7–53.9 ms。各环节单独测量，磁盘写入有波动。真机耗时与内存待测。


- 按改动检查中静态分析通过，默认测试 575 项通过、9 项条件跳过，直取专项 23 项通过。报告为 report-ae1979e66aba4c2882260f7eb4eed0f2.json。

#### 大录播目录保存复用序列化

- 保存时将校验后的归档序列化一次，供匹配的旧入口和新入口复用。保留同学期规范化全名及单来源 ID 两种匹配规则、旧档逐条校验和账号代次提交保护。录播专项共 37 项通过，覆盖 schema 1 升级、多入口更新、异学期和不同名称隔离、非匹配损坏条目拒绝整次保存，以及读取旧目录后清除账号时拒绝旧代次提交并清理暂存文件。
- Windows Flutter 对照使用 60 份旧档、6,000 条合成录播、1,376,914 字节的目录。按基线、新版、新版、基线启动四轮进程，每轮热身 3 次并测 9 次覆盖保存。两轮基线的中位耗时为 117.84、120.89 ms，两轮新版为 112.40、115.75 ms。20 个匹配旧入口和一个新入口将校验后的归档序列化从 21 次降到 1 次。
- 独立分段探针中，重建 60 份旧档的中位耗时为 75.11–78.22 ms。序列化 21 次为 0.616–0.792 ms，序列化一次为 0.035–0.051 ms。每个环节单独计时，真机耗时待测。


- 按改动检查中静态分析通过，默认测试 491 项通过、9 项条件跳过，直取专项 23 项通过。报告为 report-509d70ba181645aab1d3bbd54dfa1640.json。

#### 持续背景动效调度测量

- 在干净的 457ab43 上测量真实 QuietBackdrop 的默认「柔和弥散」组件。宿主 widget 探针使用固定 390 × 844 逻辑像素，前景无其他动画，按指定帧间隔注入 vsync。每组热身 2 秒，稳态与减少动态各记录 3 个 1 秒窗口。稳态中每帧只观测到一个待执行回调，背景绘制使用对应 RepaintBoundary 的调试计数，并核对外层边界在测量期间未重绘。

| 模拟 vsync | 稳态每秒回调 | 稳态每秒背景绘制 | 减少动态每秒回调／绘制 | 切页后首秒背景绘制 |
|---|---:|---:|---:|---:|
| 60 Hz | 60 | 30 | 0／0 | 47 |
| 90 Hz | 90 | 30 | 0／0 | 64 |
| 120 Hz | 120 | 30 | 0／0 | 81 |

- 切页前后相位连续，采样峰值约 1.90 倍，之后回到 1.0 倍和每秒 30 次绘制。九项合成探针全部通过。宿主计数描述 Flutter 的回调与绘制，实际设备刷新率和 GPU 光栅次数另计。
- Android 16 x86_64 Pixel 8 模拟器使用 Impeller OpenGLES 和 60 Hz，安装摘要核对为现有隔离 Release 首页探针 e067d7d。该提交与当前分支的背景控件、绘制节奏和主题参数相同。三轮首页稳态各取约 6 秒窗口，用调度计数器采到 Android 主线程 CPU 时间 318.4、337.0、352.9 ms，Flutter Raster 线程 1,487.1、1,553.4、1,575.0 ms。各轮约 11 秒首页场景收到 660–661 个 FrameTiming。运行中未出现独立 Flutter UI 线程，因此主线程数据不能细分到 Dart 背景回调。
- 本轮形成调度基线，未改应用代码。后续若试验按需调度，应保留稳态相位、交互当帧响应和切页加速，再以真机配对测线程 CPU 与功耗。宿主探针日志和模拟器汇总保留在本地 build/checks/。


#### 全部学期成绩长列表测量

- 基线 a731bbe。合成会话从真实课程成绩页面手动查询「全部学期」，每次发布 47、100、200 或 400 条本地生成的记录。Flutter 宿主探针在 390 × 844 逻辑像素、浅色、1.0 倍字下热身一轮，随后轮转四种规模的位置，各测四次。每轮校对了全部卡片的课程顺序、计数、最后一项可达、仅一次手动查询及离开时会话销毁。
- 首次布局耗时取成绩发布后到完成构建及布局的首次 pump。滚动使用 12 次等距 96 dp 位移加完整 pump。表中滚动分位来自每种规模的 48 个步长样本，计时包含宿主 Flutter 测试绑定开销。

| 合成记录 | 首次挂载卡片 | 视口子树 RenderObject | 首次构建布局中位数 | 每步滚动中位数 / p95 |
|---|---:|---:|---:|---:|
| 47 | 47 | 2,847 | 107.7 ms | 13.4 / 22.3 ms |
| 100 | 100 | 5,937 | 234.1 ms | 28.1 / 38.8 ms |
| 200 | 200 | 11,762 | 459.4 ms | 55.6 / 117.1 ms |
| 400 | 400 | 23,412 | 1,010.8 ms | 105.4 / 183.1 ms |


- Android 16 x86_64 模拟器使用 60 Hz、Impeller OpenGLES。隔离 Release 探针已核对 AOT、R8 8.11.18、签名、安装摘要和内嵌 a731bbe SHA。仅用合成会话触发真实成绩页手动查询。先用 47 条热身，再以三种顺序重复四个规模。每次首帧后等距滚动约 5,486 dp，动画目标时长 1.1 秒。下面首帧取三次中位数，滚动取三轮 FrameTiming 的 p95。相邻帧起点间隔描述 Flutter 报告的帧间距。

| 合成记录 | 首帧 Flutter UI 构建 | 首帧总跨度 | 滚动样本数 | 滚动 UI / Raster p95 | 滚动帧起点间隔 p95 |
|---|---:|---:|---:|---:|---:|
| 47 | 20.9 ms | 28.7 ms | 204 | 3.8 / 16.7 ms | 16.7 ms |
| 100 | 35.1 ms | 44.2 ms | 198 | 9.2 / 16.3 ms | 16.7 ms |
| 200 | 109.0 ms | 128.3 ms | 159 | 18.8 / 23.1 ms | 33.3 ms |
| 400 | 256.1 ms | 267.5 ms | 102 | 30.8 / 28.7 ms | 50.0 ms |

- 宿主和 Release 测量均显示，首帧挂载全部卡片推高了首次布局开销，200 条起滚动 p95 超过模拟器的 16.7 ms 帧预算。后续设计可让独立页和固定底栏成绩页共用按需构建的列表，复核来源顺序、筛选、各成绩字段、最后一项可达及无障碍朗读顺序。当前提交只登记测量。测试结果仅反映合成数据和模拟器，真机帧耗时待测。探针日志和逐帧数据保留在本地 build/checks/。


#### 成绩列表按需构建

- 独立和嵌入成绩页共用原有滚动容器。成绩卡按视口构建，保留学校顺序、卡片字段、筛选、打开官方页、结果说明和原间距。结果首尾及查询控件独立于成绩语义索引。无障碍滚动使用实际成绩总数。
- 两项合成回归分别覆盖 200 条独立页和 400 条嵌入页，检查首次仅挂载少量记录、首条可操作、原始索引、顺序、末条及页脚可滚动抵达。既有查询、切换学期或线路、离页作废及共享考试和体测入口纳入回归。
- 用 4b 同一份 390 × 844 宿主探针重复四种记录量，各四轮。改后四种规模首帧都只挂载 5 张卡片、410 个视口子树 RenderObject。原版四种规模分别挂载 47、100、200 和 400 张。400 条首次构建布局中位数由 1,010.8 降至 36.1 ms，12 步等距滚动合并 p95 由 183.1 降至 17.7 ms。该耗时包含测试绑定开销。16 次数据和顺序检查均通过。
- 在同一台 Android 16 x86_64、60 Hz、Impeller OpenGLES 专用模拟器上，于宿主检查结束后先测候选再紧接着复测基线。两份隔离 Release APK 均核对签名、本机与安装摘要及源码身份。基线是 `a731bbe`，隔离候选包在其上加入三份生产 Dart 变更，构建后的工作树生产源码差异仅为 Dart 格式化。探针仅调整首帧挂载断言，两版使用同一份合成数据、计时方式与滚动流程，每种规模各三轮、每轮滚动约 5,486 dp。原始逐帧记录在本地 `build/checks/grade-list-lazy-{baseline,candidate}.jsonl`。

| 合成记录 | 首帧挂载卡片（基线 → 候选） | 首帧 UI 构建中位数 | 滚动 UI p95 | 滚动 Raster p95 | 滚动帧起点间隔 p95 |
|---|---:|---:|---:|---:|---:|
| 47 | 47 → 5 | 29.77 → 2.05 ms | 8.21 → 1.41 ms | 21.42 → 22.34 ms | 33.33 → 16.67 ms |
| 100 | 100 → 5 | 59.58 → 2.54 ms | 19.35 → 1.35 ms | 27.08 → 19.78 ms | 33.33 → 16.67 ms |
| 200 | 200 → 5 | 146.22 → 2.54 ms | 36.74 → 2.10 ms | 25.96 → 17.07 ms | 50.00 → 16.67 ms |
| 400 | 400 → 5 | 331.50 → 2.69 ms | 70.11 → 1.74 ms | 43.30 → 21.28 ms | 83.33 → 16.67 ms |

- 400 条的首帧总跨度中位数从 338.61 降至 11.44 ms。47 条样本的滚动 Raster p95 增加 0.92 ms。基线绝对耗时在不同时段有波动，表中只比较同一时段紧接采集的两组数据。物理设备帧耗时及高刷新率表现待测。
- 成绩、考试、体测和固定底栏专项共 43 项通过。影响范围检查通过，文档链接有效、Flutter 静态分析无问题、默认合成测试 289 项通过。报告 `report-ebc97098233240de9eaf72b83ff05031.json`。

##### Android 真机 Release 成绩列表对照

- 2026-12-04 在同一台 Android 17 ARM64 真机，按 60、90、120 Hz 顺序对照按需构建前的 `09b3c54` 与实现提交 `30119b0`。两版使用独立包名和同一探针，验证了 R8 8.11.18、Flutter AOT、签名、内嵌源码及已安装 APK 摘要。隔离包通过手机系统安装器安装。
- 使用独立成绩页的「全部学期」入口与合成会话。两版在每档各热身一次，对 47、100、200、400 条各测三轮，合计 72 组有效样本。每轮发布成绩后取首个 Flutter FrameTiming，再以约 1.1 秒滚动 5,216 dp。60 和 120 Hz 先跑基线，90 Hz 先跑候选。电池报告温度为 27.6–29.3 °C。
- 面板共采样 103 次，应用报告刷新率共采样 156 次，均匹配各自请求档位。四种规模的基线首帧挂载全部记录，候选均挂载 4 张卡片。滚动统计汇总 4,614 个 Flutter FrameTiming，帧起点间隔按相邻 Flutter 帧计算。

| 实测刷新率 | 合成记录 | 首帧 UI 构建中位数（ms） | 首帧总跨度中位数（ms） | 滚动 UI p95（ms） | 滚动 Raster p95（ms） | 滚动帧起点间隔 p95（ms） |
|---|---:|---:|---:|---:|---:|---:|
| 60 Hz | 47 | 91.61 → 20.46 | 101.20 → 31.63 | 18.34 → 5.03 | 11.32 → 10.67 | 33.35 → 16.67 |
| 60 Hz | 100 | 246.29 → 8.16 | 256.49 → 14.46 | 32.43 → 4.92 | 13.90 → 10.40 | 66.56 → 16.68 |
| 60 Hz | 200 | 286.27 → 20.68 | 291.97 → 30.61 | 62.49 → 4.82 | 20.81 → 10.47 | 99.93 → 16.67 |
| 60 Hz | 400 | 801.64 → 20.96 | 807.56 → 31.65 | 103.65 → 4.92 | 29.19 → 10.14 | 166.80 → 16.67 |
| 90 Hz | 47 | 84.20 → 21.65 | 90.08 → 31.78 | 17.46 → 4.01 | 12.59 → 10.97 | 33.30 → 11.12 |
| 90 Hz | 100 | 141.26 → 22.55 | 148.07 → 32.69 | 29.46 → 3.04 | 11.67 → 10.58 | 55.53 → 11.12 |
| 90 Hz | 200 | 423.73 → 13.17 | 430.26 → 21.44 | 43.60 → 2.88 | 20.44 → 9.79 | 77.70 → 11.11 |
| 90 Hz | 400 | 447.43 → 16.31 | 451.23 → 26.42 | 92.52 → 2.45 | 24.02 → 9.70 | 155.37 → 11.11 |
| 120 Hz | 47 | 82.07 → 11.98 | 87.59 → 18.60 | 15.13 → 2.60 | 9.19 → 8.13 | 33.30 → 8.33 |
| 120 Hz | 100 | 211.30 → 12.11 | 217.43 → 20.38 | 27.51 → 2.72 | 9.92 → 7.66 | 49.96 → 8.33 |
| 120 Hz | 200 | 261.22 → 12.51 | 266.11 → 22.38 | 55.91 → 2.39 | 21.91 → 7.67 | 99.79 → 8.33 |
| 120 Hz | 400 | 687.41 → 12.89 | 692.44 → 22.36 | 102.57 → 2.06 | 22.08 → 7.15 | 166.43 → 8.33 |

- 三档、四种规模的表内五项指标均降低。候选版的滚动帧间隔 p95 分别为 16.67–16.68、11.11–11.12、8.33 ms。上述结果覆盖同一真机的合成独立页与固定滚动场景，外推到其他设备或实际屏幕呈现仍需对应测量。[固定底栏入口对照](#android-真机-release-固定底栏成绩列表对照)。手机原显示设置已回读确认恢复。原始逐帧数据、档位采样和汇总保存在本地 `build/grade-physical/run-20261204-193739/`。

##### Android 真机 Release 固定底栏成绩列表对照

- 2026-12-04 在同一台 Android 17 ARM64 真机对照 `09b3c54` 与 `30119b0`，按 60、90、120 Hz 顺序请求。两份固定底栏隔离 APK 使用同一探针，核对了 Flutter AOT、R8 8.11.18、签名、内嵌源码和已安装 APK 摘要。
- 预置「成绩」为第三席，通过实际底栏控件选中嵌入成绩页。探针确认选中状态、页面处于活动状态，以及切入时零连接、零查询、零认证。每轮调用一次连接和一次「全部学期」查询，发布合成结果后记录首帧，再用页面自己的控制器在约 1.1 秒内滚动 5,216 dp。每档每版热身一次，47、100、200、400 条各测三轮。60 Hz 先跑基线，90 Hz 先跑候选。
- 60、90 Hz 共 48 组有效样本。面板采样 82 次、应用采样 104 次均匹配各自档位，滚动共采到 2,636 个 Flutter FrameTiming，电池报告 29.1–30.6 °C。基线首帧挂载全部记录，候选版各规模均挂载 4 张卡片。

| 实测刷新率 | 合成记录 | 首帧 UI 构建中位数（ms） | 首帧总跨度中位数（ms） | 滚动 UI p95（ms） | 滚动 Raster p95（ms） | 滚动帧起点间隔 p95（ms） |
|---|---:|---:|---:|---:|---:|---:|
| 60 Hz | 47 | 54.27 → 11.56 | 62.00 → 25.32 | 17.04 → 5.10 | 10.45 → 13.07 | 33.38 → 16.67 |
| 60 Hz | 100 | 263.24 → 5.88 | 283.15 → 11.67 | 29.92 → 5.89 | 14.74 → 14.82 | 66.61 → 16.67 |
| 60 Hz | 200 | 297.35 → 18.62 | 311.25 → 30.15 | 68.28 → 6.04 | 19.66 → 12.44 | 133.48 → 16.67 |
| 60 Hz | 400 | 849.29 → 8.67 | 856.12 → 16.86 | 134.43 → 4.81 | 17.60 → 12.59 | 216.72 → 16.67 |
| 90 Hz | 47 | 65.09 → 9.87 | 73.02 → 16.46 | 18.05 → 2.97 | 13.16 → 11.02 | 33.29 → 11.11 |
| 90 Hz | 100 | 256.76 → 9.74 | 269.66 → 20.48 | 31.06 → 3.38 | 13.87 → 11.63 | 55.50 → 11.11 |
| 90 Hz | 200 | 427.39 → 15.10 | 434.45 → 27.67 | 63.51 → 3.21 | 24.26 → 13.32 | 111.11 → 11.11 |
| 90 Hz | 400 | 872.18 → 15.42 | 879.27 → 27.12 | 147.55 → 3.64 | 18.59 → 15.09 | 244.48 → 22.15 |

- 所有已配对规模的首帧构建、首帧总跨度、滚动 UI p95 和帧起点间隔 p95 均降低。滚动 Raster p95 在 60 Hz 的 47 条（10.45 → 13.07 ms）、60 Hz 的 100 条（14.74 → 14.82 ms）上升。90 Hz 的 400 条候选样本，帧起点间隔 p95 为 22.15 ms，约两个刷新周期。帧起点间隔来自 Flutter，实际呈现需另行测量。

**120 Hz 请求诊断**

- 首次请求后，使用 120.00001 Hz 的面板模式与下限、120.1 Hz 的上限复测。两次请求的 81 次面板采样均为 120 Hz，应用报告 99 次 60 Hz 和 5 次 120 Hz。各轮结果发布和滚动阶段均未形成起止稳定在 120 Hz 的配对，候选版 400 条滚动帧间隔中位数也约为 16.65 ms，因此诊断数据不计入 120 Hz 性能对照。

| 120 Hz 请求 | 面板 120 Hz 次数 | 应用报告 120 Hz 次数 | 应用报告 60 Hz 次数 | 400 条候选滚动帧间隔中位数 |
|---|---:|---:|---:|---:|
| 首次请求 | 41 | 3 | 49 | 16.65 ms |
| 精确档位复测 | 40 | 2 | 50 | 16.66 ms |

- 两次测试结束后均回读确认恢复原显示设置。原始逐帧数据、档位采样和汇总保存在本地 `build/grade-dock-physical/run-20261204-195636/` 和 `build/grade-dock-physical/run-20261204-200437/`。

**120 Hz 回落定位与补测**

- 2026-12-04 在同一台 HyperOS 4、Android 17 真机复现。原隔离包在成绩查询阶段报告 60 Hz 时，内屏面板模式与 SurfaceFlinger 的全局渲染速率仍为 120 Hz，测试窗口也持续请求 120 Hz。系统公开转储没有显示这两个包被列为默认游戏，具体限频组件尚未确定。
- 将原 `gradedockbase`／`gradedockcurrent` 更换为先前独立成绩页对照使用的隔离包名 `gradebase`／`gradecurrent`，保留固定底栏入口、合成数据、页面脚本、窗口请求和同一源码提交。APK 内 Flutter AOT 库、引擎库及 Android DEX 逐项摘要一致，两组安装包分别核对摘要。新包名让两版应用稳定报告 120 Hz。随后切回两个原包名，各取 47、100 条的查询和滚动样本，12 次面板采样仍为 120 Hz，8 次应用采样全部回到 60 Hz。此次处理定位并解决了当前设备上这组隔离包的测量阻塞。
- 补测的 24 组固定底栏样本使用相同四个规模，每版每种规模三轮。41 次面板和 52 次应用采样全部匹配 120 Hz，汇总 1,880 个滚动 FrameTiming。滚动距离 5,216 dp，约 1.1 秒，电池报告 30.7–31.7 °C。首帧基线挂载全部成绩，候选版四种规模均挂载 4 张。

| 120 Hz 合成记录 | 首帧 UI 构建中位数（ms） | 首帧总跨度中位数（ms） | 滚动 UI p95（ms） | 滚动 Raster p95（ms） | 滚动帧起点间隔 p95（ms） |
|---|---:|---:|---:|---:|---:|
| 47 | 51.43 → 13.98 | 57.22 → 24.81 | 13.34 → 2.52 | 8.38 → 8.57 | 24.98 → 8.34 |
| 100 | 254.21 → 12.36 | 264.43 → 22.81 | 45.79 → 2.59 | 18.26 → 8.56 | 83.25 → 8.34 |
| 200 | 327.49 → 19.59 | 335.24 → 36.77 | 76.68 → 2.93 | 21.74 → 8.72 | 133.12 → 8.34 |
| 400 | 897.27 → 12.83 | 903.99 → 21.80 | 132.01 → 2.81 | 30.46 → 10.22 | 224.85 → 8.34 |

- 47 条的 Raster p95 小幅增加 0.19 ms，四种规模的首帧构建、滚动 UI 和帧起点间隔均改善。400 条的候选滚动帧起点间隔中位数为 8.33 ms，p95 为 8.34 ms。补测和回切后均回读确认恢复原显示设置。逐帧数据与回切记录在本地 `build/grade-dock-id-control/run-20261204-201747/`、`build/grade-dock-id-control/switchback-20261204-202011/`。

## 2026-12-03 代码结构优化阶段 4B

- 用户已审核通过阶段 4A（`3b987cf`）与阶段 4B（`a631736`），整轮阶段 1–4B 已于 2026-12-03 经 [PR #24](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/24) 合入 `main@7114dc1`（`quality` CI [Run 46934394793](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46934394793) 通过）。基于 `3b987cf`（工作分支 `zhihaorao8-web/review-antigravity-chat-changes`），阶段 4B 由 Codex（`gpt-6.2-astra`，`high`）实施并经主 Agent 审核通过。
- 将 `mobile/lib/ui/` 全部 79 个平铺 Dart 文件按域迁入 8 个子目录：`common/`（16）、`shell/`（7）、`schedule/`（12）、`classroom/`（14）、`library/`（18）、`teaching/`（4）、`auth/`（2）、`settings/`（6），顶层平铺文件清零；同步更新 `mobile/lib/main.dart`、48 份单测/辅助文件、涉及 UI 导入的全部 5 份 `mobile/integration_test/` 集成测试（共 6 份，`school_adapter_test.dart` 不依赖 `ui/`）、`scripts/iconmcp_assets.py`、`scripts/generate_macintosh_hello_glyphs.py` 及 `DESIGN.md` / 文档内本地 Markdown 链接目标。核验 `design/` 目录已仅保留定稿母版与图标资产，无历史探索稿待删。
- 语义与结构核对：全量 137 个 Dart 库文件及测试/集成测试在归一化 import/export/part 路径后与基线 `3b987cf` 为 **0 逻辑差异**；620 条本地依赖边 0 循环、0 跨层反向依赖、0 缺失目标、`domain/` 0 Flutter/`dart:ui` 引入；452 个源码输入文件与同源校验副本 SHA-256 逐字节一致。
- 本机工作区直接运行 `python scripts/check.py --module docs --module tooling` 通过（466 个本地 Markdown 目标、37 项 Python 工具测试、49 个 IconMCP SVG 资产与合成样本全通过）。同源校验副本运行 `flutter analyze --no-pub integration_test/` 与全量 `python scripts/check.py --all --flutter <本机 Flutter>` 全部通过：双静态分析 0 问题，65 套默认 Flutter 测试 579 项通过、9 项条件跳过、0 失败，课堂直取专项 2 套 23 项通过，Java 5 套与 Node 14 套全通过。Android 设备/模拟器及真实学校会话未开展。

## 2026-12-03 代码结构优化阶段 4A

- 用户已审核通过阶段 3（`137d7f0`）。基于 `137d7f0`（工作分支 `zhihaorao8-web/review-antigravity-chat-changes`），阶段 4A 由 Codex（`gpt-6.2-astra`，`high`）实施并经主 Agent 逐文件审核通过（已审核通过并合入 `main@7114dc1`）。
- 将 `mobile/lib/ui/classroom_course_page.dart`（2,810 → 1,483 行，净减 1,327 行 / 47.2%）按职责拆解：新增纯 Dart `application/classroom_bulk_import_queue.dart`（29 行，批量游标与失败快照重试）；新增 `ui/classroom_webview_shell.dart`（230 行，多标签 WebView 壳及 post-frame 延迟释放）、`ui/classroom_native_view.dart`（537 行，单课原生录播视图）、`ui/classroom_bulk_import_view.dart`（202 行，批量导入进度视图）；并以私有 library part 分出 `ui/classroom_document_reader.dart`（490 行）与 `ui/classroom_webview_events.dart`（201 行）。公开构造接口、12 处调用方、全部 7 处 `ValueKey`/`ObjectKey(tab)`/`GlobalKey`、课堂导航白名单、单次自动登录与 `ClassroomSessionCache` 独占释放时机全部保持不变。
- 在 `mobile/test/classroom_import_progress_test.dart` 与 `mobile/test/classroom_session_cache_test.dart` 新增批量队列游标/快照重试及标签 post-frame 释放顺序回归测试。
- 结构与静态核对：137 个 Dart 文件 / 620 条本地依赖边，循环导入 0、跨层反向依赖 0、`domain/` 引入 Flutter/`dart:ui` 为 0；62 个累计变更文件与同源校验副本 SHA-256 逐字节一致。
- 在同源校验副本中执行 `python scripts/check.py --changed --flutter <本机 Flutter>` 与补充课堂测试全部通过：文档链接检查通过，`flutter analyze --no-pub` 0 问题；59 套默认 Flutter 测试 548 项通过、9 项条件跳过、0 失败；课堂直取专项 2 套 23 项通过、0 失败；补充 2 套课堂测试（`classroom_access_test.dart`、`classroom_read_progress_test.dart`）7 项通过、0 失败。Android 设备/模拟器及真实学校会话未开展。

## 2026-12-03 代码结构优化阶段 3

- 用户已审核通过阶段 2（`bd893b6`）。基于 `bd893b6`（工作分支 `zhihaorao8-web/review-antigravity-chat-changes`），阶段 3 由 Codex（`gpt-6.2-astra`，`high`）实施并经主 Agent 逐文件审核通过（已审核通过并合入 `main@7114dc1`）。
- 将图书馆纯领域计算下沉至纯 Dart `domain/`（零 Flutter/`dart:ui` 引入）：`domain/library_seats.dart` 承接 `libraryMinutesOnDate`/`normalizeLibraryHours`/`libraryBookedIntervalsOnDate`/`libraryFreeGapsOnDate`；新增 `domain/library_floor_layout.dart` 承接楼层分组与 2F/3F–5F 分区解析；新增 `domain/library_seat_projection.dart` 承接 `LibrarySeatListProjection` 与 `isFocusLibraryBooking`/`partitionLibraryBookings`（`library_seat_bookings.dart` 同步复用）。
- 按职责拆解三份巨型图书馆 UI 文件并保留既有公开导出与全部 47 处 `ValueKey`/`PageStorageKey`：`library_floor_overview.dart`（2,130 → 5 行桶）拆至 `library_spatial_geometry.dart`、`library_spatial_transitions.dart`、`library_floor_list_view.dart`、`library_floor_schematic_view.dart`；`library_seat_sheets.dart`（1,533 → 4 行桶）拆至 `library_sheet_primitives.dart`、`library_area_sheet.dart`、`library_time_slot_sheet.dart`、`library_reservation_sheets.dart`；`library_seat_query_page.dart`（2,607 → 1,519 行）拆出 `library_seat_controls.dart` 与 `library_seat_status_cards.dart`；`library_seat_palette.dart` 解耦 `library_seat_map.dart`（1,047 → 834 行）与控制卡色板复用。
- 在 `mobile/test/library_seat_queries_test.dart` 新增 4 项纯领域回归测试（时段合并/裁剪/空闲区间、楼层分组与重复槽位、座位状态筛选/选中独立性、预约焦点与历史分层）。
- 结构与静态核对：131 个 Dart 文件 / 599 条本地导入边，循环导入 0、跨层反向依赖 0、`domain/` 引入 Flutter/`dart:ui` 为 0，47 处 Key 全量一致；54 个累计变更文件与同源校验副本 SHA-256 逐字节一致。
- 在同源校验副本中执行 `flutter analyze --no-pub integration_test/liquid_glass_library_test.dart` 与 `python scripts/check.py --changed --flutter <本机 Flutter>` 全部通过：文档链接检查通过，双静态分析 0 问题；59 套默认 Flutter 测试 546 项通过、9 项条件跳过、0 失败；课堂直取专项 2 套 23 项通过、0 失败。Android 设备/模拟器及真实学校会话未开展。

## 2026-12-03 代码结构优化阶段 2

- 用户已审核通过阶段 1（`60d3098`）。基于 `60d3098`（工作分支 `zhihaorao8-web/review-antigravity-chat-changes`），阶段 2 由 Codex（`gpt-6.2-sol`，`high`）实施并经主 Agent 逐文件审核通过（已审核通过并合入 `main@7114dc1`）。
- 将 `AppShell` 中的手动录播角标防抖轮询迁至 `application/recording_badge_provider.dart`（`classroomLibraryProvider` + `recordingBadgeKeysProvider` / `RecordingBadgeController`，保留 150ms 防抖合并、revision 变更即清、迟到结果丢弃、前台恢复刷新与释放清理）；将内联的今日、课表、更多三个一级页及壳层公共子视图分别拆出至 `ui/today_tab_page.dart`、`ui/schedule_tab_page.dart`、`ui/more_tab_page.dart` 与 `ui/shell_common.dart`（含 `ScheduleLoadErrorView`）。`mobile/lib/ui/app_shell.dart` 由 1,603 行缩减至 1,060 行（减少 543 行 / 33.9%），26 处 `ValueKey`/`PageStorageKey` 及底栏重映射、滚动控制器和零自动连接契约全部保留。
- 在 `mobile/test/recording_badge_test.dart` 新增 5 项角标 Provider 单元测试（目录与课表联动、150ms 防抖合并、revision 即清与在途丢弃、异常回空、释放清理），并在 `mobile/test/quote_service_test.dart` 显式推进外部容器的 `autoDispose` 释放。
- 结构与静态核对：118 个 Dart 文件 / 538 条本地导入边，循环导入 0、跨层反向依赖 0、`domain/` 引入 Flutter/`dart:ui` 为 0；与独立验证副本 40 个变更文件 SHA-256 逐字节一致。
- 在同源校验副本中执行 `python scripts/check.py --changed --flutter <本机 Flutter>` 全部通过：文档链接检查通过，`flutter analyze --no-pub` 0 问题；59 套默认 Flutter 测试 542 项通过、9 项条件跳过、0 失败；课堂直取专项 2 套 23 项通过、0 失败；定向复跑 `recording_badge_test.dart` 与 `quote_service_test.dart` 共 11 项通过。Android 设备/模拟器及真实学校会话未开展。

## 2026-12-02 代码结构优化阶段 1

- 基于 `2d17f72`（工作分支 `zhihaorao8-web/review-antigravity-chat-changes`），由 Codex（`gpt-6.2-sol`，`high`）实施并经主 Agent 逐文件审核通过（已审核通过并合入 `main@7114dc1`）。
- 完成 4 项零行为变更快赢：① 消除 `design/app_palette.dart`↔`design/backdrop_styles.dart` 与 `ui/classroom_course_page.dart`↔`ui/course_widgets.dart` 两处循环导入（抽出 `BackdropDiffusionPalette` 与 `ui/course_information_sheet.dart`）；② 抽出纯 Dart `domain/library_seats.dart` `formatLibraryClock` 与 `ui/library_seat_time.dart`，将 `library_seat_map.dart` 14 处硬编码色值回流至 `AppPalette`、将 `library_floor_overview.dart` 5 处硬编码时长回流至 `AppMotion`；③ 将 `AppearanceSettings`/`PinnedDockFeature`/`AppearanceRepository`/`FileAppearanceRepository` 迁至 `data/appearance_repository.dart`（`appearance_controller.dart` 保持兼容导出），在 `data/local_files.dart` 新增 `readBoundedJson` 与 `SerialTaskQueue` 并接入外观、课表、录播目录与本机进度仓库（文件名、schema、备份与 revision 契约不变）；④ 在 `platform/restricted_webview.dart` 统一 7 个文件共 8 组受限 `InAppWebViewSettings` 模板及证书/权限拒绝回调（保留各业务独立 URL 白名单，初始配置全项等价），并在 `platform/session_epoch_guard.dart` 统一 `SchoolAdapter.sessionChanges` 订阅与代次比对。
- 结构与静态核对：113 个 Dart 文件 / 513 条本地导入边，循环导入 0、跨层反向依赖 0、`domain/` 引入 Flutter/`dart:ui` 为 0；8 组 WebView 初始配置逐字段零差异；29 个变更文件与独立验证副本 SHA-256 逐字节一致。
- 在具备已准备公开资产的同源校验副本中执行 `python scripts/check.py --changed --flutter <本机 Flutter>` 全部通过：`flutter analyze --no-pub` 0 问题；受影响的 59 套默认 Flutter 测试 537 项通过、9 项条件跳过、0 失败；课堂直取专项 2 套 23 项通过、0 失败；含 `atomic_file_test.dart`、`campus_login_contract_test.dart`、`library_seat_queries_test.dart` 新增定向回归。文档链接检查通过。Android 设备/模拟器及真实学校会话未开展。

## 2026-12-02 底栏实看调整

- 2026-12-03 用户授权将本轮实看调整合入 `main`，实看审核包来自 `55f1c2d`，最终线路选择位于顶栏。整合 `main@c2a43f9` 后，`python scripts/check.py --all` 通过，静态分析零问题，默认 Flutter 579 项通过、9 项条件跳过，录播直取专项 23 项通过，Java、JavaScript、图标和文档检查通过。
- 基于 `main@2d17f72`。校园登录移至「更多」首卡，独立应用设置保留外观、隐私与数据及项目信息。移除底栏管理卡和管理页，用图书馆、考试、成绩和体测各页顶栏的图钉完成固定、替换及移除。独立图书馆页的默认和滚动顶栏均透明。
- `python scripts/check.py --changed --base origin/main --flutter <本机 Flutter>` 通过。Flutter 静态分析零问题，默认 563 项通过、9 项条件跳过，课堂直取专项 23 项通过。覆盖固定按钮 48dp、原子保存、写入失败重试、独立页留在原处和嵌入页取消固定后返回更多。
- 隔离 Android 模拟器断网运行 `integration_test/pinned_dock_teaching_test.dart`，320dp 浅色 1.5 倍和深色 2 倍两个合成用例均通过，覆盖独立页固定、一级页显式连接及查询、在途结果失效和移除。真实学校会话未纳入此轮验收。
- 项目信息的开发者、ChatGPT、Gemini 和 GitHub 仓库使用统一透明材质。仓库卡整卡可点击，失败可重试。主机测试检查透明组件、外链参数、失败提示与重试、320dp 深色大字布局。删减课表、录播、外观、隐私与查询入口的重复说明，保留授权条件、敏感数据清理后果及恢复步骤。
- 本轮实看后，教务顶栏的访问线路按钮与图钉之间增加 8dp 间隔，常规描边减淡，高对比度保留清晰边界。考试、成绩及体测页面合成测试 38 项通过，包括 320dp 浅色 1.5 倍和深色高对比度 2 倍的间距及触控区验证。
- 项目信息使用 [ChatGPT 与 Gemini 官网产品图标](../design/branding/README.md#项目信息中的产品标志)。已核对原始 PNG 和本地打包源摘要一致。静态分析、设置及图标 40 项合成测试（含两张图的离线解码）、文档与工具检查通过。
- `8bd5c6a` 的选定主机回归 256 项通过。基于 `15514f6` 构建 Android x64 审核包并核对源码身份、签名、包内图像摘要和已安装 APK 摘要。隔离 Android 模拟器断网实查考试独立页，线路与图钉间隔 8dp、菜单可打开，并查看项目信息的浅色与深色卡片。可见 Pixel 8 模拟器覆盖安装成功，保留原应用数据。真实学校会话未参与检查。
- 课表顶栏撤下录播导入快捷按钮，找课和课表同步继续在顶栏提供，「更多 → 课表与录播」保有原导入流程。Flutter 静态分析与设置、找课、艺术标题及主界面的 53 项合成测试通过。
- 从 `e9af6d6` 构建 Android x64 审核包，在 Pixel 8 模拟器覆盖安装并核对源码身份、签名及设备 APK 摘要。课表顶栏实看仅有找课与同步，两个触控区均为 48dp。设备保留原应用数据，实看停在课表页。
- 考试、成绩、体测显示登录提示时，访问线路与「登录校园账号」放在同一张卡片，顶栏右侧只留下固定按钮。离开登录提示后线路入口回到顶栏。静态分析、38 项教务页面测试及隔离 Android 模拟器 320dp 浅色 1.5 倍和深色 2 倍两项合成场景通过。从登录卡切换 WebVPN 仅重新准备会话，无自动查询或登录。
- 基于 `daa42cb` 的 Android x64 审核包已在可见 Pixel 8 模拟器覆盖安装，源码身份、签名和已安装 APK 摘要一致。原有应用数据保留，界面停在「更多」。校方会话未参与此轮检查。
- 用户撤回把访问线路移入登录卡片的调整。线路选择恢复顶栏，胶囊高 32dp，默认底色不透明度为 8%。48dp 触控区与高对比度边界保留，气泡以可见胶囊为锚点。静态分析与 38 项教务页面测试通过，验证登录状态的位置、窄屏大字以及点击胶囊外缘仍能打开菜单。
- 从 `55f1c2d` 构建 Android x64 审核包。隔离模拟器断网对照体测顶栏的新旧外观，验证两项线路可见、触控高度 48dp 和图钉间距 8dp。核对源码身份和签名后覆盖安装至可见 Pixel 8 模拟器，设备 APK 摘要一致，原有应用数据保留，停在「更多」。

## 2026-12-02 可自选常用入口阶段 2

- 用户已审核通过实现提交 `7edcc41`。
- 基于已审核的 `141de24`，在「更多 → 底栏常用入口」可从图书馆、考试、成绩、体测中固定一项。更换后仍只有一个自选席位。三个固定教务页共用 `TeachingQueryView` 的学期、线路、查询和官方页流程，从「更多」仍可打开原独立页。
- 恢复偏好、固定、切入或横滑经过教务页时不创建查询会话、不联网、不自动重登。用户主动连接才准备学期，正式查询单独提交。离开、替换、移除或学校会话变化时丢弃在途任务和旧结果。合成测试包括人工连接及查询、独立页回归、迟到结果和认证回调隔离。
- 基于阶段 1 远端提交的 `python scripts/check.py --changed --base origin/zhihaorao8-web/redesign-bottom-nav-concepts --flutter <本机 Flutter>` 通过。Flutter 静态分析零问题，默认 563 项通过、9 项条件跳过，课堂直取专项 23 项通过，文档、工具、Java、Node、图标及示例检查通过。
- 新建隔离 Pixel 8 Android 16 模拟器（API 36.1），飞行模式运行 `flutter test --no-pub -d emulator-5560 integration_test/pinned_dock_teaching_test.dart`，2 项通过。使用合成会话覆盖 320dp 浅色 1.5x 和深色 2.0x、三个教务入口的固定与替换、移除、切入零请求与零认证、主动查询和离页释放。首次构建受本机 Gradle 未监听的代理端口影响，临时 Gradle 配置目录复用缓存后成功，未修改构建配置。实际学校会话和真机未开展。

## 2026-12-02 可自选常用入口阶段 1

- 方案 D 的底栏默认「今日／课表／更多」。从「更多 → 底栏常用入口」可预览、应用或移除图书馆固定项。固定时插在「课表」和「更多」之间。添加和删除以稳定目的地重映射当前页、滚动及色场，实际切入图书馆后才加载。「今日」和「更多」顶栏打开独立应用设置，返回原页。三个教务查询从「更多」打开原独立页面。
- `appearance-v1.json` 使用可选功能键。本机偏好原子写入后发布，加载旧文件或未知功能键时显示三席并保留其他偏好。合成检查覆盖保存失败与重试、草稿取消、重新读取、选中状态、横滑，以及 320dp 窄屏、1.5x/2.0x 字号、浅深色、高对比度和减少动画。
- `python scripts/check.py --changed --base origin/main --flutter <本机 Flutter>` 通过。Flutter 静态分析零问题，默认 553 项通过、9 项条件跳过，开启课堂直取的专项 23 项通过。文档链接、工具 37 项、Java 5 套、Node 14 套及图标、合成样本检查通过。本阶段证据为主机合成验证，Android 模拟器、真机及真实学校会话未开展。用户已审核通过 `141de24` 并授权阶段 2。

## 0.6 发布验证

- 本科教务查询和「小杏er」改名经 [PR #21](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/21) 合入。PR 头提交 `b7b172e` 的质量检查通过，合入后的 `main@4134f01` 通过全量检查及双包预览。Flutter 静态分析无问题，默认 541 项通过、9 项条件跳过，专项 23 项通过。[PR 检查](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46817976282) · [主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46818945263)
- 隔离 Android API 36.1 模拟器的 R8 合成 XLS 测试通过。随后从干净主线提交重建正式附件，核对 Android 标签「小杏er」、包名 `cn.bucm.campus_schedule`、`0.6` / `code20`、两种构建模式、兼容开发签名、ARM64/ARMv7/x86_64 引擎和公开资产。
- 同一隔离模拟器从已校验的公开 `0.5.2` 覆盖升级到最终 `0.6` 正常版，安装时间保留，设备 APK 摘要与最终附件一致。模拟器以宿主 GPU 的 OpenGL ES 配置冷启动通过。
- `v0.6` 已公开预发布。标签指向主线构建提交，四份远端附件的大小和 SHA-256 与本机一致。[GitHub 预发布](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.6) · [附件明细](releases/0.6.md)

## 2026-12-02 教务气泡菜单描边修复

- 基于 `f71b595` 移除三项教务查询共享的访问线路、学期气泡外描边，保留圆角、阴影、标题分隔线和高对比选中态。
- Flutter 静态分析无问题，考试安排、课程成绩和体测成绩三套定向测试共 32 项通过。气泡回归断言覆盖浅色、深色、高对比度与选项交互。Dart 格式检查仍报两份文件的既有格式差异，本次改动符合格式。
- 从干净源码 `c4e690a` 构建 `cn.bucm.campus_schedule` 0.5.2/code19 ARM64 debug 包，确认内嵌源码标识、签名和运行时架构。保留数据覆盖安装到 Android API 37 真机，本机与设备 APK 的 SHA-256 均为 `997d4de0775b87eac362261fe6fd21bc0173a86363138980a3d9519000298ce4`。用户确认访问线路和学期气泡的真机验收通过。
- 验收期间的连接排查显示，在当时 Wi-Fi 下，真机访问 `jw.bucm.edu.cn` 校内地址时无法建立受信任的证书链，学校统一认证与 WebVPN 的 HTTPS 校验通过。直连入口的证书链故障原因待进一步确认。

## 2026-12-02 教务查询页布局验收

- 用户确认阶段 5 审核通过，审核包来源为 `fa1c581`，模拟器与双线路验证记录见 `ec83f48`。真机补验见下节，真实期末非空样本仍待验证。
- Antigravity Neon（高思考程度）统一考试安排、课程成绩和体测成绩三页。首次查询前学期和主查询居中，首次点击后缩至页顶两控件卡。线路移至页头气泡菜单并改为「校园网直连」。学期气泡贴着控件展开，官方页入口以较轻的文字动作呈现，读取失败时放在提示旁。合并场次区分提前与期末，部分失败时保留已取得记录。换学期后撤下上一学期查询错误并保持手动查询，连接级和认证级错误继续显示。
- Codex 复跑全工程 Flutter 静态分析，无问题。9 套相关 Flutter 定向测试通过 101 项，跳过 1 项需显式启用的课堂预览截图。覆盖气泡锚定与键盘、320dp 大字、减少动画、浅深色和高对比、两控件卡、空与部分失败、认证及会话切换。三项教务 Node 检查通过。
- 从干净检出 `fa1c581` 构建 0.5.2/code19 Android debug 审核包，校验包名和 APK v2 签名后覆盖安装到 Pixel 8 API 36。设备与本机 APK 的 SHA-256 均为 `af9d51c5b98cacf91acfd2cd2288374e8566cac38c969928d7fe73609e27683a`。
- 模拟器从设置分别打开考试、课程成绩及体测，三页均确认页头线路菜单、学期气泡、首查前控件位于屏幕中部、点击查询后同一行两控件置顶且学校页面按钮在卡外。考试 `2026-2027-1` 在本人授权校园网直连及 WebVPN 均显示 2 条「提前考试」并提示期末为空，切线清除旧记录。校园网直连的课程成绩全部学期读到 47 条，体测 `2025-2026-1` 读到 1 条，从学校页面返回后旧结果清空。

### Android 真机复验

- 从同一审核源码 `fa1c581` 构建 0.5.2/code19 ARM64 debug 包，通过 APK v2 签名与 arm64 Flutter 运行时检查。保留数据覆盖安装到 Android API 37 真机，设备与本机 SHA-256 均为 `1b12a0a95127c9422273cc8485b050474b2a98ebeefdc5f9d1c942f1693a9b32`。
- 真机从设置进入三项查询。三页均确认学期气泡贴着控件展开、首查前控件居中、查询后学期和查询按钮收为页顶两控件卡，校方页面入口在卡外。切线后需手动点击查询，从校方页面返回后旧结果清空。
- 本人在真机分别完成校园网直连和 WebVPN 的官方认证，App 查询结果如下。仅记录条数、界面状态及学期，逐字段对照证据仍见模拟器记录。

| 真机查询 | 校园网直连 | 学校 WebVPN |
|---|---|---|
| 考试安排 `2026-2027-1` | 2 条提前考试，期末为空 | 2 条提前考试，期末为空 |
| 课程成绩「全部学期」 | 47 条 | 47 条 |
| 体测成绩 `2025-2026-1` | 1 条，单项为空 | 1 条，单项为空 |
| 体测成绩 `2026-2027-1` | 本轮未复查 | 无记录 |

- 校方页往返在校园网直连的体测和 WebVPN 的课程成绩均通过。手机保留正式审核包，验收结束时课程成绩页在 WebVPN 下就绪，未展示成绩。

## 2026-12-02 提前考试与期末考试合并查询业务层

- 用户授权将提前考试纳入考试安排，并统一三张查询页。Android 本人授权会话确认提前考试入口使用 `ksapQueryForm`、`queryKsap()`、`fcenter`，与期末的结果框分开。业务层在明确查询后使用两个校方表单，均核对来源、筛选和新结果框。保留原文和类别，可解析日期时间按起始排序，未能解析的保留学校行序并置后。单类读取失败时保留另一类已验证的记录及各自状态。
- 考试、课程成绩、体测三项 Node 检查通过，覆盖双表单、排序、明确空、部分失败、迟到结果框和非校方来源。定向 Flutter 静态分析无问题，考试、课程成绩、体测会话及认证边界 18 项合成测试通过。
- Pixel 8 API 36 临时验收入口在本人授权的两条线路均得到 `2026-2027-1` 提前考试 2 条、期末空结果。两条 App 线路的课程名称、考试时间、教室和监考教师均与独立打开的校方直连页面逐项一致。只记录条数和比对结论，临时入口未入库，模拟器已恢复此前审核包。正式界面和期末真实非空样本另验。

## 2026-12-01 本科教务查询验收汇总

用户已审核通过本轮期末考试、课程成绩和体测成绩查询，对应阶段 2 `c6b68d3`、阶段 3 `f06b180`、阶段 4 `420f561` 的记录。三项均从 Android「设置」进入，在 Pixel 8 API 36 模拟器使用本人授权会话验证校内直连和学校 WebVPN。最后一版审核包为 `c119cad` 构建的 0.5.2/code19 debug APK。最后一轮 8 套 Flutter 定向合成测试共 78 项通过，静态分析、3 项教务 Node 检查和 37 项工具测试通过。成果已推送工作分支，以下记录为该分支的审核证据。

| 查询 | 真实学校验证 | 尚待核验 |
|---|---|---|
| 期末考试 | `2026-2027-1` 双线路显示明确空结果，与校方同筛选一致。 | 有期末记录后逐条核对一个完整学期或批次，覆盖时间、校区、考场及校方实际返回的其他字段。[分项记录](#2026-12-01-期末考试查询界面集成) |
| 课程成绩 | `2025-2026-2` 双线路各 10 条，9 个字段逐条与校方一致。WebVPN「全部学期」47 条的 9 个字段均与校方一致。 | 校方出现分页样本时核验识别分页后能否转到学校页面查看完整记录。[全部学期复验](#2026-12-02-全部学期课程成绩逐条复验) |
| 体测成绩 | `2025-2026-1` 双线路各 1 条，学期、计划、总成绩和等级与校方一致。`2026-2027-1` 双线路均为空。 | 实测样本的单项均为空。有真实样本后核对单项原值与单位，以及补测和免测标志。[分项记录](#2026-12-01-体测成绩查询界面集成) |

三项后来均在 Android API 37 真机完成双线路手动查询及界面补验，覆盖校方认证与官方页回退。[真机复验](#android-真机复验) 真实学校验证仅记录结构、行数和比对结论，合成测试使用示例数据。

## 2026-12-02 全部学期课程成绩逐条复验

- 在 Pixel 8 API 36 模拟器使用本人授权的 WebVPN 会话。正式审核包 `c119cad` 从「设置 → 课程成绩查询」手动查询「全部学期」显示 47 条。使用同一源码与会话的临时本地验证入口，调用 App 原有课程成绩适配层，再单独打开校方正式成绩查询页，核对学期为全部、显示全部成绩、课程属性和性质不限，以及校方结果未分页。
- App 与校方各 47 条。用完整记录逐条匹配，忽略顺序并保留重复条目数量。开课学期、课程名称、最终成绩、原始成绩、学分、绩点、考试性质、成绩标识和补重学期共 423 项一致，缺少、多出或有差异的记录均为 0。仅记录数量与核对结论，未保存个人成绩。临时入口未入库，已恢复正式审核包。

## 2026-12-01 体测成绩查询界面集成

- Antigravity Neon（高思考程度）在设置的本科教务查询合卡加入唯一体测入口，保留四项一级导航。Android 界面支持直连与 WebVPN、校方学期选择、手动查询和官方页回退。同学期各计划独立展示。空结果、认证、连接失败和表格无法解析分开提示。
- Flutter 静态分析无问题，涉及期末、课程和体测查询页与会话以及设置和通用界面的 8 套合成测试共 78 项通过。覆盖换线、换学期与会话变更后的旧结果清除，回跳后仍需本人发起查询、零值、缺失、有值单项的原文单位、320dp、大字、浅深色和无障碍降级。3 项教务 Node 检查及 37 项工具检查通过。
- 从干净检出 `c119cad` 构建 0.5.2/code19 Android debug 审核包，校验包名和 APK v2 签名后保留数据覆盖安装到 Pixel 8 API 36。本机 APK 与设备副本 SHA-256 均为 `3c64dfa4be744b0e67b4886a345b0a3a55ba024d0bcf53206205fea001e0f673`。从设置进入体测页，旧会话失效时查询禁用，可打开校方认证。
- 本人完成直连认证后自动返回体测页，先显示学期就绪。逐次手动查询 `2026-2027-1` 和 `2025-2026-1`，正式界面分别显示空结果和 1 条体测记录。临时验证入口另外加载校方同学期结果，学期、体测计划、总成绩、等级逐项一致，单项均为空。
- 本人完成 WebVPN 认证后，同一审核包先返回体测页并显示学期就绪。手动查询 `2026-2027-1` 显示空结果，改选 `2025-2026-1` 后仍需点击查询才显示 1 条体测记录。另开校方同学期结果核对学期、体测计划、总成绩和等级，四项一致，单项均为空。验证了打开学校页面和返回时旧结果清空。只记录行数和比对结论，临时入口未入库，模拟器恢复正式审核包。阶段 4 待用户审核，物理真机和真实有值单项的单位、补测及免测样本仍待验证。

## 2026-12-01 体测成绩查询业务层

- 复用教务直连、WebVPN 和页面会话。准备阶段只读取校方实际提供的学期选项。已在本人的 Android 授权会话确认 `Form1` 的 POST 表单、`btn_query` 的学校查询动作、`fcenter` 结果框，以及总成绩和成绩等级的表头。打开筛选页时结果框没有体测表，点击查询后才读取新结果框。
- 解析校方学期、计划名称、总成绩、成绩等级和有值的受支持单项，保留校方原文及已给出的单位。同学期可有多条计划，空单项保持缺失。只有官方空结果提示才记为空，表头或分页异常时提供官方页回退。

## 2026-12-01 课程成绩查询界面集成

- 用户明确通过阶段 3 并授权开始阶段 4 体测成绩查询，审核记录对应 `f06b180`。
- Antigravity Neon（高思考程度）在设置的本科教务查询合卡加入「课程成绩查询」，复用期末查询的学期选择、提示与学校页面。默认使用校内直连，支持切换学校 WebVPN；登录回跳只准备学期，切换线路或学期清除旧结果。成绩卡显示校方原文和记录数，保留正式零分和缺失值的区别，支持「全部学期」及官方页回退。
- Codex 复跑 Flutter 静态分析，无问题。成绩和期末页面及会话、设置、通用界面和校园登录边界 7 套合成测试共 76 项通过，覆盖 320dp、大字、浅深色、高对比度和材质降级。两项 Node 读取检查、37 项工具测试及文档链接检查通过。正式界面的模拟器验收单列。
- 从纯 ASCII 路径的干净检出 `f090464` 构建 0.5.2/code19 Android debug 审核包。校验包名和 APK v2 签名后，保留数据覆盖安装到 Pixel 8 API 36 模拟器。本机和设备 APK 的 SHA-256 同为 `9f10d3b4aeb329e9ac23f248d8b2d1da825cfc1b738707fdecd6e94d5fa8ff90`。
- 模拟器从「设置 → 课程成绩查询」进入，准备及切换筛选时均不显示旧结果。本人授权的直连及 WebVPN 均在手动查询 `2025-2026-2` 后显示 10 条记录，业务层逐字段对照见下节。WebVPN 改选「全部学期」并手动查询后显示 47 条，与校方总行数一致。打开学校页面再返回，原线路重新就绪，成绩保持清空至再次查询。同包直连期末查询回归显示当前学期「未查询到期末考试安排」。阶段 3 待用户审核，课程成绩物理真机未验。

## 2026-12-01 课程成绩查询业务层

- 用户通过阶段 2 并授权课程成绩查询。基于 `c6b68d3` 把已有教务直连/WebVPN 导航和页面会话控制提取为期末、成绩共用的适配层，保留各自的官方表单和结果路径。原生准备只加载成绩筛选页，用户提交后才加载成绩结果。保留校方原值及状态，发现分页时转为官方页回退，待具备可验证分页样本再考虑自动翻页。
- 期末与成绩 Node 合成检查通过。针对改动的 Flutter 静态分析无问题，`teaching_grade_session_test.dart`、`teaching_exam_session_test.dart` 和 `teaching_exam_page_test.dart` 共 16 项通过。
- Pixel 8 API 36 使用 `0d5fbcf` 业务层的临时验收入口和本人已授权的两条学校会话。直连与 WebVPN 分别准备学期、手动提交 `2025-2026-2`，各得 10 行。课名、学期、最终成绩、原始成绩、学分、绩点、考试性质、成绩标志和补重学期逐行一致。用同一模拟器另行打开学校官方成绩页，从全部 47 行中筛取同学期 10 行，逐字段对照一致。仅记录数量与对照结论，临时入口未进入仓库。正式设置入口的 Android 验收随界面集成补充。

## 2026-12-01 期末考试查询界面集成

- 基于 `728fcfc`，Antigravity Neon / high 实现设置页入口、查询页和受限官方页面回退，Codex 审阅并登记合成测试。认证回跳准备学期，切线或切学期撤下旧结果。仅在本人点击查询时提交期末表单，明确区分空结果、网络失败及无法读取。
- Codex 复跑 `flutter analyze --no-pub` 无问题。`teaching_exam_page_test.dart`、`teaching_exam_session_test.dart`、`settings_test.dart` 和 `ui_test.dart` 共 52 项通过，包含 320dp、大字与浅深色降级，认证回跳无自动查询。文档及工具检查通过。设备结果单独记录。
- 从 `145971b` 在纯 ASCII 路径的干净检出构建 0.5.2/code19 Android x64 debug APK，覆盖安装到 Pixel 8 API 36 模拟器，设备与本机 APK SHA-256 同为 `301a59641b8bab84c06e6d1cf356fa4ba041dccbb973f517c81a71c033a66aa8`。冷启动后设置入口可达，直连缺少有效会话时可打开学校登录页，系统返回取消后查询仍禁用。WebVPN 可切换并打开学校页面回退，初次准备仍显示连接失败。
- 补充已完成加载的 WebVPN `/login` 识别和网关根页登录片段识别。Node 查询边界检查、Flutter 静态分析和 12 项考试查询合成测试通过。`bccde5f` 的 0.5.2/code19 Android x64 debug APK 覆盖安装后与设备 SHA-256 同为 `0122e5983bf63e2af8c717c18b7aa9cdf984e684b8190406e48b0e30d32da4f5`。WebVPN 由连接失败变为正确提示登录，可打开学校认证，取消后查询保持禁用。更新包也复验了直连未登录识别。模拟器内无有效 App 会话，待本人登录后核对双路径的学期就绪、手动查询和真实空结果。真实期末非空记录及完整验收继续待补。
- 本人在模拟器完成直连认证后，`bccde5f` 可重现期末页面读取失败。临时诊断仅记录状态，证实 Android 已报告期末查询 URL 时脚本仍看到其他文档路径。适配层改为等待与当前地址一致的主文档提交，脚本探测学期时对仍在切换的同源页面继续等待。实际提交期末查询仍要求固定页面路径、来源和表单校验。
- 更新后的 Node 迟到文档检查、Flutter 静态分析及 12 项考试查询合成测试通过。从干净的 `00918e6` 构建 Android x64 debug APK，覆盖安装到同一 Pixel 8 API 36 模拟器，设备与本机 SHA-256 同为 `5abfb97fadb9b7c90d9ae187dbf30e12e52edfc563b7174b1349115677f477e7`。保留本人已完成的直连会话，再次打开期末查询先显示当前学期就绪，点击查询后才显示「未查询到期末考试安排」，与前阶段校方页面同筛选的空结果一致。切到 WebVPN 时撤下直连结果，查询恢复禁用，进入独立的校方认证页等待本人完成。校外 App 查询、真实非空记录与完整学期逐项校对仍待补。
- 本人完成模拟器 WebVPN 认证后，校外查询返回时出现读取失败。临时诊断证实 WebVPN 门户已找到本科教务资源，随后出现与教务资源前缀不同的网关内 CAS HTTPS 认证跳转，原规则将其拦截。修正只允许已发现教务资源后的同一网关 CAS 路径和经验证的本科教务 HTTPS 服务目标，拒绝其他服务、明文 HTTP 和重复 service 参数。定向分析、13 项 Flutter 合成测试和 Node 查询检查通过。
- 放行教务 CAS 后，校方又返回带 HTTP 隧道的旧学生主页跳转。改为只在已从门户确认 HTTPS 教务资源时，将该精确主页路径换回原 HTTPS 隧道，忽略旧路由参数，与同域升级共用最多四次限制。定向分析、14 项 Flutter 合成测试和 Node 查询检查通过。
- 从干净的 `795a10b` 构建 0.5.2/code19 Android x64 debug APK，覆盖安装至同一 Pixel 8 API 36 模拟器，设备与本机 SHA-256 同为 `f130647f44d956a3e6fbd3bfcd460e87b4991942e0fbcfd064ce73759b90f3b4`。复用本人完成的 WebVPN 会话，进入期末页先得到 `2026-2027-1` 学期并显示就绪，点击查询后显示「未查询到期末考试安排」。同包切回校内直连，旧结果撤下，直到再次点击查询才显示同一空结果。两条线路均与桌面校方页面同筛选的空结果一致。阶段 2 待审核，期末非空结果、完整学期逐项校验及物理真机仍待验证。

## 2026-12-01 期末考试查询业务层

- 用户审核通过阶段 1。本分项基于 `1d90206` 实现期末查询适配层，使用校方表单和新加载的同源结果框。桌面 Ego 本人授权会话中，读取脚本在直连与 WebVPN 均找到学期选项，提交相同的当前期末筛选后正确识别官方空结果。WebVPN 使用校方原有提交动作处理网关对表单地址的改写。
- `node tests/teaching-exam-test.cjs` 通过。Flutter 的 `teaching_exam_session_test.dart` 和 `campus_login_contract_test.dart` 共 12 项通过，`flutter analyze --no-pub` 无问题。Flutter 检查通过本地 ASCII 路径联接访问同一工作树，以避开 Windows 中文工作区路径触发的分析服务异常。
- 当前为平台与模型分项。Flutter 功能入口、Android 同会话联调、真实期末非空结果及完整学期逐项对照待验。

## 2026-12-01 本科教务与体测查询 WebVPN 核验

- 以 `868c3af` 为工作基线。本人完成学校 WebVPN 认证后，桌面 Ego 从门户「本科教务系统」进入学生主页。三个查询的表单与结果 iframe 均在 WebVPN HTTPS 同源下运行，与直连所见的教务路径后缀和表头一致。
- 期末考试当前学期及两个历史学期均显示「未查询到数据」，页面未说明发布状态。当前学期的提前考试返回 2 行。课程成绩全学期 47 行、当前学期 1 行、抽查历史学期 10 行。体测当前学期为空、四个历史学期各有 1 行总成绩与等级，所见单项为空。
- 对同筛选的提前考试 2 行、历史课程成绩 10 行和历史体测 1 行，分别在浏览器内比较两条线路的表头与结果行，忽略行序和空白格式，三项均一致。记录保留数量、表头和比较结论。期末非空样本、体测非空单项和 Android 仍待验证。[调研与读取约定](research/TEACHING_QUERIES.md)

## 2026-12-01 本科教务与体测查询直连核验

- 以 `5ad333aa0845a92f47d0d87e4750de145bf527ae` 为工作基线。本人在官方 CAS 完成认证，桌面 Ego 的直连会话到达本科教务学生主页。仅操作本人查询菜单和官方只读表单，记录框架路径、表头、空状态及聚合对照结果。[核实的菜单及路径](research/TEACHING_QUERIES.md#直连页面与读取约定)
- 考试安排的期末筛选对当前和抽查的历史学期均提示「未查询到数据」。独立「提前考试」筛选在当前学期返回两条记录，日期与起止时间字段均有值。待补期末非空样本、来源完整性和 Android 验收。
- 课程成绩「显示全部成绩」下，以全部学期表作为对照。当前、一个历史学期分别筛选得 1 行、10 行，两次都与同学期对照行逐字段一致。此处为官方网页筛选对照，App 解析与 Android 待验。
- 体测成绩当前学期为明确空结果。四个历史学期均有总成绩和等级记录，所见单项为空。单项有值时的格式、单位及补测/免测状态待验。

## 2026-12-01 本科教务与体测查询前期调研

- 基于 `45c9c89ff3510d85c58cdeb7133866a9df2343a5` 核对教务配置、认证及课表读取入口。以默认 TLS 校验、无 Cookie、关闭自动重定向的 HTTPS GET 检查公开入口。本机访问教务 `/` 和 `/jsxsd/` 均返回 200；WebVPN `/` 返回 302 指向同域 `/login`；数字北中医门户此次连接报 `SocketException`，当前网络可达性未确认。
- 教务处及国际学院公开资料支持从教务系统查找考试安排与课程成绩；体育部公开栏目查到测试介绍与评价标准。三个目标页的登录后菜单、DOM/只读接口、真实样本和 Android 运行均未验证。[来源与待查项](research/TEACHING_QUERIES.md#学校入口与证据)

## 2026-12-01 各页统一持续背景动效

- 用户确认 `a1e0741` 对应的背景动效审核版通过。审核在 Pixel 8 模拟器进行，真机性能验证单独记录。
- Antigravity 在 `81613fc` 基线上将动态背景的常速统一为 1.0 倍，覆盖四个一级页及沿用 `QuietBackdrop` 的可见全屏子页。一级页共用连续相位，保留 400ms、峰值 1.9 倍的切页加速。柔和弥散沿用今日页的运动幅度，独立页色场继续适配其内容。月弧微光、外观手机缩略预览、被覆盖的页面及减少动画状态下静止。
- 全量宿主检查通过，Flutter 默认组 500 项通过、9 项条件跳过，直取专项 23 项通过，静态分析无问题。Codex 复跑三个定向用例，覆盖四个一级页的常速、切页、全屏子页与不可见预览暂停。设置说明同步后复跑静态分析。
- Pixel 8 API 36 审核模拟器覆盖安装 debug 包，设备摘要与本机一致（SHA-256 `193933dc52704da042740f7116b7c276dd810dae239dc675185873ff9fbaf537`）。用合成数据，在今日、课表、图书馆和设置切页停稳后分别采样约 1.65 秒，背景边缘平均 RGB 差为 `2.101`、`1.105`、`2.195` 和 `1.814`。窗口已返回今日合成示例。真机 Vulkan、长时间功耗及实际高刷表现待验。

## 2026-12-01 切页背景短暂加速

- 用户在模拟器审核中提出切页加速后恢复。Antigravity 在 `259b7f5` 基线上实现 400ms 的速度变化，峰值 1.9 倍，同一时钟按帧间隔积分。点击和横滑触发加速，折返延续当前速度；将色场适配改为 560ms 柔和过渡。今日恢复常速，阅读页在过渡收尾后静止，月弧微光保留静态。
- Antigravity 静态分析无问题，六套定向测试 67 项通过。Codex 单独复跑两项切页加速回归，验证峰值、恢复常速、横滑触发一次、快速折返、阅读页零常驻 ticker，以及后台、不可见和减少动画下的暂停与回落。
- Pixel 8 API 36 审核模拟器已通过 `adb install -r` 覆盖安装 debug 包，设备 APK 摘要与本机一致（SHA-256 `c69bf716abe490bdd3048008e81a468ede61c954fc353c6b37de3bccee4b69de`）。冷启动后用合成数据验证今日与课表往返，窗口保留在今日页。视觉节奏待用户现场审核，真机性能未验。

## 2026-12-01 背景动效与切页验证

- Antigravity 在 `42aa08f` 基线上审查今日、底栏、课表周视图与日视图、标题以及图书馆等动效。当前范围内已加强今日背景流动、将点击过渡调整为 420ms，并使背景跟随横滑页面位置。月弧微光保留静态构图。审查中记录的后续优化包括星期选项的选中反馈、周视图与日视图切换期间的子树重建，以及艺术标题描边的首帧绘制。
- Codex 复核发现未完成手势接管就落位会使背景跳变，以及旧切页完成回调可能清除新的同目标请求。Antigravity 修复并补测首帧像素连续、快速折返与稳定后无活动 ticker。着色器异常回落、高对比度、减少动画和今日页时钟暂停行为均有合成覆盖。
- 修正后六套定向测试 65 项通过。Codex 复跑 `python scripts/check.py --changed --base origin/main`，Flutter 静态分析通过，默认组 497 项通过、9 项条件跳过，直取专项 23 项通过，Java、Node 与其他宿主检查通过。报告 `build/checks/report-4231a83a64814fc78bd14c7e7ae69577.json`。
- 隔离 Pixel 8 API 36 模拟器使用 Impeller OpenGLES 与合成课表，以 debug 包采集浅深色前后对比及切页录屏。实测系统减少动画下，同一今日页两帧的背景像素差为 0。验证高对比度回落、前台恢复流动，并用修正后的 debug 包复拍重复点击和接管期间取消横滑。截图与录屏留在本地审核产物，真机 Vulkan、120Hz 帧步调及功耗待验。

## 0.5.2 发布验证

- 用户审核通过八款背景并授权发布。候选 `f876ef9` 经 [PR #17](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/17) 合入 `main` 的 `a056c6295d8b19d66e61612a1053c39561a995ad`，两者文件树一致。精确主线 `quality` 与 `dual-preview` 均成功。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46435969843)
- 隔离 Android API 36.1 模拟器的压缩 XLS 解析 1/1 通过。隔离测试后从干净的主线提交顺序重建正常包名双包，核对 0.5.2 / code19、实际模式、兼容开发签名、固定 Flutter 引擎、公开资产、四份背景着色器和 ZIP 完整性。
- 同一隔离模拟器通过 `adb install -r` 从已校验摘要的公开 0.5.1 正常版升级到最终 0.5.2 正常版。初次安装时间、旧背景偏好保留，设备 APK 摘要与最终附件一致。设置验证浅深色各四款，青屿水彩与翡翠极光在冷启动后各自回读；Impeller OpenGLES 下目检翡翠极光的今日、课表合成示例。真机 Vulkan 和功耗待验。
- `v0.5.2` 已公开预发布，标签指向上述主线提交，四份远端附件大小与 SHA-256 同本地一致。原 `v0.5.1` 仍可下载，标签和附件摘要核对一致。[GitHub 发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.5.2) · [附件明细](releases/0.5.2.md)

## 2026-11-30 翡翠极光替换与复验

- 在 `e1eb7bd` 的八款预设基础上，按用户参考独立绘制深蓝星空和青绿光帘，替换墨灰环纹。旧 `inkRings` 选择回读为 `emeraldNight`。今日前台轻微漂移，减少动画时保持静帧，课表使用较弱光帘。八款集成基线的远端 `quality` 已通过。[基线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46432557626) · [预设来源](THIRD_PARTY.md)
- `flutter analyze --no-pub` 无问题，外观、背景、导航、液态玻璃、今日、设置与公共材质共七套 90 项通过，覆盖旧选择映射、极光动静帧以及既有亮度、可读性降级和着色器加载检查。
- 隔离 Android API 36.1 模拟器用 Impeller OpenGLES 重拍四款深色的纯背景、今日和课表，共 12 张 1080×2400 合成预览。翡翠极光三种效果完成目检，审核产物与已有浅色预览一起留在本地。测试 debug APK SHA-256 为 `2e8e84e4358dbbb44c14d2294d7f98f9ccfbe8a1fb8e002300bd2d914be484ca`。真机 Vulkan 与功耗待验。[当前开发进度](DEVELOPMENT_PLAN.md)

## 2026-11-30 背景预设八款集成验收

- 用户在 `941fd48` 的青屿水彩之后确认继续，并将余下六款改为同批完成后统一审核。`941fd48` 的远端 `quality` 通过。[阶段 2 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46430115763)
- 蜜桃水彩复用湿边着色器并调节方向和速度，蓝天云雾使用分层云带，四款深色共用单 Pass 着色器中的月弧、旋涡、环纹和锥形色场。浅深色分别持久化主题，旧 `backdropTheme` 继续作为对应亮度的回读来源。前台动效、切页、纸纹和无障碍降级复用现有 `QuietBackdrop`。[参考来源](THIRD_PARTY.md)
- Flutter 静态分析无问题，外观、背景、导航、液态玻璃、今日、设置与公共材质共七套 89 项通过。覆盖旧设置、浅深色独立读写、各主题色场/页间差异、减少动画、高对比度和着色器回落。文档链接和差异检查通过。
- 隔离 Android API 36.1 模拟器（Impeller OpenGLES）用同一实现捕获八款独立背景及实际应用的「今日」「课表」，共 24 张 1080×2400 合成截图。八款均完成着色器渲染和目检，截图仅保存在本地审核产物。真机 Vulkan 与功耗待验，当前停在统一审核。

## 2026-11-30 背景预设独立实现阶段 2

- 第一阶段 `84ff590` 已获用户审核通过，该提交的远端 `quality` 已通过。[阶段 1 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46428717388)
- 青屿水彩独立实现单 Pass Flutter 着色器，以多尺度噪声形成湿边和颜料沉积，沿用纸纹开关。今日使用现有前台时钟驱动轻微流动，课表使用更淡的纸底，减少动画时背景维持静帧。[参考来源](THIRD_PARTY.md)
- Flutter 静态分析无问题，`appearance`、`atmosphere`、`navigation_motion`、`liquid_glass`、`today_focus` 49 项通过，覆盖浅色选择保存、深色回落、页间差异、正常动效帧变化与减少动画。隔离 Android API 36.1 模拟器（Impeller OpenGLES）捕获同一着色器的独立背景及「今日」「课表」合成示例，三张 1080×2400 预览已目检。真机 Vulkan 与功耗待验，用户同意继续。

## 2026-11-30 背景预设独立实现阶段 1

- 以 `7ad8321` 为基线独立实现浅色紫藤薄雾着色器，使用四个宽色场、静态颗粒和各页位置/强度参数。接入「外观设置 → 背景主题」，深色时显示柔和弥散并保留已存选择。减少动画、关闭柔光、高对比度及着色器失败继续由公共策略处理。[参考来源](THIRD_PARTY.md)
- Flutter 静态分析无问题，`appearance`、`atmosphere`、`navigation_motion`、`liquid_glass`、`today_focus` 49 项通过。覆盖颜色采样、页间差异、浅色选择保存、深色回落及既有降级。差异检查和文档链接检查通过。
- 隔离 Android API 36.1 模拟器（Impeller OpenGLES）使用相同着色器捕获 1080×2400 独立背景和实际应用「今日」「课表」的合成示例，目检色场与前景可读性。截图和日志保存在本地，真机 Vulkan 和功耗待验。用户已审核通过这一款。

## 0.5.1 发布验证

- 发布源码 `70c0a5c4755f8c7e0b36aa93227cf87f7eb5d6e4` 经 PR #15 合入 `main`，精确 `quality`、`dual-preview` 均通过。隔离 Android API 36.1 模拟器上 R8 XLS 合成测试 1/1 通过，之后从同一干净源码顺序重建正常包名双包，核对兼容证书、版本、模式、固定引擎、公开资产和 ZIP 完整性。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46385899146)
- 隔离模拟器离线用 `adb install -r` 从已核对摘要的公开 `0.5` 升级到最终 `0.5.1` 正常版，初次安装时间维持一致，设备 APK 摘要与发布文件一致。用合成示例观察到今日波浪进度条、四项背景选择及选用「极光柔幕」后今日页渲染变化。真机 Vulkan 与功耗未复验。
- `v0.5` 已撤回为草稿，原标签对象与四个附件摘要核对一致，公开 APK 请求返回 404。`v0.5.1` 已公开预发布，四个附件大小及远端 SHA-256 与本机归档一致。[发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.5.1) · [附件明细](releases/0.5.1.md)

## 2026-11-30 背景主题与今日进度条集成

- 依据 Antigravity 背景设计对话 `5816fb42-2e81-422f-bb5e-0ab5f5566505` 与原分支 `codex/backdrop-themes` 的 `361273a`、`727392a`、`95b2734`，在 `main@4ef8eb6` 基线上恢复 3 套新背景、外观选择与实时预览及短暂停顿后的跨页渐变，柔和弥散仍为默认主题。原始阶段 1–2 已经用户审核，`4a204eb` 曾在 `Pixel_8_API_36`（Impeller OpenGLES）核对四套主题和浅深色渲染，记录见 `e3f9662`。这次集成未复做设备目检，真机 Vulkan 与功耗待验。
- 背景分项 `python scripts/check.py --changed --base origin/main` 按共享着色器和资源注册选择全量主机检查。Flutter 静态分析通过，默认组 491 项通过、9 项条件跳过，直取专项 23 项通过。报告 `build/checks/report-333e29fbdfd94086aea9a936b350c242.json`。
- 今日焦点卡依据 Antigravity 对话 `6077f40f-4dae-4635-9247-bc5aa2356f97` 中用户确认的 Pen 设计，集成 `29ca53f` 的 Flutter 实现、规范与测试。以背景集成提交 `e5bdc18` 为基线执行 `python scripts/check.py --changed --base HEAD`，静态分析通过，49 套默认测试 444 项通过、9 项条件跳过，直取专项 23 项通过。涵盖进度语义、浅深色、高对比度、减少动画、隐藏、后台与停用环境动效。报告 `build/checks/report-96a62c45690844028dc2680800c5594f.json`。本轮未进行设备视觉复验。

## 2026-11-30 轻新课堂直播底层实现

- 用户授权先做业务和原生播放底层，并暂缓界面。分项 1 新增受限直连 WebView 查询、场次匹配及认证后重查。定向 Flutter 静态分析无问题，直播业务与既有课堂/播放器四组共 25 项测试通过。5 组课堂脚本、37 项工具测试和文档检查通过。真实 WebView 客户端、校方水印查询返回及整版入口待验。
- 分项 2 新增直播独立媒体传输规则、播放组的实时位置、首帧和结束状态、一次有限恢复及后台释放。主机 Java 验证直播与录播来源隔离、越界重定向拒绝及既有传输，录播播放准备 Node 回归通过。
- Android 16 模拟器隔离版 `cn.bucm.campus_schedule.mediatest` 的 7 项合成媒体测试通过。新增用例验证直播在清单的默认实时位置解码、单路音频和清单关闭后停止，另六项为录播回归。第一次测试因模拟器失去 ADB 连接中断，使用宿主 GPU 并关闭 Vulkan 后复跑通过。报告保存在本机忽略目录 `build/native-media-summary.json`。真实直播、原生会话回跳、水印和网络恢复效果随整版候选验证。
- 隔离测试后从当前工作树重建普通 debug APK，包名 `cn.bucm.campus_schedule`，版本 `0.5` / `code17`。已核对直播桥接脚本与源码字节一致，合成媒体素材未打包。SHA-256 为 `07876b35585f598949a3b8ec93d334d175496667857f0fbbc5354abedf8639ae`。

## 2026-11-30 轻新课堂直播调研

- **桌面校方实测。** 应用源码基线 `4ef8eb6`。本人完成官方 CAS 后，从「课程平台 → 课程中心 → 今日课程 → 查看直播」打开一场真实课堂。校方当日课表的一行与播放路由的课程、教室、课时标识全部一致。当前样本为 `flag = 1` 且可查看直播，另一条 `flag = 2` 且有回放标识，页面显示「查看回放」。本次 `livePermission` 为真。另一次抽查直播按钮仍在，媒体清单已数分钟未更新，停更原因和同场自然下播均未确认。
- **桌面播放实测。** 三路均解码出视频帧，24 个不同 HLS 分片均为 HTTP 200。观察到默认 HTTPS 端口 443 的 `qxkt3.bucm.edu.cn/live/`，一份媒体清单的目标分片长度为 2 秒，含媒体序列且无结束标记。校方播放器脚本配置观看记录请求，本轮采样未观察到实际提交。记录仅保留脱敏的契约和汇总状态。[直播接入契约](CLASSROOM.md#直播接入契约)
- **验收状态。** 用户已确认首版为 HTTPS 直连和整版验收。WebVPN 实测仅到独立登录页。当前是桌面调研和开发交接，尚无直播功能实现、App 合成测试、模拟器播放或 Android 真机播放证据。真实权限拒绝、同一场自然下播，以及真机出声和生命周期留待候选验证。[开发计划](DEVELOPMENT_PLAN.md#轻新课堂直播)
- **交接文档检查。** `python scripts/check.py --module docs` 核对 424 个本地文件目标通过，本次新增章节锚点与 `git diff --check` 另行核对通过。

## 0.5 发布验证

- 2026-11-30 按用户授权通过 [PR #12](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/12) 合入 `main`。发布候选 `f9869db` 与最终提交 `e5e3bd44d390c7b2b12b8583d368ff6c08c55ee0` 文件树一致。全量宿主检查通过，Flutter 静态分析 0 问题、默认组 485 项通过和 9 项跳过、直取组 23 项通过。PR 检查通过，精确主线提交的 `quality` 和 `dual-preview` 均成功。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46352156577)
- 在隔离 Android API 36.1 模拟器验证最终源码，`school_adapter_test.dart` 的 3 项合成用例通过，隔离 R8 XLS 用例 1/1 通过。隔离测试后重建正常包名双包。正常版从已核对摘要的公开 `0.42` 覆盖升级，切换到主机 GPU 并关闭模拟器 Vulkan 后完成离线冷启动，四个一级导航入口可见。设备 APK 摘要与最终上传的正常版一致。
- 从同一干净提交以发布模式顺序构建双包。核对 `0.5` / `code17`、正常包名、debug 与 release 模式、兼容证书、固定 Flutter 引擎、公开资产及 ZIP 完整性。匿名 GitHub API 限额时，经授权登录的 GitHub CLI 读取同一精确运行与作业响应，原验证器仍执行同样的校验。
- `v0.5` 已公开预发布。标签指向合入提交，四个附件的状态、大小和 SHA-256 与验签归档一致。真实学校阶段 5 验收继续按分项记录。[发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.5) · [附件明细](releases/0.5.md)

## 2026-11-30 0.5 发布准备

用户授权保存当前进度、合入 `main` 并公开预发布 0.5。本次以阶段 5 真机隔夜复测后的 `ba600a1` 为功能基线，增加 `0.5` / `code17` 版本与发布说明。阶段 5 的待验项继续保留。 [发布说明](releases/0.5.md)

## 2026-11-30 阶段 5 真机隔夜复测

- 同一 Android API 37 物理手机继续使用 `e7bbab1` 的 `0.42` / `code16` release 预览，设备 APK 摘要匹配。以 UTC+8 00:42:09 首次真机登录回读为起点，手机和电脑在本次复测均显示 11 月 30 日上午，距起点约 10 小时 58 分钟。这次记为隔夜复测，24 小时检查点尚未到达。
- 蜂窝网络下从课表打开一门课程，主动点击「刷新录播」。11:39:52 显示「导入完成」，1/1 组完成、1 个学校来源、0 组未匹配、0 组失败。连接过程中出现「打开学校页面」入口，未出现需本人处理的密码、短信或扫码。本次取得新的目录结果，未观察到自然失效或凭据提交。
- 蜂窝网络下主动刷新图书馆楼层目录，11:40:46 显示未能读取及检查网络提示。官方预约网页入口显示「正在连接图书馆预约页面」与可用的「打开学校页面」，随后呈现官方预约网页。该样本只证明网页外壳可达，原生目录未取得，无法判断认证状态。
- 本人切换到校园网，设备回读默认网络为 Wi-Fi。图书馆进入原生短信二次验证，本人确认此前手动输入和提交账号密码均为 0 次，未主动清除会话。原生短信页须匹配本次密码认证尝试，结合当前版本一次性凭据恢复保护，确认触发了前台保存账密重登。单次提交限制由代码及既有合成用例验证，本轮未抓取或计数学校请求。
- 本人完成短信验证，11:44:27 回读时 App 已返回「选座」并显示可选楼层目录，未再点击刷新。本轮图书馆只读查询恢复通过。录播尚未出现需要重登的样本，直连 CAS 的扫码和手机号仍待验。

## 2026-11-30 阶段 5 真机校园登录与保存

- 在 Android API 37 物理手机复核 `e7bbab13fa436c8ca72cbc3e80e46cf592431c4f` 的 Android `0.42` / `code16` release 预览，设备端 APK SHA-256 与验签文件一致。从设置打开原生校园登录页，显示账号密码、企业微信扫码和手机号选项。
- 本人在手机上使用账号密码登录，确认遇到并完成校方短信二次验证，主动勾选 App 的「保存账号密码」。在 UTC+8 00:42:09 回读观察到已返回设置，且「隐私与数据」的独立清除已保存账密操作可用，表明 App 已检测到本机保存记录。该时间为验证观察时刻。校方记住选项与系统自动填充状态未核对。
- 随后打开课表，直接显示已有本地课表及手动刷新入口。此处只记真机首屏观察。联网刷新及其可能出现的登录回跳单独验证。录播和图书馆自然失效后的恢复需各自采样。
- 本人主动点击课表刷新后，导入页提示登录校园账号。认证入口打开学校 WebVPN 企业微信扫码页，本人完成校方认证。回跳后真机显示「已返回学校页面」，「自动导入」按钮可用并等待再次点击，未自动开始导入。该样本验证 WebVPN 课表回跳的手动接续行为。
- 本人再次点击「自动导入」并确认成功。真机随后回到课表，设置的教务课表卡显示本学期更新于 2026-11-30 00:51（UTC+8）。本次验收覆盖本人发起、认证回跳后再次点击、刷新成功和本机更新时间更新。
- 同一真机随后从设置再次打开校园登录，直接回到设置并显示「校园账号登录成功，教务系统已可访问」。未出现直连 CAS 表单，本轮未进入直连扫码或手机号登录。图书馆点击「登录校园账号」后直接显示可选楼层目录，本人无需再次验证。本次只核对只读入口与楼层目录，未判定是否读取保存凭据。
- 从课表打开一门课程并点击「刷新录播」。连接时出现「打开学校页面」入口，未要求本人再认证，随后显示「导入完成」；结果为 1/1 组完成、1 个学校来源、0 组未匹配、0 组失败。本次只核对单门真实课程目录读取及导入。上述同日观测均未触发可确认的自然会话失效。

## 2026-11-30 图书馆校园网提示与学校网页加载补验

- 补验范围为图书馆校园网提示 `e10f4b3` 及共用学校网页加载组件和入口 `e7bbab1`。在干净提交 `e7bbab13fa436c8ca72cbc3e80e46cf592431c4f` 运行 `flutter analyze --no-pub`，0 问题。使用 `flutter test --no-pub` 验证 `library_seat_queries_test.dart`、`settings_test.dart`、`classroom_page_test.dart`、`school_loading_view_test.dart`、`campus_login_native_test.dart`、`classroom_connection_test.dart` 和 `classroom_recovery_page_test.dart`，合计 134 项通过。覆盖选座和我的预约的提示、320dp 双倍字与深浅色、减少动画、手动打开网页、加载与原任务恢复。预约和取消使用合成样本。
- 原工作分支的手动触发被现有分支规则拒绝。在 `codex/verify-school-loading` 上对相同 SHA 的推送检查中，`quality` 成功，双包按配置跳过。随后手动预览的 `quality` 和 `dual-preview` 均成功，已核对 APK、构建日志及检查报告三个远端产物均已上传。[推送检查](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46283285551) · [精确提交的双包 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46283415495)
- 使用仓库锁定依赖和兼容签名顺序构建 Android `0.42` / `code16` 双预览包，包名 `cn.bucm.campus_schedule`，两包嵌入源码标识为 `e7bbab13fa436c8ca72cbc3e80e46cf592431c4f`。模式、签名、引擎、公开资产和 ZIP 完整性核验通过。本机忽略目录 `build/flutter-previews/e7bbab13-71dad694e51f4e4ab79f8314c5201dda/` 保存 APK、`build-metadata.json` 和 `SHA256SUMS.txt`。debug 摘要为 `86f9e747e365745e0be9c67d2489fac0a380b72e7b307a88b4071c1cb8089f23`，release 摘要为 `88ca05ae29a5521379aa528abd0a8303c7ac74e7586cee47649e27aa5b0ffac1`。
- Android API 37 物理手机以 `adb install -r` 从 `49ae304` 兼容签名预览覆盖安装 release 预览包，设备端 APK 摘要与本机一致。真机界面抽查通过。图书馆选座与切换我的预约后可见校园网提示，「打开学校预约网页」进入 WebView，「返回应用」回到原页。设置里的原生校园登录提供「打开学校官方页面」，点击后出现 WebView，系统返回回到设置。
- 设备抽查覆盖提示、打开网页和返回。加载动画和慢加载状态已有合成测试证据，真机未捕捉到等待过程。真实学校认证、录播与图书馆自然失效后的恢复、课表手动刷新及跨天采样仍按阶段 5 验收。

## 2026-11-29 原生校园登录阶段 5 验收预览包

- 基于干净提交 `49ae304b2b9a83726639f552de62214edc6116d4`（工作分支 `zhihaorao8-web/research-login-session-auth`）顺序构建 `kind: preview` 双包（Android `0.42` / `code16`，包名 `cn.bucm.campus_schedule`，Flutter SDK `3.47.9` / `c197ca5199e9ee5661e865596c9c07294dfab51c`），并经 `scripts/build_flutter_previews.ps1` 与 `scripts/verify_apks.py` 静态核验通过（输出位于被忽略目录 `build/flutter-previews/49ae304b-aeb0cf55fb3c42ce9df7ba5788cbf7fc/`，含 `build-metadata.json` 与 `SHA256SUMS.txt`）：
  - `campus-schedule-0.42-android-debug.apk`：`230185076` 字节，SHA-256 `7c5535202bfd6c56e3d5850e400f08038622f6e4dabb7ec8fc861cff12781fbc`（`debuggable: true`，`arm64-v8a` / `armeabi-v7a` / `x86_64`）。
  - `campus-schedule-0.42-android-release.apk`：`68480712` 字节，SHA-256 `51588650c3ebcfcbda014c7df66d6d3250b01069d9633bc5f5a7d70f7bc13bd2`（`debuggable: false`，`arm64-v8a` / `armeabi-v7a` / `x86_64`）。
- 静态核验覆盖模式（`kernel_blob.bin` / AOT `libapp.so`）、版本与 `code`、包名、嵌入源码标识（无 `-modified`）、单一有效签名（证书 SHA-256 `4584a62b3daab61954f0842f65c4d7974f9cf9bb84155b150741b7d538faf40c`，与 `0.42` 兼容开发签名一致，支持保留已有离线数据的 `adb install -r` 覆盖安装）、ZIP 完整性、公开脚本/图标/品牌/许可逐字一致性、固定 Flutter 引擎指纹及测试媒体/私人缓存排除。
- **尚未验证（待阶段 5 真机实测）**：本次预览包尚未安装到物理真机或模拟器；真实校方直连 CAS 登录（账号密码、短信二次验证、企业微信扫码导出相册与客户端唤起、手机号登录）、录播与图书馆前台单次自动登录回跳、课表手动刷新及自然跨天失效采样仍待用户在真机执行并确认。

## 2026-11-29 原生校园登录阶段 4（已审核通过）

- 凭据桥接在 Android 前台只接受官方直连 CAS 及指定录播或图书馆服务，清除或离开前台后丢弃迟到结果。Flutter 在提交前复核请求状态，沿用既有顶层文档和表单同调用校验。真实账号、短信及校园会话均未用于检查。
- 在新建隔离 Android API 36.1 模拟器执行 `flutter test --no-pub integration_test/school_adapter_test.dart -d emulator-5554`。3 项通过，覆盖合成账密的 Keystore 保存、限定读取、清除后不可读、跨目标及无权地址拒绝、禁网 Android WebView 单次表单提交和既有合成课表解析。
- 登录页由 Antigravity Neon（high）实现，复用原生密码等待、错密和短信验证状态。Codex 集成前将录播回跳测试改为等待合成 WebView 的就绪回调，消除测试时钟与资源加载的竞态。登录页合成检查覆盖有效会话零取凭据、一次提交、过期回调丢弃、错密回落本人操作、快速短信回跳及零重复保存。
- 录播单课程目录和点播、图书馆前台座位查询接入单次重登。点播沿用原课时的身份与权限核验。座位登录回跳最多恢复一次读取，预约或取消中断仅查单。课表回到学校页面后等待本人再次点击，离线数据保留。模拟宿主验证了图书馆只读恢复和教务回跳零次自动导入。
- `--flow auth-recovery` 静态分析 0 问题，4 组 Node、106 项默认及 23 项直取通过（`report-b53bd9bb15984d8090617f80c1af5614.json`）。录播回跳测试换用确定性资源回调后，对认证、录播、设置与图书馆重新执行 13 套宿主 Flutter 测试，共 199 项通过。Android 合成集成终态复跑 3 项通过，测试 APK SHA-256 为 `305a2bf8bee095e808223d116a5ae316e39d76b499e38a2b78f9cd4c185336a2`。
- 2026-11-29 阶段 4（`2b8ad4c`、`5c47ae8`、`e6b4730`）已获用户审核通过，现进入阶段 5（真机联调与自然跨天验收）。新版真实校方登录、短信和业务回跳仍待本人授权联调，物理真机和自然跨天失效恢复待阶段 5 实测。

## 2026-11-28 原生校园登录阶段 3（已审核通过）

- **当前分支与基线**：工作分支 `zhihaorao8-web/research-login-session-auth`，阶段 2 审核基线 `60a87e7`；阶段 3 已按 3 个独立代码/测试提交与规范同步（`9d25abe`）推送，并于 2026-11-28 获用户审核通过、先行保存进度，暂停于阶段 4 启动前。
- **公开校方页面实况核查（只读内存检查 `https://cas.bucm.edu.cn/cas/login`、`login10.js?v=20251128`、`login-qrcode.js`、`qrcode.js`，未保存任何会话或图片）**：
  - `login-qrcode.js` 对 `#qrcode` 使用 Canvas+Image 绘制并于过期后叠加 `.code-gray`/`.code-fail`/`.code-refresh`（180s 后失效），`login10.js` 点击一次 `#qrcode_login` 后会解除自身绑定并在 `#password_login` 中重新初始化事件，因此未过期刷新需切过 `password_login` 再切回 `qrcode_login` 或直接点击 `.code-refresh`。
  - 手机登录（`#loginByMobile`）中 `sendMobileCode` 成功提示（`发送成功，验证码有效期5分钟，请注意查收`）与错误提示均写入 `#errormsg`，且多账号手机会向 `#accountForm` 填充 `#chooseloginid` / `div[name="numbercard"]`。
- **已交付代码与测试（全部已提交并推送）**：
  1. `1765358`（`Extend Android login actions and native CAS QR/mobile protocol`）：更新 [AndroidManifest.xml](../mobile/android/app/src/main/AndroidManifest.xml)（新增 `WRITE_EXTERNAL_STORAGE` `android:maxSdkVersion="28"` 及 `<queries>` 下 `com.tencent.wework`、`com.tencent.mm` 包可见性声明），新增 [CampusLoginActions.java](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/CampusLoginActions.java)（PNG 魔数与 64–2048 尺寸校验、`MediaStore` / legacy 相册写入与异常清待处理条目、白名单客户端可用性查询与 `getLaunchIntentForPackage` 拉起），更新 [MainActivity.java](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/MainActivity.java)（新增 `cn.bucm.campus/login_actions` 通道、`saveQrImage` 权限请求回调与 `onDestroy` 清理；保持 `cn.bucm.campus/credentials` 不暴露 `read`），更新 [runtime_config.dart](../mobile/lib/config/runtime_config.dart)（`AppChannels.loginActions`）、[campus_native_login.dart](../mobile/lib/platform/campus_native_login.dart)（`CampusQrState`、`CampusScanClient`、`CampusScanLaunchResult`、`decodePngDataUrl`、`saveQrImage`、`availableScanClients`、`launchScanClient` 及 `#qrcode` / `#loginMobile` / `#accountForm` 受限 JS 协议）与 [campus_login_page.dart](../mobile/lib/ui/auth/campus_login_page.dart)（枚举穷举过渡分支）。
  2. `14515fb`（`Add native CampusQrForm and CampusMobileForm widgets and tests`）：在 [campus_login_forms.dart](../mobile/lib/ui/auth/campus_login_forms.dart) 新增 `CampusQrForm`（载入/纯白二维码承载/过期刷新/显式保存/企业微信与微信按钮/无客户端提示与状态横幅）与 `CampusMobileForm`（脱敏控制器、纯白图形验证码承载与刷新、主动获取短信与倒计时、6 位验证码提交、320dp 深色 2.0x 高对比度及键盘安全适配），并在 [campus_login_forms_test.dart](../mobile/test/campus_login_forms_test.dart) 新增 2 项合成 PNG 组件测试（全套 13/13 通过）。
  3. `ed23b3f`（`Integrate QR and mobile login flows into CampusLoginPage`）：在 [campus_login_page.dart](../mobile/lib/ui/auth/campus_login_page.dart) 接入原生扫码与手机号流程（保持 WebView 在拉起外部客户端及切签期间存活，回前台只读检查认证回跳或刷新/倒计时状态而不自动重发短信；切换、取消、打开官方页与完成时立即清理 `_qrBytes`/`_captchaBytes` 与轮询定时器；多账号自动退回官方页；手机号登录不触发凭据保存且与账号密码 `#PM1` 短信二次验证完全隔离），同步在 [campus_native_login.dart](../mobile/lib/platform/campus_native_login.dart) 改用 `getElementById` 选择 `#password_login`/`#qrcode_login` 以避免脚本字符串干扰现有重试计数断言，并在 [campus_login_native_test.dart](../mobile/test/campus_login_native_test.dart) 新增 5 项单元契约及端到端合成测试。
- **阶段 3 已运行验证（合成宿主检查与 Android Java 编译，全部退出码 0）**：
  - `1765358`：`dart format`、全包 `flutter analyze --no-pub`（0 问题）、`flutter test --no-pub test/campus_login_native_test.dart`（11/11 通过）、`mobile/android` 下 `.\gradlew.bat :app:compileDebugJavaWithJavac '-Dhttp.nonProxyHosts=*' '-Dhttps.nonProxyHosts=*'`（`BUILD SUCCESSFUL`，41s，96 tasks）、`git diff --check`。
  - `14515fb`：`dart format`、`flutter analyze --no-pub lib/ui/campus_login_forms.dart test/campus_login_forms_test.dart`（0 问题）、`flutter test --no-pub test/campus_login_forms_test.dart`（13/13 通过）、`git diff --check`。
  - `ed23b3f`（终态代码/测试）：`dart format`、`python scripts/check.py --flutter C:\studentsAPP\build\toolchain\flutter\bin\flutter.bat --module tooling --module ui --module adapter`（37 tooling、图标/示例、4 组 Java、6 组 Node、全包 `flutter analyze --no-pub` 0 问题、20 套默认 Flutter 测试 243 通过 / 1 既有可选预览跳过，报告 `report-afd93edd35cb42d39873c2cd7dfb33ae.json`）、`python scripts/check.py --flutter C:\studentsAPP\build\toolchain\flutter\bin\flutter.bat --flow auth-recovery`（`flutter analyze` 0 问题、4 组 Node、默认 101 通过、直取 23 通过，报告 `report-97b5537200a84f26b8a3ab05a21e1354.json`）、`.\gradlew.bat :app:compileDebugJavaWithJavac '-Dhttp.nonProxyHosts=*' '-Dhttps.nonProxyHosts=*'`（`BUILD SUCCESSFUL`，26s，96 tasks）、`git diff --check`。
- **尚未验证（明确区分边界，未自动运行）**：
  - Android 真机/模拟器运行时核验 `CampusLoginActions` 写入系统相册（API 29+ 免权限 `MediaStore` 与 API 26–28 动态权限路径）、企业微信/微信从本机相册识别导出的直连 CAS 二维码、普通微信能否识别、从 App 拉起客户端仅到首页或可直达扫一扫的实际系统表现，以及 180s 自然过期刷新。
  - 本人授权学校官方直连 CAS（`cas.bucm.edu.cn`）与真实手机账号的图形验证码加载/刷新、短信发送/倒计时、多账号选择弹窗退回官方页及登录后业务回跳实测；阶段 4（录播与图书馆前台单次自动登录）尚未启动，待用户审核阶段 3 后推进。

## 2026-11-28 原生校园登录阶段 2（已审核通过）

- **当前分支与基线**：工作分支 `zhihaorao8-web/research-login-session-auth`，阶段 1 审核基线 `57bb8f6`；阶段 2 已按 4 个独立代码/测试提交推送，并于 2026-11-28 获用户审核通过（同步提交 `60a87e7`）。
- **已交付代码与测试（全部已提交并推送）**：
  1. `962b173`（`feat(ui): add native campus login forms, container and widget tests`）：新增 [campus_login_forms.dart](../mobile/lib/ui/auth/campus_login_forms.dart)（`CampusPasswordForm`、`CampusSmsForm`、`CampusLoginContent`）、[campus_login_forms_test.dart](../mobile/test/campus_login_forms_test.dart)（11 项合成组件测试），并在 [check_plan.py](../scripts/check_plan.py) 登记 `campus_login_forms`；遵循正式短信挑战无独立发送/重发入口的实测确认，`CampusSmsForm.onRequestCode` 保持可空。
  2. `1a0d228`（`feat(auth): harden Android credential store and native CAS login protocol`）：新增 [CampusCredentialStore.java](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/CampusCredentialStore.java)（`noBackupFilesDir` + `AndroidKeyStore` `AES/GCM/NoPadding`、密钥失效重建、内部 `read()`/`hasSaved()`、`clear()` 必删密文、`Credentials.toString()` 脱敏）、加固 [MainActivity.java](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/MainActivity.java)（`credentialGeneration` 与 `save`/`clear`/`hasSaved`/`clearSession` 代次防竞态，阶段 2 通道不暴露 `read`）、新增/加固 [runtime_config.dart](../mobile/lib/config/runtime_config.dart)（`AppChannels.credentials`）、[school_adapter.dart](../mobile/lib/platform/school_adapter.dart)（`CampusNativeLogin.clearWithSession`）与 [campus_native_login.dart](../mobile/lib/platform/campus_native_login.dart)（`CampusCredentials` 脱敏类、区域安全的串行代次队列、CAS 顶层表单同调用检验、`ST-` 回跳校验、分类错误与严格脱敏手机号正则）。
  3. `db460b0`（`feat(ui): wire native password and SMS login into CampusLoginPage with e2e tests`）：将 `CampusLoginContent`、`CampusPasswordForm`、`CampusSmsForm` 接入 [campus_login_page.dart](../mobile/lib/ui/auth/campus_login_page.dart)，扩展 [campus_login_webview.dart](../mobile/test/support/campus_login_webview.dart)，新增 [campus_login_native_test.dart](../mobile/test/campus_login_native_test.dart)（单元契约/串行队列防竞态 + Android 端到端合成测试，覆盖未勾选零保存、勾选后 `ST-` 回跳单次保存、错密保留账号清密码后重试、短信挑战隐藏标签与无重发及错码/限流/发送失败/过期/取消、现有会话及无票据返回零保存、保存失败提示、换号覆盖、`clear()`/`clearSession()` 途中及保存中阻断迟到写回、打开官方页/切换方式/未知表单兜底及退后台不自动提交），同步调整 [settings_test.dart](../mobile/test/settings_test.dart) 切签重试断言并在 [check_plan.py](../scripts/check_plan.py) `adapter`、`ui`、`auth-recovery` 登记 `campus_login_native`。
  4. `6a29240`（`feat(ui): add independent saved credential clear entry in PrivacyDataPage`）：在 [privacy_data_page.dart](../mobile/lib/ui/settings/privacy_data_page.dart) 更新凭据与本地数据说明文案，新增独立中性「清除已保存的校园账号密码」确认入口及状态监听，「退出学校会话」同步标记已保存账密清除且保留离线课表；更新 [settings_test.dart](../mobile/test/settings_test.dart) 覆盖无保存禁用、独立取消/确认/不退出会话、清除失败恢复、退出学校会话联动清除与示例模式行为。
- **阶段 2 已运行验证（合成宿主检查与 Android Java 编译，全部退出码 0）**：
  - `962b173`：`dart format`、`flutter analyze --no-pub lib/ui/campus_login_forms.dart test/campus_login_forms_test.dart`（0 问题）、`flutter test --no-pub test/campus_login_forms_test.dart`（11/11 通过）、`python scripts/check.py --module tooling`（37 项用例及图标/示例检查通过，`report-f58531547f0944e882e74bcc48e1e38a.json`）、`git diff --check`。
  - `1a0d228`：`dart format`、`flutter analyze --no-pub lib/config/runtime_config.dart lib/platform/school_adapter.dart lib/platform/campus_native_login.dart`（0 问题）、`mobile/android` 下 `.\gradlew.bat :app:compileDebugJavaWithJavac '-Dhttp.nonProxyHosts=*' '-Dhttps.nonProxyHosts=*'`（绕过本机 `~/.gradle/gradle.properties` 中失效代理 `127.0.0.1:7890` 后 `BUILD SUCCESSFUL`，96 tasks）、`git diff --check`。
  - `db460b0`：`dart format`、`python scripts/check.py --flutter C:\studentsAPP\build\toolchain\flutter\bin\flutter.bat --module tooling --module ui --module adapter`（37 tooling、图标/示例、4 组 Java、6 组 Node、`flutter analyze` 0 问题、20 套默认 Flutter 测试 235 通过 / 1 既有可选预览跳过，报告 `report-9cae0081e32a40cc89b6ab30910b6aad.json`）、`python scripts/check.py --flutter ... --flow auth-recovery`（`flutter analyze` 0 问题、4 组 Node、默认 96 通过、直取 23 通过，报告 `report-8ab33ac7212f41eea1e3768138bad385.json`）、`git diff --check`。
  - `6a29240`（终态代码/测试）：`dart format`、`python scripts/check.py --flutter C:\studentsAPP\build\toolchain\flutter\bin\flutter.bat --module tooling --module ui --module adapter`（37 tooling、图标/示例、4 组 Java、6 组 Node、全包 `flutter analyze` 0 问题、20 套默认 Flutter 测试 236 通过 / 1 既有可选预览跳过，报告 `report-99d1c66fc38f4f6b86d4317ff7524762.json`）、`python scripts/check.py --flutter ... --flow auth-recovery`（`flutter analyze` 0 问题、4 组 Node、默认 96 通过、直取 23 通过，报告 `report-003e6feb702f4e2eaf1bf0cbd56f83e9.json`）、`.\gradlew.bat :app:compileDebugJavaWithJavac '-Dhttp.nonProxyHosts=*' '-Dhttps.nonProxyHosts=*'`（`BUILD SUCCESSFUL`，25s）、`git diff --check`。
- **尚未验证（明确区分边界，未自动运行）**：
  - Android 模拟器/真机运行时验证 `CampusCredentialStore` Keystore 加解密、密钥失效重建、退后台/重启后持久状态及 `PrivacyDataPage` 真机视觉抽查尚未执行。
  - 本人授权学校官方直连 CAS（`cas.bucm.edu.cn`）与真实账号的原生账号密码/短信二次验证实测尚未执行；阶段 3（二维码保存与手机号登录）及阶段 4（录播/图书馆前台单次自动登录）尚未启动，待用户审核阶段 2 后推进。

## 2026-11-28 原生校园登录阶段 1

- 用户审核通过原生登录开发方案。新增测试用的 Dart 登录流程模型，复用生产代码中的 `campusCasForm` 和 `CampusLoginTarget.isDestination`。模型使用合成账号、表单和短信挑战接续录播或图书馆业务，未接入实际 WebView 或用户数据存储。十项新增用例覆盖有效会话零凭据读取、同一次登录中的短信验证、业务就绪和单次恢复、错误来源及提交目标、子框架、重复请求、同地址重新导航、切换方式、退后台和取消。
- `python scripts/check.py --flow auth-recovery` 使用本机已安装的 Flutter SDK 通过，静态分析 0 问题、4 组 Node 检查和 Flutter 专项均通过，直取 23 项通过。`python scripts/check.py --module tooling --module docs` 验证 37 项工具用例和本地文档目标。
- 本人在桌面 Ego Browser 的学校官方 CAS 页提交账号密码，确认本次未遇到短信验证而直接跳转门户。门户根页显示 `ERR_CONNECTION_CLOSED`，尝试已知 HTTPS 门户入口后未取得门户就绪证据。同一浏览器会话打开图书馆后，座位目录只读检查返回 HTTP 200、业务成功且数据为列表，未再次进入登录页。未保存凭据、短信或目录内容。
- 同一桌面浏览器通过教务的直连 CAS 入口请求重新认证。本人提交账号密码后，学校在同一个 `/cas/login` 路径显示独立的短信验证界面。原登录方式标签和密码输入框已隐藏，短信输入框 `PM1` 的 HTML 长度上限为 6，当前样本无需另输手机号。本人完成校方验证后回到教务，页面出现课表就绪标识。短信的发送时机、重发和失败提示留待阶段 2 核对。
- 教务目标的官方扫码页显示内联二维码图片并提示用企业微信扫描。重新加载该页后，页面内比较确认图片发生变化，只记录比较结果。本人扫描更新后的二维码并确认，原扫码标签页回到教务并出现课表就绪标识。阶段 3 在 Android 上继续验证二维码自然过期、保存到相册、普通微信识别与直接打开扫一扫。此次桌面测试未保留二维码或会话数据。
- 阶段 1 合成验证和所列桌面样本已完成，等待用户审核。后续原生界面、本机加密保存及录播、图书馆的 Android 认证回跳按[开发计划](DEVELOPMENT_PLAN.md)分阶段验收。图书馆既有的三种官方认证回跳见[前次学校验证](#2026-11-21-校园账号登录阶段-1-官方认证流程验证)。

## 2026-11-27 Orca 派单配置

- 在 `8139876` 的派单规则上扩展 T3 Code 和 Orca 的职责范围。在 Orca 设置页回读确认「外观与前端派单」属于 `studentsAPP`，提示词指定 Codex 协调、Antigravity 负责全部界面工作。已核对保存的完整提示词和标签栏入口。文档检查的 355 个本地文件目标及 Git 差异检查通过，实际 Worker 回传待具体任务验证。

- 基于 `c90cdc0`，在本机 Windows Orca `1.4.280` 保存「Flutter 设计派单」。设置页回读确认命令范围为 `studentsAPP`，类型为 Codex 代理提示，项目标签栏已显示该入口。
- 仓库 [Orca 派单流程](PROJECT_MANAGEMENT.md#orca-多-agent-协作) 复用既有任务模板。用安装版 CLI 的 `--help` 核对 `worker-start`、`worker-show` 和 `worker-read` 参数。文档检查与 Git 差异检查通过。此项验收覆盖保存回读及命令参数，实际 Worker 启动和回传留待已确认的设计任务验证。

## 2026-11-27 Orca 工作树初始化

- 在 Windows Orca `1.4.280` 的 `studentsAPP` 项目核对当前 `fangtooth` 工作树（基线 `604097f`），确认 Codex 和 Antigravity 可被 Orca 发现，且两者的托管状态 Hook 已安装。项目 Setup Hook 已通过设置界面保存，CLI 回读与验证脚本一致，运行策略为默认执行、等待设置完成后启动 Agent。
- 在当前工作树用 Windows `cmd` 执行该 Setup Hook。7 个固定 SHA-256 的 XLS 依赖校验完成，生成 Flutter 依赖配置，`flutter pub get --enforce-lockfile` 通过。`pubspec.lock` 字节和修复后的 LF `pubspec.yaml` 字节及修改时间保持一致。用合成环境令依赖步骤返回 `37`，Hook 返回同一退出码且后续准备步骤未执行。验收覆盖当前工作树的初始化命令和保存回读。
- `python scripts/check.py --module docs` 的 351 个本地 Markdown 文件目标检查通过，`git diff --check` 通过。

## 0.42 发布验证

- 正式启动图标和学期内找课经 [PR #8](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/8) 合入 `main` 的 `b10f09ce27e61466d0fa88059201ddda9b44cb76`，公开预发布 `v0.42`（Android `0.42` / `code16`，Flutter `0.42.0+16`）。[GitHub 发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.42)
- 候选 `8bf789d` 与 `main` 合入提交的文件树一致。全量 `--all` 静态分析 0 问题，默认 Flutter 432 项通过、9 项跳过，直取配置 23 项通过。`main` 精确 CI 的 `quality`、`dual-preview` 均成功。[GitHub Actions](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/45993383746)
- 专用 Android 模拟器通过隔离 R8 XLS `1/1`，正常 release APK 冷启动、版本、合成搜索入口及应用抽屉图标确认。真机和真实学校课表另行验证。
- 从干净 `b10f09c` 顺序构建兼容签名双包，包身份、实际模式、公开资产及 ZIP 完整性通过核验。GitHub 四份公开附件的大小和 SHA-256 与本地归档一致。[附件和摘要](releases/0.42.md#验证与附件)

## 历史验证汇总（0.3–0.41.1 与工程优化 A–F）

| 对象 | 已有证据 | 未完成/限制 |
|---|---|---|
| 0.41.1 修复与发布（`main@b87784a2`） | PR #6 已合入 `main` 并公开预发布 `v0.41.1`（`0.41.1/code15`，保留 `v0.41` 标签与附件不变）。修复 `v0.41` 点击课程卡片转场/Hero/周日切换全屏圆角黑块；候选全量 `--all`（52 默认套 424/9/0、直取 23/23、`report-f87c999806824ec5b3ca4697dfc5cfd7.json`）、精确 `main` CI `45400708516`、隔离 R8 XLS `1/1`、可信签名 `release` 双包（`9170362e...`/`57d96e6d...`）、模拟器 `release` 抽查及 4 份远端附件大小/SHA-256 均核对通过。[0.41.1 发布记录](releases/0.41.1.md) · [修复详情](#2026-11-24-液态玻璃转场黑块修复) | 兼容开发签名预发布；真机 Vulkan 实测与性能功耗等独立待验 |
| 0.41 集成与发布（`main@8107fed`） | PR #4 已合入，校园账号登录、设置重排、课表/录播恢复与液态玻璃阶段1–3随v0.41预发布。精确 `quality`、`dual-preview`、隔离R8 1/1、可信签名双包及四份远端摘要均通过。[0.41发布记录](releases/0.41.md) | 兼容开发签名预发布；真机性能、Vulkan及学校整页等独立待验 |
| 设置页重排（阶段 1–3，已审核通过并合入 `main`） | 阶段 1（`d685d9e`）、阶段 2（`b096c94`、`859bdd4`）与阶段 3（`40983d6`，用户已确认“审核通过”）均已审核通过；阶段 3 移除设置页图书馆快捷卡及空分组并同步 `DESIGN.md` / `ARCHITECTURE.md`；干净工作树 `flutter analyze --no-pub` 0 问题、7 套受影响测试 106/106 全通过；`Pixel_8_API_36`（`0.4`/code13 debug APK `99e9f735`）覆盖浅/深色、`320dp` `1.5x/2.0x` 换行与末项清栏、三子页往返与底栏直达「图书馆」；2026-11-22 在 `04a27af` 通过 `python scripts/check.py --all` 全量宿主检查。[阶段 3 记录](#2026-11-22-设置页重排阶段-3导航收尾与整页验收) | 物理真机整页目检与完整 TalkBack 仍待另行验收 |
| 校园账号登录（阶段 3，已获用户验收） | `bdcc287` debug 包中的录播原课时恢复与图书馆认证后只读恢复通过宿主检查。模拟器与真机保留数据安装，模拟器冷启动通过。用户确认阶段验收通过。[用户验收](#2026-11-21-校园账号登录阶段-3-用户验收) · [测试包安装](#2026-11-21-校园账号登录阶段-3-测试包安装) | 用户反馈为阶段汇总结果，设备、网络、是否触发重新认证及分项样本未单列。 |
| 校园账号登录（阶段 2，已获用户验收） | `f8f4125` 通过宿主合成回归及模拟器会话复用回跳复验。用户确认该修复包的重新认证、真机回跳、课表恢复和图书馆登录均通过。[用户验收](#2026-11-21-校园账号登录阶段-2-用户验收) · [回跳修复与复验](#2026-11-21-校园账号登录阶段-2-教务回跳误拦截修复) | 课表恢复为用户汇总反馈，完整学期逐项准确性单独验收。 |
| 校园账号登录（阶段 1，已审核通过） | 2026-11-21 在 `Pixel_8_API_36` 模拟器（0.4/code13 release 包 `e6256285`）完成官方认证流程验证与公开协议核查：图书馆直连实测账号密码、手机短信与企业微信扫码三种方式均完成本人登录、官方页回跳与原生只读恢复（`0` 写入）；同 CAS 会话免密复用进入教务系统（`jw.bucm.edu.cn`）；WebVPN 扫码登录与直连会话隔离并进入 `WebVPN - 资源站点`；真实「退出学校会话」验证保留离线课表且清除学校会话。[阶段 1 记录](#2026-11-21-校园账号登录阶段-1-官方认证流程验证) | 教务真机回跳后续已获阶段 2 验收。门户直连认证回跳及 WebVPN 扫码后恢复原课表或录播任务仍缺分项通过证据。 |
| 0.4/code13 发布 | 源码 `7a73decf` 全量 `--all` 检查、精确 `main` CI `44750357261` 成功、隔离 R8 XLS `1/1`、双包签名与 release 模拟器抽查通过。`v0.4` 已预发布，四份附件的大小和 SHA-256 已核对。同一 release 包的真实退出学校会话已在上方校园账号登录阶段 1 验证。[0.4 发布说明](releases/0.4.md) | 物理真机性能/功耗与提交/取消、完整 TalkBack、预测返回及完整学期准确性仍待验 |
| 0.3/code12发布 | 729663f本地合成/静态检查、隔离R8 XLS 1/1、同源双包签名/摘要、最终release模拟器抽查及4份远端附件核对 | 精确提交的Actions因当时账户计费限制未运行；用户仅就该次发布授权例外，不作为未来跳过CI规则 |
| 0.3 阶段 UI（历史） | 五阶段及B1/语录分项验收；最终0.3课堂页模拟器抽查 | 物理手机性能/功耗、完整读屏与预测返回等仍待验 |
| 学校链路 | 模拟器上的 WebVPN 扫码后恢复课表自动导入已通过；WebVPN 录播修复版（`69c83f6`）在模拟器通过原任务教学平台认证回跳、权限重验、原生双流短时播放及本机进度保存；用户确认真机上人工实际听音质量与完整课时播放均已验证通过（无需重验）。修复版 XLS 和 DOM 各 31 条均与独立官方导出吻合，并通过单周及切换时的旧课表保留测试。直连目录、短时播放和续播已有分项样本。[课表复验](#2026-11-23-课表读取修复) · [录播复验](#2026-11-23-录播-webvpn-回跳验收) | 水印组合、门户直连回跳、真实会话失效、其余物理真机项及 7 天会话待验。[录播复测记录](#2026-11-23-录播-webvpn-回跳验收) |
| 图书馆座位预约 | Pixel 8 API 36 与真实学校平台通过原生提交、非空查单和原生取消（阶段 1–6 已审核通过）；前端重设计阶段 7A（`4bd9329`）、7B（`9d5d2bd`）与 7C（`b4227e5`）已全部获用户审核通过；三级渐进空间选座及顶栏 B1 统一阶段 8A（`cf0189b`）、8B（`bf2e2e2`）、8C（`6c47522`）与 8D（`ff716b2`）已全部获用户审核通过，通过主机变更检查（`report-fb07fac86c6944828ac2fa41d4fb9608.json`）与 Pixel 8 API 36 真实校园会话深/浅色只读验收（0 POST 写入） | 真实退出会话已在模拟器验证，物理真机提交、查单及取消另行验收 |
| 工程优化A | 当前规则/进度入口、模块索引与清理清单已整理；文档检查通过，详情见A节 | 成果222ae74及状态1664bdb已推送；用户继续指令确认通过，进入B；未新增运行时验证 |
| 工程优化B | 模块/变更测试调度与分层规范已实现；本地检查通过，详情见B节 | 成果a215cb7已普通推送到origin/codex/maintenance-stage-b，用户继续指令确认通过，进入C；L3设备、构建/学校验证未运行 |
| 工程优化C | 公共视觉令牌/策略、维护与分段控件、页面参数及可执行规范已完成；对应回归、直取与合成预览通过 | eca3e55、41c26d3已推送至codex/maintenance-stage-c，用户继续指令确认通过，进入D；真机/学校验证不由本轮补齐 |
| 工程优化D | 业务配置、原子文件操作及课堂连接/导入/播放准备公共入口已完成；受影响模块检查通过，详情见D节 | 938f108、6de667e、f756644及状态8fe2a4f已推送；用户继续指令确认通过，进入E |
| 工程优化E | 旧Flutter/Java原型与关联清理，运行时资产迁移，文档按职责归并；分项检查通过 | 697de30、fdbbe82、d025f08及状态6c37980已推送；用户继续确认通过，进入F，未新增构建/设备/学校验证 |
| 工程优化F | 分层CI、精确双包构建/核验、五条复用调试场景已实现；本地及分项远端证据见F节 | e2b39fd、0c35317、d756fed、f0c449c已推送；2026-11-16用户明确审核通过，A–F全部完成审核；主线集成见下节，当时未应用 main 保护（现已启用 `quality` 保护），未发布/安装或新增学校验证 |

## 2026-11-24 液态玻璃转场黑块修复

- **0.41.1 发布完成（2026-11-24，标签 `v0.41.1`）**：基于 `1608ab433a4b205c1c62aefb0f0f10805f91734a` 完成 `0.41.1/code15` 候选准备（`b3a88af`）并通过全量宿主检查 `python scripts/check.py --all`（报告 `report-f87c999806824ec5b3ca4697dfc5cfd7.json`：52 默认套 424 通过 / 9 跳过 / 0 失败、直取 23/23、`flutter analyze` 0 问题），经 [PR #6](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/6) 合入 `main`（精确发布提交 `b87784a2667d0e2e92557e3699b185fddf0a4824`）；远端精确 CI [Run 45400708516](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/45400708516)（`quality` 与 `dual-preview`）全部成功；`Pixel_8_API_36` 隔离 R8 XLS 测试 `ReleaseParserTest#optimizedBinaryXlsKeepsTeacherWeeksAndSegments` 通过（1/1，UTC `2026-11-24T13:33:19`）；随后顺序重建 `debug` 与 `release` 双包并通过 `verify_apks.py --kind release`（因公共 GitHub API 403 限流，由忽略包装脚本在内存中注入 `gh auth token` 保持全项核验生效），可信证书 SHA-256 为 `4584a62b3daab61954f0842f65c4d7974f9cf9bb84155b150741b7d538faf40c`，产物归档至忽略目录 `dist/release-0.41.1/`；`release` APK 在 `Pixel_8_API_36`（GLES，保留离线课表）覆盖安装后设备 APK SHA-256 核对一致（`9170362e...`），冷启动可见离线课表且 `设置 -> 项目信息` 显示 `发布构建`、`版本 0.41.1 (15)`、`b87784a2`（无测试诊断入口，`logcat` 0 崩溃/0 Flutter 异常，仅 1 条系统 `E/ashmem` 弃用提示）；已创建注释标签 `v0.41.1` 并公开 GitHub 预发布（保持 `v0.41` `8107fed` 标签与附件未改），4 份远端附件上传状态、大小与 SHA-256 逐项核对吻合。详情见[0.41.1 发布说明](releases/0.41.1.md)。
- **用户审查通过与 0.41.1 候选准备（2026-11-24，工作分支阶段）**：基于干净提交 `1608ab433a4b205c1c62aefb0f0f10805f91734a` 经 `build_flutter_previews.ps1`（`kind: preview`）顺序构建并通过 `verify_apks.py` 静态核验双包（归档于 `build/flutter-previews/1608ab43-25df942ac2974a65beab272a8c93859b/`：`campus-schedule-0.41-android-release.apk` `69,114,992` 字节、SHA-256 `d546eff4bce33d58ade25d4deb242a3ac1517a19b36ec1e43f9366a52ff196b0`；`campus-schedule-0.41-android-debug.apk` `222,284,987` 字节、SHA-256 `45d3a4bf034f0906797cd2d651ec41c16486b7cd548535fd0a3538a44502770a`；证书 SHA-256 `4584a62b3daab61954f0842f65c4d7974f9cf9bb84155b150741b7d538faf40c` 与 `0.41` 一致）。用户回复「审查通过」并授权合入 `main` 且按 `0.41.1`（`versionCode 15`）前推发布，保持 `v0.41` 标签与附件不变。详情见[0.41.1 发布说明](releases/0.41.1.md)。
- **问题现象与根因定位**：`v0.41`（`0baba2c`）在物理 Android 设备（Xiaomi HyperOS，Impeller Vulkan）点击「今日」课程卡切换至课程详情页时，出现按规则网格全屏平铺的黑色圆角伪影（Hero 飞行卡片正常叠加在最上层）。核对引擎源码与像素特征后确认复合根因：（1）`FadeForwardsPageTransitionsBuilder` / `ZoomPageTransitionsBuilder` 路由转场 `SaveLayer`（`OpacityLayer` / `SnapshotWidget`）内持续运行活 `BackdropFilter` 与 `ImageFilter.compose(shader, blur)`；（2）`GlassNavigation`（`dock-lens` 嵌于 `dock-blur` + `ClipRRect(40)`）与 `ClassroomSectionSwitch`（`AppSegmentIndicator(liquidGlass: true)` 嵌于 `AcrylicSurface`）存在 `BackdropFilter` 嵌套与 `AcrylicSurface` 重复 `ClipRRect`；（3）`CourseCardHero` 返回 `FocusCourseCard` 的 Hero 飞行在 Overlay 内脱离路由动画继续运行 `LiquidGlassSurface`，`ScheduleModeTransition` 与选座胶囊 `FadeTransition` 也包含活 `BackdropFilter`；（4）随附 Flutter `3.47.9`（引擎 `c197ca5199`）未包含上游 Vulkan subpass/stencil 与 `EntityPassClipStack::RecordRestore` 修复，且 `ImageFilter.blur` 未显式传 `TileMode.clamp`。
- **修复内容**：在 `mobile/lib/ui/visual_policy.dart` 新增 `isBackdropAnimationActive`、`BackdropSuspensionScope`、`BackdropSuspensionAnimation` 与 `BackdropTransitionBuilder`（以单一监听驱动开关、零逐帧重绘）；`LiquidGlassSurface` 补齐 `TileMode.clamp` 并在转场期间跳过 Shader 采样/合成与 `BackdropFilter`（保留已编译缓存与浅透底色）；重构 `GlassNavigation` 与 `AcrylicSurface` 为非嵌套兄弟模糊栈、移除 `AcrylicSurface` 重复 `ClipRRect`（为 `WeekdayTabs` 保留内容圆角裁剪）；接入 `CourseCardHero.flightShuttleBuilder`、`QuietSliverAppBar`、`QuietSheet`、主/设置 `MiuixTopAppBar`（保持半透明 tint 避免闪白）、`ScheduleModeTransition` 及选座胶囊进出场过渡暂停。在 `mobile/test/liquid_glass_test.dart` 与 `mobile/test/course_interaction_test.dart` 补齐作用域/路由推入弹出/Hero 返回飞行/零嵌套 `BackdropFilter`/`ScheduleModeTransition` 回归测试。
- **宿主与模拟器（OpenGLES）验证**：
  - 变更范围检查：`python scripts/check.py --changed --base main`（报告 `report-da14b2d9880d44a2849a77208f045c66.json`）通过：`flutter analyze --no-pub` 0 问题；`flutter-default` 38 套受影响测试 342 通过、9 个既有可选预览/探针用例跳过、0 失败（含 `liquid_glass_test.dart` 与 `course_interaction_test.dart` 10/10）；`flutter-direct` 23/23 通过。
  - 模拟器构建与运行：`mobile` 单次进程设置 `GRADLE_OPTS=-Dhttp.nonProxyHosts=* -Dhttps.nonProxyHosts=*` 绕过失效本地代理完成 `flutter build apk --debug --no-pub`（13.7s，`app-debug.apk` `222,284,987` 字节），通过 `adb -s emulator-5554 install -r` 保留现有离线数据覆盖安装，冷启动 `.MainActivity` 并完成焦点课程卡 ↔ 课程详情页（`课程课堂`/`完成`）往返及「课表」周/日切换，`logcat` 中 Flutter/Impeller/AndroidRuntime 警告与错误计数 `app_logcat_warnings_errors=0`。
- **明确边界**：`Pixel 8 API 36` 模拟器运行 Impeller **OpenGLES** 后端，不能代替物理 **Qualcomm Adreno Vulkan** 渲染管线；2026-11-24 已由用户基于上述 `1608ab4` 预览包汇总回复「审查通过」，具体机型/场景细节未单列，main CI、R8 XLS、完整 TalkBack 与功耗/性能等发布门禁仍另行核验。

## 2026-11-24 0.41 发布

- 用户授权保存当前进度、合入 main 并准备 GitHub 新版本0.41。候选版本0.41/code14，pubspec0.41.0+14。当前准备全量检查与PR，合入、候选CI及发布附件尚待核验，实际进度见[发布记录](releases/0.41.md)。
- 已保存原有Stitch规范改动（`f471569`），版本候选提交 `7aa8f72`。本地 `python scripts/check.py --all` 全部步骤通过，含Java/Node、静态分析、默认Flutter与23项直取专项，报告 `report-8ff888b5bbd04f1e8afc6768e79febf4.json`。[PR #4](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/4) 已建立，远端CI及合入后精确提交的发布门禁继续执行。
- 发布完成于2026-11-24 18:36:45（UTC+8）。PR #4 已合入main，精确源码 `8107fedc4d4b90cdd6a7b3de44cc171e664e660d` 的 CI `45372926858` 全部成功。隔离R8 XLS实测1/1通过。最终双包由干净源码顺序重建并经发布级核验，可信签名与0.4一致；公开API限流时用现有GitHub认证为原核验器请求添加认证头，所有校验保持生效。
- `v0.41` 注释标签指向上述源码，GitHub预发布已公开，4份附件的上传状态、大小与SHA-256逐项吻合。实际release附件在Pixel8 API36覆盖安装，设备摘要与本地相同，冷启动今日页及设置→项目信息可见“发布构建 / 源码8107fedc / 版本0.41 (14)”且无测试诊断入口。当前离线课表可见，恢复完整性与学校会话未复验。完整摘要和本机构建网络修复条件见[发布记录](releases/0.41.md)，截图与日志仅保留本机忽略目录。

## 2026-11-24 液态玻璃阶段 3

- 2026-11-24 用户确认「审核通过」，对应今日焦点卡 `e92dad5` 与图书馆分项 `894985e`，阶段3用户验收关闭。阶段1–3均已获用户审核通过，现有设备、学校整页及数据恢复限制继续保留。

- 今日焦点分项由 Antigravity Neon / high 实现，Codex 审阅与验证。`AcrylicSurface` 新增默认关闭的可选微折射，`FocusCourseCard` 显式开启，`LiquidGlassSurface.blurKey` 透传原滤镜键。非定位前景在列表内决定自然高度，背景 `Positioned.fill` 获取有限尺寸，仅一个有效背景滤镜，文字在之后绘制。公共边缘深8、折射1.5、原模糊10，材质开关及高对比度降级、减少动画静态材质复用现有策略。
- `--changed --base HEAD --dry-run` 已核对；定向 `quiet_design`、`today_focus`、`atmosphere`、`course_interaction`、`classroom_ui_polish`、`weekday_tabs` 65通过、1个可选截图跳过，静态分析0问题。日志 `build/liquid-focus-host.log`、`build/liquid-focus-analyze.log`。
- Pixel 8 API36、GLES、420dpi，320dp列表、浅深色、1x/2x字号，真实 `FocusCourseCard` 的 Shader 背景有限宽288dp、自然高度与前景一致，设备测试通过。合成截图目检课程长名自然换行，边框贴合，无黑块/裁切。日志 `build/liquid-focus-device.log`，截图 `mobile/build/liquid-focus-{light,dark}-{1.0,2.0}.png`。沿用临时离线测试依赖固定脚本，`flutter drive` 显式保留应用。该构建含工作区修改，Vulkan、真机与学校整页另验。
- 今日焦点分项 `e92dad5` 已推送。图书馆分项在当前预约焦点票卡与选座悬浮胶囊显式开启同一微折射变体，保留原圆角、滤镜键、按钮状态与回调。
- 图书馆宿主 `library_seat_queries_test.dart` 48/48 通过，覆盖浅深色、大字、各类材质降级、减少动画、提交/取消忙碌态、普通历史行/座位节点的材质边界；最终静态分析0问题。日志 `build/liquid-library-host-final.log`、`build/liquid-library-analyze-final.log`。测试回调初始化的级联解析问题已修正，最终结果以这两份日志为准。
- 图书馆设备合成场景复用 FakeLibrarySeatReader，320dp、浅深色、1x/2x字号下完成选区、选座、清除选择和切换预约票卡；预约与取消调用均为0。初次截图发现大字胶囊座位/时段被按钮挤占，Codex 补充超过1.3倍字号时的上下布局、完整换行及更强时段文字对比度，最终增加 RenderParagraph 未省略断言。定位滚动目标时显式区分主滚动容器，并按页面流程清除选择后切换控件。截图 `mobile/build/liquid-library-{capsule,ticket}-{light,dark}-{1.0,2.0}.png`，日志 `build/liquid-library-device-final.log`。2x 票卡自然增高，内容通过页面纵向滚动访问。
- 本阶段设备构建继续使用忽略目录中的临时离线测试依赖固定脚本及 `flutter drive --keep-app-running`。合成工作区debug构建通过不等于学校整页、Vulkan或真机性能验收。图书馆分项提交推送后，阶段3整体停审。
- 设备测试后覆盖安装 `lib/main.dart` 正常入口并启动成功，日志 `build/liquid-stage3-normal-build.log`。保留四个既有未提交文件，因此正常入口仍为标明含工作区修改的 debug 构建。此前测试卸载造成的模拟器课表/学校会话数据恢复仍未验证。

## 2026-11-24 液态玻璃阶段 2

- 2026-11-24 用户确认「审核通过，继续」，对应底栏 `a3048dc` 与分段 `4520212`。阶段2用户验收关闭，授权推进此前待定的阶段3焦点卡与图书馆胶囊微折射。既有设备和数据恢复限制继续保留。

- 底栏分项由 Antigravity `gemini-pro-orchestrator-neon` / high 回传实现，Codex 审阅、格式化与串行验证。`GlassNavigation` 保留 `dock-blur`、四项语义和按压入口、400dp 上限与单一分页时钟，选中层复用 `LiquidGlassSurface`，前景在之后绘制。关闭玻璃保留普通模糊，关闭模糊/非悬浮/高对比度卸载透镜，减少动画保留静态材质。
- 静态分析最终 0 问题；`navigation_motion`、`quiet_design`、`ui`、`appearance`、`liquid_glass` 37/37 通过，覆盖快速切换、滑动取消、连续位置、Tab/Enter、320dp 大字和降级。Pixel 8 API 36 GLES 在 320dp、1x/2x 字号与浅深色下点击 3→1→0 通过。合成截图目检文字与图标清晰，无黑块/裁切异常。本地日志 `build/liquid-dock-host.log`、`build/liquid-dock-device-keep.log`，截图 `mobile/build/liquid-dock-{light,dark}-{1.0,2.0}.png`，未提交。构建沿用阶段 1 的临时离线依赖固定条件。
- 发现之前使用的 `flutter drive --use-application-binary` 默认结束时卸载正常包名的测试应用，模拟器本机课表和学校会话可能已清除。已告知用户，后续命令使用 `--keep-app-running` 并在整阶段结束时覆盖安装正常入口。此次未恢复学校会话，不能将安装成功视为数据恢复。
- 本分项验证为合成组件设备场景。整页学校数据下的视觉、Vulkan、物理真机与性能/功耗仍待验证。公共分段指示器接入另行分项，完成后阶段 2 停审。

- 分段分项由同一 Antigravity 模型回传，Codex 审阅集成。`AppSegmentIndicator` 保留旧纯装饰用法与 `indicatorKey` 外层定位，周/日、录播/直播占位、图书馆分段共用静态透镜与可中断位移，边缘深8、折射2.5、内模糊3集中于公共令牌。`LiquidGlassSurface` 增加可选 edgeDepth/refraction。指示器不接收触控/语义，前景在滤镜之后绘制。
- `--changed --base HEAD --dry-run` 已核对公共依赖影响，实际选择改动的材质/分段消费者与导航回归。7 套宿主测试初次 68 通过、3 失败、1 个可选截图用例跳过，均因新增边框将周/日触控高缩至46.8dp。改用前景边框后，对应 `schedule_motion` 与 `week_stack` 22/22 通过，其余5套此前通过，合计71通过、1跳过。静态分析0问题。日志 `build/liquid-segment-host.log`、`build/liquid-segment-retest.log`、`build/liquid-segment-analyze-final.log`。
- Pixel 8 API 36 GLES 使用同一临时离线依赖条件构建，`flutter drive --keep-app-running` 完成320dp、浅深色、1x/2x字号下周→日、录播→直播占位、选座→我的预约及底栏3→1→0切换。截图测试容器补齐 Material 文字环境后，周/日标签完整，分段边缘无黑块和裁切。图书馆2x标签按现有单行省略，完整语义保留。合成截图在 `mobile/build/liquid-controls-{light,dark}-{1.0,2.0}.png`，日志 `build/liquid-segment-device-final.log`。设备测试是工作区debug构建，学校整页、Vulkan、物理真机与功耗尚未覆盖。阶段2完成提交推送后停审。
- 验证后以 `lib/main.dart` 重建正常包名 debug 应用，`adb install -r` 成功并启动正常 `MainActivity`。日志 `build/liquid-stage2-normal-build.log`。这是保留既有未提交文件的工作区构建；正常入口恢复不代表此前可能清除的本机数据或学校会话已恢复。

## 2026-11-24 液态玻璃阶段 1

- 2026-11-24 用户确认「审核通过」，对应已推送的 `29f4881`，阶段 1 用户验收关闭，按此前授权推进阶段 2。

- 从 `codex/schedule-acceptance@75e87b0` 接续，T3 本回合运行记录与运行时均为 Codex `gpt-6.1-sol` / high。既有 `.gitignore`、`AGENTS.md`、`DESIGN.md` 与 `PROJECT_MANAGEMENT.md` 修改保留，仅选择性提交本阶段新增设计规范行。
- 实现 `LiquidGlassSurface`、共享 `FragmentProgram` provider、每实例 Shader 释放、`AppLiquidGlass` 参数、`AppVisualPolicy` 复用及 Shader 注册。支持能力不足、加载中/失败时普通模糊回退，关闭玻璃/模糊或提高对比度时不透明，减少动画保留静态材质。阶段 1 的调用入口为合成测试。MIT 原文由既有 prepare 随原生资产打包。
- `--changed --dry-run` 已复核，其范围包含此前分支业务改动和共享配置而保守扩展。本阶段实际定向执行 `flutter analyze --no-pub` 0 问题，`liquid_glass`、`quiet_design`、`appearance` 三套测试 17/17 通过。文档与 tooling 37 项通过，报告 `report-df764a1b7bd041299a3fd7e01576ffad.json`。一次残留测试进程导致缓存复制冲突，结束残留后串行复跑通过。
- Pixel 8 API 36，420dpi（DPR 2.625），Impeller OpenGLES，debug 合成测试在 220×100 与 300×100 逻辑像素、浅/深主题下检查顶部红色/底部蓝色采样方向，并要求 Shader 与普通模糊输出存在超过 100 个通道的显著像素差异，均通过。初版 GLES 额外 Y 翻转使背景颠倒，移除后在实际 `compose(outer: shader, inner: blur)` 下通过。证据为本地 `build/liquid-glass-drive-final.log` 与集成测试，不包含学校页面。
- 常规 `flutter test integration_test/liquid_glass_test.dart` 构建因 Maven 动态依赖解析失败。离线直接 Gradle 构建进一步暴露 runner 严格版本边的解析错误。使用忽略目录内的临时 init 脚本固定已有缓存 runner 1.3.0、rules 1.2.0、espresso-core 3.3.0 后离线构建成功，再通过 `flutter drive --use-application-binary` 与临时 integration driver 执行同一测试通过。日志 `build/liquid-glass-build-final.log`。该临时条件未写入项目依赖配置，标准在线设备测试入口仍待依赖环境恢复。
- 本次为有未提交修改的工作区测试构建。Vulkan、物理真机性能/功耗、业务底栏/分段入口与最终视觉目检仍待后续阶段验证。阶段 1 完成后停审，阶段 2 等待用户确认。

## 2026-11-23 录播 WebVPN 回跳验收

- 用户确认本阶段仅验证录播 WebVPN 回跳，完整课时另排。Pixel 8 API 36 模拟器内仍为 `ea7b2307a5d7194e70ae98b179a9f0d0b699be64` 的 0.4/code13 debug APK，设备 APK SHA-256 为 `c7537fd23e85319511bf1590937d4ffaff40fe0117bed7a6a2d542ffb4da1138`。
- 从课表进入带已有录播目录的课程，两次点播同一条已发布回放并在原任务中选择「校外访问（学校 WebVPN）」。WebVPN 门户复用现有会话；通往教学平台的自动入口均收到校方网关 `CONNECTION_FAILED`，可见错误为教学平台上游 80 端口连接被拒绝。App 显示学校服务暂时无法连接，诊断有 `accessWebVpn`、`selectedWebVpn` 与 `upstreamConnectionFailed`，本次未观察到 `authenticationNeeded`、`mediaPrepare` 或 `mediaReady`。关掉网页后同一回放仍可在本地目录找到。
- 使用同一个 WebView 会话单独打开 WebVPN 资源门户，手动点「智慧教学平台」能到达显示扫码、账号、手机三种方式的校方统一认证页。该旁路检查止于认证页。原任务的真实扫码回跳、同一课时权限重验与实际开播未取得证据。
- 宿主 `python scripts/check.py --flow auth-recovery` 通过，静态分析 0 问题、4 组 Node、73 项默认 Flutter 与 23 项直取专项通过，报告 `report-4ce0808cb4c84c34827c2a969755c806.json`。合成通过不能替代本次学校链路结果。

### 校方入口排查与修复

- 本轮网关 `CONNECTION_FAILED` 与 2026-11-13 记录的教学平台 WebVPN 上游 HTTP/80 拒绝一致。11-21 统一登录修复另覆盖教务同域 HTTP 跳转、WebView 回调和 WebVPN 根路径扫码页识别，发生阶段不同。本次错误发生在已有会话的门户选择教学资源时，在录播授权或播放准备之前。
- Android 模拟器 Chrome 由本人在官方 WebVPN 扫码后，确认门户当前按钮打开经过验证的同一 HTTPS 网关 `/cc/` 入口并附带校方查询参数。按官方入口进入 `/cc/` 后，测试入口脚本调用页内「课程平台」可达 WebVPN 课程目录，聚合读取到 12 个目录项。App 原先在门户就绪后直接跳转专用课程页，绕过了校方资源入口。
- 修复改为在门户等待并跟随校方教学资源按钮，保留校方在当前 WebView 内发出的查询参数；只接受被校验的 HTTPS 来源与固定资源路径。`/cc/` 已加载后发生历史空白循环仍沿用一次专用课程页恢复。`auth-recovery` 宿主 4 组 Node、73 项默认 Flutter 和 23 项直取专项通过，报告 `report-74761910351946b6bd5ded00e02c5736.json`，App 原任务及开播另验。
- `df3e9a3` 的正常包名 debug APK 覆盖安装后，原录播的 WebVPN 路径越过旧网关错误，进入 WebVPN HTTPS 隧道内的 CAS 表单。实际 `service` 指向教学平台固定的官方身份回调。该分支现在将教学平台认证留在原学校 WebView 并保留待播放任务，避免打开已经登录的 WebVPN 门户。合成验证覆盖原课时复核、取消、错误服务和重复 `service` 参数，`auth-recovery` 4 组 Node、75 项默认 Flutter 和 23 项直取专项通过，报告 `report-48248cea0c75430c9ec970405579c28f.json`。
- 使用干净源码 `69c83f6c8d6f9304b96a7a91ab5aadc43c253aff` 构建正常包名 0.4/code13 debug APK。包内源码与入口脚本一致，Pixel 8 API 36 保留数据安装后的 APK SHA-256 为 `87c1ca81365f69064f5799119f642dc97517a31ad15c0d23883f9089217a1729`，与本地一致。再次点播同一课时并选择 WebVPN，显示「请在当前学校页面完成教学平台认证，登录后继续观看原回放」，官方扫码页在原任务内可见。
- 本人在原任务 WebView 内完成教学平台 CAS 认证后，应用自动回跳至 WebVPN 代理下的 `/coursePlatform/#/courseCenter/courseVideo/videoListXS` 并重定位同一录播条目、校验访问与 WebVPN 媒体边界；原生 `ClassroomPlayerGroup` 完成 2 路视频（`1280×720` H.264）与 48kHz 双声道 AAC 解码准备并进入播放页。点按播放后 `AudioTrack` 激活无欠载运行，屏幕保持 `KEEP_SCREEN_ON`，`AudioFlinger` 累计播放 `36.376834` 秒；`classroom-progress-v1.json` 仅为该原课时唯一匹配记录写入本机续播位置（播放中 `20432` ms，返回前更新为 `36082` / `10498015` ms）。按系统返回退出播放页后，音频焦点释放、`AudioTrack` 停止并移除、`KEEP_SCREEN_ON` 清除，界面回到无报错的课程录播列表页。
- 同进程 `TestDiagnostics`（`test-recording-directory`，`dropped: 0`）按序记录 `accessAutomatic` → `selectedDirect` → `accessWebVpn` → `selectedWebVpn` → `authenticationNeeded` → `mediaPrepare` → `mediaReady`，未记录任何失败事件。本项模拟器实测覆盖 WebVPN 认证回跳、原课时重验与短时实际开播；水印组合、真实会话失效及真机 WebVPN 回跳未在本次模拟器样本覆盖。
- **真机听音与完整课时用户验收（2026-11-23）**：用户明确确认「人工实际听音质量、完整课时播放在真机上验证通过，无需再次验证」，据此关闭这两项待验；反馈为真机汇总确认，未单列具体构建号、网络路径、时长或水印参数。
- 2026-11-23 用户明确回复「审核通过」，第三阶段用户审核通过。审核对应工作分支的验收记录 `f0b12ef`、`b45aa79` 与被测源码 `69c83f6`。

## 2026-11-23 课表读取修复

- DOM 时序修复基于 `3762fbb`。真实教务文档证实「周次」是提交表单的选择控件，第 1 周由服务器标为默认选项。DOM 备用在同一次脚本内验证已加载文档、全周选项和同一表单的当前选项与 HTML 初始值一致，再提取唯一通过的文档。切换到全部而旧文档仍在时只显示刷新提示。合成回归另覆盖学期变化、加载状态、候选文档歧义和跨域 iframe。
- 复用模拟器 Chrome 的本人官方教务会话，仅返回聚合结果，脚本在第 1 周返回 0 表，切换全部后仍处旧文档时返回 `refreshing` 与 0 表，新文档稳定后返回 1 表、25 个源单元格并识别学期及未排课区。此处验证的是学校页面和生产读取脚本，App 安装及保存链路另验。
- `python scripts/check.py --flow schedule-import` 通过，含静态分析、4 组 Java、6 组 Node 和 17 项 Flutter（报告 `report-b04ffbd6dcda454780c40964f9aa01bb.json`）。`flutter test --no-pub test/settings_test.dart` 30/30 通过，含刷新中保留旧课表的认证回跳用例。
- 教师字段修复基于 `66dbfa3`。用同一官方页面确认，附注后的文本确为校方 `title="教师"` 字段，两个重复来源均一致。共享 `ScheduleParser` 仅在括号附注、短姓名及标准排课行的顺序吻合时补识别，复用已有标注优先级和未标注歧义处理。合成教师候选与二进制 XLS 带附注回归通过；`python scripts/check.py --flow schedule-import` 报告 `report-8e98936ab4a6486b96bd78e664c597a1.json`。
- 综合模拟器复验使用干净源码 `ea7b2307a5d7194e70ae98b179a9f0d0b699be64` 的正常包名 0.4/code13 debug APK，内嵌源码一致，两个 DOM 资产与维护源逐字节一致。Pixel 8 API 36 保留数据安装，设备 APK SHA-256 与本地一致，为 `c7537fd23e85319511bf1590937d4ffaff40fe0117bed7a6a2d542ffb4da1138`。
- 已认证教务直连下，App 官方 XLS 与稳定「（全部）」DOM 均保存 52 段来源、去重后各 31 条、21 个重复项，均提示未排课区。以阶段一浏览器独立导出的同学期官方工作簿逐项核对，课程名、教师、地点、星期、周次、节次、分段、学期起点及来源次数均匹配，两个方向的差集均为 0。数据来源标记分别核对为 `official-xls` 和 `dom`。
- 第 1 周执行备用读取提示选择全部，既有官方 XLS 保存时间与课程保留。为复现旧文档窗口，在模拟器临时配置 2,400ms 网络延迟，从第 1 周切到全部后约 0.5 秒触发备用读取，App 显示「学校课表仍在刷新」，比较前后持久化快照相同。延迟已恢复为 0；最后在正常网络下重新导入官方 XLS，并再次逐项核对 31 条。
- 2026-11-23 用户明确回复「审核通过，继续」，第二阶段用户审核通过。审核对应工作分支的验收记录 `eb192f2` 和被测源码 `ea7b230`。

## 2026-11-23 课表完整学期与 WebVPN 恢复验收

- 基线 `926cb45fd1a7dfd6f85a64aa429c2ad61c8e4a0f`，正常包名 0.4/code13 debug APK，内嵌源码 SHA 与基线一致，保留数据覆盖安装至 Pixel 8 API 36 模拟器。设备安装包与本地 SHA-256 同为 `22e3b8327e82f88a8d1a2e9d34cfd0c2a3c265fa96e00f199d55bb9104884d15`。模拟器窗口启动异常后用冷启动及独立显示窗口恢复，连接模拟器自带虚拟 Wi-Fi 后学校页面可达。
- `python scripts/check.py --flow schedule-import` 通过，含静态分析 0 问题、4 组 Java、6 组 Node 和 17 项 Flutter 合成测试（报告 `report-0234a73e6cd84dd1b66d655a1a2093fc.json`）。`flutter test --no-pub test/settings_test.dart` 30/30 通过，含课表导入及 DOM 读取的合成认证恢复。
- WebVPN 真实样本从未认证的「自动导入」进入官方扫码并保留原任务。回跳后应用返回设置并新增「官方 Excel」导入记录，52 段来源合并 21 项完全重复后保存 31 条排课规则，全部标记为 `official-xls`。摘要提示另有未排课区域。此证据覆盖认证回跳、原任务恢复和 XLS 整批结构校验及保存。
- 独立参考从模拟器 Chrome 的教务直连官方页导出 `2026-2027-1`「学期理论课表 →（全部）」，使用 `xlrd` 在内存读出 17,408 字节二进制 XLS 的 1 张表、7 个星期列、25 个排课单元格、52 段源排课和独立的「无课表课程」区。按同星期及完整原文独立分组后得到 31 条规则和 21 个重复项。按周次集合、明确列举的节次与[作息规则](COURSE_TIME_RULES.md)展开后，逐项对照 App 的课程名、地点、星期、周次、节次、授课分段、学期起点和来源次数，31 条均吻合。教师 30 条吻合，1 条在课名后的括号附注之后有一行疑似教师文本，两个 App 入口均留空。两次对照仅输出聚合结果。
- DOM 备用在教务直连「学期理论课表」分别验证。第 1 周筛选下拒绝读取，原 XLS 保存时间和排课数均未变化。切换到「（全部）」后约 1 秒内点击读取，页面可读、DOM 提取和结构化保存均成功，但 App 仅保存 19 段来源合并出的 10 条规则，比同一学期 XLS 少 21 条。筛选已显示全部与表格内容更新之间存在时序窗口，具体页面就绪信号待定位。
- 重新进入同一学期理论课表，待加载稳定后，DOM 独立保存 52 段来源、31 条规则和 21 个重复项。与首次官方 XLS 对照，课程名、教师字段现值、地点、星期、周次、节次、分段、学期起点与来源次数逐项一致。独立官方工作簿对照仍有上述教师字段缺口。实测结束复用官方 XLS 恢复，确认全部已保存排课记录与本阶段初次 XLS 导入一致。

## 2026-11-22 项目进度同步

- 通过 Git 远端引用和 GitHub Actions API 核对 `main` 精确提交 `76f5bca32e20388eb2bde768f9e1b87baaf97df5`。`quality` 全量宿主检查与 `dual-preview`（顺序构建 debug/release 预览）均完成且成功。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/44928859064)
- 根 Manifest 仍为 `0.4` / `13`。GitHub 最新预发布 `v0.4` 仍指向 `7a73decf`，四份附件的 GitHub API 大小及 SHA-256 字段与发布记录一致。统一登录与设置页重排位于该标签之后，已有测试包和主线 CI 预览。[0.4 发布记录](releases/0.4.md) · [GitHub 预发布](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.4)

## 2026-11-24 T3 Code 模型切换与任务接续

- 在 `codex/schedule-acceptance@93a2e7e` 上回读 T3 线程配置、运行历史与上下文传输状态。「完善 Agent 协作规范」中，Codex 从 `gpt-6.2-astra` 改为 `gpt-6.1-sol` 后，后续运行的 `executedModel` 为 `gpt-6.1-sol`。「查看项目当前进度」从 Codex 切至 Antigravity 后，传输标记为 `consumed`，后续回合沿用已确认的录播验收范围。
- 「评估液态玻璃应用集成」记载跨提供方切换因活动回合被拒。随后回读显示线程仍配置为 Antigravity `gemini-pro-orchestrator-neon`（高），两个既有回合均由 Antigravity 运行，且无上下文传输记录。方案已交付，Codex 接续未验证。此次仅核对既有记录，未重跑切换或开始页面实现。
- `python scripts/check.py --module docs` 核对 332 个本地文件目标通过，新章节及文档内锚点另行核对。`git diff --check` 通过。此次验证范围为开发文档。
- 2026-11-24 用户确认文档阶段审核通过，审核对应规范提交 `ba21494e3455b40f67c756c03e4e8b7851da2324`。已核对该提交位于远端 `codex/schedule-acceptance`，文档阶段关闭。

## 2026-11-24 协作技能与 MCP 核对

用户于 2026-11-24 确认本阶段审核通过。规范提交 `8fc4efebcbe9e84c51226d9062511a567eb61889` 已推送至 `codex/schedule-acceptance`，远端分支 SHA 与本地一致。下述子会话及运行时验证缺口继续按对应页面阶段核对。

- 对象为 `c8dd92a` 上的协作流程及本机两方工具。Codex 核对其会话技能目录与 MCP 工具，并读取 Antigravity `~/.gemini/config/skills`、`config/plugins/flutter`、`config/plugins/stitch-*` 和 CLI 的 MCP 定义。检查配置时仅提取服务名及启用标志。相关目录中的安装与定义已确认，Antigravity 当前子会话加载和运行时执行仍待具体任务验证。
- Antigravity Flutter 插件包含响应式布局、约束异常诊断、widget 测试、静态分析和 widget 预览技能。Dart MCP 定义包括 `analyze_files`、`widget_inspector`、`get_runtime_errors` 和热重载，widget inspector 要求活动 DTD 连接。组件预览技能说明其 Web 环境对原生 API 的限制。以上内容已用于完善派单和证据要求，本次未启动应用或连接 Dart 运行时。
- 两方均有 frontend-stack 等设计技能和 Stitch 技能。已读取按阶段选择技能及现有设计优先的规则，并核对 Stitch 生成设计技能的适用范围。Codex 本会话暴露 IconMCP、Stitch、REA、Scrapling 等工具，实际只读调用 IconMCP `search_icons` 成功返回 `calendar`。Antigravity 配置列有 context-mode、REA、Stitch，CLI 缓存含 Flutter Dart MCP 定义。Stitch 生成、REA 和抓取服务本轮未执行，配置及缓存的存在仅作为能力盘点证据。
- T3 能力目录已列出 Codex 与 Antigravity 提供方和用户所选模型。用户指定 Codex `gpt-6.1-sol` / high、Antigravity `gemini-pro-orchestrator-neon` / 高思考程度。Codex 线程配置切换后回读一致，并由新模型接续本阶段。Antigravity 本轮未派单，其思考选项的传递与实际会话工具状态在下次委派时核对。
- 本轮增加技能与工具选择表，补齐派单的模型、文件范围、执行归属、日志与视觉证据，明确共享目录和隔离工作树的基线、文件写入与设备操作交接。开工已有 `.gitignore`、AGENTS、DESIGN 和 PROJECT_MANAGEMENT 中的 Stitch 未提交改动，保留在工作区，本次仅暂存自身文档改动。
- 工作区 `python scripts/check.py --module docs` 通过，核对 330 个本地文件目标，检查器未验证锚点和远端 URL。报告 `build/checks/report-c3cc8c62da954cb3b8ba5ff7d7054083.json`，`git diff --check` 通过。本记录随规范提交，推送结果在阶段交接时核对。页面协作、Android 设备和真实学校验证随各自已确认阶段执行。

## T3 Code 协作准备

按用户要求补充新对话选模规则，提交 `1b833af` 的文档检查及 Git 差异检查通过。用户已明确确认审核通过。新对话首次执行该规则时可核对询问流程。

2026-11-22，基于 `main@76f5bca`，Codex 通过 T3 Code 核对 Antigravity 可用，并用 `delegate_task` 完成一次只读设计交接。Antigravity 回传了 `AppSpace`、`AppActionButton`、`AppVisualPolicy` 的源文件，并指出校园认证导航归 Codex；Codex 已逐项对照源码。此次只验证派单、读取规范和回传，尚无双 agent 实现页面的验收记录。

`python scripts/check.py --module docs` 检查 306 个本地文件链接目标通过，`git diff --check` 通过。本阶段仅修改 Markdown，未运行 Flutter 或设备测试。

协作规范提交 `3834d0db77e18e0b4b2accaeda31702a89efb730` 已推送至 `codex/t3-agent-collaboration`。GitHub Actions 的 `quality` 变更检查通过，`dual-preview` 按文档变更范围跳过；阶段待用户审核。[协作分支 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/44997601942)

## 2026-11-22 设置页重排阶段 3：导航收尾与整页验收

- **源码与文档同步**：工作分支 `codex/campus-account-login` 提交 `40983d66e618e32f3662a6ad98780ff81f4ae436`（`40983d6`）完成设置页重排阶段 3，涉及 [app_shell.dart](../mobile/lib/ui/shell/app_shell.dart)、[library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart)、[settings_test.dart](../mobile/test/settings_test.dart)、[DESIGN.md](../DESIGN.md) 与 [ARCHITECTURE.md](../docs/ARCHITECTURE.md)。工作区原有未提交调试改动 [campus_login_page.dart](../mobile/lib/ui/auth/campus_login_page.dart) 继续保留未动、未暂存且未进入本次提交与构建。
- **改动要点**：移除设置首页「校园服务」分组及「图书馆座位预约」快捷卡，确认设置首页最终呈「登录校园账号 → 课表与录播合卡 → 外观设置 / 隐私与数据合卡 → 页尾项目信息」五模块结构；同步更新设计规范和架构索引中关于设置页入口、子页与图书馆底栏直达的描述；补齐五模块纵序、子页往返、`320dp` `1.5x/2.0x` 与降级回归测试。
- **干净工作树宿主检查**：在基于 `40983d6` 的独立干净工作树执行 `python scripts/prepare_flutter.py`（`Android 0.4, pubspec 0.4.0+13`）及 `flutter pub get --offline --enforce-lockfile`（使用 `PUB_HOSTED_URL=https://pub.flutter-io.cn`、`PUB_CACHE=C:\studentsAPP\build\pub-cache`）：
  - `flutter analyze --no-pub`：通过（`No issues found!`）。
  - `flutter test --no-pub test/settings_test.dart test/appearance_test.dart test/library_seat_navigation_test.dart test/library_seat_queries_test.dart test/navigation_motion_test.dart test/ui_test.dart test/quiet_design_test.dart`：**106/106 全部通过**，覆盖五模块垂直顺序、移除快捷入口与重复标题、三子页往返、底栏懒加载切换「图书馆」，以及 `320dp` 浅/深色 `1.5x/2.0x` 下末项 `project-info-entry` 清出悬浮底栏、关闭模糊/玻璃与高对比度材质降级（顶栏 `blurred=false`、`CourseSurface` 回退纯色）。
- **模拟器多场景整页目检**：从干净工作树 `40983d6` 构建 `0.4`（`versionCode 13`）debug APK（SHA-256 `99e9f735cda4351b6239e9f91d6cd15291c739d08114eb428b0c1dc0480a8ff6`），以 `adb install -r` 保留数据安装至 `Pixel_8_API_36`（`emulator-5554`，设备 `base.apk` 摘要一致）：
  - **浅色默认字号（`420dpi`、`font_scale=1.0`）**：设置首页无「校园服务 / 图书馆座位预约」残留，五模块排布整齐；完成「外观设置」「隐私与数据」「项目信息」三个子页打开与系统返回，验证底栏「图书馆」直接切入图书馆选座首页。
  - **深色模式（应用内`外观设置 → 深色` + `cmd uimode night yes`）**：目检设置首页与「隐私与数据」子页，卡片边界、tonal 按钮与破坏性红色图标/文字对比清晰，随后已恢复应用内「浅色」与系统 `Night mode: no`。
  - **窄屏大字（`wm density 540` 折算 `320dp` 宽 + `font_scale` `1.5` 与 `2.0`）**：文字自然换行无溢出截断，上滑至底部的 UI 节点与截图确认 `项目信息`（`y=[1374, 1894]`）完整清出悬浮底栏（`y=[2063, 2299]`）且顶栏折叠无遮挡。
  - **收尾状态**：已执行 `wm density reset`（恢复 `420dpi`）、`font_scale=1.0`、`Night mode: no`，强停应用、清除 `/data/local/tmp` 临时截图/XML 并关闭测试模拟器。
- **用户审核**：2026-11-22 用户确认“审核通过”，设置页重排方案 A 阶段 1–3（`d685d9e`、`b096c94`、`859bdd4`、`40983d6`）全部完成并获验收通过；此前 `55e5e06` 已推送阶段 3 验证记录，本轮仅补充归档终审结论。
- **工作区清理**：2026-11-22 经用户确认丢弃 [campus_login_page.dart](../mobile/lib/ui/auth/campus_login_page.dart) 遗留未提交 `kDebugMode` 调试改动（`git restore`），主工作区恢复干净；在主工作区执行 `flutter analyze --no-pub` 0 问题（`No issues found!`），`test/settings_test.dart` 与 `test/library_seat_queries_test.dart` **77/77 全部通过**。
- **全量宿主检查与主线合入**：2026-11-22 在 `codex/campus-account-login`（`04a27af`）运行 `python scripts/check.py --all` 全部通过（报告 `report-bd1dbba8d6ab4f5591f10480d54121b0.json`：`docs`、`tooling` 37/37、`icons`、`examples`、`java-compile` + 5 套 Java、11 套 Node v24.22.1、`flutter analyze --no-pub` 0 问题、`flutter-default` 52 文件 `+381 ~9` 全部通过且无失败、`flutter-direct` 23/23 通过），随后按用户授权将本分支自 `a5c5b43` 快进合入并推送至 `main`（不改版本、不发版）。
- **未验证边界**：物理真机整页目检与完整 TalkBack 读屏仍按独立待验事项处理。远端 `main` CI 已通过，后续版本待发布授权。[项目进度同步](#2026-11-22-项目进度同步)

## 2026-11-22 设置页重排阶段 2：隐私与数据子页

- **源码与方案**：工作分支 `codex/campus-account-login` 提交 `b096c94d520635fea9a2a5a7d8ef0430479598b8`（`b096c94`）与测试底座修补 `859bdd47ba19e69705a1053de83a2511d31f1923`（`859bdd4`）完成设置页重排阶段 2，涉及 [app_icon_controls.dart](../mobile/lib/ui/common/app_icon_controls.dart)、[privacy_data_page.dart](../mobile/lib/ui/settings/privacy_data_page.dart)、[app_shell.dart](../mobile/lib/ui/shell/app_shell.dart)、[settings_test.dart](../mobile/test/settings_test.dart) 与 [library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart)（滚出悬浮底栏后点击）。工作区另保留用户未提交调试改动 [campus_login_page.dart](../mobile/lib/ui/auth/campus_login_page.dart)，未修改、未暂存且未进入本次提交与验证构建。
- **改动要点**：
  - 扩展公共控件 `AppArrowPreference` 新增 `destructive` 参数（复用 `colorScheme.error` 设置标题及尾箭头颜色，不另造控件）。
  - 复用 `SettingsScaffold`、`settingsGroup` 与现有清理逻辑新建 `PrivacyDataPage`（「凭据与本地数据说明」卡、中性「学校会话 → 退出学校会话」卡、物理分隔的语义红「本地数据 → 清空本地课表」卡及各自独立 `AlertDialog` 文案与按钮：`取消` / `确认退出` vs 红色 `确认清空`）。
  - 设置首页将「外观设置」与「隐私与数据」（副标题「退出学校会话、管理本地课表」）合卡并移除原内联「登录与隐私」区块；「校园服务 → 图书馆座位预约」与页尾「项目信息」暂保留至阶段 3。
- **干净工作树宿主检查**：在基于 `859bdd4` 的独立干净工作树执行 `python scripts/prepare_flutter.py`（`Android 0.4, pubspec 0.4.0+13`）及 `flutter pub get --offline --enforce-lockfile`（使用 `PUB_HOSTED_URL=https://pub.flutter-io.cn`、`PUB_CACHE=C:\studentsAPP\build\pub-cache`）：
  - `flutter analyze --no-pub`：通过（`No issues found!`）。
  - `flutter test --no-pub test/settings_test.dart test/navigation_motion_test.dart test/ui_test.dart test/library_seat_queries_test.dart`：**88/88 全部通过**，覆盖「隐私与数据」打开、两项操作取消无副作用、确认后仅执行所选清理（保留离线课表 vs 保留会话并禁用清空行）、示例模式禁用「清空本地课表」、忙碌态双禁能与失败恢复保留课程、`colorScheme.error` 语义红区分及系统返回；阶段 1、导航与图书馆回归同步通过。
- **模拟器默认字号与交互目检**：从干净工作树 `859bdd4` 构建 `0.4`（`versionCode 13`）debug APK（SHA-256 `5764d2be89d5089eb63ccacf4acbbc6f2c0eb6b583a1c396c99f48c8cb0b3c36`），以 `adb install -r` 保留数据安装至 `Pixel_8_API_36`（`emulator-5554`，设备 `base.apk` 摘要一致）。在 `font_scale=1.0`、浅色模式（`Night mode: no`）冷启动并核对：设置首页「外观设置 / 隐私与数据」合卡清晰；点入「隐私与数据」可见顶部说明卡、中性「退出学校会话」与语义红「清空本地课表」分层明确；依次打开「退出学校会话？」（`取消` / `确认退出`）与「清空本地课表？」（`取消` / 红色 `确认清空`）确认弹窗并**仅点击「取消」**以保留用户数据（实际确认清理与隔离效果已由上述合成测试验证）；按系统返回键顺利回到「设置」首页；已强停应用、清理 `/data/local/tmp` 临时产物并关闭测试模拟器。
- **未验证边界**：阶段 3（移除设置页「图书馆座位预约」快捷入口、320dp/1.5x–2.0x/深浅色/材质降级整页验收及更新 `DESIGN.md` / `ARCHITECTURE.md`）与物理真机仍待后续阶段推进。

## 2026-11-22 设置页重排阶段 1：账号、课表与录播

- **源码与方案**：工作分支 `codex/campus-account-login` 提交 `d685d9ee3afc9c4d8baf5865d0cd3ea45eff8176`（`d685d9e`）按用户选定的 **方案 A** 完成设置页重排阶段 1，涉及 [schedule_sync_card.dart](../mobile/lib/ui/schedule/schedule_sync_card.dart)、[app_shell.dart](../mobile/lib/ui/shell/app_shell.dart)、[settings_test.dart](../mobile/test/settings_test.dart) 与 [navigation_motion_test.dart](../mobile/test/navigation_motion_test.dart)。工作区另存在用户预先保留的未提交调试改动 [campus_login_page.dart](../mobile/lib/ui/auth/campus_login_page.dart)，未修改、未暂存，亦未纳入本次提交与验证包。
- **改动要点**：设置首页首行放置紧凑 `campus-account-card`（「登录校园账号 · 北京中医药大学统一身份认证 · 官方页面登录」），移除原「登录与隐私」内重复账号行；「课表与录播」分组下的 `ScheduleSyncCard` 升级为 `FilledButton.tonalIcon` 主操作并在同卡底部以细分隔线接入「导入本学期录播」（无课表提示「请先导入本学期课表」）；「外观设置」移至学习功能之后且取消重复「外观」分组标题；阶段 2–3 的「校园服务」「登录与隐私」与「项目信息」暂保留。
- **干净工作树宿主检查**：在基于 `d685d9e` 的独立干净工作树执行 `python scripts/prepare_flutter.py`（`Android 0.4, pubspec 0.4.0+13`）及 `flutter pub get --offline --enforce-lockfile`（使用 `PUB_HOSTED_URL=https://pub.flutter-io.cn`、`PUB_CACHE=C:\studentsAPP\build\pub-cache`）：
  - `flutter analyze --no-pub`：通过（`No issues found!`）。
  - `flutter test --no-pub test/settings_test.dart test/navigation_motion_test.dart test/ui_test.dart test/library_seat_queries_test.dart`：**87/87 全部通过**，覆盖阶段 1 五项布局顺序、无课表/已有课表/合成示例/忙碌状态及登录取消返回设置，以及既有导航与图书馆回归。（注：在主工作区带未提交 `campus_login_page.dart` 调试文案的环境下，`teaching campus login` 用例会因 `kDebugMode` 附加诊断字符串而与原文案断言不一致，属该未提交改动所致。）
- **模拟器默认字号目检**：从上述干净工作树 `d685d9e` 构建 `0.4`（`versionCode 13`）debug APK（SHA-256 `9691b30e5357ad03e929e3260de25f6f15340130043cd8da170b27d57ff78458`），以 `adb install -r` 保留数据安装至 `Pixel_8_API_36`（`emulator-5554`，设备 `base.apk` 摘要一致）。在默认字号 `font_scale=1.0`、浅色模式（`Night mode: no`）冷启动并进入「设置」页目检截图与 UI 节点：首屏账号卡、tonal 课表主操作按钮、合卡内录播入口及下方「外观设置」间距均匀，无文字截断、重叠或遮挡；已停止应用并清理设备 `/data/local/tmp` 临时截图与 XML。
- **未验证边界**：阶段 2（「隐私与数据」独立子页与确认流）、阶段 3（移除「图书馆座位预约」快捷入口及 320dp/1.5x–2.0x/深浅色/材质降级整页复核）、真机端到端人工认证回跳仍待后续阶段与独立实测验证。

## 2026-11-21 校园账号登录阶段 3 用户验收

- 用户在收到 0.4/code13 debug 测试包 `bdcc287` 的安装与验收交接后回复「验收通过」。据此关闭校园账号登录阶段 3，记录为用户汇总验收。设备、访问路径、是否触发重新认证及播放样本未在反馈中单列。图书馆中断后查单及零自动重发的合成证据见[图书馆分项](#2026-11-21-校园账号登录阶段-3-图书馆中断查单)。

## 2026-11-21 校园账号登录阶段 3 测试包安装

- 从干净源码 `bdcc28774b8c8b22302a4a905096b42f59fc3f6c` 构建 0.4/code13 正常包名 debug APK。首次构建解析 `integration_test` 的 AndroidX 运行器时遇到 Flutter 镜像返回 424，离线重试仍未解析；随后用本次构建的 Gradle init 脚本限定 Flutter 镜像仅解析 `io.flutter`，沿用现有 AndroidX 仓库与构建参数，`assembleDebug` 成功。详细日志保存在本地 `build/checks/s3-bdcc287-build.log`、`s3-bdcc287-offline.log`、`s3-bdcc287-filtered.log`。
- 验签、源码标识、包名、版本、模式、资源、许可、引擎与 ZIP 完整性检查通过，APK SHA-256 为 `ab1ee70eec58c5322856f630703bcaba22cde154cdc69b66ba70de7a191f598f`，核验报告 `build/checks/s3-bdcc287-apk.json`。模拟器与 USB 真机经 `adb install -r` 覆盖安装，已安装 APK 摘要一致。模拟器冷启动通过，本次安装检查尚未执行真实学校任务恢复。

## 2026-11-21 校园账号登录阶段 3 录播恢复

- 点播遇到认证时，直连进入轻新课堂的官方课程入口并等待目录就绪，WebVPN 走独立扫码通道。一次点击最多触发一次认证恢复。返回后从原学校课程重新定位原页码及公开回放，播放脚本和原生准备继续执行当次验证。取消或退出账号丢弃在途任务，没有查看权限时停止播放。
- 本地 `--changed --base HEAD` 静态分析无问题，默认合成测试 373 项通过、9 项条件跳过，直取专项 23 项以及 Java、Node 分层检查通过。报告 `build/checks/report-ca3caa464e294073959b93b9a480454c.json`。合成样本覆盖同名课程同 ID、直连与 WebVPN、取消或换账号、权限拒绝、播放准备时再次遇到认证、错学期和错页拦截。真实学校只在本人授权会话上另行验收。
- `--flow auth-recovery` 已纳入原来源恢复及原生准备的测试。该场景通过 4 组 Node 检查、静态分析、72 项默认回归与 23 项直取专项，报告 `build/checks/report-ed0bce55c58c450486950dd7a74ffd2e.json`。具名场景调度自身 4 项通过。
- 补充覆盖原生准备前页面退回 WebVPN 根路径并显示官方扫码的情形。复用现有扫码标识判定，再走独立认证和原课时回读。隔离工作树重跑 `--flow auth-recovery`，73 项默认回归、23 项直取专项及 4 组 Node 检查通过，静态分析无问题，报告 `build/checks/report-7ff8f549932349f690075462da2c2880.json`。

## 2026-11-21 校园账号登录阶段 3 图书馆中断查单

- 登录取消保留查询或提交中断原因。重新认证成功后，预约中断先查询请求日期所在周的本人预约，取消中断刷新原日期范围与页码。已恢复的查询即使还有可取消记录，也须再次经本人确认才能发出取消请求。
- `flutter analyze --no-pub` 无问题。`flutter test --no-pub test/library_seat_queries_test.dart test/library_seat_navigation_test.dart` 49 项通过，合成测试核对查单先于刷新余位，预约和取消写请求没有自动重发。模型与网页写入协议未变。此分项未执行设备真预约或取消。

## 2026-11-21 校园账号登录阶段 2 用户验收

- 用户确认 0.4/code13 debug 修复包 `f8f4125` 的四项实测均通过：重新认证、真机回跳、课表恢复和图书馆登录。阶段 2 据此验收通过。模拟器上复用既有会话并返回设置的独立观察见下节。
- 课表恢复按用户提供的验收层级记载，XLS 自动导入及 WebVPN 备用读取的逐路径样本、网络与认证方式未单列。完整学期逐项准确性仍单独验收；录播及图书馆中断任务的恢复按阶段 3 验证。

## 2026-11-21 校园账号登录阶段 2 教务回跳误拦截修复

- 本人在模拟器使用 `69e6733` 的 debug 包完成学校认证，设置入口仍停在独立登录页并显示导航拦截。隔离诊断包在同一授权会话复现：教务主框架收到同域 HTTP 跳转，应用已发起 HTTPS 替换，随后 Android 仍报告原 HTTP 的页面回调，导致登录页错误终止。诊断仅使用固定回调类别与学校域名分类。
- 登录页识别本次已经发出 HTTPS 替换的原导航，丢弃其迟到的页面和加载错误回调。HTTPS 页面仍由原域名校验、证书检查与服务就绪判定处理。合成回归在旧代码重现误拦截，修复后核对原 HTTP 回调没有执行页面脚本，仅在 HTTPS 服务就绪后返回设置并提示成功。
- `python scripts/check.py --changed --base HEAD` 覆盖 14 个受影响 Flutter 测试文件，静态分析无问题，145 项通过，报告 `build/checks/report-0815b1d5112745bfa8edd86268ff4bdb.json`。
- 从干净源码 `f8f4125bf72fe71c9732623473f168380743f480` 构建并验签 0.4/code13 debug APK（SHA-256 `990b01202fccb7c961031889f012179f2ec0b3a823406c3e4ec0daf75027faab`），在模拟器保留数据覆盖安装，设备端 `base.apk` 摘要一致。冷启动后从「设置 → 登录校园账号」复用了本人刚完成认证的学校会话，页面自动返回设置并出现「校园账号登录成功，教务系统已可访问」。重新认证及真机、课表、图书馆分项的用户反馈见[阶段 2 用户验收](#2026-11-21-校园账号登录阶段-2-用户验收)。

## 2026-11-21 校园账号登录阶段 2 测试包安装

- 在隔离干净工作树 `69e6733b12064507207d3f37834d6c92716d5910` 执行 `python scripts/prepare_flutter.py`、`flutter pub get --offline --enforce-lockfile` 和 `flutter build apk --debug --no-pub --dart-define=CAMPUS_DIRECT_CATALOG=true --dart-define=CAMPUS_TEST_DIAGNOSTICS=true`。构建退出码为 0，详情见本地 `build/checks/s2-69e6733-build.log`。
- 0.4/code13 debug APK 包名为 `cn.bucm.campus_schedule`，SHA-256 为 `1f13fcc1c55a1ab65147673bfe9bb6bad0ac889f11046908f0889c37e2366641`。复用 APK 核验工具验证签名、包内源码标识、模式、资源、许可及 Flutter 引擎，报告为 `build/checks/s2-69e6733-apk.json`。
- 模拟器与 USB 真机均使用 `adb install -r` 保留数据覆盖安装，设备端 `base.apk` 摘要与本地一致。模拟器通过 `am start -W` 冷启动。本人认证后的教务回跳、课表自动恢复及图书馆会话复用仍待设备验收。

## 2026-11-21 教务回跳与图书馆登录复用

- `5b306a1` 将教务登录后的同域 HTTP 回跳有界改写为 HTTPS。目标服务就绪后自动返回，并用公共提示组件反馈成功。图书馆先尝试复用仍有效的 CAS 会话，需要本人登录时显示官方认证页。确认楼层目录可读后返回并刷新，预约和取消均保持本人确认，认证恢复期间的自动写请求为零。保留手动打开学校预约网页的入口。
- 提交前宿主 `python scripts/check.py --changed` 通过文档检查、Flutter 静态分析、受影响的默认合成测试及直取专项。报告为 `build/checks/report-5e8c8cf2b143496a9ab6934be61dc3c7.json`。`5b306a1` 已核对为远端工作分支提交，后续设备构建另见[测试包安装记录](#2026-11-21-校园账号登录阶段-2-测试包安装)。

## 2026-11-21 校园账号登录阶段 2 设置入口

- 以 `73e11bb` 为基线实现独立登录页、设置入口与门户 HTTPS 路径。公开页面检查确认该路径引导至官方 CAS，账号密码找回链接位于同一官方域名。
- `python scripts/check.py --changed` 通过文档检查、Flutter 静态分析、受影响合成测试及直取专项 23 项，报告 `report-deeb82250a00471bbd1d2e5a149f963e.json`。设置测试覆盖深色、320dp、2 倍字号、直连默认账号密码、方式切换、目标服务仍在加载、WebVPN 回落、取消和网络超时重试。Android 新构建及真实门户登录回跳待阶段 2 联合核对。

## 2026-11-21 校园账号登录阶段 2 课表恢复

- 以 `118e103` 为基线接入课表认证恢复。合成 WebView 核对从教务入口发起自动导入或备用页面读取，取消后保留原数据，复用已有会话时直接返回，并在教务页恢复后各执行一次原操作。重复页面回调未重复恢复，再遇认证时结束本次自动恢复。
- `python scripts/check.py --changed --base 118e103` 通过文档检查、Flutter 静态分析及 135 项受影响合成测试，报告 `report-adb5b098d44e4da3a036feb0ea96bfe3.json`。真实登录和课表导出仍需在本人授权会话下验证。

## 2026-11-21 校园账号登录阶段 2 WebVPN 根路径兼容

- 首轮 Android 模拟器抽查使用源码 `023d931` 的 0.4/code13 debug APK（SHA-256 `a3d1ff973df875dec0d873c1157d330446067787a8c1ff3f7bfbf4a0e22d805e`）。设置能进入独立页、处理加载超时、重试并返回。课表自动导入可打开独立的官方 WebVPN 扫码页，系统返回可取消并回到导入页。
- 在同一模拟器中，WebVPN 从根路径可展示官方扫码页面。兼容修复用官方页标识识别该状态，让备用页面读取也进入独立认证页，并允许本人继续扫码等待。设置的门户直连和课表中的门户、教务直连在这次抽查未加载出登录表单。
- `python scripts/check.py --changed --base 023d931` 通过 Flutter 静态分析和 136 项受影响合成测试，报告 `report-1c11321631d14c488de75f2deb3dc38a.json`。新增回归核对根路径扫码识别、备用页面读取进入认证，以及等待扫码超过 25 秒仍保留官方页面。
- 使用源码 `ef39da2` 的 debug APK（SHA-256 `96eb4c89f13f7b05118fd5c743926b324c6d844aadf4c5be7011aa798eef292a`）确认备用页面读取能打开官方扫码页，但页面已可见时仍可能触发初始加载超时。补充 Android 页面可见回调，页面可见时即检查认证与目标状态。`python scripts/check.py --changed --base ef39da2` 的静态分析和 136 项合成测试通过，报告 `report-876d4da4111c4eab918544cc50e57a80.json`。
- 源码 `e68e332` 的模拟器样本仍出现扫码页已显示而加载回调迟到。到达超时时限时，增加一次有界检查。官方扫码页已可见则保留，页面不可用则提示重试。`python scripts/check.py --changed --base e68e332` 的静态分析和 136 项合成测试通过，报告 `report-e229705325d346cc9e60b275904c6aa0.json`。
- 用干净源码 `848bd68be63b08b1c2b0f0ce479736e9228b93ca` 构建正常包名 0.4/code13 debug APK，验签通过，保留数据安装后设备端 SHA-256 与本地一致（`89f004e2d68644fdf598d161fd875cd7651f5cbaca3b86914ac1c5505ff57516`）。从设置进入课表导入，点「页面读取（备用）」显示官方 WebVPN 扫码页，28 秒后扫码区仍可见。样本覆盖登录前路径，本人认证后的回跳、真实课表导出和物理真机仍待验。

## 2026-11-21 校园账号登录阶段 2 设置公网入口与完整证书链 CAS 复核

- **5G 手机与校内网模拟器差异实测**：
  - 在 5G 蜂窝网络（`8560efd2`，DNS `43.239.172.1`）直接测得：`i.bucm.edu.cn` 无公网解析（`No address associated with hostname`），解释了真机打不开 `tp_nup/` 而校园网模拟器可打开；`kjyy.bucm.edu.cn` 校外 TCP 443 超时；`jw.bucm.edu.cn`（`183.162.226.231`）、`cas.bucm.edu.cn`（`150.138.231.68`）、`qhz.bucm.edu.cn`（`202.204.46.42`）与 `webvpn.bucm.edu.cn`（`123.117.56.23`）均公网可达。
  - 在校内网使用 Java `SSLSocket` 实测服务器发送的 TLS 证书链：`jw.bucm.edu.cn`（`10.64.128.31`）仅发送 **1 张叶子证书**（缺少中级 CA `GeoTrust G2 TLS CN RSA4096 SHA256 2022 CA1`），导致冷启动 WebView 进程在未缓存该中级 CA 前报 `net_error -202`（`ERR_CERT_AUTHORITY_INVALID`）；`cas.bucm.edu.cn`、`qhz.bucm.edu.cn` 与 `webvpn.bucm.edu.cn` 均发送完整 **3 张证书链**。
- **修复范围（`1bf9096`、`6ac24f7`）**：
  - 将「设置 → 登录校园账号」目标改为 `CampusLoginTarget.teaching`（`1bf9096`），同时保留 `ImportPage` 中的 `数字北中医` 入口供校内网络使用。
  - 在 [network_policy.dart](../mobile/lib/config/network_policy.dart) 与 [campus_login_navigation.dart](../mobile/lib/platform/campus_login_navigation.dart) 新增 `SchoolEndpoints.teachingCasLogin` 与 `CampusLoginTarget.loginEntry`，使 `CampusLoginPage` 直接从公网可达且发送完整 3 证书链的 `https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fjw.bucm.edu.cn%2F` 进入，并在 `onReceivedServerTrustAuthRequest` 证书拒绝时立即提示失败、保持严格 TLS 校验（`6ac24f7`）。
- **宿主检查**：`python scripts/check.py --changed` 通过，报告 `build/checks/report-9cc20c31de3e47de922468357a0a56f7.json`（`docs` 268 项本地目标、`flutter-analyze` 0 问题、`flutter-default` 260 通过 / 6 条件跳过、`flutter-direct` 23 通过）。
- **构建与双端冷启动实测（未输入凭据或清除会话）**：
  - 在干净树 `6ac24f7` 执行 `python scripts/prepare_flutter.py` 并构建正常包名 0.4/code13 debug APK（SHA-256 `fee51d276cd7967d07770a50c4ce3fca4369194da719e9350db9a6402257d62e`），保留数据安装至 `emulator-5554` 与 `8560efd2`，两台设备端 `base.apk` SHA-256 核对一致。
  - **校内网模拟器冷启动（`emulator-5554`，`am start -W -S`）**：打开 `设置 → 登录校园账号`，无 TLS/网络报错，自动显示 `学校官方页面 · 教务系统` 与「账号密码（已选）/ 手机号 / 企业微信扫码」。
  - **5G 物理真机冷启动（`8560efd2`，`am start -W -S`）**：打开 `设置 → 登录校园账号`，在 5G 蜂窝网络下加载 `学校官方页面 · 教务系统`，显示三枚原生方式标签并自动选中「账号密码」，网页呈现「新教务系统」「记住账号密码」「忘记密码」「立即登录」。
- **尚未验证边界**：基于 `6ac24f7` 构建包完成本人真实登录后的教务服务就绪回跳与真机端到端自动恢复尚待本人实测核对。

## 2026-11-21 校园账号登录阶段 2 WebView 回调判等修复与登录前复核

- 根因定位：`flutter_inappwebview_android` 为 `onWebViewCreated` 与后续回调（`onLoadStart`、`onPageCommitVisible`、`onLoadStop`、`onReceivedError` 等）创建同一底层平台控制器的不同 Dart 包装实例；此前直接使用 `==` / `!=` 比较控制器，导致真实 Android 上回调全部被丢弃，表现为设置门户直连与教务独立登录页 25 秒超时、课表页返回后未感知学校页加载完成。
- 修复范围（提交 `acc5120c09faf248b0eaec2fe2bb73bbd3d0cbd7`）：新增 [webview_identity.dart](../mobile/lib/platform/webview_identity.dart)（`sameWebViewController` 比对 `identical(a.platform, b.platform)`）并在 `CampusLoginPage`、`ImportPage`、`LibrarySeatPage` 统一复用；`campus_login_navigation.dart` 兼容 `/cas//login` 路径并校验 `.active` 类；`CampusLoginPage` 区分 `onPageCommitVisible` / `onLoadStop` 并支持 `onLoadStop` 补选默认账号密码；`ImportPage` 仅在 `onLoadStop` 消费 `_waitingForSchool` 恢复原操作；测试替身 `CampusLoginTestPlatform` 同步改为 `onWebViewCreated` 传入独立包装对象并新增 2 项回归用例。
- 宿主检查：`python scripts/check.py --changed` 通过，报告 `build/checks/report-aff9e77f4b2547b998e03cc0ea9b472e.json`（`docs` 266 项本地目标、`flutter-analyze` 0 问题、`flutter-default` 260 通过 / 6 条件跳过、`flutter-direct` 23 通过）。
- 构建与设备安装：在干净树 `acc5120` 执行 `python scripts/prepare_flutter.py` 后构建正常包名 0.4/code13 debug APK（SHA-256 `3557f4f32a5ea1db441ab76210d52054b664c7176c8bd99cf563a557f54c9fbd`），保留用户数据安装至 `Pixel_8_API_36` 模拟器（`emulator-5554`）与 USB 物理真机（`8560efd2`），两台设备端 `base.apk` SHA-256 均核对一致。
- 模拟器登录前实测（`emulator-5554`，未输入凭据或清除会话）：
  - `设置 → 登录校园账号`（`CampusLoginTarget.portal`）：`https://i.bucm.edu.cn/tp_nup/` 自动跳至 CAS 并渲染三枚原生 `ChoiceChip`，自动选中「账号密码」且网页展示账号/密码表单及「记住账号密码」「忘记密码」「立即登录」，静置超过 35 秒未超时；切换「手机号」显示图形/短信验证码控件，切换「企业微信扫码」显示扫码区与提示。
  - `课表导入 → 学校 WebVPN → 页面读取（备用）`：`ImportPage` 自动识别 WebVPN 根路径需登录；独立登录页即刻显示 WebVPN 扫码区，系统返回退回课表页并提示「已取消登录，离线课表保留。」。
  - `课表导入 → 教务系统（校内） → 自动导入`：`ImportPage` 自动识别教务 CAS；独立登录页显示 `学校官方页面 · 教务系统`、选中「账号密码」并展示「新教务系统」表单，静置超过 28 秒未超时，系统返回退回课表页并提示「已取消登录，离线课表保留。」。
- 尚未验证边界：基于 `acc5120` 包在本人完成真实登录后门户 `tp_nup/` 的就绪回跳、课表与 WebVPN 端到端自动恢复及物理真机复测仍需用户本人操作核对。

## 2026-11-21 校园账号登录阶段 2 真机验证

- Android API 37 物理真机使用源码 `848bd68be63b08b1c2b0f0ce479736e9228b93ca` 的 0.4/code13 debug APK。系统拒绝 ADB 安装，经用户通过系统安装器手动安装后，已安装 APK 的 SHA-256 与已验签测试包一致（`89f004e2d68644fdf598d161fd875cd7651f5cbaca3b86914ac1c5505ff57516`）。
- 设置入口打开独立登录页，数字北中医门户在该页触发加载超时。课表选择「教务系统（校内）」时，原 WebView 显示校方扫码、账号和手机三种方式。点「自动导入」进入独立教务登录页后触发加载超时。
- 「页面读取（备用）」打开独立 WebVPN 扫码页。本人用企业微信完成扫码后，App 返回课表导入，显示正在返回学校 WebVPN。独立登录页随后再次出现，最后课表页显示「学校页面暂未恢复」。独立页返回通过，本次备用读取的端到端恢复未通过。
- 手动重选「学校 WebVPN」可复用刚才的会话，资源页显示「本科教务系统」入口。发起一次「自动导入」后，App 在真机上显示「课表已保存」。该入口使用官方 XLS 导出和整批校验流程。此次验证覆盖真实导出与本地保存，完整学期逐项准确性仍单独验收。

## 2026-11-21 校园账号登录阶段 1 官方认证流程验证

- 日期：2026-11-21
- 被测环境与包身份：工作分支 `codex/campus-account-login`（基线 `945d9b1`）；被测安装包为已安装于 **Android 模拟器 `Pixel_8_API_36`**（`emulator-5554`，`1080×2400`，浅色模式）的 0.4（`versionCode=13`）release 包（发布源码 `7a73decf7f887af4fb296ce84ed8107ec1448269`，设备端 `base.apk` SHA-256 `e6256285158bd8a215843c37168573cddce4199fb1e380786907db2aae17c4a1`，与 `dist/release-0.4/` 一致）。全程不忽略 TLS 校验、不记录任何凭据或个人数据，图书馆保持 `0` 次预约/取消写操作；尚未在物理真机验证。

### 三种直连方式与 WebVPN 分项结果

| 方式 / 入口 | 入口可见 | 本人登录 | 返回目标服务与复用结果 | 测试设备与边界 |
|---|---|---|---|---|
| 账号密码登录<br>（直连 CAS `login10.js`） | 通过（`#password_login`、`#un`、`#pd`、`#rememberName`、`#pwd_url`、`#index_login_btn` 均可见） | 通过（本人在 `LibrarySeatPage` 账号登录页提交完成） | 图书馆回跳官方首页并「返回应用」自动只读恢复 `共 4 层 · 16 个区域`；同会话下 `ImportPage → 教务系统（校内）`（`jw.bucm.edu.cn`）免密 SSO 复用直接进入教务桌面；轻新课堂（`qhz.bucm.edu.cn/cc/`）已跳过 CAS 登录表单但停滞于空白 `#app`（未自动推进到 `coursePlatform`，单列缺口） | `Pixel_8_API_36` 模拟器；`0` 次写入；未测门户 `tp_nup/` 回跳 |
| 手机号登录<br>（直连 CAS `login10.js`） | 通过（`#loginByMobile`、`#loginMobile`、`#sendConfirm`、`#codeImage`、`#phoneCode`、`#getMobileVerifyCode`、`#finishloginbymobile` 可见，软键盘弹起无重叠遮挡） | 通过（本人填写手机号、图形验证码与短信验证码并送达提交） | 回跳 `北京中医药大学图书馆预约服务平台`，点击「返回应用」后原生图书馆自动恢复 `共 4 层 · 16 个区域` | `Pixel_8_API_36` 模拟器；`0` 次写入 |
| 企业微信扫码<br>（直连 CAS `login10.js`） | 通过（默认激活 `#qrcode_login`，`#qrcode` 约 `402×415 px`；`login-qrcode.js` 本地生成并同源轮询 `/checkQRCodeScan`，不嵌入微信第三方 iframe） | 通过（本人使用绑定企业微信扫码确认） | 回跳 `北京中医药大学图书馆预约服务平台`，点击「返回应用」后原生图书馆自动恢复 `共 4 层 · 16 个区域` | `Pixel_8_API_36` 模拟器；`0` 次写入 |
| WebVPN 扫码<br>（`webvpn.bucm.edu.cn/login` 及 WebVPN CAS `login4.js`） | 通过（仅开放 `wrd_qrcode` 统一认证扫码；桌面宽视口下 `#bucm-qrcode` 约 `100×114 px` 需缩放方便扫码；且直连 CAS 已登录时 WebVPN 仍未登录，实证会话隔离） | 通过（本人扫码确认登录） | 回跳 `WebVPN - 资源站点` 门户，可见「最近访问」「本科教务系统（`jw.bucm.edu.cn`）」「智慧教学平台（`qhz.bucm.edu.cn/cc/`）」「办公系统」「业务系统」「其他资源」 | `Pixel_8_API_36` 模拟器；WebVPN 下进入教务/录播子系统待阶段 2/3 端到端验证 |

### 取消、返回与真实退出会话

- `LibrarySeatPage` 与 `ImportPage` 在未登录认证页按 Android 系统返回（`KEYCODE_BACK`）均干净退回原页面，无自动写操作或意外重发。
- 经用户授权两次在「设置 → 退出学校会话」（`SchoolAdapter.clearSession`）执行真实会话清理，核对设置页离线课表（`2026-2027-1 学期`）继续保留，切换至「图书馆」页恢复未登录提示（`学校会话已清除`），确认 WebView 会话与图书馆状态已被真实清除。

### 公开协议核查与已发现缺口

1. **门户根路径明文重定向**：公开只读请求及 `ImportPage → 数字北中医`（`https://i.bucm.edu.cn/`）实测均先返回 `301 Location: http://i.bucm.edu.cn/tp_nup`，在 Android WebView 严格禁止明文 HTTP 下直接报错 `net::ERR_CLEARTEXT_NOT_PERMITTED`；直接请求 `https://i.bucm.edu.cn/tp_nup/` 可跳过明文跳直接返回 HTTPS 200，留待阶段 2 调整并验证。
2. **轻新课堂 `/cc/` 首页初始化停滞**：在已登录 CAS 会话下打开 `统一导入录播`（`qhz.bucm.edu.cn/cc/`），虽跳过 CAS 登录页但停留在标题为 `智慧教学平台` 的空白 `#app` 页（进度条持续、`继续导入` 按钮禁用）；手动切换「数字北中医（直接访问）」除受 `i.bucm.edu.cn` 明文重定向影响外，[classroom-entry.js](../assets/classroom-entry.js) 也未将 `i.bucm.edu.cn` 识别为合法入口宿主，留待阶段 3 衔接修复。
3. **WebVPN 服务端仅开放扫码**：校方 `webvpn.bucm.edu.cn/login` 及 `cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fwebvpn.bucm.edu.cn%2Flogin%3Fcas_login%3Dtrue`（`login4.js`）均未提供账号密码与手机短信标签，仅开放统一认证扫码。
4. **教务直连 TLS 链**：Python 默认信任库对 `jw.bucm.edu.cn:443` 报 `unable to get local issuer certificate`（颁发者为 `GeoTrust G2 TLS CN RSA4096 SHA256 2022 CA1`），但 Android WebView 在正常 TLS 校验下可直接通过并跳转到三标签 CAS 页。

### 阶段 1 设计选择依据（供审核）

- **直连四业务合并与 WebVPN 独立**：门户、教务、录播、图书馆四项直连均指向同一 `cas.bucm.edu.cn` 三标签页面（`login10.js`）且共享 Android WebView `CookieManager` 会话，可合并共用统一「校园账号登录」页实现一次认证多业务免密复用，各业务保留各自回跳目标与独立恢复校验；WebVPN 因会域隔离且仅支持扫码，保留为校外独立通道。
- **方式选择器 vs 完整官方页**：`login10.js` 不支持 URL 参数直达指定标签；基于用户已授权在 CAS 加载后执行受限脚本仅 `.click()` 切换标签，直连场景下**采用原生方式选择器并默认切至「账号密码」**；检测到 WebVPN 或目标页面缺少对应标签时自动回落直接展示官方页，不呈现不可用选项。
- **白名单保持不变**：直连与 WebVPN 二维码均在页面本地绘制并轮询同源 `/checkQRCodeScan`，不嵌入微信第三方 iframe，[library_seat_navigation.dart](../mobile/lib/platform/library_seat_navigation.dart) 无需放宽域名白名单。
- **尚未验证项**：物理真机、门户 `https://i.bucm.edu.cn/tp_nup/` 实际登录回跳、WebVPN 进入教务/录播子系统的端到端恢复、独立登录页在 320px/2.0x/无障碍下的适配（留待阶段 2/3）。

## 2026-11-20 0.4（code 13）版本核验与标签发布

- 日期：2026-11-20
- 版本与精确源码：分支 `main` 快进合并 `codex/library-seat-booking` 至 `7a73decf7f887af4fb296ce84ed8107ec1448269`，根 `AndroidManifest.xml` 为 `0.4` / `versionCode 13`，`mobile/pubspec.yaml` 同步为 `0.4.0+13`（`mobile/pubspec.lock` 未改动）。
- 全量宿主检查：`python scripts/dependencies.py`、`python scripts/prepare_flutter.py`、`flutter pub get --enforce-lockfile`，以及 `python scripts/check.py --all --flutter C:\studentsAPP\build\toolchain\flutter\bin\flutter.bat` 全部通过（耗时 `67.141s`，报告 `build/checks/report-9c934563184c40b1be2ea909db89cef1.json`：`docs`、`tooling`、`icons`、`examples`、`java-compile`、5 项 Java、11 项 Node、`flutter-analyze`、`flutter-default` 351 通过 / 9 条件跳过、`flutter-direct` 23 通过）。
- 精确提交远端 CI：`main` 推送触发 GitHub Actions 运行 [`44750357261`](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/44750357261)（`status: completed`, `conclusion: success`）：`quality`（`14:06:57Z`–`14:11:11Z`）与 `dual-preview`（`14:11:14Z`–`14:25:21Z`）均通过。
- 隔离 R8 二进制 XLS 测试：刷新正式插件注册表后，于 `Pixel_8_API_36` 执行 `.\gradlew.bat connectedReleaseAndroidTest -PcampusReleaseParserTest=true`（隔离包 `cn.bucm.campus_schedule.releasetest`），`cn.bucm.campus_schedule.ReleaseParserTest#optimizedBinaryXlsKeepsTeacherWeeksAndSegments` 1/1 通过。
- 可信签名双包校验：以 `pwsh -NoProfile -File ./scripts/build_flutter_previews.ps1 -Kind release`（关联 CI `44750357261`、证书 SHA-256 `4584a62b3daab61954f0842f65c4d7974f9cf9bb84155b150741b7d538faf40c`、Flutter SDK `c197ca5199e9ee5661e865596c9c07294dfab51c`）通过 `scripts/verify_apks.py` 全项检查并归档至 `dist/release-0.4/`：
  - `campus-schedule-0.4-android-release.apk`：`68,733,994` 字节，SHA-256 `e6256285158bd8a215843c37168573cddce4199fb1e380786907db2aae17c4a1`
  - `campus-schedule-0.4-android-debug.apk`：`185,220,270` 字节，SHA-256 `e2d2c5fbd5fd5e4faa6f98dd75fb390b3bd6619cf9192cd28f2fcefaf14cfefa`
  - `SHA256SUMS.txt`：`212` 字节，SHA-256 `f9e8e9852b26bf1ea9e0ac29833938143858c52ffa5bc05a197756f15011864f`
  - `build-metadata.json`：`1,715` 字节，SHA-256 `2a797a6ec3da2da20c15a9185018399a79f13c1cac9184866219b42347b067f3`
- 模拟器 release 抽查：将 `campus-schedule-0.4-android-release.apk` 覆盖安装至 `Pixel_8_API_36`（设备 `base.apk` SHA-256 与上述一致、`Night mode: no`、0 POST 写入），冷启动核对“今日”“图书馆”及“设置 → 项目信息（`发布构建 / 源码 7a73decf / 版本 0.4 (13)`）”，确认无“测试诊断”。
- 2026-11-21 核对 GitHub 预发布状态。远端 `v0.4` 解析为源码 `7a73decf7f887af4fb296ce84ed8107ec1448269`。Release API 返回 `prerelease=true`、`draft=false`，两个 APK、`SHA256SUMS.txt` 与 `build-metadata.json` 共四份附件均为 `uploaded`。逐项比对文件大小及 SHA-256，均与本地归档一致。[GitHub 预发布](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.4)

## 2026-11-20 图书馆顶栏统一高度与 B1 艺术标题阶段 8D

- 日期：2026-11-20
- 验证版本与安装口径：
  - 分支 `codex/library-seat-booking`（版本维持 `AndroidManifest.xml` 的 `0.3` / `code 12`，`mobile/pubspec.yaml` 为 `0.3.0+12`）。
  - `python scripts/prepare_flutter.py`（`Android 0.3, pubspec 0.3.0+12`）后执行 `flutter build apk --debug --no-pub`，生成 `mobile/build/app/outputs/flutter-apk/app-debug.apk`；`adb -s emulator-5554 install -r` 安装至 `Pixel_8_API_36` 模拟器，主机 APK 与设备端已安装 `base.apk` 的 SHA-256 一致，均为 `e9071ab1ac21a5ecf1ed51ba3f11e0c70e997e9145e5434c1c53448011e006c2`。
- 完成范围：
  - `scripts/generate_macintosh_hello_glyphs.py` 与 `mobile/lib/ui/macintosh_hello_glyphs.g.dart`：新增“图”（3 轮廓、`[32, 100, 8]` cubics、7 笔）、“书”（3 轮廓、`[87, 14, 12]` cubics、4 笔）、“馆”（3 轮廓、`[138, 13, 12]` cubics、9 笔）自研 B1 Macintosh 骨骼填充字形与笔顺，7 字全集为 `['今', '日', '课', '表', '图', '书', '馆']`。
  - `mobile/lib/ui/app_shell.dart`：`navigationHeader` 仅在 `设置`（`index == _settingsTab`）跳过 B1 覆盖，使 `图书馆`（`index == _libraryTab`）与 `今日`、`课表` 共用 `AppType.artisticHeader`（`40.0`、`height: 1.16`、`FontWeight.w400`）展开大标题高度、透明 `largeTitle` 占位与 `MacintoshHelloHeaderOverlay`（1350ms 书写动画，滚动折叠后显现居中系统标题）。
  - `mobile/test/artistic_title_test.dart` 与 `DESIGN.md`：覆盖 7 字全集、`hello-title-图书馆` 渲染、`topbar-2` 与 `topbar-0`/`topbar-1` 高度一致（`(false, 1.0, 390x844)`、`(true, 1.5, 390x844)` 与 `(false, 2.0, 320x720)` 差值 `< 0.5dp`）、`hello-title-设置` 不存在、`图书馆` 笔顺渐进推进与 `disableAnimations: true` 跳过首尾断言，并同步 `DESIGN.md` 规范说明。
- 主机检查结果（最终代码与测试编辑后）：
  - `python scripts/generate_macintosh_hello_glyphs.py`：Clean 生成 7 字 `mobile/lib/ui/macintosh_hello_glyphs.g.dart`。
  - `C:\studentsAPP\build\toolchain\flutter\bin\flutter.bat analyze --no-pub`：`No issues found! (ran in 3.6s)`。
  - `flutter test --no-pub test/artistic_title_test.dart test/atmosphere_test.dart test/library_seat_queries_test.dart`：`00:13 +55: All tests passed!`（随后追加 `320x720` 视口用例并复跑 `flutter test --no-pub test/artistic_title_test.dart`：`00:03 +2: All tests passed!`）。
  - `python scripts/check.py --changed`：退出码 `0`（耗时 `59.046s`，报告 `build/checks/report-fb07fac86c6944828ac2fa41d4fb9608.json`：`docs`、`tooling`、`icons`、`examples`、`java-compile`、5 项 Java 测试、11 项 Node 测试、`flutter-analyze`、`flutter-default` 351 passed / 9 skipped、`flutter-direct` 23 passed）。
- Android 模拟器真实校园会话只读验收（Pixel 8 API 36 / `emulator-5554`，0 POST 写入）：
  - **深色模式**：`今日` 展开大标题像素范围 `y=[214, 308]`（高 `95px`、`x=[68, 267]`），`课表` `y=[213, 311]`（高 `99px`、`x=[69, 278]`），`图书馆` 完成 1350ms 书写后 `y=[215, 309]`（高 `95px`、`x=[71, 397]`、`w=327px`），`设置` 保持纯系统字体。
  - **浅色模式**：`图书馆` 展开大标题像素范围 `y=[215, 309]`（高 `95px`、`x=[70, 397]`、`w=328px`）；进入 `图书馆五层 → 五层南区`（164 席）切换紧凑网格并上滑滚动后，B1 艺术标题平滑淡出，顶栏居中显示折叠系统标题 `图书馆`。
  - **收尾状态**：已切回 `今日` 页、确认 `cmd uimode night` 为 `no`，并清理设备 `/data/local/tmp` 临时截图与 XML。
- 未验证边界：真实物理机与真实预约提交/取消写操作未在本阶段触发，仍按既有边界单独验收。

## 2026-11-20 图书馆座位预约三级选座体验微调阶段 8C

- 日期：2026-11-20
- 验证版本与安装口径：
  - 分支 `codex/library-seat-booking`（版本维持 `AndroidManifest.xml` 的 `0.3` / `code 12`，`mobile/pubspec.yaml` 为 `0.3.0+12`）。
  - `python scripts/prepare_flutter.py`（`Android 0.3, pubspec 0.3.0+12`）后执行 `flutter build apk --debug --no-pub`，生成 `mobile/build/app/outputs/flutter-apk/app-debug.apk`；`adb -s emulator-5554 install -r` 安装至 `Pixel_8_API_36` 模拟器，主机 APK 与设备端已安装 `base.apk` 的 SHA-256 一致，均为 `62159cf983af29ef362385553b1a4c988d20f7ae02565539a82a3ce8f3a7eae1`。
- 阶段 8C 主机检查证据（合成数据与静态分析）：
  - `flutter analyze --no-pub`：无警告或错误（`No issues found!`）。
  - `flutter test --no-pub test/library_seat_queries_test.dart`：41/41 全部通过（新增阶段 8C 合成回归覆盖 `西A区`/`南区` 等比投影与方席无重叠校验、`LibrarySpatialBreadcrumbBar` 三段垂直中线对齐、`_seatControlsCard` 三分组纵序与无黑底 Chip、以及 `西A区` 1.0x/缩放显号一致性）。
  - `flutter test --no-pub test/atmosphere_test.dart`：12/12 全部通过。
  - `python scripts/check.py --changed`（退出码 `0`，耗时 `51.203s`，报告 `report-dc99e3e34ad747d49a934e21700954da.json`）：`docs`、`tooling`、`icons`、`examples`、`java-compile`、Java 单测 5/5、Node 单测 11/11、`flutter-analyze`、`flutter-default`（351 passed / 9 skipped）与 `flutter-direct`（23 passed）全部通过。
- 阶段 8C 模拟器真实只读验收（`Pixel_8_API_36`，校园会话已登录，`0` 次预约/取消 POST 写入）：
  - **深色模式**：
    - **五层西A区（1.0x 与 225% 缩放）**：索引条`全部楼层 > 图书馆五层 > 五层西A区`严格水平对齐同一中线（Bounds `y=525..620`）；控制区呈三组清晰排布（定位微标与平面/网格切换首行对齐 + 深色迷你缩略图清晰可读 -> `今天|明天` 与 `2026-11-20` 等高齐平及 `08:30–22:00 调整` -> `共 48 席` 与右侧`仅看空闲`统一样式胶囊）；两排面对面书桌呈紧凑水平带状居中、无垂直空洞、方席均一无重叠；放大至 `225%` 统一显示 `5WA015`–`5WA034` 等清晰座号。
    - **三层南区（1.0x）**：从放大状态的西A区切入后自动复位至 `1.0x`，整体保持横向厅室比例，底部靠窗密排座位为均一正方形、无细长竖条。
    - **五层南区（1.0x）**：与官方原图 1:1 比例一致，四叶圆桌簇、靠壁包厢与东侧纵列分布清晰无挤压重叠。
    - **四层西C区（1.0x）**：`全部楼层 > 图书馆四层 > 四层西C区` 索引条垂直中线对齐，倒 L 形两翼方席排布清晰。
  - **浅色模式（`外观设置 → 浅色` + `cmd uimode night no`）**：
    - `四层西C区` 面包屑、三组控制卡片、`中庭东南翼 · ↑ 北` 定位微标及 L 形平面图对比度清晰无遮挡。
  - **收尾清理**：已退回`今日`首页，确认 `Night mode: no` 并清除设备 `/data/local/tmp` 临时截图与 XML dump。
- 尚未验证边界：本轮为只读验收，未实发阶段 8 界面上的预约/取消 POST（最近真实写入记录仍为阶段 1–6）；本次真机/模拟器实测已抽查 `五层西A区`、`三层南区`、`五层南区` 与 `四层西C区`，其余未抽查子区域共享同一 `1.72:1` 等比投影管线；真实退出会话及物理真机仍待后续按需单独验证。

## 2026-11-20 图书馆座位预约三级空间选座阶段 8A 与 8B

- 日期：2026-11-20
- 验证版本与安装口径：
  - 分支 `codex/library-seat-booking`，阶段 8A 代码提交 `cf0189bad75b14bf9ae8ac9bab208d791a903ad8`（版本保持 `AndroidManifest.xml` 的 `0.3` / `code 12`，`mobile/pubspec.yaml` 为 `0.3.0+12`）。
  - `python scripts/prepare_flutter.py`（`Android 0.3, pubspec 0.3.0+12`）后执行 `flutter build apk --debug --no-pub`，生成 `mobile/build/app/outputs/flutter-apk/app-debug.apk`；`adb -s emulator-5554 install -r` 安装至 `Pixel_8_API_36` 模拟器，主机 APK 与设备端已安装 `base.apk` 的 SHA-256 一致，均为 `5a7f4071ab3ce8c93bb14273aabec6d0885a139164208b6d5704c83dfcb0b7ab`。
- 阶段 8A 主机检查证据（合成数据与静态分析）：
  - `flutter analyze --no-pub`：无警告或错误（`No issues found!`）。
  - `flutter test --no-pub test/library_seat_queries_test.dart`：39/39 全部通过（覆盖楼层分组 `groupLibraryFloors`、2F 专绘 vs 3F–5F 示意图、连续 L 形 `西C` 双触控臂、未标明轮廓隔离、按需拉取时机、面包屑/`LibrarySpatialLocatorPill`/`PopScope` 逐级回退与空间转场）。
  - `flutter test --no-pub test/atmosphere_test.dart`：12/12 全部通过（覆盖 `LibrarySpatialLevelTransition`、`LibrarySeatViewModeTransition` 动效曲线及减少动画/无障碍降级）。
  - `python scripts/check.py --changed`（退出码 `0`，耗时 `44.406s`，报告 `report-895f62e72720401e8c3b4504e2d34177.json`）：`docs`、`tooling`、`icons`、`examples`、`java-compile`、Java 单测 5/5、Node 单测 11/11、`flutter-analyze`、`flutter-default`（349 passed / 9 skipped）与 `flutter-direct`（23 passed）全部通过。
- 阶段 8B 模拟器真实只读验收（`Pixel_8_API_36`，用户在场完成 CAS 登录，`0` 次预约/取消 POST 写入）：
  - **浅色模式（`cmd uimode night no`）**：
    - **L1 楼层列表**：真实学校接口返回 `共 4 层 · 16 个区域`，展示 `图书馆二层`（`1 个区域 · 二层北区`）及 `图书馆三层`–`五层`（各 `5 个区域`）；微型平面预览 `2F` 仅点亮东北侧 `北区`，`3F–5F` 点亮全部 5 个区域。
    - **L2 楼层平面示意图**：点击 `图书馆二层` 显示专绘二层视图（`↑ 北`、`中庭`、东北方位共享 `libraryNorthZoneRect` 的 `北区` 与未标明虚线轮廓，无 `西A`/`西B`/`西C`/`南区` 标签）；返回点击 `图书馆三层` 显示 3–5 层示意图（`↑ 北`、`中庭`、北侧无标明虚线轮廓、`西A`、`西B`、统一连续 L 形 `西C` 东/南两臂、`北区`、`南区` 与`< 返回楼层`）。
    - **L3 具体区域与退回链路**：点击 `西C` 南翼拉取并展示真实 `三层西C区` 座位（`共 64 席 · 空闲 57 · 半空闲 7`），顶部显示 `中庭东南翼 · ↑ 北` 的 `LibrarySpatialLocatorPill` 与面包屑 `全部楼层 > 图书馆三层 > 三层西C区`，缩放条位于视口上方且座位节点无重叠；切入`紧凑网格`可见搜索框与 4 列席位砖块（`3WC001` 起）；切回平面图并点击方位微标准确退回 L2 `图书馆三层`，再触发系统返回准确退回 L1 并在 `图书馆三层` 卡片显示`刚才查看`微标。
  - **深色模式（应用内`外观设置 → 深色` + `cmd uimode night yes`）**：
    - L1 四层卡片（含 `图书馆三层` 的`刚才查看`微标）、L2 `图书馆三层` 五区示意图（L 形 `西C`、`中庭`、虚线非选座区、`↑ 北`）及 L3 `三层南区` 真实 145 席位（`共 145 席 · 空闲 131 · 半空闲 14`，`东南翼 · ↑ 北`微标）均对比度清晰、无重叠或截断。
  - **收尾清理**：已将模拟器调回浅色模式、导航至`今日`首页并删除 `/data/local/tmp` 临时截图与 UI dump，工作区无截留临时产物。
- 尚未验证边界：本轮为只读验收，未实发阶段 8 界面上的预约/取消 POST（最近真实写入记录仍为阶段 1–6）；本次真机/模拟器实测已覆盖 L1 四层真实目录、L2 `图书馆二层`（专绘北区）与 `图书馆三层`（五区含 L 形 `西C`）示意图，以及 L3 `三层西C区`（浅色 64 席）与 `三层南区`（深色 145 席）真实座位拉取，其余楼层及子区域共享同一 schematic 与查询管线；真实退出会话及物理真机仍待后续按需单独验证。

## 2026-11-20 图书馆座位预约前端重设计阶段 7C

- 基于已审核基线 `9d5d2bd`（阶段 7B）完成阶段 7C 收尾重设计，保持所有提交前余位复核、防连点、取消预检、fail-closed 写入与示例隔离语义不变：
  1. 扩展 [library_seat_sheets.dart](../mobile/lib/ui/library/library_seat_sheets.dart)：复用 `QuietSheet` 新增 `showLibraryConfirmReservationSheet`（响应式英雄摘要卡含 `AppIcons.book` 与时长胶囊、`适用规则` 列表、琥珀色`签到提示：`提醒框、越权/时段阻塞提示及防连点吸底操作区）与 `showLibraryConfirmCancelSheet`（预约标的摘要、红色释位提示框及破坏性`确认取消`防连点吸底操作区），并在窄屏大字号下自动纵向叠放按钮。
  2. 新增 [library_seat_bookings.dart](../mobile/lib/ui/library/library_seat_bookings.dart)：实现 `isFocusLibraryBooking`、时区无关的 `libraryBookingTimeHint`、`LibraryBookingsControlsCard`（`本周` / `近 30 天` 快捷切片 + 自定义范围 + 刷新与分页）、`LibraryBookingsLoadingSkeleton`、`LibraryBookingsEmptyCard`（`去选座` / `查看近 30 天` 快捷操作）、`LibraryBookingFocusTicket`（基于 `AcrylicSurface` 展示待生效/生效中票卡、相对倒计时、`HH:MM–HH:MM` 大号时间与操作栏）及 `LibraryBookingHistoryRow`（近期记录分组下的 `QuietCard` 历史行）。
  3. 集成 [library_seat_query_page.dart](../mobile/lib/ui/library/library_seat_query_page.dart)：将原 `AlertDialog` 提交与取消确认替换为 `showLibraryConfirmReservationSheet` 与 `showLibraryConfirmCancelSheet`；重构“我的预约”为聚焦票卡 + `近期记录` 分层视图并移除被替代的旧 `_bookingControlsCard` / `_bookingRow`。
  4. 扩充 [library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart)：保留阶段 4–6 全部防超卖/防重发/取消确认断言并新增 5 项 7C 专项测试（聚焦状态与 7 天倒计时规则单元测试、`QuietSheet` 规则/释放提示与关闭零写入测试、`我的预约` 焦点 `AcrylicSurface` 票卡与历史分层及`近 30 天` / `去选座`交互测试，以及 320px `1.5x` 浅色与 `2.0x` 深色高对比关闭玻璃和动画的 7C 响应式检查）。
- **静态与合成检查通过**（与真机/学校验收分列）：
  - `mobile/` 下 `flutter analyze --no-pub`：0 问题（`No issues found!`）。
  - 靶向 `flutter test --no-pub test/library_seat_queries_test.dart test/atmosphere_test.dart test/ui_test.dart`：55 项全部通过。
  - `python scripts/check.py --changed`：退出码 0，报告 `build/checks/report-8ac94089c2414e8d875b974f450e2304.json`（49.984s：`docs`、`tooling`、`icons`、`examples`、Java 5 组、Node 11 组、`flutter-analyze`、`flutter-default` **344 项通过 / 9 项条件跳过**、`flutter-direct` **23 项通过**）；`mobile/pubspec.lock` 无改动。
- **Android 模拟器只读浅/深色视觉核对通过**（`emulator-5554` / `Pixel 8 API 36`，debug 包 `0.3/code12`，宿主机与设备 `/data/app/.../base.apk` SHA-256 校验一致：`5654e003a85d7c0408772140fbd8b7f66a6cd289ad854d802286cbc514af6baf`）：
  - 在已登录官方会话下仅执行只读查询与确认抽屉弹出核对（全程 **0 次写入请求**，未点击`确认提交预约`或`确认取消`）。
  - 浅色模式核对：`二层北区` 选中 `2N172` 呼出 `确认预约座位` `QuietSheet`（英雄摘要卡、规则列表、琥珀色 `签到提示：`、`开始时间早于当前时间` 阻断提示与禁用状态 `确认提交预约` 布局清晰，点`取消`关闭零写入）；`我的预约` 在`本周`显示空态引导卡片，切换`近 30 天`后真实加载 2 条历史记录卡片（`三层西A区 · 3WA040`、`四层北区 · 4N163`）无溢出。
  - 深色模式核对：通过应用内 `设置 → 外观设置 → 深色` 切换后核对`我的预约`（2 条历史记录卡片 + 四项底栏）与 `确认预约座位` `QuietSheet` 对比度与圆角边距均清晰无遮挡，查验后已恢复应用外观为`浅色`并切回`今日`。
- 更新 [DESIGN.md](../DESIGN.md)、[ARCHITECTURE.md](ARCHITECTURE.md) 与 [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md)；不修改应用版本，阶段 7C 已获用户审核通过（`b4227e5`），当前暂停等待后续调整指示。

## 2026-11-20 图书馆座位预约前端重设计阶段 7B

- 基于已审核基线 `4bd9329`（阶段 7A）实施并完成阶段 7B 选座体验重设计：
  1. 新增 [library_seat_map.dart](../mobile/lib/ui/library/library_seat_map.dart)：实现 `LibrarySeatPalette`（浅/深色与高对比度状态语义配色）、`canUseLibraryFloorMap`、`LibrarySeatFloorMap`（基于学校归一化 `coordinate` 绘制平面布局，`InteractiveViewer` 1.0x–6.0x 双指缩放与顶栏外置 `+`/`-`/`复位` 控件，`1.6dp` 最小间隔无重叠节点测距并在缩放后显现密集座位编号，筛选命中外显示轻量轮廓，手势互不遮挡/不冲突）、`LibrarySeatGridControls`（座位号实时搜索 + 80 席号段快跳）、`LibrarySeatGridRow`（自适应 2–5 列紧凑网格）及 `LibrarySeatLoadingSkeleton`（加载骨架）。
  2. 新增 [library_seat_sheets.dart](../mobile/lib/ui/library/library_seat_sheets.dart)：复用 `QuietSheet` 实现 `showLibraryAreaSheet`（楼层横向过滤切片 + 当前区域高亮列表）与 `showLibraryTimeSlotSheet`（`08:30–22:00` 可视时间轴刻度条、半空闲座位已约占位与可用空档切片、快捷时段、“+1/+2/+4 小时”调节及 `resvRule`/当前时间实时校验提示）。
  3. 重构 [library_seat_query_page.dart](../mobile/lib/ui/library/library_seat_query_page.dart)：采用 `ClassroomSectionSwitch`（`选座` / `我的预约`）、2 行紧凑筛选卡、可点击状态计数图例（`共 N 席` / `空闲` / `半空闲` / 按需显示 `使用中` 与 `不可用`）、双视图自动切换与无坐标自动回落紧凑网格、点选半空闲座位呼出空档时间轴抽屉，以及悬浮于四项底栏之上的 `AcrylicSurface` 选中操作胶囊（展示完整时长、快速清除及 `确认预约` 主按钮）。独立页顶栏补充刷新与官方网页入口。保留现有确认弹窗及“我的预约”页结构供 7C 重构。
  4. 更新与扩充 [library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart)：迁移阶段 4–6 用例以适配新控件并保留全部零超卖/防重发/状态校验断言，新增 7 组 7B 专项用例（有坐标默认平面图/缩放与复位/切网格搜号段、无坐标回落网格+楼层筛选抽屉、半空闲空档校验与规则超限拦截、320px `1.5x` 浅色与 `2.0x` 深色高对比关闭玻璃和动画溢出检查，以及混合密集坐标零重叠与顶栏缩放控件不遮挡视口检查）。
- **静态与合成检查通过**（与真机/学校验收分列）：
  - 在 `mobile/` 下执行 `flutter analyze --no-pub`：0 问题（`No issues found!`）。
  - 执行 `python scripts/check.py --changed`：退出码 0，报告 `build/checks/report-4ff47f82cda44ae7b24d7a58764eed4d.json`（45.953s：`docs`、`tooling`、`icons`、`examples`、Java 5 组、Node 11 组、`flutter-analyze`、`flutter-default` **339 项通过 / 9 项条件跳过**、`flutter-direct` **23 项通过**）；`mobile/pubspec.lock` 无改动。
- **Android 模拟器只读视觉核对通过**（`emulator-5554` / `Pixel 8 API 36`，debug 包 `0.3/code12`，构建后宿主与设备 `/data/app/.../base.apk` SHA-256 校验一致：`cb5eeaf896c55d7dc53422a600c35daf2e245ef3a59b16d890effdf4186afb53`）：
  - 使用已登录官方会话只读加载真实学校数据（全程 **0 次写入请求**，未点击`确认提交预约`或`确认取消`）。
  - 首轮真机核对发现 `三层南区` 边缘密排座位（`3S001–3S010`、`3S049–3S061`）横向重叠、悬浮右下角缩放栏遮挡 `3S049–3S061` 及悬浮选中胶囊时长 `13 小时 30 分钟` 截断为 `13 小…`；已在上述代码中修复（外置缩放栏到视口上方标题栏、逐对 `1.6dp` 防重叠尺寸与缩放显号、胶囊副标题允许 2 行显示）。
  - 修复重装并核对最终 SHA-256 包后复查通过：真实 `二层北区`（282 席）与 `三层南区`（145 席）在 `1.0x` 均零重叠且缩放栏不遮挡座位、`225%` 放大后编号清晰、选中胶囊完整显示 `13 小时 30 分钟`、区域抽屉 / 时段轴抽屉（含半空闲 `3S006` 空档）/ `今日` 四项底栏 / `我的预约` 及深色模式切换（测后已恢复浅色模式）均视觉正常。
- 更新 [DESIGN.md](../DESIGN.md) 与 [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md)；不改应用版本号，等待用户审核 7B 后进入 7C。

## 2026-11-20 图书馆座位预约前端重设计阶段 7A

- 基于 `229f002`（阶段 6 已审核基线）与用户确认的“四项悬浮底栏（今日 / 课表 / 图书馆 / 设置）+ 阶段 7A→7B→7C 方案”实施阶段 7A：
  1. 离线从已配置 `iconmcp` 服务增补 6 个 MIT outline SVG（`book`、`map`、`grid`、`search`、`clock`、`globe`）至 [清单](../design/icons/iconmcp/manifest.json) 与 [app_icons.g.dart](../mobile/lib/ui/common/app_icons.g.dart)，共 49 个；原有 43 个 SVG 文件与摘要未改动。
  2. 扩展 [library-seat-read.js](../assets/library-seat-read.js)（`coordinate` 百分比提取，缺失或越界/畸形安全置 `null` 且不阻塞查询）与 [library_seats.dart](../mobile/lib/domain/library_seats.dart)（`LibrarySeat.x/y` 及 `hasCoordinates`，要求双分量均在 `[0, 100]` 有限范围）。
  3. 升级 [glass_navigation.dart](../mobile/lib/ui/shell/glass_navigation.dart)（四项标签 `今日 / 课表 / 图书馆 / 设置`、4 等分滑块及窄屏防溢出排版）、[app_palette.dart](../mobile/lib/design/app_palette.dart)（`tab == 2` 图书馆浅/深色静谧阅览柔光，原设置移至 `tab == 3`）、[library_seat_query_page.dart](../mobile/lib/ui/library/library_seat_query_page.dart)（内嵌一级页壳层、`LibrarySeatTabController` 顶栏联动、仅在激活且非示例模式下惰性加载）与 [app_shell.dart](../mobile/lib/ui/shell/app_shell.dart)（四页切换与滑过中间页不误唤醒图书馆加载；图书馆独立于本地课表状态；顶栏沿用系统字体而非 B1 艺术标题；设置页入口同步直达底部“图书馆”栏）。
  4. 同步迁改 8 组现有导航/外观/设置测试并补测 [app_icons_test.dart](../mobile/test/app_icons_test.dart)（49 图标解码）、[ui_test.dart](../mobile/test/ui_test.dart)（4 项触控区 `>= 48dp` 与 320px `1.5x/2.0x` 大字号不溢出）、[atmosphere_test.dart](../mobile/test/atmosphere_test.dart)（四页光场与顶栏模糊）与 [library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart)（坐标校验、未激活零加载、示例隔离及设置联动跳转）。
- 同步更新 [DESIGN.md](../DESIGN.md)、[PROJECT_BRIEF.md](PROJECT_BRIEF.md)、[ICON_SYSTEM.md](ICON_SYSTEM.md)、[THIRD_PARTY.md](THIRD_PARTY.md)、[ARCHITECTURE.md](ARCHITECTURE.md) 与 [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md)。
- 本地验证通过：`python scripts/iconmcp_assets.py`（49 个本地 SVG 离线校验）、`python scripts/prepare_flutter.py`（`Android 0.3, pubspec 0.3.0+12`）与 `python scripts/check.py --changed`（报告 `build/checks/report-1ad3bf49cafd43618a066c56b5a7c72b.json`：`docs` 203 个本地目标、`tooling` 37 项、`icons`/`examples`、`java` 5 组、`node` 11 组（含 `library-seat-read-test.cjs` 8 项与 `library-seat-write-test.cjs` 9 项）、`flutter analyze --no-pub` 0 问题、`flutter-default` 333 项通过 / 9 项条件跳过、`flutter-direct` 23 项通过）。
- 本阶段未重构页内选座双视图/抽屉与票卡（留待 7B/7C），未重新打包 APK 或在模拟器/真实学校会话实机安装运行；`mobile/pubspec.lock` 未改动；等待用户审核 7A 后开展 7B。

## 2026-11-20 图书馆座位预约真实验收

- 用户授权在 Android 模拟器中创建、查询并取消测试预约。基线 `75c59bf`，沿用已认证官方会话，确认测试周的有效预约列表为空。选择次日上午的 30 分钟最短时段，每轮只提交一次且在上轮确认取消后才创建下一笔。
- 第一轮原生预约获学校接受并返回预约编号。原生自动回查和手动查单均失败。官方预约管理查到唯一一条座位及时段相符的记录，取消后显示「暂无预约」。第二轮的匿名结构诊断表明非空记录起止时间使用带时区的 ISO 字符串。读桥接统一换算为北京时间，取消预检按绝对时间比对，同时兼容原有本地时间字符串和毫秒时间戳。
- 第二轮原生「我的预约」与同次提交相符，显示一条待生效、审核通过的记录。学校拒绝首次原生取消。复核官方移动版及桌面版请求包装器后确认，`POST /ic-web/reserve/delete` 将 UUID 放入 JSON 请求体。修正后重新查单，核对唯一记录与确认框的座位、时段和编号，再提交一次取消。学校接受，应用显示「取消已核对」，自动回查和手动刷新均显示「暂无座位预约」，官方预约管理也显示「暂无预约」。两笔测试均已清理。[官方移动版脚本](https://kjyy.bucm.edu.cn/js/mobile_1791875373286.js)
- `node --test tests/library-seat-read-test.cjs tests/library-seat-write-test.cjs` 的 16 项合成用例通过，涵盖跨日时区换算、时段不匹配时零写入和取消 JSON 请求体。最终复测包基于 `75c59bf` 与本节修复工作区构建，普通包名 debug 0.3/code12，验签通过，APK 与设备端 SHA-256 均为 `34F7474CFAEA90270198070C3A90D0B7C8029A7FAB644A8C753C442970B641D7`。提交后的自动确认由合成测试覆盖，最终包的真实查单从「我的预约」入口复核。

## 2026-11-20 图书馆座位预约原生取消

- 基线 `550fa77`。核对官网公开发布的个人预约列表脚本和请求模块。取消控件检查预约归属及生效、结束状态，确认后调用 `POST /ic-web/reserve/delete`。UUID 的请求格式经后续真实验收修正，见上节。提前结束与签离走独立操作。
- 原生确认显示区域、座位、预约编号、起止时间和释放影响。确认后在同源 WebView 重新读取当前账号和原筛选页，匹配编号、归属、座位和时段，应用对已到起始时间或不具备已知可取消状态的记录停在预检。UUID 留在 WebView 内。收到学校接受响应后刷新预约列表，仅在完整筛选结果内确认原单已移除。响应丢失时提示查单，并抑制同会话重复操作。
- 静态分析通过，Flutter 定向 35 项及图书馆读写脚本 14 项均通过。合成用例覆盖取消确认、归属和时段变化、重复点击、超过可取消时间、认证失效和响应丢失。真实学校的有单、写入和取消样本仍待本人确认。
- 从 `550fa77` 和本阶段工作区构建普通包名 debug APK（0.3/code12），验签通过，SHA-256 为 `EB2CE7EF7C435A12FF71989C8AAC959E272E41D39F348094A896DD3A337CF7D9`。核对 APK 包内写入脚本与源码一致。Pixel 8 API 36 启动时 ADB 一度断开，恢复后重新安装并核对设备 APK 摘要。设置入口和原生「我的预约」可打开，未认证时显示登录提示。取消确认对话框的证据来自合成组件测试。

## 2026-11-20 图书馆座位预约原生预约确认与结果核对

- 基于公开 `kjyy.bucm.edu.cn` 前端脚本与公开配置接口核实提交流程：移动版选座图（`chunk-a8895e30`）点击座位仅选中并跳转，不触发锁座，`freeUseSeatLockTime` 公开配置为 `'0'`；移动提交页（`chunk-2ddf8094`）确认后发出单次 `POST /ic-web/reserve` JSON（`sysKind: 8`、`memberKind: 1`、`resvProperty: 0`、`resvDev: [devId]`，`appAccNo` 与 `resvMember` 取自同源 `/ic-web/auth/userInfo`），并由 `ResearchInfo` 展示 `openTimes`、`minResvTime`/`maxResvTime`、`earliestResvTime`/`latestResvTime`、`cancelTime` 与 `limit` 规则。公开接口 `/ic-web/sysConfig/public` 返回 `resvCode: '0'`、`needToKnow: ''`、`resvTheme: '1'`、`resvthememust: null`、`classKindMemoRequired: '0'`、`resvTimeUnit: '10'`，规则中文文案对照 `/ic-web/Language/getLanList` 核实。
- 实现阶段 5 原生确认与单次提交回查：[library-seat-read.js](../assets/library-seat-read.js) 补充数值规则字段（仅 `resvRule` 白名单）；新增独立单次写入桥接 [library-seat-write.js](../assets/library-seat-write.js)，仅在固定 `https://kjyy.bucm.edu.cn/config/config.js` 顶层文档执行，先请求 `/ic-web/sysConfig/public` 与 `/ic-web/auth/userInfo`（启用验证码/须知/必填主题或备注时 fail-closed 返回网页办理且零 POST；身份标识别留在 JS 局部并从返回消息剥离），最多发送一次 `POST /ic-web/reserve` 且禁止自动重试。[library_seats.dart](../mobile/lib/domain/library_seats.dart)、[library_seat_reader.dart](../mobile/lib/platform/library_seat_reader.dart)、[library_seat_queries.dart](../mobile/lib/application/library_seat_queries.dart) 与 [library_seat_query_page.dart](../mobile/lib/ui/library/library_seat_query_page.dart) 实现候选横幅规则、滚动确认对话框（本地当天过去时段与时长拦截、防双击保护）、提交前实时余位复核、提交后立即回查“我的预约”及 8 类结果卡片（含认证中断后不自动重发与结果不明查单提示）。
- 执行 `python scripts/prepare_flutter.py` 与 `python scripts/check.py --all` 全部通过（报告 `build/checks/report-338b37ae19174a0dbe0d1cde7f3be73d.json`）：`docs` 194 个本地目标、`tooling` 37 项、`icons` 与合成示例、`java` 5 组、`node` 11 组（含 `library-seat-read-test.cjs` 6 项与新增 [library-seat-write-test.cjs](../tests/library-seat-write-test.cjs) 5 项）、`flutter analyze` 0 问题、Flutter 默认 323 项通过 / 9 项条件跳过（[library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart) 16 项覆盖规则解码/拦截、重复点击单写、余位变化、学校拒绝、需网页办理、认证中断后重登零自动重发、超时不明转查单、320px/2.0x/深色确认对话框）、直取专项 23 项通过；恢复并 `--enforce-lockfile` 验证 `mobile/pubspec.lock` 未被篡改。
- 构建普通包名（`cn.bucm.campus_schedule`，版本 `0.3` / `code 12`）Debug APK，SHA-256 为 `B66961E9C11BD73DB7576E79EB0F5EB4D41B665374DAF6C411454AC8AA60C266`，保留数据覆盖安装到 `Pixel_8_API_36` 并核对设备端 `base.apk` 摘要一致。
- 2026-11-20 00:25–00:28（北京时间）完成模拟器只读确认对话框核对：隔日空闲后旧 IC 会话失效提示“需要登录学校账号”，点击“打开学校页面登录”后原 CAS 会话自动续签回到预约首页；返回应用后成功读取 `图书馆二层 · 二层北区` `2026-11-20 08:30–22:00`（`共 282 个座位 · 空闲 279 · 半空闲 3 · 使用中 0 · 不可用 0`）。选中 `2N001` 并打开“确认预约座位”对话框，实测展示区域、座位、日期、时段及学校真实规则（`当日开放：08:30–22:00`、`允许时长：最短 30 分钟 · 最长 1 天`、`提前预约范围：最多提前 1 天`、`签到提示：预约生效后 30 分钟 内未签到即视作违约 1 次，预约不再保留`），核对无溢出后点击“取消”，未发送任何写入请求。
- 当前限制与待验：未在未获用户对真实目标座位与时段的明确确认前发出真实 `POST /ic-web/reserve`，**真实预约写入与非空个人预约回查**待用户提供明确实际需求后手动实测；真实“退出学校会话”清理需本人同意；原生取消预约属阶段 6，图形化座位图留待功能验收后优化。

## 2026-11-19 图书馆座位预约原生选座与查单

- 基于公开 `kjyy.bucm.edu.cn` 前端脚本核实查询与展示规则：PC 与移动版均按 `(devProp & 2) > 0 || onlyView === true` 筛选可见座位并按 `devSn` 升序排序（解释此前二层北区多出的 6 条设备记录），同时排除 `resvStatus & 128` 已结束预约，解析字符串与毫秒时间戳，并按官方 `resvStatus` 位掩码（`2` 待生效、`4` 生效中、`16` 违约、`64` 已签到、`128` 已结束、`256` 待审核、`512` 审核未通过、`1024` 审核通过、`2048` 暂离中、`4096` 已签离）解码个人预约状态。
- 实现阶段 4 原生只读选座与查单分层（[library-seat-read.js](../assets/library-seat-read.js)、[library_seats.dart](../mobile/lib/domain/library_seats.dart)、[library_seat_reader.dart](../mobile/lib/platform/library_seat_reader.dart)、[library_seat_queries.dart](../mobile/lib/application/library_seat_queries.dart)、[library_seat_query_page.dart](../mobile/lib/ui/library/library_seat_query_page.dart)），WebView 桥接脚本在出错时自动重置并严格剔除预约人身份字段，将 [library-seat-read-test.cjs](../tests/library-seat-read-test.cjs) 与 [library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart) 登记到 `adapter` 与 `ui` 检查模块。
- 执行 `python scripts/prepare_flutter.py` 与 `python scripts/check.py --all` 全部通过（报告 `build/checks/report-9080c7dee8454abcbc5afdfdcd0d990d.json`）：`docs` 186 个本地文件目标、`tooling` 37 项、`icons` 与合成示例、`java` 5 组、`node` 10 组（含 `library-seat-read-test.cjs` 6 项）、`flutter analyze` 0 问题、Flutter 默认 318 项通过 / 9 项条件跳过、直取专项 23 项通过（合成覆盖空列表、半空闲/使用中/不开放/仅查看、失败重连、会话过期、退出/清除后迟到响应隔离、浅深色、320px 窄屏、1.5x/2.0x 大字号、高对比度与减少动画）。
- 构建普通包名（`cn.bucm.campus_schedule`，版本 `0.3` / `code 12`）Debug APK，SHA-256 为 `3383F18FB57225565C2A943B70367A680F66F54E191F10C9C8EAAADEC07B4B8D`，在 `Pixel_8_API_36` 模拟器保留数据安装并核对设备端 `base.apk` 摘要一致。
- 2026-11-19 23:46–23:51（北京时间）复用本人在可见官方页面完成的统一身份认证会话完成模拟器实机核对：`/ic-web/seatMenu` 返回 2 至 5 层全部 16 个可选区域；二层北区 `2026-11-19 08:30–22:00` 为 `共 282 个座位 · 空闲 282 · 半空闲 0 · 使用中 0 · 不可用 0`（对应官方页 `282/282`）；`2026-11-20 08:30–22:00`（`明天`）为 `共 282 个座位 · 空闲 280 · 半空闲 2 · 使用中 0 · 不可用 0`，与官方移动版同日期同时间段座位分布图逐一吻合（280 空闲、2 半空闲、0 使用中、0 不开放）；选中 `2N001` 显示“已选候选座位”横幅并支持“清除选择”，`仅看空闲` 筛选可切换恢复；`我的预约`（`2026-11-16 至 2026-11-22`）显示 `第 1 页 · 共 0 条` / `暂无座位预约`，与官方 `预约管理` 的“暂无预约”一致。
- 当前限制与待验：非空个人预约实测留待阶段 5 有真实预约时补验；真实“退出学校会话”会清除课堂本地目录与续播进度，需本人同意后验证；提交预约写入与确认流留待阶段 5，取消预约留待阶段 6，图形化座位分布图不在当前范围。

## 2026-11-19 图书馆座位预约同源查询验证

- 源码基线为 `a14c489`。查阅学校图书馆公开入口及站点检索结果，未找到公开的座位预约开发者接口文档。本次使用本人此前在 Ego Browser 完成认证的官方预约页面。先观察官网实际发出的查询，再在相同页面独立发送同源 GET。
- 2026-11-19 22:04–22:05（北京时间）核对二层北区。查询为 `GET /ic-web/reserve`，参数 `roomIds`、`resvDates`、`sysKind`。页面样本为 2026-11-20 08:30–22:00，区域 `32`、业务类型 `8`。查询按日返回，起止时间只用于本次状态核对。响应 HTTP 200、业务码 0，`data` 有 288 条设备记录。以 `devName` 对照网页座位标题首行，282 个可见座位均能匹配。280 个空闲座位与所选时段没有预约重叠，2 个半空闲座位有部分重叠。另有 6 条设备记录无对应网页标记，现有开放状态和坐标字段不足以解释，需核实后才能纳入可选座位。完全占用、不开放及仅查看状态未取得实测样本。
- 本人预约使用 `GET /ic-web/reserve/resvInfo`，查询参数为 `beginDate`、`endDate`、`needStatus`、`page`、`pageNum`、`orderKey`、`orderModel`。同会话复查官网筛选区间 2026-11-16 至 2026-11-22 的第 1 页，HTTP 200、业务码 0，`data` 与 `count` 均对应 0 条，官网显示“暂无数据”。同一查询省略 Cookie 时返回 HTTP 200、业务码 300 和登录提示。真实会话自然过期、非空预约、分页完整性及 Android WebView 取数仍待验证。
- 座位响应中的 `resvInfo` 可包含预约人身份字段。后续适配器应在 WebView 内按白名单提取业务字段，座位可用性只需座位标识和时段信息。本次仅记录字段名和聚合结果。阶段 3 只读核对结束，实际提交、取消和原生界面留待后续阶段。

## 2026-11-19 图书馆座位预约 Android 接入

- 设置 → 校园服务 → 图书馆座位预约，打开可见的官方WebView。预约站点和学校CAS使用独立的HTTPS主文档校验。页面退出时销毁WebView，认证沿用本机官方WebView会话和现有“退出学校会话”入口。
- Flutter静态分析通过，预约URL边界、既有课堂URL策略与设置页共17项定向合成检查通过。文档和工具检查通过，涵盖37项工具回归。测试注册表导致变更预选扩展为全量，日常验证按预约导航、设置、既有边界和注册表的实际改动范围定向执行。
- 以 `664ea18` 为基线的含未提交改动源码构建普通包名debug APK，版本0.3/code12，签名校验通过。SHA-256 为 `81c7fd4cc96d55e9911bcab67edb28bc241d8d8d3ab70f6ca9faa6aa7ed27329`。在Pixel 8 API 36模拟器中保留数据安装，验证从设置入口打开预约页并显示官方统一身份认证的扫码、账号和手机登录选项。
- 本人在模拟器官方页面完成认证，同一WebView回到移动版预约首页。按“座位 → 图书馆二层 → 二层北区”打开选座页，确认起止时间控件与空闲、半空闲、使用中图例。底栏“预约管理”可打开，样本显示“暂无预约”。
- 官方移动页的“首页”可从个人中心回到预约首页。二层北区和预约管理两处按Android系统返回均直接回到App设置。离开后重开入口回到官方预约首页并继续使用有效会话。真实会话清理需本人同意后验证，预约写入与取消属于后续验收。

## 2026-11-19 图书馆座位预约只读验证

源码基线为 `96213b2`。使用桌面 Ego Browser，由本人在官方页面完成统一身份认证。本次核对网页可达性、可见控件和字段。

| 步骤 | 本次证据 | 待验 |
|---|---|---|
| 进入学校平台 | [预约首页](https://kjyy.bucm.edu.cn/#/ic/home)跳转至 `https://cas.bucm.edu.cn`。认证页提供企业微信扫码、账号和手机入口。本人完成认证后回到预约首页 | Android的可见认证、有效会话复用、退出隔离及必要的扫码跳转 |
| 选楼层和区域 | 座位预约菜单展示二至五层。展开二层后，选择二层北区进入官方座位页 | 其他区域入口、移动视口中的选座可用性 |
| 核对选座控件 | 二层北区样本显示日期、开始时间和结束时间，座位图图例包括空闲中、半空闲、使用中、不开放和网站不开放但可查看。页面显示该区域开放时间为周一至周日08:30–22:00 | 实际可订日期、放号、时长限制、签到、取消期限与确认步骤需核实。点击座位是否会立即影响库存尚未确认，本次止于座位图 |
| 回查预约 | 个人中心的“个人预约”支持日期区间及多状态筛选，列表包含预约编号、预约对象、预约时间与状态。本次只核对界面和字段 | 实际订单的显示、取消入口及状态变化 |

Android构建及设备验证在后续阶段开展，真实预约和取消在本人有实际需求时手动验收。

## 2026-11-16 主线集成

- 用户明确授权“把当前进度合入main”。集成范围为已审核A–F、长期管理规范及审核记录；从main 580eac985d7dfab9da1ed00d720792e1bcfc33f5到候选e3712d1886e02a6001310a6ad193cbfb5352de82为23个提交，main为其祖先，核对时工作区干净。
- 候选精确[Actions 43791865438](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/43791865438)成功：quality通过，dual-preview按工作分支规则跳过。最终候选7278b5a的PR检查43792842193成功，经[PR #1](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/1)合入6380b25a34a0ab53e229e62d8f31cab96fcd729f，保留阶段提交历史。本地main已快进同步，核对合入树与候选一致、工作区干净。
- 合入提交的[Actions 43793288471](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/43793288471)全量quality通过：工具35项、静态分析、Flutter305项/9跳过及显式直取23项。debug、release均编译成功，但dual-preview在签名输出解析时报错，未上传双包；不能将编译通过写成完整核验成功。
- 本次同步集成文档仅运行文档及差异检查；不改版本、标签/发布附件或远端保护，不访问学校或安装设备。应用仍0.3/code12，既有设备/学校验证缺口保留。

## 2026-11-16 集成签名核验修复

- 用户继续确认排查。在6380b25基础上建立codex/fix-ci-apk-identity；按runner镜像清单定位37.0.0，并从Android官方下载、校验SDK压缩包，在忽略的工作区复现：相同0c35317双包用35/36读取成功，37的证书前缀由Signer #1变为V2 Signer:，旧正则因此失败。包名和源码资源读取正常，未据笼统报错推断证书损坏或更换签名。
- 核验器兼容这两种单证书格式，要求Number of signers=1及唯一证书摘要；重复/额外/未知证书、轮换格式、公钥或Source Stamp替代均拒绝，实际apksigner非零退出仍直接失败。补充真实格式的合成拒绝边界与命令失败回归，同步双包文档。
- 修复源码4e5bbde已提交推送，提交前docs/tooling检查通过（37项Python、图标/合成样本及180个本地文档目标）。37工具对既有0c35317双包完整核验通过，报告build/checks/sdk37-full-apk-recheck.json；35/36对两包身份/签名读取通过。这不是修复分支新构建，也不是新的设备/学校/发布验收。首次复核误指只含部分引擎的缓存而失败，改用实际完整缓存后通过，未放宽引擎校验。
- 修复集成在[PR #2](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/2)跟踪，最终合入SHA、候选检查及主线双包核验/上传结果以该PR的精确提交记录为准；原6380b25失败保留，不因本地复核通过改写为远端通过。

## 2026-11-16 长期项目管理规范

- 用户要求将本轮方法作为后续开发必须遵守的规则。在264ebdb基础上建立codex/project-management，仅新增[PROJECT_MANAGEMENT](PROJECT_MANAGEMENT.md)并同步AGENTS开工/阶段要求、README/开发入口、生效需求、维护台账及PR检查项。规范覆盖范围/现状核对、复用与配置集中、分项检查提交推送、阶段审核、分层测试/具名调试、文档证据维护和分支/构建/发布分工；具体标准引用现有唯一入口，不复制整套内容。
- 长期规范3968e8a已推送；该提交时F尚待审核，后续明确确认见F节。文档检查180个本地文件目标通过，差异检查通过；变更计划确认9项均为Markdown且仅选择文档检查，AGENTS/README/开发入口/PR模板均已链接长期规范。未运行应用全量、构建或设备/学校验证。

## 2026-11-16 工程优化F分项

- 用户继续确认E通过，从6c37980创建codex/maintenance-stage-f。F1实现工作分支/PR变更检查、main/发布候选全量及独立双包预览；显式dispatch分changed/full/preview。固定source/base SHA、所需工具和计划，执行复用check.Runner，失败报告保留退出码，CI归一化锁源不改变已选范围。
- F1最终22项Python工具回归、文档目标/图标/合成示例检查通过；YAML本地解析及外部Action精确SHA核对通过，日志build/checks/stage-f1-verified-tests.log。初次新增夹具将临时目录字符串当Path导致工具测试报错，已修正并完整重跑；未把初次失败计为通过。未运行新的应用构建/设备/学校验证，远端Actions状态在推送后另核对。
- F1成果e2b39fd已推送；精确SHA的[Actions 43785658318](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/43785658318)成功，quality通过、dual-preview按工作分支规则跳过，未构建APK。不能沿用该结果为后续F2/F3提交通过。
- 公开GitHub API只读核对main=580eac9、protected=false、rulesets=[]；CLI无登录且连接器无保护接口，未读取凭据。已提供main保护JSON模板及职责规范，未应用远端设置，不声称主分支已受服务器规则保护。当前不创建标签/发布或合入main。

- F2实现只读双包核验与顺序构建门禁：精确源码/版本/签名/模式、资源与许可、ZIP及已知测试载荷；以固定引擎可执行段区别profile，保留符号剥离兼容。预览/发布候选分开，后者还要求干净源码、可信证书及精确SHA的完整CI成功；不发布/安装或跳过检查。
- F2初轮只读0.3双包核验发现Android已剥离引擎符号、Gradle SHA1目录省略前导0，按实际结构修正并补合成检查后，现存729663f双包身份/签名/资源/引擎核验通过（build/checks/stage-f2-historical-apks.json）。这是旧包对新工具的实证，不是新分支构建或新的release/学校验收。构建失败/无新APK两项PowerShell隔离检查及7项核验边界检查通过；初次夹具输出编码问题已显式UTF8处理，不计首次通过。新分支双包实测见下项。
- F2成果0c35317已推送；31项工具/文档/图标检查通过（report-2533354b237b4cf0bb154729919ccda7.json）。随后从干净0c353174e465e8428f976bbd99811efc744439c8顺序构建debug/release并完整核验通过，两包嵌入同一干净SHA、0.3/code12及既有可信证书；未安装/发布。debug为221496120字节、SHA256 361a936ddb731e023a8b345681878da0d0ee08ab8ea3b5eee545acc7114244ff；release为64808486字节、SHA256 144a05d51b75a155967226d4f01641f81b7ae51af5ba4fcc0999d933fbb66c93。
- 本轮预览在build/flutter-previews/0c353174-6e7d78a3c0c2423a97ea44f37dd137be/，同目录有元数据/校验文件；详细日志在build/flutter-preview-logs/0c353174-*-{debug,release}.log及build/checks/stage-f2-preview.log。kind=preview，CI字段null，不冒充发布候选验证；未重跑设备R8/原生媒体/学校链路，不替换旧0.3附件。

- F3在原check.py加入--flow，复用同一个计划/Runner/报告，不新增设备或登录入口。五条实际场景全部通过：schedule-import默认17项；classroom-import默认41项/6跳过＋直取23项；auth-recovery默认52项＋直取23项；playback-resume默认39项/1跳过；storage-recovery默认47项。各自静态分析及选定Java/Node通过；不是跨场景去重后的独立总数，不冒充全量或真实认证/解码。
- F3工具35项、文档/图标/合成示例检查通过（report-93ee144824ed4c539ad41b89ded9ba5f.json）；五条日志为build/checks/stage-f3-<flow>.log，报告分别81f1a81cc334499ebd4e31a29554af2f、55663ddacc7e452bab283c426f45cd93、8826cd08e4e54a94b313b96c26a6b41b、acbc0322c9804aa2be8278a3442fad2e、8b6795b9d916464694b9e54770dffb8d。发布/公共接口仍用--all或--changed复核影响，调试场景不替代必要验收。

- F3成果d756fed已推送。收尾将摘要读取改为Python3.10兼容的分块计算，并严格限定历史目录API路径回退，不放宽摘要/资源校验；35项工具、文档/图标/示例检查与0c35317双包只读复核通过（report-9a8137923bd24986b14374528237dabe.json、stage-f-final-apk-recheck.json）。所有Python脚本以3.10语法解析通过，实际运行解释器为3.12，未宣称已用3.10解释器实跑。

- 收尾成果f0c449ceeb17298a4427cc31c158a7b7832b7b41已推送，精确[Actions 43788910849](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/43788910849)的quality成功、dual-preview按工作分支规则跳过。已读取完整任务日志：35项工具、分析无问题、默认Flutter305项通过/9跳过，显式直取23项通过；本轮跨模块/工具改动保守全量，未以F1旧CI替代。已知87b096f的真实x64 profile APK另被新核验器正确拒作release（stage-f-profile-rejection.txt）。
- F阶段代码/文档完成后按约定停止；2026-11-16用户明确表示“f阶段审核通过”，本轮A–F全部完成审核。此次仅同步审核记录，文档180个本地文件目标及差异检查通过，不重跑应用全量或重建APK。main保护JSON未应用，新版远端双包任务本轮未触发；本机0c35317双包证明顺序构建/包核验，不作为设备或发布验证。版本仍0.3/code12，未合入main、改既有标签/附件或安装设备。

## 2026-11-16 工程优化E分项

- 用户继续确认D通过，从8fe2a4f创建codex/maintenance-stage-e；只清理已核对引用的旧实现及重复文档，保留7个Java共享核心与有效协作/安全/组件规则。
- E1删除无主应用入口的ClassroomBrowser，将小屏大字手动访问/离页后迟到探测断言迁到当前课堂恢复页；保留纯探测测试。删除无读取调用的ClassroomLinks及专用测试，当前页停止无用写入/注入/保存错误提示。旧关联不读取或迁移，在显式清除学校会话/目录时连同pending删除；合成测试确认课表/外观保留。
- E1最终`--module classroom --module storage --direct`通过：静态分析、138项Flutter/7项条件跳过、直取23项、4组Node；工具调度15项通过。报告build/checks/report-1e76d7aa6f9149b29a1a3f91816b5e0e.json，日志stage-e1-passed-tests.log。初次分析发现遗漏的旧注入参数已移除；迁移测试最初沿用旧按钮/未滚动到可点击区域失败，修正夹具后单项及组合通过，失败日志/报告保留，不算首次通过。未访问学校或设备。
- E1成果697de30已提交推送。E2将JDK定位迁到scripts/java_tools.py，删除根旧Java页面/提醒接收器、build.py及专用res；根Manifest只留原版本元数据，实际Flutter宿主Manifest/包名/权限未改。保留7个共享核心；recording-api.cjs原样迁至assets，prepare、Node引用及变更选择同步更新。
- E2无参数旧离线检查（5组Java、9组Node、图标/示例）通过；docs/tooling含15项工具回归通过，报告report-80dea98dd19f4ca1aac7e761c3b4cf50.json、report-9dd351e9f0514e11bf613fe0a4ba410e.json；日志stage-e2-host.log、stage-e2-tooling.log。prepare执行通过，7个Java/8个Flutter脚本副本逐字节一致，目录API迁移前后内容一致，根版本仍0.3/code12、pubspec 0.3.0+12。未构建APK，不以复制核对替代R8/设备/学校验证。
- E2成果fdbbe82已推送。E3删除20份旧接续/专项/重复历史文档，新增CLASSROOM、PLAYER及UI_VALIDATION三个职责入口；受控Markdown从51份减至34份，正文约4260行收敛至1800行以内。STATUS按链路归并，保留真实成功/失败、构建归属、14个关键APK摘要及验收缺口；旧过程可查Git历史，不另复制失效档案。
- E3修正单来源关联、目录“未接入”、已中断B组“时间未到”、双包“仅计划”及旧原型“仍构建”等过期描述；保留原始需求/设计提示词、有效协作/组件/发布规则及许可，提取用户地点编码来源。发布说明只修复一处文档链接，不改历史结果、标签或附件。
- E3 docs/tooling（15项）及图标/合成示例检查通过，最终155个本地文档目标通过，报告build/checks/report-0a6c4fbb0efe4d2c848b2c06dda96773.json；14个APK摘要均与旧STATUS/验收原文一致，原始需求文件逐字未改，本地唯一Markdown标题锚点已核对。文档删除去向与统计仅存忽略的build/checks/stage-e3-doc-map.json、stage-e3-doc-audit.json；未校验远程链接。最终文档差异检查通过，不为纯文档重跑应用全量。
- E3成果d025f08已普通推送到origin/codex/maintenance-stage-e。E阶段完成并停止供用户审核，F未开始；版本保持0.3/code12，不合入main、不改标签/发布附件，设备/学校验证缺口保留。

## 2026-11-16 工程优化D分项

- 用户继续指令确认C通过，从3e7ab69创建codex/maintenance-stage-d。保持0.3/code12、存储格式/键、官方认证与按用途域名校验；不新增业务模块。
- D1：按职责集中StoragePolicy、ClassroomLimits、PlaybackPolicy、网络入口/探测/导入/语录策略及资源/通道/编译开关；模型与会话共用续播有效位置判断。现有数值、文件名、原始资源与通道字符串保持兼容；Java/JS独立安全校验不合并，跨语言协议仍各自校验。
- D1静态分析无问题；15个相关文件106项回归、直取专项23项通过。日志build/checks/stage-d1-analyze.log、stage-d1-tests.log及stage-d1-direct.log。D1成果938f108已提交推送。

- D2：applicationFile统一应用私有文件定位；writeAtomicText统一pending/flush/rename/finally清理，提交前同步canCommit检查阻止旧账号写回。五类存储保留各自队列、schema、备份/损坏恢复和revision，未引入全局写队列或路径迁移。
- D2 storage模块静态分析及47项回归通过（含新增5项原子文件成功、失败、取消与清理检查），工具调度15项回归通过；报告build/checks/report-9e11e98c97ce44bb90055b95adb6fc79.json，日志stage-d2-tests.log。D2成果6de667e已独立提交推送。

- D3：ClassroomConnectionCoordinator拥有连接代次、路由选择与读轮询；ClassroomImportCoordinator复用完整来源集合与API读取，统一revision约束的整组提交；ClassroomPageScripts统一脚本资产、命令及容量/超时校验；ClassroomPlaybackPreparation负责begin/play/prepare、固定错误文案及移交前原生会话释放。课堂页保留WebView、导航/认证展示、来源恢复、队列切换和播放器路由，不宣称整个页面状态机已迁出。
- D3新增12项合成边界测试，覆盖迟到路由、官方认证可达、取消轮询、部分来源/保存失败保留旧目录、账号revision、直取取消及播放会话移交/释放。已登记到独立classroom/player模块；工具测试不再硬编码player测试文件数。
- `python scripts/check.py --module classroom --module player --direct`通过：静态分析无问题；27个Flutter测试文件161项通过、8项条件跳过，显式直取23项通过；1组Java及5组Node通过。报告build/checks/report-d51b5eca27284eb3b135871a224e1916.json，日志stage-d3-tests.log；测试调度自身15项另行通过。最初分析误从仓库根目录启动，已结束该次进程并在mobile重跑通过；该次未完成的分析不作为通过证据。
- 最终补齐提交回调返回页面时的mounted检查后，静态分析及名称合并/协调器14项回归通过（stage-d3-final-analyze.log、stage-d3-final-import.log）。文档214个本地文件目标及差异检查通过；页内锚点/远程链接未校验。
- D3成果f756644已普通推送到origin/codex/maintenance-stage-d。D阶段完成并停止供用户审核，不进入E。未改版本、认证策略、原生/JS安全校验、CI或发布附件；未构建/安装APK或访问真实学校会话。

## 2026-11-15 工程优化C分项

- 用户继续指令确认B通过；从b65bd51创建codex/maintenance-stage-c。本阶段统一视觉参数、组件复用与交互规范，版本与学校业务边界不变。
- C1共享策略：新增design/app_tokens.dart及AppVisualPolicy，焦点/列表/密集/抽屉材质统一降级判断；主/课程/设置顶栏共用滚动雾化；导航、详情/播放路由、周日/周次、标题时长集中。保留底栏关闭玻璃高光后仍可普通模糊的现有独立行为。
- C1静态分析通过；11个相关UI/手势测试文件81项通过、2项条件跳过，含新增浅深色偏好/无障碍材质切换矩阵。日志build/checks/stage-c1-analyze.log及stage-c1-tests.log。分项eca3e55已提交推送。

- C2固定配色集中到AppPalette（含默认/可选强调色、课程和环境光），页面使用主题字阶、间距与圆角令牌；AppActionButton复用4个维护/恢复动作并补齐48dp最小高度，AppSegmentIndicator复用周日和课堂切换几何/时长。busy下保留打开学校页的显式恢复动作；业务取数/权限策略未改动。
- C2跨模块ui/schedule/player/classroom检查中，Java4组/Node5组及分析通过，45个Flutter文件中272项通过/9条件跳过，新增忙碌态测试因pumpAndSettle等待持续进度动画超时。只将夹具改为有界pump，组件/外观19项通过/1条件跳过；该轮未执行的直取专项另跑23项通过。失败报告report-25103503f6e749d4874cba3074f94146.json保留，不将原报告写成整体通过。
- C2最终分析无问题；现有CAPTURE_PREVIEW检查15项通过（含完整合成页面/动效采样和课堂浅深色预览）。已目检今日/课堂浅深色、周表/日视图/冲突大字，以及减少动画/关闭玻璃/高对比度共12张代表图，未见本次迁移导致的溢出、遮挡或材质回退丢失。截图/拼图仅在忽略的dist/flutter-preview下，不提交，不作为设备性能证据。
- 相关日志：build/checks/stage-c2-tests.log、stage-c2-final-analyze.log、stage-c2-target-tests.log、stage-c2-direct-tests.log、stage-c-preview.log。设计规范已改为入口/组件/状态/降级/验收表；AGENTS及架构索引同步引用。文档链接213项通过，页内锚点/远程链接不在该检查范围。
- C2成果41c26d3已提交并普通推送；C阶段完成，当前停止供用户审核。最终文档/差异检查通过；本阶段未改Android宿主、依赖锁、版本、CI或学校脚本，未构建/安装APK或新增学校会话。

## 2026-11-15 工程优化B检查

- 从已审核A阶段1664bdb建立codex/maintenance-stage-b；只修改检查工具、自身合成回归、测试规范及必要入口文档。应用/原生业务、版本、依赖锁和CI工作流未改动。
- check.py保留无参数旧离线行为，新增8个模块、组合去重、merge-base及工作区变更选择、dry-run、显式直取配置、独立JSON报告和失败即停。Dart按import/export/part传递依赖选择，未知/删除/共享配置保守扩大；新增/删除未登记测试直接报错。
- 无参数检查通过：图标/示例、5组Java、9组Node，未调用Flutter；报告build/checks/report-e5685ab84931460eb8975ca44fea52be.json。
- --all通过：文档链接、工具自身14项（当时数量）、图标/示例、5组Java/9组Node、flutter analyze零问题、48个Flutter文件默认285项通过/9项条件跳过、直取专项23项通过。普通预览文件已排除，故比旧默认集合少1项预览跳过，不代表减少业务覆盖。报告build/checks/report-c489d45bc9df4443a8b4fea71e29a49c.json，详细输出stage-b-all.log；均在忽略的build/checks内。
- 全量后补充空变更/工具无需SDK、未知Java回退、分叉base及暂存文件边界，最终15项工具回归通过；docs/tooling组合命令通过。全部8个模块dry-run通过，实际工作区--changed --base HEAD选择48文件及直取专项，dry-run未写报告。
- 最终独立player模块通过：1组Java媒体传输、1组Node播放准备、分析及8个Flutter文件64项通过/1项条件跳过；没有XLS依赖编译或目录测试。报告build/checks/report-f7e66d0324354c70bfc83339e10ed6d5.json。
- 初次沙箱--all在Flutter分析前因VM resolved_executable_name参数启动失败，报告保留failed（report-50b29dd5c74547d7a155988e2b8de9dd.json）；正常本机环境重跑后通过。不把该启动失败当业务测试失败或首次通过。
- Git差异/文档链接检查在同步前执行；本阶段不构建/安装APK，不运行L3设备专项、预览或学校会话。CI分流留到F阶段，远端本次CI结果不作为上述本地通过的依据。
- 成果提交a215cb7已普通推送，状态记录另随本分支同步；B阶段已由后续继续指令确认通过，转入C。

## 2026-11-15 工程优化A检查

- 文档成果提交222ae74已普通推送，工作分支上游跟踪已建立；该阶段已由随后用户继续指令确认通过。此条是后续状态记录，不改变成果提交、main或版本标签。
- 基于main@580eac9创建codex/maintenance-stage-a；只修改Markdown，应用代码、构建配置、Manifest与pubspec未修改，版本仍0.3/code12。
- 核对仓库Markdown中的201个本地相对文件链接目标，零缺失；检查范围不含远程URL和页内锚点。旧进度页14处失效目标随当前入口重整消除。
- 架构表列出的19个代表测试文件路径全部存在；通过源码/脚本静态核对7个共享Java维护源、prepare列表及原生媒体脚本6项预期用例。
- git diff --check通过；旧浏览页引用与关联存储读写调用核对已形成候选清单，未据此删除代码。
- 本次为文档整理，未运行应用全量回归、原生仪器测试、APK构建、模拟器或学校会话验证。上述历史发布/学校验证缺口不变。

## 历史证据：按链路归并

2026-11-16删除重复接续/旧计划和被后续覆盖的过程性待办；原文仍可从fdbbe82及之前Git历史追溯，不另复制失效档案。下列真实结果只属于所记日期、构建及样本，不能上推为当前维护分支已完成设备/学校验证。发布包摘要/签名/CI以各版发布说明为准。

### 课表与课堂

| 日期/对象 | 实际证据 | 限制 |
|---|---|---|
| 2026-11-09旧Java DOM | 当前周18、全部周次25个非空单元格；25格拆成52段候选，周次/节次与各自原文一致；52段有21项重复、31种原文/星期组合 | 单元格、排课段、课程门数不同；地点标点修正只复验含差异的前27段，不补称全52重测 |
| 2026-11-09官方XLS | 17408字节BIFF/OLE文件；修正附加区域边界后25源项/52段，首段核对通过；自动时间预检/去重后保存31条，重复导入及冷启动仍31条，10条多段/14条晚间，缺时间0 | XLS全部字段未独立逐项核对，旧DOM核对不替代；“无课表课程”只提示，地点/线上与作息的用户来源见COURSE_TIME_RULES |
| 2026-11-10桌面录播 | 本人官方认证后进入现行岐黄智；教师/学生/PPT约2秒实际解码，三份HLS清单200，样本未见加密标签 | 仅桌面短样本；不是Android、直播、长期同步/听音或所有视频无加密的证明 |
| 2026-11-11原生初期 | Android WebVPN样本PPT/教师播放超过1分钟，学生切换及暂停可用；qxkt3修正后首次/缓存/刷新分别推进超过30/19/21秒 | 水印关闭，其他节点、听音及完整课时不外推；源画面无信号不等于解码故障 |
| 2026-11-11导入恢复 | 最终普通debug包R1保留数据、关闭临时诊断并重启后，仅设置入口自动导入24/31课表项、9来源，7项待确认 | 诊断中手动切换的一轮不算无干预证据；另一设备门户复测未完成 |
| 2026-11-11同名多教师 | R2整组导入26/31课表项、11来源、5待确认；同名2来源中8条/0条均显示，有内容来源双画面推进28秒，返回目录 | 空来源不算播放通过；同ID跨来源播放分支为合成证据，非完整学期审计 |
| 2026-11-12直连认证修复 | b30f3da对应R3包保持直连认证；本人关闭系统VPN、保持校园Wi-Fi后真实统一导入13组/31项，10完成/11来源/3未匹配/0失败 | 当轮未独立取得最终文档类别；系统VPN与学校WebVPN不同，不用离线目录充当联网成功 |
| 2026-11-12桌面目录API | cf66690研究及后续相同适配模块取得12课程/13页/85条，逐来源唯一数=total；单门9条业务字段与页面逐项相同，学期列表28条 | 只对照一门；约3.2秒为该次桌面观察，非手机性能承诺；未请求媒体/观看记录 |
| 2026-11-12 Android首轮API | R4已安装摘要一致，本人反馈统一导入成功 | 系统日志没有直取/回退类别，当轮不能认定命中直取或WebVPN通过 |
| 2026-11-13目录直取确认 | R5本人确认校园网，复制白名单诊断：10组保存/3未匹配、11来源/12页/78条，含空来源与10＋6跨页，无回退/错误/丢失 | 只记录聚合，原始JSON不入Git；不是完整学期准确性、认证失效或媒体验收 |
| 2026-11-13官方文档类别 | R6自动selectedDirect；10课程响应/12目录响应均officialContextDirect，仍10组保存/3未匹配、78条 | 不据文档类别推断Wi-Fi或所有跳转。手动WebVPN上游HTTP/80拒绝未解决，真实认证异常未复现 |
| 2026-11-13任务隔离 | eacc754干净源码R7实际安装一致，单课刷新1来源/1页/9条directReady→importSaved，课程12条、响应均direct | 正常取数确认；认证先完成/旧请求迟到等竞态只经合成复现修复，真实异常恢复未测 |
| 2026-11-13节点/就绪/名称修复 | d9db911的R8包，两门qxkt1直连双画面分别00:00→00:27/00:43；fc6d911最终R9包目标括号宽度课程1来源/1页/7条导入、冷启动可读，另一个回放续播推进 | R8两门不虚增为R9逐门重测；页面未发load-stop的确定缺口有修复前失败/修复后6项时序证据，非所有随机超时唯一根因；qxkt1 VPN未观察 |

### 播放、音频与交互

| 日期/构建 | 实际证据 | 限制 |
|---|---|---|
| 2026-11-12 / 92ea6f4、R10 | WebVPN真实双流；暂停时±10秒变化10000ms且仍暂停，全屏显隐/返回先退全屏可用 | 水印关闭；该旧基线关闭短PPT会改变总时长、续播未通过，不因后来修复补写通过 |
| 2026-11-12 / 中间R11 | 时长修复中间包关闭短PPT后共同总长5986494ms保持；退出重开出现14:53续播，恢复约894243ms并推进 | 最终653b526e包的共同末尾停止/重播归4项原生合成检查，不将中间包写为最终包完整真实验收 |
| 2026-11-12原生资源/焦点 | 独立mediatest从3→4→5→6项检查，最终双流实际解码、共同时间轴、单音轨释放恢复、临时焦点暂停/归还和资源释放均通过；测试后重建正常包 | 约60秒本地合成HLS不是学校完整课时，不等于真实来电/耳机/蓝牙/人工听音 |
| 2026-11-12旧模拟器音频 | 本人本机/远程均报告底噪/卡顿/重复；绕过学校和Media3的PCM也异常，同参数Windows WAV清楚；DirectSound仅部分改善，延迟/麦克风设置未解决且已恢复 | 未确定具体根因，启动崩溃/未播放不计有效样本；旧设备不标记已修复 |
| 2026-11-12全新隔离模拟器 | 不复制旧快照/会话，30秒PCM本人确认稳定；正式播放组AAC首次太小未判通过，调音量后再次听音稳定，六项原生回归通过 | 仅新模拟器合成输出，不是另一物理手机或学校长时音频验收 |
| 2026-11-13 / R6 | 本人对短时及约5分钟播放任务反馈正常；重开同条明确出现继续/从头，恢复位置合理；白名单新增3对准备成功约1.388/1.064/1.033秒 | 实际连续时长未独立计量，准备事件不表示持续播放；没有跳转前后值，不补称精确±10秒/完整课时/水印通过 |
| 2026-11-13 / 4e2ba42、R12 | 实际安装摘要一致，本人对竖屏滑动预览/松手、横屏透明显隐、右侧半屏抽屉切换与返回反馈正常 | 横屏滑动未单独口述；精度/持续时长、所有画面/设备/网络仍未验 |
| 2026-11-13 / b538f9b、R13 | 滑块中央时间预览：分析、默认197/8跳过及相关27项、浅深色窄横屏大字预览通过，干净debug包核验 | 该交互当轮无手机安装/体验证据；不能借R12反馈补为新交互实机通过 |

完整课时、全部水印/画面组合、倍速/中断、更多网络设备仍按[验收表](research/PLAYER_ACCEPTANCE.md)留待人工验证（2026-11-16 当时缺口；其中完整课时与真机人工听音已于 2026-11-23 获用户确认通过，见上文及验收表）；长期会话的旧B组已因11月12日重新认证中断，不能累计到7天，见[会话记录](research/SESSION_LONGEVITY_TEST.md)。学校观看记录未接入。

### UI与发布

- 2026-11-13：caf4b6a干净源码R14本人安装一致，底栏/设置/外观/播放器图标反馈正常；43个SVG及许可/摘要核验、178项默认/8跳过、14项可选检查通过，不外推全部页面/字号。
- 2026-11-13–14：柔光五阶段及审核修订已获用户通过。模拟器profile独有样本与性能边界保存在[UI验证](research/UI_VALIDATION.md)，物理手机功耗/FrameTiming、完整TalkBack/预测返回/反向键盘仍未完成。
- 2026-11-14：e64f85d的B1标题/语录普通debug构建并保留数据安装，模拟器抽查正常、用户明确验收；最终0.3 release另抽查新版课堂页。移除旧字体，不能用早期字体检查描述最终资源。
- 发布0.1/0.2/0.25/0.27/0.3的精确SHA、CI和签名/附件证据归各[发布说明](releases/0.3.md)及[复盘](releases/0.1-retrospective.md)，不重写标签/附件。0.26本地标签保留；旧记录中的发布准备不能替代远端附件核验。

### 上表本机测试包身份

这些均为当时正常包名测试包，未替换对应版本GitHub附件；R4–R6等开发中构建不补造干净源码SHA。摘要是APK身份，不是课程或设备标识。

| 编号 | 版本/来源 | APK SHA-256 |
|---|---|---|
| R1 | 0.25导入恢复最终包 | 3ef06b8708382295bb639f0018b7c8f899bfca367efab9400113f165296c5e78 |
| R2 | 0.25同名合并 | 077e9905f5f242cbc973db023b22354f3a926fc9ee80dad1de78dfe84c5a9698 |
| R3 | 0.25路由修复，含修改 | 0c778b844dd87077946da1574054eddbee133076d67d11ae98fd9c353fb62378 |
| R4 | 0.26首轮API，含修改 | efbd2dc6c72b96d04ebd053211ff42b2f821901cd84f7384718efb35c281a525 |
| R5 | 0.26诊断，含修改 | fd917128efe3c3f74131ddcef489033cddc10170fd0713d98a8d18359e1df3e9 |
| R6 | 0.26路径类别，含修改 | 9185851d09ae46be190ab59cb0ebb095556d4df131284ab4bdd1ad7676f9bb04 |
| R7 | 0.26 / eacc7548e871ab32420d700a1f8ba4f78e09d729 | 28c331ba4aff679db998ca4e4a3d0cd83fd7d571725454f928c86c7bfbf8b280 |
| R8 | 0.27 / d9db911 | bfdcd4ec035b4bd9687fa42e6ce8ab896342a5571608519e7d48a4dc2be89f20 |
| R9 | 0.27 / fc6d911dcaf8300dbd4805c2488e83fb83fdc8d4 | 17332306d24793ebff5834b65514f39e95a3a0bdef462d70a76a72e8ad2a41b3 |
| R10 | 0.25 / 92ea6f49b86e4a6a8177999ce4bb8df333eb0d92 | 1277176b6358af5e38008053d1ce4f9ea55aa2f1817ae8641309239ac8f0a659 |
| R11 | 0.25时长中间包，含修改 | ee2f6723a7f2c2045c624a36fae6988c171ada9d6692e29d7e3ebbeccb97b580 |
| R12 | 0.26 / 4e2ba42 | 8560dbefc6f16dc4e5024e96a5d5cfeb17d45dea6a23f51ef21859e5526b4213 |
| R13 | 0.27 / b538f9b9071aeb5ea37c8801e2da2d8382a4a939 | 3458a28503fddf94c67cc2789f727eca7c22b791ddc55ed3a57297327f439d74 |
| R14 | 0.26 / caf4b6afd5659f67f33c6af34c75b8dfe082ad61 | d20c1dc5bd4540d3cf8c05e9b8841f96473b4783c936313c4b57e72c851092db |
