# 分层测试与排查入口

更新：2026-12-30。统一入口为根目录`scripts/check.py`，纯选择规则在`scripts/check_plan.py`。已有业务计算与职责见[架构](ARCHITECTURE.md)，Android专项操作见[FLUTTER](FLUTTER.md)。本页描述已实现的本地检查调度，CI分流已复用同一计划/Runner，分支职责见[版本规范](VERSIONING.md#分支与ci分工)。

## 巡检建议与验证证据

- [Stitch Loop](STITCH_LOOP.md) 的发现和模型推断只提供排查线索。记录来源、分析基线、复现条件和反例。云端评分、建议消失、Agent 报告完成均不能代替对应模块检查、精确提交的 CI 或用户审核。
- 子任务回传工作目录、基线、实际命令、退出码、样本范围和跳过项。Codex 在集成后的工作树复核差异并运行受影响检查。分别标注主机合成、模拟器、物理真机与本人授权的校方验证，不将真实学校会话放入 CI。
- 性能结论须有可比条件和测量结果，标明构建模式、样本、指标与测量环境。Web 无障碍建议需映射到 Flutter 语义和 Android 实际操作，按[界面规范](../DESIGN.md#完成与复核)验收。外部服务不可用时保留待复核项，既有本地检查照常执行。

## 日常命令

在仓库根目录执行；首次准备公开依赖/资产与Flutter环境见[DEVELOPMENT](DEVELOPMENT.md)。脚本不自动下载依赖或运行pub get，缺少环境/锁定依赖直接失败。

```powershell
# 无参数运行离线检查，包括图标、合成样本和已登记的 Java/Node 检查
python scripts/check.py
# 明确模块；可重复--module组合，重叠测试去重
python scripts/check.py --module schedule
python scripts/check.py --module player --module storage
python scripts/check.py --module classroom --direct-catalog
# 短信二次验证提示分类，使用合成 DOM 运行应用内探测脚本，也随 adapter 和 auth-recovery 执行
node tests/campus-sms-test.cjs
# 具名调试链路：不操作学校或设备
python scripts/check.py --flow auth-recovery --dry-run
python scripts/check.py --flow playback-resume
# 基于与main的共同祖先，包含已提交+已暂存+未暂存+未跟踪改动
python scripts/check.py --changed --base origin/main --dry-run
python scripts/check.py --changed --base origin/main
# --all包含全部宿主检查、静态分析、默认Flutter及开启直取的专项
python scripts/check.py --all
# 文档或检查调度自身的快速验证，不需要Flutter/JDK
python scripts/check.py --module docs --module tooling
```

`--module`、`--flow`、`--changed`、`--all`四选一；无选择时是旧离线检查。`--flutter PATH`可指定Flutter可执行文件，否则先PATH，再找仓库build/toolchain/flutter/bin。dry-run只输出选择理由、测试集合、Flutter命令与设备补验提示，不调用SDK、不创建报告。

## 模块与检查范围

| 模块 | 宿主检查 | Flutter合成测试 |
|---|---|---|
| docs | Git 已跟踪及未忽略新增 Markdown 中的本地文件、目录和 Markdown 标题链接 | 无。只校验仓库内的行内链接与 `#` 式标题，不访问外链，不判断正文是否符合当前实现 |
| schedule | 周次/教师/作息Java、合成示例标记 | 导入协调与学期起点、课程模型、差异/新鲜度、今日焦点、周网格/层叠/星期、学期内找课及相邻错色 |
| storage | 无Java/Node | 原子文件、课表恢复、目录（含旧关联清理）、续播存储、外观与底栏固定入口偏好；覆盖相应仓库读写与失败保护 |
| classroom | 目录DOM、入口导航、目录API和桥接 Node、直播场次与权限读取 Node | 课程匹配、分页/来源组、批量队列、录播角标、进度、连接/恢复、短时缓存、时间线、提示与诊断、直播控制器与课程页入口 |
| player | 独立媒体传输Java、播放准备Node | 播放控制器、路由、横屏、控件显隐、手势/进度条预览、小窗与续播、直播播放状态与交互 |
| ui | 图标资产摘要与许可检查 | 主题、导航与底栏自选入口、设置、外观、材质/按压、课堂列表、艺术标题、语录、图书馆、原生校园登录与校方加载视图、考试安排、课程成绩和体测成绩查询页 |
| adapter | 课表解析/XLS/作息/教师Java，导出/DOM范围/缩放Node，图书馆读写边界，教务查询表单、网关、新结果框、空结果和分页回退 | 课程模型、学校URL/认证与原生直连登录边界、图书馆时段状态、会话切换、预约确认及取消回查，考试安排、课程成绩与体测成绩的模型和会话 |
| tooling | 检查调度Python回归、图标、示例标记 | 无 |
| update | Python 工具回归，合成双包报告与本地文件校验 | `update_manifest_test.dart` 启动 Python 和 JDK，以临时 P-256 密钥贯通签名、原生 Java 验签和 Dart 解析，覆盖版本、重放与 URL 边界 |

更新检查运行 `python scripts/check.py --module update --module docs`，可加 `--flutter` 指定已准备的固定 SDK。需 Python 3.12（Windows 为 `python`，其他平台为 `python3`）及带 keytool 的 JDK 17+。不读取开发者密钥，不请求 CNB，不启动设备。宿主 JVM 验签通过与 Android 实机通道验证分开记录。 界面回归纳入 `ui` 模块，也可在 `mobile/` 单跑 `flutter test --no-pub test/app_update_ui_test.dart test/settings_test.dart`。

`app_update_controller_test.dart` 使用合成响应和临时目录验证节流、串行写入、缓存重验、跳过恢复、重放、取消与重定向拒绝。隔离 Android 模拟器的 L3 验签使用以下步骤。先准备已核准的 Debug APK 公开签名证书摘要 `$signer`，确保根目录 build 已存在。脚本创建临时密钥并销毁，输出只含公开配置和合成信封。文件只供本次测试。

```powershell
python tests/test_update_manifest.py --device-fixture $signer | Set-Content -Encoding utf8NoBOM build/u2-defines.json
if ($LASTEXITCODE) { throw 'fixture failed' }
Set-Location mobile
flutter test --no-pub integration_test/update_channel_test.dart -d $isolatedEmulator --dart-define-from-file=../build/u2-defines.json
```

U4 的 `update_install_test.dart` 用临时目录、合成清单和假安装器覆盖显式授权、拒绝、取消、复验、并发和升级后清理。设备验证只在独立模拟器中使用合成数据。分别准备同包名、同签名、同构建类型的较低版本入口和较高版本目标，隔离包与正常包名分开。临时清单须绑定目标摘要，不能公开、混入生产构建或降低线上校验条件。经项目信息验证拒绝授权、授权后不自动安装、系统取消、继续安装、安装后身份与数据保留。

U3 的 `update_download_test.dart` 使用假传输与临时缓存，覆盖重定向、Range、恢复、校验及取消。可选 L3 仅在专用隔离模拟器显式运行。准备公开 0.64 正常版 APK 和原核验报告所在目录 `$folder`、独立确认的签名证书摘要 `$signer` 以及与其同签名的测试入口。以下测试使用临时清单公钥，从 CNB 测试仓库匿名下载该公开附件，核对非零续传偏移、原生校验、等长篡改和清理。Debug 入口验证正常版清单不符合自身升级条件后，仅测试底层传输和归档校验，不安装附件。测试配置不可用于发布。

```powershell
python tests/test_update_manifest.py --apk-fixture $signer $folder | Set-Content -Encoding utf8NoBOM build/u3-defines.json
if ($LASTEXITCODE) { throw 'fixture failed' }
Set-Location mobile
flutter test --no-pub integration_test/update_download_test.dart -d $isolatedEmulator --dart-define-from-file=../build/u3-defines.json --dart-define=U3_PUBLIC_SAMPLE=true
```

模块是当前测试文件的命名集合，不宣称已拆成独立Dart package，也不宣称每个文件内只有一个测试层级。准确集合以check_plan.py输出为准；新增/删除Flutter或Java/Node测试必须更新注册表，否则立即报错，不默默跳过。预览截图显式排除，见下文。

模块命令默认跑其默认配置；目录直取相关模块用`--direct-catalog`加跑现有直取专项。`--all`总是包括该专项，`--changed`选中目录相关消费者时自动加入；不能把默认跳过的直取用例当作通过。

### U5 正式镜像

离线回归使用 `python scripts/check.py --module update --module docs`。镜像检查使用 JDK 17+、Python 和本机已核定的[发布文件](APP_UPDATE.md#u5-正式镜像操作顺序)。`$folder` 是含原始 APK 和 build-metadata.json 的目录，`$bundle` 是含本地 public.json 与 android 子目录的目录，`$minSdk` 来自两包实测。单次完整回读消耗两份 APK 大小的流量。

**切换前**，先验本地签名文件与 CNB 上待推荐版本的 APK。两个通道都通过后，才能[提交新清单](APP_UPDATE.md#u5-正式镜像操作顺序)。

```powershell
$inputs = @('--artifacts', $folder, '--bundle', $bundle, '--min-sdk', $minSdk)
python scripts/check_update_mirror.py @inputs --phase assets
if ($LASTEXITCODE) { throw '附件或本地签名校验失败，不切换清单' }
```

**切换后**，使用同一组输入核对线上清单。只检查清单时不会重新下载 APK。若核对旧版基线，用旧版的目录和最低 SDK 重新构造 `$inputs`。

```powershell
python scripts/check_update_mirror.py @inputs --phase feeds
if ($LASTEXITCODE) { throw '清单回读失败' }
```

切换网络后使用 `python scripts/check_update_mirror.py @inputs --phase online` 一次完成清单和 APK 核验。只访问固定正式源，清单不得跳转。每个 APK 分两段请求，第二段从原始地址重新发起，要求准确的 206 范围、长度与合并摘要。记录网络类别、日期和结果，不记录网络标识或临时链接。该检查不负责上传、切网、安装或验证手机系统权限。

## 可复用调试场景

所有场景复用check_plan和同一个Runner；报告注明flow及实际步骤/退出码，不另建一套测试框架。

| --flow名称 | 调试链路与范围 |
|---|---|
| schedule-import | Java XLS、DOM 导航与覆盖检查、`schedule_import_test.dart` 的轮询取消、迟到下载及学期确认、课程模型、差异和存储恢复。登录回跳后再次点击另见 `settings_test.dart`。不操作 Android 设备或真实导出 |
| classroom-import | 元数据/完整名称→全部来源分页→任务/整组保存；含API及DOM桥，自动跑开启直取专项 |
| auth-recovery | 访问探测、认证等待、取消、迟到回调、录播与图书馆单次重登、保存队列与暂停确认、短信接续及原生加载视图。教务 P1/P2 用 `teaching_consent_settings_test.dart`、`teaching_recovery_test.dart` 与 `campus_login_native_test.dart` 验证独立授权、精确用途、优先复用会话、前台主动连接单次恢复与登录后仅准备学期、旧快照失效、撤销及固定页预建/课表/通用登录/WebVPN 隔离。另用 `python -m unittest discover -s tests -p test_teaching_consent.py` 在主机 JDK 检查授权绑定和用途，随 tooling 执行。Android Keystore 与真实服务另验。 |
| playback-resume | 原生准备/移交→路由→续播选择/保存/清理及控制；仅Java传输/JS准备与Dart模拟，不实际解码或访问学校 |
| storage-recovery | 原子暂存/提交/失败→课表备份→目录旧文件清理→进度/外观；仅合成临时文件 |

例如`python scripts/check.py --flow classroom-import`，先加`--dry-run`可看准确集合。场景是显式排查范围，不自动扩展全部消费者；公共接口改动仍先用--changed看影响，发布候选用--all。默认不开启预览、不安装、不创建学校会话、不读取真实数据；L3与手动样本不能由场景通过替代。

## 按变更选择

- 合成课表样本 `sample` 由 [sample_course.dart](../mobile/test/support/sample_course.dart) 提供，内存课表仓库 `MemoryRepository` 由 [memory_schedule_repository.dart](../mobile/test/support/memory_schedule_repository.dart) 提供。按需导入共享助手，避免借用其他测试入口引入无关的页面或存储依赖。
- base先解析为Git提交，再取merge-base；分支改动、暂存/未暂存及未忽略新增文件取并集。重命名按旧路径删除+新路径新增处理，避免漏测旧消费者。无法解析base或无共同祖先直接失败，不当作无变更。
- Dart按本地import/export/part（含条件URI和测试辅助文件）计算反向传递依赖。只运行受影响的现有测试，源码没有测试消费者或删除路径无法映射时回退全部宿主检查。
- [选测脚本](../scripts/check_plan.py) 在生成计划时检查 `mobile/lib` 和 `mobile/test`。同库 `part` 合并后检查导入环，改动分片仍选中所属库的消费者。领域层可使用纯配置，禁止经导入或转导出依赖 Flutter、`dart:ui` 或其他本地层。检查在 `--dry-run` 和 CI 生成计划时同样生效。
- 跨 `ui/` 子目录引用（指向 `common/` 除外）和直接引用 `*_test.dart` 的存量文件对分别见 `_UI_IMPORTS` 与 `_TEST_IMPORTS`。删除旧引用时同步移除对应例外。新增引用优先提取共享组件或测试助手，不能用当前工作树自动覆盖基线。运行 `python scripts/check.py --module tooling` 验证规则，Flutter 分析另行检查 Dart 语法与类型。
- [构建输入清单](../scripts/flutter_sources.py) 按用途登记 Flutter 脚本、Android 播放器脚本及共享 Java 核心。新增时同步配置和测试映射。选测前核对维护源，不依赖生成副本。Flutter 脚本在 `flutter.assets` 下逐行列出，并在 `mobile/lib/config/` 用静态常量声明。Java/JS 改动额外扩展到 Dart 接口消费者。
- 未知文件、共享配置、工具链/依赖锁及原生宿主保守回退全部宿主检查，输出原因；不靠文件名猜测可以跳过。新增/删除测试若未登记则报错要求维护映射。Android 宿主源码按方法通道、原生媒体、R8 解析与更新验签分别输出对应 L3 补验提示，共享构建/压缩/锁文件仍保守提示全部 L3。发布候选可执行 `python scripts/check.py --changed --base v<上一公开版> --dry-run` 确认本版实际需要重跑的 L3 项。
- `--changed` 按整个比较范围选测。只有 Markdown 及 `docs/showcase/*.svg|.png` 改动时仅选 `docs`，经 Git diff 确认为纯版本号递增的 `AndroidManifest.xml` 与 `mobile/pubspec.yaml` 仅选 `tooling` 并保留 L4 提醒（其余变更保守全量），无改动时输出空计划，上述场景均仍检查注册表。`codex/**` 普通分支推送从与 `origin/main` 的共同祖先比较，最后一次提交只改文档也可能触发应用回归；`main` push 仅含文档与展示图时只跑 `docs` 且不构建 APK。全量与双包任务见[分支与 CI 分工](VERSIONING.md#分支与ci分工)。
- `--module`是开发者明确选择的集合，不自动补齐所有消费者；公共接口或跨模块变更优先用`--changed`查看影响，也可组合模块。

## 分层与触发条件

| 层级 | 场景与最小动作 |
|---|---|
| L0 文档/资产/配置 | 文档链接、图标摘要、测试注册表、静态分析；Flutter分析对涉及Dart的选择运行一次 |
| L1 纯逻辑/存储 | 周次、名称匹配、分页完整性、原子保存/损坏恢复、缓存失效；修改哪个模块运行哪个集合 |
| L2 组件/流程 | 真实拖动/取消、减少动画、大字/小屏、连接失败恢复与迟到结果；使用对应现有widget测试 |
| L3 Android专项 | 方法通道、原生媒体、压缩规则及解析依赖变更，显式执行隔离设备检查；脚本required_manual只提示，不会自动安装 |
| L4 发布/广泛集成 | --all全量宿主回归；另外核验正常包名的双包、R8、签名、版本、精确源码与摘要，详见版本规范 |
| 手动学校/真机 | 官方认证、完整学期/课时、水印、跨天会话与真实性能，单独授权并记录证据，不进入CI |

应用测试只使用合成数据。补登文件格式另有独立宿主检查，在仓库根目录运行以下命令。临时文件只含合成字节，覆盖旧记录、写后不一致、重新读盘、重复确认与更换凭据，不调用 Android Keystore。

```powershell
javac --release 17 -d build/p2-classes mobile/android/app/src/main/java/cn/bucm/campus_schedule/CredentialRecovery.java mobile/android/app/src/test/java/cn/bucm/campus_schedule/CredentialRecoveryTest.java
java -cp build/p2-classes cn.bucm.campus_schedule.CredentialRecoveryTest
```

测试通过不代表学校链路或设备验收。保存凭据桥接另在无校园账密的隔离 Android 模拟器执行 `flutter test --no-pub integration_test/school_adapter_test.dart -d <设备>`，校验 Keystore 读写、跨业务暂停与确认、拒绝无权请求以及禁网合成 WebView 表单提交。--all也不包含APK构建、安装、仪器测试、学校访问或预览截图。旧无参数命令也不自动增加这些动作。

在全新、仅供合成测试的模拟器上，可从 `mobile/` 执行 `flutter test --no-pub integration_test/school_adapter_test.dart -d <模拟器> --dart-define=ISOLATED_LOGOUT_TEST=true`。附加用例会连续两次调用退出通道，清除该安装的凭据、Cookie 和 WebStorage，不在有个人数据的安装上开启。默认检查还覆盖应用信息、WebView 准备、拒绝未知链接或客户端、拒绝无效图片和四个通道的未知方法回包。

## 可选合成预览与设备专项

今日直播场次骨架在 `mobile/` 运行 `flutter test --no-pub test/classroom_live_panel_test.dart test/classroom_live_entry_test.dart`。检查读屏播报、减动效、旧场次隐藏、时间对齐、取消查询、切回录播和课程中心入口。确认无匹配、认证、准备播放及示例课程不显示骨架。

单课录播骨架屏在 `mobile/` 运行 `flutter test --no-pub test/classroom_recording_skeleton_test.dart test/classroom_timeline_test.dart test/classroom_recovery_page_test.dart`。核对课程回放与本次课回放的首卡位置、学校页面入口、单次播报、窄屏大字、减少动画以及缓存、认证、汇总与直播的显示边界。

图书馆骨架屏在 `mobile/` 运行 `flutter test --no-pub test/library_seat_queries_test.dart test/library_seat_navigation_test.dart test/library_seat_reuse_test.dart`。检查楼层、座位和预约缺数据时的单次播报与减动效、已有楼层刷新、结果及空态退出。认证和提交保留进度提示，确认没有新增预约或取消请求。

教务骨架屏在 `mobile/` 运行 `flutter test --no-pub test/teaching_grade_page_test.dart test/teaching_exam_page_test.dart test/teaching_fitness_page_test.dart`。检查独立页和底栏入口，区分准备学期与手动查询，覆盖全部学期成绩、考试部分来源失败、体测取消后迟到结果、正常返回及异常退出。等待时标题旁不显示「正在读取…」或条数，读屏保留查询状态。核对结果条数靠右、与标题基线对齐。窄屏大字放不下时条数换行靠右，检查首卡位置及操作可达性。减少动画时检查静态占位。共用查询视图变更时加跑教务会话、恢复及通用加载视图测试。合成数据不代表真实学校验收。

预览：在mobile目录运行`flutter test --no-pub test/preview_capture_test.dart --dart-define=CAPTURE_PREVIEW=true`，需要该测试约定的本机字体，只生成合成图。不会用截图存在代替目检或真机体验。

方法通道按[隔离模拟器要求](#分层与触发条件)执行。R8 XLS 使用 `connectedReleaseAndroidTest -PcampusReleaseParserTest=true` 隔离目标。`scripts/check_native_media.py` 运行 16 项原生媒体检查，覆盖录播、小窗 HLS 档位与合成直播起播、[状态同步和校时退避](PLAYER.md#直播状态同步)、[多路直播容错](PLAYER.md#多路直播容错)和下播。完整参数、设备限制和隔离后重建正常包名规则见 [FLUTTER](FLUTTER.md#原生合成媒体检查)。

液态玻璃底座：`flutter test --no-pub integration_test/liquid_glass_test.dart -d <指定模拟器>` 使用合成渐变背景，检查 Impeller 支持、两种尺寸/主题的采样方向与 Shader 相对普通滤镜的像素差异。测试应用直接构造公共组件，后续业务入口及物理真机性能另验。设备命令与宿主 Flutter 检查串行执行。

控件设备场景为 `integration_test/liquid_glass_controls_test.dart`，仅写合成截图至应用临时目录。使用预构建测试包配合 `flutter drive --use-application-binary` 时须显式添加 `--keep-app-running`，该命令默认结束会卸载应用，正常包名测试可能清除本机课表及学校会话。结束后覆盖安装正常入口。

焦点列表与图书馆专项分别为 `integration_test/liquid_glass_focus_test.dart` 和 `integration_test/liquid_glass_library_test.dart`。前者验证内容自然高度下的有界滤镜，后者复用宿主 FakeLibrarySeatReader 进入选座与预约票卡，断言0预约/取消调用及大字胶囊文字未省略。截图均为合成数据，不提交仓库。

底栏固定常用入口专项为 `integration_test/pinned_dock_teaching_test.dart`，在隔离模拟器离线模式下使用合成教务会话覆盖 320dp 浅色 1.5x 与深色 2.0x、考试/成绩/体测三个固定入口的切换与移除、切入/横滑零联网零认证、人工主动连接查询以及离页/移除时在途释放。

## 输出与失败定位

每次执行在忽略的build/checks/report-<随机ID>.json保存独立报告，含计划、选择理由、已运行步骤、退出码、耗时与补验提示。报告scope固定为synthetic-host-checks；status=passed仅表示选定宿主检查通过，不能据此宣布设备补验通过。dry-run没有报告。

按步骤顺序执行、遇错停止；子进程失败码传回调用方，后续步骤不继续执行，报告保持failed；人工中断返回130。控制台保留原测试输出，报告不收集通用logcat、认证数据或原始异常正文。测试报告与生成文件均不提交。

Windows公共依赖与工程同盘；Flutter命令使用--no-pub，环境准备与检查分开。单次命令只调用一次静态分析，测试集合去重，默认/直取两种配置顺序执行；不要与构建或其他会刷新Flutter插件注册表的命令并发。CI工作分支/PR按变更，`main` 纯文档跑 `docs`、代码改动跑全量且不默认编包，仅 `codex/release/*` 或显式 `preview` 跑双包预览；实际远端结果另记精确SHA。
