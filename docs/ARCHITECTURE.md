# 架构与公共能力索引

更新于 2026-12-31。本页索引当前分支的业务链路、公共能力与测试入口。决定代码归属、依赖方向和失败处理时，先读[项目架构设计规范](ARCHITECTURE_STANDARDS.md)。需求见[生效需求](PROJECT_BRIEF.md)，交互见[界面规范](../DESIGN.md)，当前进度和验收分别见[开发进度](DEVELOPMENT_PLAN.md)与[验证记录](STATUS.md)。

专项协议与排查入口：校园登录见[CAMPUS_LOGIN](CAMPUS_LOGIN.md)，课堂连接/目录与直播见[CLASSROOM](CLASSROOM.md)，播放器与媒体边界见[PLAYER](PLAYER.md)，图书馆读写契约见[LIBRARY](LIBRARY.md)，应用内更新见[APP_UPDATE](APP_UPDATE.md)；不要从已删除的旧专项计划重新实现功能。

## 分层与入口

```text
mobile/lib/main.dart → AppShell（今日 / 课表 / [一个固定的常用入口] / 更多）
  config/         业务参数、存储路径、公开资源与桥接标识
  design/         固定色板、基础/语义/组件视觉令牌
  ui/             按域分 8 个子目录：common/、shell/、schedule/、classroom/、library/、teaching/、auth/、settings/
  application/    Riverpod状态、课堂连接/导入/播放准备协调、本机续播生命周期
  domain/         课程、日历、匹配、分页模型与校验
  data/           本机文件、目录归档、展示时间线、合成示例
  platform/       官方页面访问、受限桥接、播放通道、短时会话、诊断
  mobile/android/ Android宿主、HSSF导入桥、Media3播放组与受限数据源
  src/.../        7个共享Java核心唯一维护源；旧原型仅在历史分支保留
```

页面调用应用状态、模型和平台接口。纯计算不依赖页面，`domain/` 保持纯 Dart。Dart 库导入环、领域层反向依赖、跨界面目录引用和测试入口互引由[选测与依赖检查](TESTING.md#按变更选择)统一核对。外观数据模型与文件仓库已归入 `data/appearance_repository.dart`，课堂/图书馆/主壳视图已按域拆解，部分大型页面协调器仍保留较大体量（见文末「结构边界与遗留大文件」）。

接入校园业务先查[登录权限矩阵、状态转换与源码入口](CAMPUS_LOGIN.md)。变更认证方式前核对[调研与决策](research/CAMPUS_LOGIN_RESEARCH.md)。

## 业务链路与数据所有权

| 链路 | 入口与处理 | 提交/失败边界 |
|---|---|---|
| 课表导入 | [ImportPage](../mobile/lib/ui/schedule/import_page.dart) 持有 WebView、登录回跳和选择对话框。[ScheduleImportCoordinator](../mobile/lib/application/schedule_import_coordinator.dart) 管理轮询、取消、等候导出、DOM 备用读取、学期确认和整批提交。按 [school_urls.dart](../mobile/lib/platform/school_urls.dart) 核对来源后，由 `SchoolAdapter` 调用 Android `SchoolChannel` 和 Java XLS/作息核心；官方页面自动点击与桌面视口适配分别由 `assets/export-nav.js` 与 `assets/school-viewport.js` 承担。录播导航复用认证地址判断。 | 登录回跳保留入口，用户再次点击才运行导入。取消、认证中断、会话清除或超时使当前操作失效。DOM 由 `assets/coverage-check.js` 校验已加载的筛选文档，并在同一脚本调用 `assets/extract.js`。仅整批有效才交给 `ScheduleController` 保存，成功后发布同学期更新。 |
| 教务结果绑定 | 独立页与固定页各持有一个 [TeachingQueryController](../mobile/lib/application/teaching_query_controller.dart)。每次连接或查询生成独立标识，随请求交给 [TeachingQuerySession](../mobile/lib/platform/teaching_query_session.dart)（WebVPN 门户资源发现使用 `assets/teaching-portal.js`）。平台层保留 WebView、导航、文档代次和超时处理。页面管理会话生命周期、弹层、滚动与展示。 | 控制器校验请求标识、学校会话代次、线路与学期，把记录和考试各来源状态保存为同一份只读 `TeachingQueryResult`。成绩的空字符串表示全部学期，`null` 不绑定结果。切学期、切线、取消、打开登录或官方页、离开固定页和退出均撤下结果。超时清空学期后仅报告连接失败。回归见三组 `teaching_*_session`、`teaching_*_page` 及 `integration_test/pinned_dock_teaching_test.dart`。 |
| 考试安排查询 | 更多（或固定到底栏第 3 席）→ `TeachingExamPage` → `TeachingExamSession`。共享教务会话和网关导航。`assets/teaching-exam.js` 读取学期选项，点击查询时分别提交提前考试与期末考试官方表单，校验各自同源结果框、筛选和表头。 | `TeachingExam.category` 标注来源，保留时间原文，能解析的时间按起始时刻排序。`TeachingExamSession.sourceStatuses` 单独提供各来源状态，供部分成功时保留记录并提示失败来源。切线、取消、离页或退出会话丢弃在途结果。合成检查见 `teaching-exam-test.cjs`、`teaching_exam_session_test.dart` 和 `teaching_exam_page_test.dart`。 |
| 课程成绩查询 | 更多（或固定到底栏第 3 席）→ `TeachingGradePage` → `TeachingGradeSession`。与考试、体测共用 `TeachingQuerySession<T>` 的导航、回跳与在途结果控制，以及学期选择和受限官方页组件。`assets/teaching-grade.js` 在准备时打开成绩筛选文档，本人提交单学期或全部学期后才读取新结果 iframe。 | 依据表头取字段，保留零分、空值、校方成绩标志及同名重修记录。无法确认分页完整性或筛选不符时提示无法读取，并提供官方页入口。考试、课程成绩和体测共用 `TeachingQueryView.sliverQueryLoadingBuilder` 与 `ui/common/app_skeleton.dart`，在查询进行中且已选学期（仅课程成绩允许空字符串）时复用原滚动容器，连接时仍显示通用加载视图。独立与嵌入结果通过 `TeachingQueryView.sliverResultsBuilder` 将成绩卡片按视口构建到原滚动容器。结果头尾为独立 Sliver，成绩索引与学校顺序对应。合成检查见 `teaching-grade-test.cjs`、`teaching_grade_session_test.dart` 和 `teaching_grade_page_test.dart`。 |
| 体测成绩查询 | 更多（或固定到底栏第 3 席）→ `TeachingFitnessPage` → `TeachingQueryView` → `TeachingFitnessSession`（模型在 `domain/teaching_fitness_result.dart`）。共享教务会话、受限官方页和学期选择。`assets/teaching-fitness.js` 在本人点击查询后使用校方表单读取新 `fcenter` 结果。 | 按学期和表头核对体测计划、总成绩、等级和有值单项。仅显示学校提供的单位与状态。换学期、线路或会话后撤下旧结果。合成检查见 `teaching-fitness-test.cjs`、`teaching_fitness_session_test.dart` 和 `teaching_fitness_page_test.dart`。 |
| 校园账号登录 | 「更多」/课表导入/教务查询/录播/图书馆 → `openCampusLogin` → `CampusLoginPage` → `CampusLoginContent`（隔离覆盖层下保持官方 WebView 存活）+ `CampusPasswordForm` / `CampusSmsForm` / `CampusQrForm` / `CampusMobileForm`（`ui/auth/campus_login_forms.dart`）；`platform/campus_login_navigation.dart` 管理各入口的 HTTPS 主文档域名、CAS 标签、`upgradeSameHostHttps`（教务 `:80` 跳回有界升级 HTTPS/:443）与同步/异步就绪判定；`platform/campus_native_login.dart`（`CampusNativeLogin`）管理同源顶层 CAS 表单探测/提交（账号密码、#PM1 短信二次验证、企业微信 `#qrcode` 图像提取与刷新、手机登录 `#loginMobile` 图形验证码刷新/短信发送/登录及 `#accountForm` 多账号检测）、服务票据（`ST-`）校验、分类错误/脱敏手机号解析、串行代次队列、`cn.bucm.campus/credentials` 通道 → Android `CampusCredentialStore` / `CredentialChannel`（`credentialGeneration` 防竞态）以及 `cn.bucm.campus/login_actions` 通道 → Android `CampusLoginActions` / `LoginActionsChannel`（PNG 边界校验 + `MediaStore` / legacy 相册保存与 `<queries>` 白名单拉起企业微信/微信） | 已有有效会话可跳过凭据保存；仅主动勾选「保存账号密码」、完成学校全部验证（含短信二次验证）且确认 `ST-` 回跳和目标就绪后才按未变更代次本机加密保存；手机号登录不保存账密；二维码仅响应明确点击保存至相册并在刷新/切页/取消/成功时清除；短信与图形验证码离开即清；前台重登通过 `submitSavedRecovery` 在获准的前台直连录播、图书馆或已单独授权的三项教务查询密码表单发出一次请求；未知页面/多账号选择/异常退回官方 WebView；发起方只接收目标可用或取消，自己保留业务上下文 |
| 录播导入 | `ClassroomCoursePage` → [ClassroomImportCoordinator](../mobile/lib/application/classroom_import_coordinator.dart) 的 `readOnce` 串行处理目录与分页通知。`startGroup` 和 `acceptPage` 决定选择来源、读取下一页、重开目录或整组保存，页面执行 WebView 导航。 | `ClassroomImportCollection` 按学期、完整名称和来源 ID 核对当前页，只复用本轮完整来源。`ClassroomArchive` 校验完整分页，协调器核对学校会话和仓库 revision 后交给 `ClassroomLibrary` 原子保存。 |
| 播放 | 时间线保留来源课程ID、录播ID及原分页 → `ClassroomPlaybackPreparation` → 原生`ClassroomPlayback` / `ClassroomPlayerGroup`。`ClassroomCoursePage` 复用 `openCampusLogin` 处理直连和 WebVPN 门户认证，门户就绪后 `assets/classroom-entry.js` 跟随校方当前教学资源入口。隧道内教学平台自己的 CAS 表单在原官方 WebView 继续，由本人认证；手选与自动直连均从课堂 `/cc/` 进入。加载停滞、循环或平台轮询耗尽且确认没有可用入口时，只允许一次专用入口恢复。仍由 `ClassroomConnectionCoordinator` 合并轮询，目录直取期间只复核认证状态，不重复开始导入。 | 一次点播最多打开一次独立认证页。前台查看单门课程目录或播放遇到官方直连 CAS 登录时可尝试一次保存凭据，批量导入与 WebVPN 走原有人工认证。认证完成后重新读取原来源与分页，播放脚本校验学期、来源、页码、公开状态与唯一录播 ID，原生准备仍执行当次访问检查。取消或切换账号即丢弃请求，准备器负责移交前的原生会话释放。 |
| 退出会话 | `PrivacyDataPage` 独立确认退出、仅清凭据或仅清课表。退出调用 [schoolSessionControllerProvider](../mobile/lib/application/school_session_controller.dart) 的 `clearSession()`。先使旧会话失效，清空内存诊断与录播 WebView 缓存，再等待录播目录、观看进度和 `CampusNativeLogin.clearWithSession` 的原生清理，保留离线课表。监听者同步重入及清理中的重复调用共享同一 Future。仅清凭据走 `CampusNativeLogin.clear()`，仅清课表走 `scheduleProvider.notifier.clear()`。 | 缓存、存储、凭据代次与 Android `credentialGeneration` 拒绝旧回调。清理先入队再通知凭据监听者。任一环节未完成时抛出 `SessionClearFailure`，仅携带两项本地清理结果和 `NativeSessionClear`。原生通道整体成功或报告凭据、网页错误，缺失的分项回执保持未知。重试须重新确认，不回滚已删除的数据。 |
| 图书馆座位预约 | 「更多」打开 `ui/library/library_seat_query_page.dart` 的独立页，固定图书馆后也可从底栏进入嵌入页（实际切入后按需加载，合成示例模式下隔离）。两入口共用 `ui/library/library_query_skeleton.dart` 的楼层、座位及预约占位，读取状态由原查询控制器提供。纯领域计算位于 `domain/library_seats.dart`、`domain/library_floor_layout.dart` 及 `domain/library_seat_projection.dart`；受限读写经 `platform/library_seat_reader.dart` 与 `assets/library-seat-read.js` / `assets/library-seat-write.js` 执行，官方网页导航白名单在 `platform/library_seat_navigation.dart`（协议与排障见[图书馆指南](LIBRARY.md)）；三级空间视图经 `ui/library/library_floor_overview.dart` 桶导出 `library_spatial_geometry.dart`、`library_spatial_transitions.dart`、`library_floor_list_view.dart`、`library_floor_schematic_view.dart`；选座双视图/色板在 `ui/library/library_seat_map.dart` 与 `ui/library/library_seat_palette.dart`，控制卡与状态/选中胶囊在 `ui/library/library_seat_controls.dart` 与 `ui/library/library_seat_status_cards.dart`，抽屉经 `ui/library/library_seat_sheets.dart` 导出 `library_sheet_primitives.dart`、`library_area_sheet.dart`、`library_time_slot_sheet.dart`、`library_reservation_sheets.dart`，“我的预约”在 `ui/library/library_seat_bookings.dart`；`LibrarySeatQueries` 协调查询、预约确认和取消 | L1/L2 仅通过 `/ic-web/seatMenu` 拉取楼层与区域目录，进入 L3 具体区域后才按需拉取座位清单。需要认证时「登录校园账号」先调用 `LibrarySeatReader.tryReuseCampusSession`（无界面受限 WebView 检查是否可复用有效 CAS 会话并在 `/ic-web/seatMenu` 就绪后无弹窗返回，见 `CampusLoginTarget.library`），前台目录或座位读取遇认证挑战时先自动走同一复用流程，无需保存密码。仅当复用结果明确需要认证时才检查补登资格，有资格时自动转入 `CampusLoginPage`，否则等待本人点击。超时、网络错误、禁止访问或未知结果由 `LibrarySessionReuseFailureCard` 提供重试、手动登录及官方页入口，取消则丢弃结果。成功后仅作只读刷新；`ui/library/library_seat_page.dart`（`LibrarySeatPage`）继续作为显式「打开学校预约网页」手动回退。退出会话或离页丢弃迟到响应与个人数据 |
| 外观与语录 | `AppearanceController`、`application/quote_service.dart`（`QuoteService`）、`ui/schedule/today_quote_banner.dart` → 主题及今日展示；合成示例课表数据位于 `data/demo_schedule.dart` | 外观独立存储；在线语录默认关闭，失败回退本地；合成示例仅内存展示，不写入本机课表、不访问学校 |
| 底栏固定偏好 | 各可固定功能页的 `DockPinButton` 应用选择。`AppearanceSettings.pinnedDockFeature` 通过 `AppearanceController.change` 与外观偏好写入同一个 `appearance-v1.json` 文件。 | 仅保存图书馆、考试、成绩或体测其中一项的功能键。缺失或无效时回落三席，保留同文件的其他偏好。先原子保存再发布选择，失败时保留原值，用户可以重试。 |
| 固定教务页会话 | `AppShell` 把固定教务目的地嵌入主壳。`TeachingQueryView` 共享独立页和嵌入页的学期、线路、手动查询及官方页回退；嵌入态由来源页壳控制活动状态。 | 恢复偏好、预建、切入和横滑经过时均不创建教务会话。用户主动连接后才准备学期，随后由本人提交查询。离开、替换、移除或学校会话变化时释放查询会话并拒绝迟到结果。独立页仍从「更多」进入。 |

认证由用户在可见官方页面或阶段 2/3 直连原生表单完成；仅在本人主动勾选并完成全部验证后由 Android Keystore 本机加密保存一组账密（手机号与扫码登录不保存账密）；二维码仅在用户明确点击「保存二维码」后通过 `cn.bucm.campus/login_actions` 写入系统相册，并仅允许按固定包名白名单唤起企业微信/微信。`CampusLoginCoordinator` 同时只接纳一个登录流程。只有同类录播或同类图书馆且补登请求相同才能共享成功结果。教务、通用登录与直播不共享成功。原生 `CredentialRecovery` 用占用标识包装原密文，教务授权仍绑定原密文。设置查看已保存状态，业务仅使用可补登状态。成功退场并校验原授权后由 `confirmRecovery` 恢复一次资格，明确未提交的加载失败可由 `releaseUnsubmitted` 释放。`takeForRecovery` 方法通道仅接受获准业务对应的官方 CAS HTTPS 地址，Android 前台代次与清除代次变更时丢弃结果。凭据仅在当次 Flutter 认证调用中短暂使用，在同一次脚本调用内重新核对当前顶层文档、服务与表单提交目标。下载Cookie仅在原生内存中按验证后的目标使用，不返回Dart。学校导出、主文档、认证和媒体分别校验用途/域名/端口/路径，不能合并为宽泛白名单。真实数据不进入测试或Git。

直播业务由 `ClassroomLiveController` 暴露单课时查询、可见认证回调和播放准备。[ClassroomLiveReader](../mobile/lib/platform/classroom_live_reader.dart) 仅在本次课时查询与准备之间持有受限文档，空闲上限由 `ClassroomLimits.liveCenterIdle` 控制。每次准备都重新核验学校权限和场次。取消、退后台或退出会话时终止 WebView 查询，丢弃迟到的准备结果，释放已返回而未移交的原生会话。接手播放器的调用者负责释放会话。详见[直播接入契约](CLASSROOM.md#直播接入契约)。

直播媒体由原生 `ClassroomPlayerGroup` 处理[逐路恢复、画面切换和音频移交](PLAYER.md#多路直播容错)。[ClassroomLiveUpdates](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/ClassroomLiveUpdates.java) 负责[直播状态同步](PLAYER.md#直播状态同步)，在同一播放通道合并事件并维护会话内版本。Flutter 控制器按版本接收变化，录播进度仍独立轮询。权限与安全校验失败作用于整组，界面不自行重建媒体连接。

## 开发前先复用的能力

**应用更新**（[协议及构建参数](APP_UPDATE.md)）。`ui/shell/app_shell.dart` 处理前后台和自动弹出避让，`ui/settings/project_info_page.dart` 提供手动操作，二者共用 `ui/common/app_update_sheet.dart`。`application/app_update_controller.dart` 的 `appUpdateProvider` 管理检查、取消、提醒与跳过。`data/update_repository.dart` 复用本地有界读取与原子写入。`platform/update_client.dart` 按 `config/update_config.dart` 连接 CNB，通过 AppChannel 获取安装身份、核验公钥与打开受限发布页。客户端从 `platform/update_verifier.dart` 的 `verifyUpdateManifest` 进入，按本地环境查固定公钥，通过 `AppChannel.verifyUpdateSignature` 调用 Android 的 `update/UpdateManifestVerifier.java`。纯 Dart 的 `domain/update/update_manifest.dart` 校验签名信封和正文，`update_policy.dart` 提供版本决策与固定地址构造。生成端 `scripts/generate_update_manifest.py` 复用 `verify_apks.py` 双包报告，`SignUpdate.java` 仅供宿主离线签名。无校园网络或身份依赖。

**U3 下载**。同一控制器持有 `application/update_download.dart` 的任务、进度和取消代次。`platform/update_transfer.dart` 负责每跳 HTTPS、Range 约束及原生校验，`data/update_files.dart` 管理私有缓存片段、定长写入与清理。Android 通过 `AppChannel.verifyUpdateApk` 进入 `update/UpdateApkVerifier.java`。应用只提交清单元数据，原生侧自行推导路径。

**U4 系统安装**。同一控制器管理 `InstallPhase` 与显式安装、授权动作。平台层复用下载元数据，`AppChannel` 异步调用 `UpdateApkVerifier` 复验最终文件，`UpdateInstaller` 与 `MainActivity` 处理前台、授权往返、单文件读取和系统安装结果。取消不清理，复验失败清理，安装期间禁止替换或清理。入口与验证见[更新协议](APP_UPDATE.md#u4-系统安装)及 `update_install_test.dart`。

**U5 正式镜像**。[发布操作](APP_UPDATE.md#u5-正式镜像操作顺序)复用原双包报告和生成器。Windows 可选 `scripts/update_key.ps1` 保护与使用本地签名密钥。`scripts/check_update_mirror.py` 只读核验，调用 `scripts/VerifyUpdate.java` 复用 Android 验签实现，再对照生成器和本地原包校验正文与匿名续传结果。发布权限和真实网络均不进入 CI。

下表代码路径相对于`mobile/lib/`，测试相对于`mobile/test/`。新增计算先检索此表及源码；页面不重复实现已登记的规则。

| 能力 | 当前业务入口/职责 | 代表测试 |
|---|---|---|
| 学校网页显隐 | 登录、课表导入、教务和图书馆官方页向 [SchoolWebViewLayer](../mobile/lib/ui/common/school_webview_layer.dart) 传入 `covered` 和网页子树。覆盖时通过 `Offstage` 停绘并隔离输入，原文档仍可加载。是否允许显示、错误处理和退出后丢弃回调由页面负责，组件不判断认证。 | `campus_login_forms`、`campus_login_native`、`schedule_import`、`teaching_exam_page`、`library_seat_queries`，录播独立多标签见 `classroom_recovery_page` |
| 课表导入与学期起点 | [ScheduleImportCoordinator](../mobile/lib/application/schedule_import_coordinator.dart) 通过 `start` 启动官方导出、`extract` 执行本人选择的页面读取、`cancel` 撤销计时和待处理回调。手动导出复用 `ImportPolicy.exportWait`。同文件的 `defaultImportTerm` 优先使用已保存的同学期起点，其次使用[已确认的校历](COURSE_TIME_RULES.md)，其他情况返回空值并由本人设置。 | `schedule_import_test.dart`、`settings_test.dart`、`schedule_recovery_test.dart` |
| 图书馆确认与查单 | [LibrarySeatQueries](../mobile/lib/application/library_seat_queries.dart) 在打开抽屉时用 `confirmationFor` 绑定目标、查询代次和学校会话。预约在余位复核前后检查当前选择，取消只接受原列表中的记录。`recoverableRead` 仅标识普通目录或座位读请求，`pendingVerification` 保留中断写操作的查单日期范围及页码，重试核对也只读。预约按请求所在周第一页查单，取消按原范围原页查单。登录后不会重发写请求。 | `library_seat_queries_test.dart`、`library_seat_reuse_test.dart` |
| 校园登录单次恢复 | [CampusLoginRecovery](../mobile/lib/application/campus_login_recovery.dart) 按登录路由保存不可变状态。`CampusRecoveryCheck` 核对文档、前台、登录方式、用途与表单。`canSubmit` 复核同一读取请求、目标、用途、凭据代次和当前页面条件。中断读取、转手动或提交后不再自动尝试。实际恢复入口为录播、图书馆及已单独授权的三项直连教务查询（`TeachingQueryView` 优先复用会话，仅在本人前台主动直连遇到登录时最多触发一次，登录后仅准备学期）。 | `campus_login_contract_test.dart`、`campus_login_native_test.dart`、`campus_login_forms_test.dart`、`teaching_recovery_test.dart` |
| 教务查询单独授权 | `CampusNativeLogin.teachingConsent` 仅读元数据，`teachingConsentForRecovery` 提供非阻塞有界授权读取，`setTeachingConsent` 核对旧快照。Android 的 [TeachingConsent](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/TeachingConsent.java) 用独立用途标记和完整账密密文作为 AES-GCM 附加认证数据，授权文件与账密同处不备份目录。换密文、换密钥或撤销后无法沿用。恢复需显式传入 `TeachingQueryRecovery`，平台单独核对教务 CAS 入口、三种用途、授权与前台代次，通用 teaching 目标、课表导入、WebVPN 及嵌入预建始终不能单独取密。 | `teaching_consent_settings_test.dart`、`teaching_recovery_test.dart`、`campus_login_native_test.dart`、`tests/test_teaching_consent.py` |
| 北京时间/日历天 | `domain/schedule.dart`：`schoolNow`、`dateOnly`、`calendarAdd`、`calendarDays`、`isoDate`、`schoolTimestamp` | `schedule_test.dart`、`schedule_freshness_test.dart` |
| 今日页 | `TodayTabPage` 使用 `AppShell` 的学期与选择回调，教学周胶囊复用 `showAppAnchoredMenu`。`AppAdaptiveTopBar.inlineArtisticTitle` 仅今日启用，同排容不下时走原有标题布局。`FocusCourseCard` 和 `TodayCourseTimeline` 复用课程详情入口，`CourseRow.timeline` 不改变课表和找课的默认行样式。覆盖 `ui_test`、`artistic_title_test`、`quote_service_test`、`today_focus_test` |
| 课表前台时钟 | `ui/shell/school_clock.dart` 的 `schoolClockProvider` 由今日和日课表读 30 秒刻度，周课表按分钟更新在上课程的描边，合成样本按北京时间日历天生成。无活跃订阅或应用不可见时停表，回前台即时读时钟 | `week_grid_test.dart`、`recording_badge_test.dart`、`navigation_motion_test.dart` |
| 课表日期选择 | `AppShell` 保存周次与星期，只有 `ScheduleTabPage` 订阅日期变动。选学期、导入完成或进入及退出合成示例时重置周次，点击「本周」同时恢复学校时钟的星期。周/日模式仍由主壳协调顶栏与对应滚动控制器 | `schedule_motion_test.dart`、`atmosphere_test.dart` |
| 周次/课程展开 | 同文件：`parseWeeks`、`Course.weekAt/occursOn`、`occurrencesOn`、`nextOccurrences` | `schedule_test.dart` |
| 今日焦点课程 | `domain/schedule.dart` 的 `nextOccurrence` 查询最早尚未结束的课程分段，逐课程复用已解析周次。若多个分段同刻最早，沿用 `nextOccurrences` 的选择顺序。 | `schedule_test.dart`、`today_focus_test.dart` |
| 学期内找课 | `domain/schedule.dart` 的 `searchCourseOccurrences` 按学期及部分课名查找。`ui/schedule/schedule_search_page.dart` 与日视图共用 `scheduleDayCourseRows`，按同日完整课表计算卡片颜色与冲突标记 | `schedule_test.dart`、`schedule_search_test.dart` |
| 导入差异/替换 | 同文件：`scheduleDifference`、`ScheduleData.mergeImport`；`application/schedule_controller.dart`保存后更新状态 | `schedule_difference_test.dart`、`schedule_recovery_test.dart` |
| 完整名称匹配 | `domain/classroom.dart`：`classroomName`、`matchingClassroomCourses`；`classroomStoredName`保留旧持久化键语义 | `classroom_matching_test.dart`、`classroom_name_merge_test.dart` |
| 完整分页/来源组 | `application/classroom_import_collection.dart`收集；`data/classroom_library.dart`的`ClassroomArchive`校验完整性 | `classroom_import_collection_test.dart`、`classroom_library_test.dart` |
| 批量任务进度与队列 | `application/classroom_import_progress.dart` 按学期/名称分组、状态及失败重试集合；`application/classroom_bulk_import_queue.dart` 管理纯 Dart 批量任务游标与失败快照重试 | `classroom_import_progress_test.dart` |
| 目录收集与提交 | `application/classroom_import_coordinator.dart`复用API读取器/来源集合，捕获revision、完整组提交及固定诊断 | `classroom_coordinator_test.dart`、`classroom_direct_import_test.dart`、`classroom_name_merge_test.dart` |
| 课程跳转与详情 | [course_routes.dart](../mobile/lib/ui/shell/course_routes.dart) 通过 `withCourseNavigation` 为主壳和独立搜索路由提供打开动作。今日、课表和搜索按原课程对象、日期及可选转场标识打开课程，等待返回。共用的地点与信息抽屉见 [course_information_sheet.dart](../mobile/lib/ui/common/course_information_sheet.dart) | `course_interaction_test.dart`、`schedule_search_test.dart`、`week_grid_test.dart` |
| 底栏固定入口 | `AppShell` 初始化时读取固定项，随后只监听固定项变化来重排页面。保留当前目的地或在途目标，被移除时回到更多。换项会清除旧手势，`GlassNavigation` 也检查同数量下的入口替换 | `navigation_motion_test.dart`、`pinned_dock_preference_test.dart` |
| 录播角标与壳层视图 | [classroom_stores.dart](../mobile/lib/application/classroom_stores.dart) 统一提供 `classroomLibraryProvider` 和 `classroomProgressStoreProvider`，供课程与播放路由、角标及退出流程复用。`application/recording_badge_provider.dart` 提供 `recordingBadgeKeysProvider`（`RecordingBadgeController` 监听 `scheduleProvider` 与 `ClassroomLibrary.changes`，保留 150ms 防抖、revision 变更即清、迟到结果丢弃、前台恢复刷新与释放清理）；`ui/shell/app_shell.dart` 聚焦导航、目的地重映射、顶栏/控制器、路由入口与跨页背景，一级页与公共子视图拆至 `ui/shell/today_tab_page.dart`（`TodayTabPage`）、`ui/shell/schedule_tab_page.dart`（`ScheduleTabPage`）、`ui/shell/more_tab_page.dart`（`MoreTabPage`）及 `ui/shell/shell_common.dart`（含 `ScheduleLoadErrorView` 恢复备份与重试入口） | `recording_badge_test.dart`、`ui_test.dart`、`navigation_motion_test.dart`、`pinned_dock_preference_test.dart` |
| 今日直播场次查询 | `ClassroomLivePanel` 在 `ClassroomLivePhase.loading` 用 `AppSkeletonScope` 展示占位，与 `ready` 共用场次信息容器。`preparing` 仍使用 `SchoolPageLoadingView` | `classroom_live_panel_test.dart`、`classroom_live_entry_test.dart` |
| 单课录播首次读取 | `ClassroomNativeView` 按目录读取阶段选择 `ClassroomRecordingSkeleton`，与回放时间线共享 `ClassroomRecordingHeading`，动效复用 `AppSkeletonScope` | `classroom_recording_skeleton_test.dart` |
| 录播展示排序 | `data/classroom_timeline.dart`：`classroomTimeline`、`recordingsOnDate`；展示排序不改原始播放身份 | `classroom_timeline_test.dart` |
| 路径探测/连接预算与媒体策略 | `platform/classroom_access.dart`、`platform/classroom_read_progress.dart`、`platform/classroom_policy.dart`（主文档认证导航与直连录播 `qxkt1`–`qxkt4:8880` 媒体子资源判定）；连接展示用 `application/classroom_connection_status.dart` 与 `ui/classroom/classroom_connection_card.dart` | `classroom_access_test.dart`、`classroom_read_progress_test.dart`、`classroom_policy_test.dart` |
| 连接代次/读轮询 | `application/classroom_connection_coordinator.dart`拒绝迟到路由结果、取消或替换读轮询；页面仍检查生命周期/标签并显示认证 | `classroom_coordinator_test.dart`、`classroom_connection_test.dart`、`classroom_recovery_page_test.dart` |
| 页面脚本桥接 | `platform/classroom_page_scripts.dart` 统一资产加载、命令编码、响应容量和脚本、直取、取消的独立时限。不读取凭据、请求头或 WebView 存储。 | `classroom_direct_import_test.dart`、`classroom_name_merge_test.dart`、`classroom_recovery_page_test.dart` |
| 录播页面读取 | `ClassroomConnectionCoordinator.inspectOnce` 合并同一文档的轮询和加载期限检查。重复通知不重置阶段计数或推迟已有定时器。直取期间由 `ClassroomImportCoordinator.readOnce` 保护导入，页面通知仅检查认证跳转。失败停止，重试或新文档可恢复。 | `classroom_coordinator_test.dart`、`classroom_recovery_page_test.dart`、`classroom_direct_import_test.dart` |
| 课程页与课堂视图 | 每个课程路由持有一个 [ClassroomCourseController](../mobile/lib/application/classroom_course_controller.dart)。`ui/classroom/classroom_course_page.dart`（含分片 `classroom_document_reader.dart` 与 `classroom_webview_events.dart`）配合 `classroom_import_page.dart`、`classroom_recording_timeline.dart`、`classroom_live_panel.dart` 承载目录导入、时间线与直播入口。`select` 将点播绑定到原始分页、`ClassroomPlaybackIdentity` 和学校会话，替换请求、取消、离页或退出会话时废弃旧请求并释放准备器。 | `classroom_coordinator_test.dart`、`classroom_name_merge_test.dart`、`classroom_playback_progress_test.dart`、`classroom_live_panel_test.dart`、`classroom_live_entry_test.dart` |
| 原生播放准备与播放页 | `application/classroom_playback_preparation.dart` 协调 begin/play/prepare 与错误文案，先用 `ClassroomPlayerState.sessionOf` 校验会话 ID 再解析完整快照，移交前由准备器按 ID 释放，移交后由 `ui/classroom/classroom_player_page.dart`（配 `classroom_player_route.dart`、`classroom_seek_surface.dart`、`classroom_small_window.dart`）负责。详见[播放器边界](PLAYER.md#录播职责与边界)。 | `classroom_preparation_test.dart`、`classroom_player_test.dart`、`classroom_player_route_test.dart`、`classroom_seek_surface_test.dart`、`classroom_small_window_test.dart` |
| 页面缓存 | `platform/classroom_session_cache.dart`：独占转移WebView句柄，最多2门/5分钟，clear递增revision | `classroom_session_cache_test.dart` |
| WebView 控制器判等 | `platform/webview_identity.dart`：`sameWebViewController`（比对 `.platform` 底层实例，兼容 Android 回调与创建阶段的不同包装器） | `settings_test.dart` |
| 受限 WebView 与会话代次 | `platform/restricted_webview.dart`：`restrictedWebViewSettings`、`cancelWebViewServerTrust`、`denyWebViewPermission`、`setImportWebViewPopups`（共享安全配置与证书/权限拒绝回调；各业务仍独立拥有各自的 URL/域名/端口/路径白名单）；`platform/session_epoch_guard.dart`：`SessionEpochGuard` / `schoolSessionEpoch` 提供独立会话快照、订阅与代次比对。只有整次退出通过 `invalidateSchoolSession()` 推进代次。凭据、页面文档及单次操作仍分别校验 | `campus_login_contract_test.dart`、`library_seat_queries_test.dart`、`teaching_exam_session_test.dart` |
| 图书馆无头 WebView | `platform/library_seat_reader.dart` 复用同一读写 WebView，最后一个在途请求完成后开始计算两分钟空闲时间。进入后台或系统内存压力时安全回收，新请求按需重建。学校会话代次变化会立即使旧请求结果失效。静态资源继续使用现有缓存，座位接口继续请求实时数据 | `library_seat_queries_test.dart` |
| 图书馆时钟与领域投影 | `domain/library_seats.dart`：`formatLibraryClock`、`libraryMinutesOnDate`、`normalizeLibraryHours`、`libraryBookedIntervalsOnDate`、`libraryFreeGapsOnDate`；`domain/library_floor_layout.dart`：楼层分组与 2F/3F–5F 分区解析；`domain/library_seat_projection.dart`：`LibrarySeatListProjection`、`isFocusLibraryBooking`、`partitionLibraryBookings`；`ui/library/library_seat_time.dart`：`TimeOfDay` 适配；`ui/library/library_seat_palette.dart` 与 `ui/library/library_sheet_primitives.dart` 共享色板与抽屉基础件 | `library_seat_queries_test.dart` |
| 外观持久化 | `data/appearance_repository.dart` 聚合导出 `data/appearance_settings.dart`（`AppearanceSettings`、`PinnedDockFeature`、`AppearanceRepository`）与条件导出 `FileAppearanceRepository`（`appearance_repository_io.dart` 原生文件存储 / `appearance_repository_web.dart` Web 预览内存回退；纯 Dart `SerialTaskQueue` 位于 `data/serial_task_queue.dart`，`local_files.dart` 与 `application/appearance_controller.dart` 保留兼容导出） | `appearance_test.dart`、`pinned_dock_preference_test.dart` |
| 本机续播 | `data/classroom_playback_progress.dart`校验身份/位置；`application/classroom_playback_progress_session.dart`协调选择、周期保存与清理 | `classroom_playback_progress_test.dart` |
| 相邻错色/冲突布局 | `ui/schedule/course_colors.dart` 分配色索引。`ui/schedule/week_grid.dart` 按真实时间分片和层叠，按课程快照、周一起点和列数复用分片及色索引。网格传入卡片实际内容尺寸，并用一个绘制边界隔离整周 | `course_colors_test.dart`、`week_stack_test.dart`、`week_grid_test.dart` |
| 设置子页与项目信息 | `ui/settings/settings_scaffold.dart` 的 `SettingsScaffold` 支持居中紧凑顶栏和内容边距。由 `ui/common/app_icon_controls.dart` 的 `AppArrowPreference.insideMargin` 对齐分组行。`ui/settings/project_info_page.dart` 读取平台版本和更新状态，链接失败沿用本页提示 | `settings_test.dart`、`app_update_ui_test.dart` |
| 视觉策略/控件/缩放与艺术字 | `design/app_palette.dart`、`design/app_tokens.dart`；`ui/common/visual_policy.dart`（`AppVisualPolicy` 降级、`isBackdropAnimationActive`、`BackdropSuspensionScope`、`BackdropSuspensionAnimation`、`BackdropTransitionBuilder`、`SteadyRepaintClock` 稳态重绘时钟）、`ui/common/interface_scale.dart`（80%–120% 整体缩放同时保留系统字号）、`ui/common/macintosh_hello_title.dart`（B1 描边艺术大标题）、`ui/common/app_controls.dart`、`ui/common/app_icon_controls.dart`、`ui/schedule/schedule_sync_card.dart` | `quiet_design_test.dart`、`liquid_glass_test.dart`、`artistic_title_test.dart`、`course_interaction_test.dart`、`classroom_ui_polish_test.dart`、`appearance_test.dart`、`settings_test.dart`、`school_loading_view_test.dart` |
| 校园登录导航 | `platform/campus_login_navigation.dart`：`CampusLoginTarget`（含 `library`）、`upgradeSameHostHttps`、`campusCasForm` | `settings_test.dart`、`campus_login_native_test.dart` |
| 原生校园登录表单 | `ui/auth/campus_login_forms.dart`：`CampusPasswordForm`（默认不勾选保存、脱敏控制器、保留账号清密码）、`CampusSmsForm`（6 位验证、`onRequestCode` 可空）、`CampusQrForm`（纯白对比框、显式保存、过期/刷新、白名单客户端唤起与无客户端回退）、`CampusMobileForm`（脱敏控制器、纯白图形码及刷新、主动发送与倒计时）、`CampusLoginContent`（WebView 保活与隔离覆盖） | `campus_login_forms_test.dart`、`campus_login_native_test.dart` |
| Android 通道与平台信息 | [MainActivity](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/MainActivity.java) 注册五条通道，保留生命周期、权限回调与共享串行队列：`AppChannel`（`info`/`openProjectLink`/`updateIdentity`/`validateUpdateKey`/`verifyUpdateSignature`/`verifyUpdateApk`/`installUpdateApk`/`cancelUpdateVerification`/`openInstallSettings`/`openUpdatePage`，Flutter 侧由 `platform/app_platform.dart` 与 `platform/update_*.dart` 调用）、`SchoolChannel`（XLS 导出解析与会话清理，共用 `WebViewPreparation`）、`CredentialChannel`（`save`/`clear`/`hasSaved`/`teachingConsent`/`setTeachingConsent`/`takeForRecovery` 等，配 `CampusCredentialStore`、`CredentialRecovery` 与 `TeachingConsent`）、`LoginActionsChannel`（`saveQrImage`/`availableScanClients`/`launchScanClient`）及 `ClassroomPlayback`（`prepare`/`prepareLive`/`watchLive`/`state`/`play`/`pause`/`liveEdge`/`seek`/`speed`/`layout`/`cancel`/`dispose`）。清除凭据与退出共用失效代次，退出还清空播放并在凭据清除失败时继续清理网页会话 | `integration_test/school_adapter_test.dart`、`integration_test/update_channel_test.dart`、`settings_test.dart` |
| 原生校园登录与凭据 | `platform/campus_native_login.dart`：`CampusNativeLogin`（CAS 顶层表单同调用校验、QR/图形码 PNG Data URL 解码与限幅、分类错误/倒计时/脱敏手机号/多账号探测、`ST-` 回跳校验、代次防竞态串行队列与 `credentials`/`login_actions` 通道）、`CampusCredentials`；Android 宿主 `CampusCredentialStore`、`CampusLoginActions` 与 `CredentialChannel.credentialGeneration` | `campus_login_native_test.dart`、`settings_test.dart` |
| 主题/材质/交互 | `ui/common/app_theme.dart`、`ui/common/app_motion_primitives.dart`（公共流体弹簧 `FluidSpring`/`FluidSpringValue`、被动按压微缩 `AppPressableScale` 与分级轻触觉 `AppHaptics`）、`ui/common/liquid_glass_surface.dart`（公共液态玻璃底座，经 `ui/common/visual_policy.dart` 转场暂停保护，供 `GlassNavigation`、`AppSegmentIndicator` 与 `AcrylicSurface` 复用）、`ui/common/acrylic_surface.dart`（焦点卡局部光学效果）、`ui/common/course_surface.dart`（`CourseSurface`/`QuietCard`/`QuietSheet`，列表及 dense 周板通过 `AppSurface` 取填充和描边，显式课程色优先，见[材质分级](../DESIGN.md#材质动效与降级)）、`ui/common/course_interaction.dart`（`CoursePressable`/`CourseCardLink`）、[AppSectionSwitch](../mobile/lib/ui/common/app_section_switch.dart)（课堂和图书馆共用分段控件）、`ui/common/navigation_motion.dart`、`ui/previews/motion_previews.dart`（Flutter 3.47 原生 `flutter widget-preview` 交互预览底座 `AppMotionPreview`/`appPreviewWrapper`） | `quiet_design_test.dart`、`liquid_glass_test.dart`、`course_interaction_test.dart`、`navigation_motion_test.dart`、`schedule_motion_test.dart`、`classroom_ui_polish_test.dart`、`app_common_components_test.dart`、`today_focus_test.dart`、`library_seat_queries_test.dart`、`integration_test/liquid_glass_{test,controls_test,focus_test,library_test}.dart` |

不得重新按设备时区计算教学周、模糊匹配课程，或仅按录播ID丢弃来源。Java导入校验和Dart缓存校验属于不同信任边界，保持各自防护，以合成契约样本约束一致性。

## 文件、资产与生成边界

`design/backdrop_styles.dart` 定义主题、适用亮度及各页参数。`QuietBackdrop` 和外观选择器共用 `AppearanceSettings.backdropForBrightness`。浅深色独立选择以可选字段保存，旧偏好作为默认值，亮度不匹配时显示柔和弥散。`AppShell` 提供目的页和横滑位置。`QuietBackdrop` 在底栏点击时从当前混合状态过渡至目标页，横滑时跟随实际页面位置，并在打断时接续当前混合状态。动态预设在各一级页及使用 `QuietBackdrop` 的可见全屏子页按同一常速播放。短时切页加速沿用环境时钟积分，退出前台或停用动效时清除。`ThemePhonePreview` 使用同一渲染器输出静帧。着色器加载中或失败时回落渐变与纸纹。验证入口为 `atmosphere_test.dart`、`appearance_test.dart` 与 `navigation_motion_test.dart`。

`ui/common/visual_policy.dart` 的 `SteadyRepaintClock` 供 `QuietBackdrop`、`WavyProgressIndicator` 与 `SchoolPageLoadingView` 的加载环复用。稳态每 33 ms 递增重绘信号，Painter 在新帧中读取原始 vsync 时间戳形成的相位。停用时冻结相位，恢复时排除暂停间隔。背景在切页、横滑和短时加速期间用 vsync ticker，交互结束后从同一相位交还给 Timer。

| 内容 | 维护源/生命周期 |
|---|---|
| 课表 | `schedule-v1.json`，读取schema 1/2、写schema 2；有效备份、损坏副本及清空规则在`FileScheduleRepository` |
| 外观 | `appearance-v1.json`，schema 1；独立于课表和学校会话 |
| 录播目录 | `classroom-library-v1.json`，读取 schema 1/2、写 schema 2。保存时完整校验旧档，匹配的入口复用同一份已校验归档的序列化结果。账号会话退出清除 |
| 本机进度 | `classroom-progress-v1.json`，schema 1；仅身份、位置、时长、更新时间；退出会话清除 |
| 旧单课程关联 | 已停用读写；`ClassroomLibrary.clear`在清除学校会话/目录时删除固定旧文件及pending，不读取或迁移旧关联 |
| 已保存校园账密 | `campus-login-v1.enc` 于 `noBackupFilesDir`，`AndroidKeyStore`（`AES/GCM/NoPadding`）；仅主动勾选并完整验证后保存，`clear()` 与 `clearSession()` 均同步删密钥与密文，密钥失效重建 |
| 短时页面/诊断 | `ClassroomSessionCache`和`TestDiagnostics`只在内存；诊断200条，debug硬门控 |
| 公共网页脚本 | 根`assets/`为维护源，包括recording-api.cjs；prepare复制到Flutter/原生资产 |
| Java共享核心 | `src/cn/bucm/campusprobe/`的`ScheduleParser`、`CourseTimes`、`CourseImportPlan`、`AcademicTerm`、`ExportWorkbook`、`SchoolExport`、`ClassroomMediaTransport`共7个文件 |
| 生成资源 | [构建输入清单](../scripts/flutter_sources.py) 供 `prepare_flutter.py` 和 `check_plan.py` 共用，准备前校验脚本和共享源码，复制至被忽略的 Flutter 资产、Android 资产及共享源码目录。依赖与许可仍从锁定来源生成，不编辑副本 |
| 图标/字形 | 图标源与许可在`design/icons/iconmcp/`；`ui/common/app_icons.g.dart`、`ui/common/macintosh_hello_glyphs.g.dart`由各自生成工具维护 |

旧Java页面、提醒接收器、根构建器和专用res已移除，历史保留在codex/legacy-java-prototype；当前宿主在mobile/android。根Manifest仅为版本元数据；检查工具的JDK定位函数在scripts/java_tools.py，不依赖旧构建器。

## 公共文件操作

[data/local_files.dart](../mobile/lib/data/local_files.dart) 负责应用私有文件定位、同目录暂存、刷盘、替换及暂存清理。`readBoundedJson` 读取前检查字节上限，文件达到 128 KiB 时在后台 Isolate 读取并解码。课表和录播目录通过 `writeAtomicJson` 编码 UTF-8，按同一预算估算工作量并选择 Isolate。录播保存以实际字节数校验上限。课表覆盖保存通过 `readBoundedJsonWithBytes` 读取同一份有界字节与解码结果，校验课表结构后通过 `writeAtomicBytes` 写入备份。

`writeAtomicText`、`writeAtomicBytes` 和 `writeAtomicJson` 返回 `false` 表示提交前 `canCommit` 拒绝替换。仓库负责同一目标的写入互斥，`SerialTaskQueue` 保证录播写入按调用顺序执行，单项失败后队列继续。课表备份和损坏副本、目录完整性、账号 `revision` 和状态通知仍由使用方管理。对应检查为 `atomic_file_test.dart` 及仓库存储测试。

## 业务配置维护入口

以下文件在mobile/lib/config/，只含公开常量/纯策略，无账号、Cookie或媒体地址。

| 入口 | 管理范围/兼容要求 |
|---|---|
| storage_policy.dart | 四类有效JSON文件名/容量、进度条目上限及旧关联清理名；schema及持久化键仍由各模型负责，修改有效文件名须独立迁移设计 |
| classroom_limits.dart | 字段长度、模型/官方API分页边界、来源/记录上限、短时缓存、页面/桥接超时与阶段预算 |
| playback_policy.dart | 毫秒续播阈值/时长容差、保存/轮询/准备间隔；模型与活动会话复用resumablePosition |
| network_policy.dart | 固定官方入口及 WebVPN 已知路径（`SchoolEndpoints`）、登录导航超时（`CampusLoginPolicy`）、无凭据探测（`ProbePolicy`）、课表导入等待（`ImportPolicy`）、教务查询与图书馆策略及脚本资产常量（`Teaching*Policy`、`LibrarySeatPolicy`）、可选语录请求（`QuotePolicy`）；入口不替代用途白名单 |
| runtime_config.dart | AppIdentity（`小杏er`）、AppAssets（课表/课堂脚本与品牌资产）、AppChannels（含 `app`/`school`/`playback`/`credentials`/`loginActions`）、AppFeatures、AppLinks；资源源文件仍由 prepare 复制，原生通道保持相同协议 |
| update_config.dart | CNB 仓库/主机、清单与 APK 字节上限、24 小时检查间隔、下载空闲超时、缓存目录名及 `--dart-define` 注入的 `CAMPUS_UPDATE_*` 公开公钥配置（默认空表拒绝联网） |

配置按职责维护，不能将媒体/认证/课表导出合成宽泛允许列表。Java/JS与Dart处于不同信任边界，协议页大小等仍有独立校验；涉及这些契约变化时需对应多语言合成测试及必要L3验证，不因集中常量跳过防护。业务配置不得导入UI或视觉令牌。

## 结构边界与遗留大文件

- **已完成结构重构（阶段 1–4B，`main@7114dc1`）与当前体量（`main@c34ce36`）**：全仓现共 161 个 Dart 文件（0 循环导入、0 跨层反向依赖），`mobile/lib/ui/` 共 83 个文件按 8 个业务域分目录；`ClassroomCoursePage` 已拆出 `application/classroom_bulk_import_queue.dart`、`classroom_webview_shell.dart`、`classroom_native_view.dart`、`classroom_bulk_import_view.dart` 及两份 `part` 分片（`classroom_document_reader.dart`、`classroom_webview_events.dart`）；图书馆纯计算已下沉 `domain/`，`library_floor_overview.dart` 与 `library_seat_sheets.dart` 已转为桶导出。
- **仍较大的超千行文件（截至 `c34ce36` 实测）**：`ui/teaching/teaching_query_view.dart`（2,861 行，AO-5 已移出结果绑定）、`ui/auth/campus_login_page.dart`（2,678 行，AO-6B 与 V2 已拆出协调与恢复判断）、`ui/classroom/classroom_course_page.dart`（1,826 行，AO-6A 已移出点播与来源分页判断）、`ui/library/library_seat_query_page.dart`（1,775 行）、`ui/library/library_seat_map.dart`（1,543 行）、`ui/common/app_update_sheet.dart`（1,448 行）、`ui/auth/campus_login_forms.dart`（1,436 行）、`ui/common/quiet_backdrop.dart`（1,384 行）、`ui/classroom/classroom_player_page.dart`（1,325 行）、`ui/shell/app_shell.dart`（1,263 行）、`platform/campus_native_login.dart`（1,073 行）、`ui/shell/glass_navigation.dart`（1,068 行）。
- **兼容与安全边界**：各仓库继续拥有队列、业务备份与 revision 策略，存储文件名/schema/旧键不可顺带更名或迁移；安全白名单与跨语言校验边界不合并削弱。
