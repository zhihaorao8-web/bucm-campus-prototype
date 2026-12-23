# 分层测试与排查入口

更新：2026-12-22。统一入口为根目录`scripts/check.py`，纯选择规则在`scripts/check_plan.py`。已有业务计算与职责见[架构](ARCHITECTURE.md)，Android专项操作见[FLUTTER](FLUTTER.md)。本页描述已实现的本地检查调度，CI分流已复用同一计划/Runner，分支职责见[版本规范](VERSIONING.md#分支与ci分工)。

## 日常命令

在仓库根目录执行；首次准备公开依赖/资产与Flutter环境见[DEVELOPMENT](DEVELOPMENT.md)。脚本不自动下载依赖或运行pub get，缺少环境/锁定依赖直接失败。

```powershell
# 无参数运行离线检查，包括图标、合成样本和已登记的 Java/Node 检查
python scripts/check.py
# 明确模块；可重复--module组合，重叠测试去重
python scripts/check.py --module schedule
python scripts/check.py --module player --module storage
python scripts/check.py --module classroom --direct-catalog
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

## Blackboard 本地练习

### 独立题库

「更多 → 刷题 → 独立题库」无需登录。手动粘贴有权使用的 JSON 文本或填入合成示例。导入只在本次页面有效。版本 1 的答案是从 1 开始的选项序号，只有一个答案表示单选。每次 1 到 500 题，每题 2 到 40 个选项，题干与单个选项各不超过 4000 个 UTF-16 码元，整份文本最多 262144 个码元。任一题错误都需修正后重新导入。

```json
{"version":1,"questions":[{"stem":"请选择偶数。","options":["2","3","4"],"answers":[1,3]}]}
```

本地专项 `flutter test --no-pub test/blackboard_import_test.dart test/blackboard_import_page_test.dart`。覆盖示例到练习、错误提示、超限、题目重复、选项歧义和答案越界。

普通复习模式的验证边界为「自我测验」目录。在合成 WebView 中同时放置目录内、外的启动链接，验证只提取目录标题，不返回链接，原生行不可点击。已交、未交及允许次数不能从标题推断。P6.1 的单独验证见[合成路径验证](#blackboard-p61-合成路径验证)。

### Blackboard P6.1 合成路径验证

在 `mobile/` 下用 PowerShell 7 运行，使用单独的 API 36 x64 测试实例。日常正式包和 P1/P2 调试工具均不加载此入口。

```powershell
dart analyze tool/blackboard
flutter test --no-pub tool/blackboard test/blackboard_session_test.dart
Set-Location android
.\gradlew.bat --offline -I ../tool/blackboard/isolate.gradle "-Ptarget=tool/blackboard/attempt_probe.dart" "-Ptarget-platform=android-x64" :app:assembleDebug
```

根据下方独立包安装要求核对调试包后缀 `.bbfixture` 和安装摘要。启动后仅检查该进程的 `BB_P61` 事件。[独立入口](../mobile/tool/blackboard/attempt_probe.dart)使用禁用网络加载的 WebView 和保留域名 `practice.invalid`，所有文档和请求均由[内存样例](../mobile/tool/blackboard/attempt_fixture.dart)应答，拒绝未知路径。只允许在本地样例中模拟选择、保存和提交。

三轮分别是开始后保存、继续后提交和新窗口链接。前两轮自动执行。第三轮出现 `awaiting fixture tap` 时，在 90 秒内点一次隔离包中的「Open fixture」。每轮预期按顺序经过目录、说明、表单、脚本跳转后的作答页、后台自动保存和主框架写入。检查三行均含 `steps=6 read=true` 与 `trace=true`，最后出现 `complete`。对照导航和资源请求两种回调，区分主框架与子请求。样例刻意将不同动作设计成同一地址和方法，不能据此推断实际学校请求。

学校对照只核对本人授权的既有页面可见状态和表单结构。不得把合成动作脚本注入学校页面。无法确认动作边界时保留普通复习拦截，不重开尝试，不用真实保存或提交验证猜测。

#### P6.1 只读副本验证

沿用上方 `.bbfixture` 包。[原生测试入口](../mobile/tool/blackboard/snapshot/java/cn/bucm/campus_schedule/SnapshotProbe.java)只加载[固定合成文档](../mobile/tool/blackboard/snapshot/java/cn/bucm/campus_schedule/SnapshotFixture.java)，禁用网络加载。用 `adb -s` 指定临时模拟器，核对包名和摘要后逐项冷启。下例中 `$serial` 为该模拟器，`$trial` 使用下表的场景名。

```powershell
$pkg = 'cn.bucm.campus_schedule.bbfixture'
adb -s $serial shell am start -S -W -n "$pkg/cn.bucm.campus_schedule.SnapshotProbe" --es trial $trial
$probePid = (adb -s $serial shell pidof $pkg).Trim()
adb -s $serial logcat --pid=$probePid -s BB_COPY:I
```

除 `auto` 和 `post` 外，在 60 秒内手动点「Resume fixture」，等待「Copy fixture」可用后点一次。每轮应有 `destroyed=true` 和 `pass=true`。下表依次列出进入作答页次数、观察到的 POST、其中的模拟保存、交付副本数量。所有请求都在内存中应答。

| 场景 | 操作或断言 | entry / post / save / copies |
|---|---|---|
| `copy` | 只传可见文本，销毁后本地改选，重复调用读取无效 | 1 / 0 / 0 / 1 |
| `control` | 保留网页，确认 800 毫秒定时保存可被观察到 | 1 / 1 / 1 / 0 |
| `inflight` | 延迟交付至保存请求已出现，拒绝副本 | 1 / 1 / 1 / 0 |
| `navigation` | 脚本变更当前历史记录，丢弃迟到结果 | 1 / 0 / 0 / 0 |
| `pause` | 看到 `pending` 后 2.5 秒内按 Home，丢弃迟到结果 | 1 / 0 / 0 / 0 |
| `auto` | 无手势自动跳转被阻止 | 0 / 0 / 0 / 0 |
| `post` | 向与继续链接相同的地址发起 POST，仅返回空响应 | 0 / 1 / 0 / 0 |

### P6.2 当前页单选题读取

在 `mobile/` 执行 `flutter test --no-pub test/blackboard_attempt_test.dart`。仅接受一个当前页，每页最多 500 题，每题 2 至 40 个选项，题干与单个选项各不超过 16000 个 UTF-16 码元。脚本限制返回的 JSON 长度，Dart 独立限制接收的有效文本总量，上限均为 100 万。题号不必从 1 开始。重复和逆序涉及的题、缺题号、选项重复或数据不全的题保留跳过位置。整页结构错误返回空值，全部跳过时保留原因且不可练习。

按 [P6.1 合成路径验证](#blackboard-p61-合成路径验证)构建并启动 `.bbfixture`，同时检查该进程的 `BB_P62` 和 `BB_P61`。第一轮目录导航前执行[合成 DOM 自检](../mobile/tool/blackboard/attempt_read_fixture.dart)。要求出现 `BB_P62 visible=30 options=150 mixed=13 skipped=11 extra=5 numbered=30 rejected=9 passed`，随后原三轮检查仍通过。

分别用 `.labels` 和带字母编号的三列表格核对各 30 题、150 个选项的题号、题干、内容及顺序。三列样本另含 9 个应拒绝的题位，覆盖缺失或错误绑定、重复编号、隐藏、额外文字、混合标记、编号列不明及跨题错绑的双方。其余样本覆盖跨题混组、题型冲突、禁用、媒体和上下标。检查控件取值和选中状态均未访问，没有触发表单事件、改写样例子树或增加请求。测试脚本只在固定的本地样例地址创建 DOM，不注入校方页面。

### P6.3 一次性读取会话

在 `mobile/` 执行 `flutter test --no-pub test/blackboard_attempt_test.dart`。合成来源分开控制读取完成和销毁回执，检查缺少任一必要条件时不读取，重复调用只执行一次，文档或规则变化、后台、注销、超时、写入或销毁失败均不交付。注销和主动失效覆盖读取前、读取中、等待销毁三个时点。真实入口、校方规则识别和原生销毁须分别验证，不能以合成回执代替。

#### P6.3 Android 隔离回执

在仓库根目录用 Java 17 运行导航检查，从 `mobile/` 运行 `flutter test --no-pub tool/blackboard test/blackboard_attempt_test.dart`。调试构建示例如下（x86_64 模拟器）。

```powershell
$src = 'mobile/tool/blackboard/live'
javac -encoding UTF-8 -d build/bb63-classes mobile/android/app/src/main/java/cn/bucm/campus_schedule/BlackboardNavigation.java "$src/test/LiveNavigationTest.java"
java -ea -cp build/bb63-classes cn.bucm.campus_schedule.LiveNavigationTest
Set-Location mobile/android
.\gradlew.bat -I ../tool/blackboard/isolate.gradle "-Ptarget=tool/blackboard/attempt_live.dart" "-Ptarget-platform=android-x64" :app:assembleDebug
```

仅安装核对过包名 `cn.bucm.campus_schedule.bblive`、启动 Activity 和摘要的独立包。启动 `cn.bucm.campus_schedule.AttemptLiveActivity` 附带 `--ez fixture true` 使用断网合成页。点「核验并销毁」，检查当前进程固定 `BB_P63` 事件。预期一次原生销毁后报告 `valid=true delivered=1 pass=true`。另起一轮按 Home，再返回不得恢复旧页。不要用强停代替销毁。

不带参数会访问真实学校，仅在本人授权下手动执行。本人完成统一认证，仅进入已知进行中自我测验的说明页，不点开始、继续或任何作答操作。点「核验并销毁」，检查 `kind=RULES` 和规则标记，预期 `valid=true delivered=0 pass=true`。确认原生销毁仅一次、核验按钮禁用、WebView 已移除，切后台再调回同一任务后旧页仍未恢复。仅在学校首页销毁只能证明普通页面的拒绝路径。规则标记不能证明不限次、无计时或可回退。禁止采集凭据、原文、链接、截图、设备标识或完整日志。销毁后清理请求只作用于隔离包，未验证服务端登出。

#### P6.3 正式入口

在 `mobile/` 运行 `flutter test --no-pub test/blackboard_attempt_controller_test.dart test/blackboard_attempt_page_test.dart test/blackboard_page_test.dart`。核对取消确认、双击、说明页之前禁读、规则缺失、迟到的读取或销毁结果、后台与注销。普通复习的目录仍不可点。

用上方隔离构建命令将 `-Ptarget` 改为 `lib/main.dart`，仅向指定模拟器安装核对过摘要的 `.bbentry` 包，验证正式主入口。经「更多 → 刷题」进入未做测验。取消应留在原页。确认后本人在学校页面认证，选择自我测验，只点标题。说明页仅用应用内「读取本页」核验，随后应移除网页并说明缺少哪些证据。切后台或退出后不自动重连。正式路径不清空全局 WebView 存储，不应导致已有校园登录失效。单独记录抵达认证页、本人登录、规则识别及销毁结果，不用独立工具结果代替。

### 本机记录与已交练习回归

记录专项为 `test/blackboard_notebook_test.dart` 和 `test/blackboard_notebook_page_test.dart`。只用临时目录和合成题目。验证默认无写入、区分提交、同题重新匹配、错题订正、主动清空、损坏保护、校园退出和并发清理。

在 `mobile/` 执行 `flutter test --no-pub test/blackboard_practice_test.dart test/blackboard_practice_page_test.dart`。核对无可练题、未知题型多选、明确单选替换、少选和多选、检查后锁定、随机顺序、结果统计和只重练错题。使用合成材料，测试不得向学校发请求。

## Blackboard P2.3 原生复习

在 `mobile/` 下执行 `flutter test --no-pub test/blackboard_controller_test.dart test/blackboard_page_test.dart test/blackboard_session_test.dart test/blackboard_review_test.dart`。控制器与解析属于 adapter，交互属于 ui。空目录必须有对应类别的可见空状态文案。未发现行、正在加载和不认识的页面不可当作空目录。

Android 从「更多 → 刷题」进入，连接前不得加载网页。连接后由本人完成认证。在课程或「我的成绩」列表加载完毕后按需读取。选行后回到学校页面，必要时手动进入「我的成绩」，不构造未验证的课程成绩地址。仅在确认允许重复复查时选择已交记录，遇到限时、一次性、开始或重做提示即停。分别核对有答案和仅题干样本、返回官方页、断开再连及退出。只记录匿名状态与计数。合成验证不能代替真实学校跳转与物理真机验收。

## Blackboard P1 独立验证

P2 沿用 `mobile/tool/blackboard/` 调试入口，正常应用不引用它。共享导航策略与读取模块位于 `mobile/lib/platform/blackboard_*.dart`。准备好[Flutter 环境](FLUTTER.md)后，从 `mobile/` 执行以下 PowerShell 7 命令。第一组仅用合成数据。

```powershell
dart analyze tool/blackboard lib/platform lib/domain
flutter test --no-pub tool/blackboard test/blackboard_session_test.dart test/blackboard_review_test.dart
```

仅本人授权的模拟器前台操作使用第二组。Gradle 的 `-I` 仅本次生效，限定目标并给 debug 包增加后缀。P2 使用 `cn.bucm.campus_schedule.bbreader`，与 P1 的 `.bbprobe` 及正式应用分开。安装前用 SDK 的 aapt 核对包名，安装后核对 APK SHA-256。该工具启动时也会核对包名，避免操作常规应用的 WebView 存储。调试产物占用常规构建输出位置，不作分发，后续正常包须重建。

```powershell
Set-Location android
.\gradlew.bat -I ../tool/blackboard/isolate.gradle "-Ptarget=tool/blackboard/main.dart" "-Ptarget-platform=android-x64" :app:assembleDebug
```

1. 启动独立调试包，先用本地 WebView 自检课程、测验、单标、多标、本人选项与答案分离、仅题干及未完成样本。自检通过后进入学校官方认证页，不从桌面迁移会话。调试输出只核对 `BB_P1` 固定状态与匿名计数。
2. 本人登录后进入课程及测验目录，等页面完成加载再点「读取本页」。不点击开始、继续或重新尝试。另从「我的成绩」进入已评分项目，选定可复查的已完成记录。一次性、限时或不确定的反馈不打开。切换记录后重新读取。
3. 核对课程入口、测验入口、历次复查入口和题数。单标、多标表示完整答案区中可见的正确标记数，不推断题型或成绩。无答案时仅计题干，未知状态不能视为零题。取消、离开前台或导航时撤下计数。用「退出」结束并清理独立包 Cookie 和 WebStorage。真实验证不进 CI。

P2 沿用 `BB_P1` 匿名输出前缀。列表的「可定位」只代表通过地址校验，须与读取行数分别记录。不能定位时从官方页面进入，不手拼链接。核对两类页面时只在设备前台比对，不拷贝题目、原始分数、地址或身份信息。遇到条款确认由本人处理。

- 「原选」统计能与选项唯一对应的本人原答案题数。「曾多选」只统计该次提交中选过多个不同选项的题目。「明确题型」要求明确的题型标签或每一行一致的单选、复选控件。证据冲突保留未知。原选个数和正确标记数都不能代替题型。
- 题号不连续则拒绝整页。简单数字和符号上下标按可见字符逐一对应，不能可靠转换时保留「待核」。重复的非正确选项保留顺序。若原选匹配多个位置，则原选未知。若重复项涉及正确标记，则该题「待核」。图片和复杂公式仍回到官方页。

扫码后若停在原页，只核对独立包当前进程的 `BB_P1` 匿名事件。主文档 `start` / `stop` 表示加载过程，`denied` / `request-denied` 表示导航或请求被本机拦截，`http` 后为状态码。诊断分类不授权导航，`return` 仅说明回跳含票据参数，不证明票据有效。必须在本人进入目标页面并实测目录后才能确认登录验证通过。不得记录完整地址、参数值或原始日志。

按本人 2026-12-20 确认，[独立包导航](../mobile/tool/blackboard/probe.dart)允许 BB 和 CAS 两个 HTTPS 站点的登录中转、默认首页及其他站内路径，不逐页列入导航白名单。CAS 登录须匹配目标服务，保留 TLS、域名、端口和已知测验操作拦截。新窗口链接在同一视图处理。只有本人点击后才在指定 BB 目录、成绩和复查页调用计数脚本。不要把允许页面显示视为可读取或已登录的证据。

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
| auth-recovery | 访问探测、认证等待/门户/超时、取消/迟到回调、恢复录播目录或重新核对原课时与播放权限。包含直取时序、`campus_login_contract_test.dart`、`campus_login_native_test.dart` 与 `school_loading_view_test.dart` 的录播、图书馆账号密码、短信接续及原生加载视图合成模型 |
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
- 未知文件、共享配置、工具链/依赖锁及原生宿主保守回退全部宿主检查，输出原因；不靠文件名猜测可以跳过。新增/删除测试若未登记则报错要求维护映射。
- `--changed` 按整个比较范围选测。只有 Markdown 改动时仅选 `docs`，无改动时输出空计划，两者仍检查注册表。`codex/**` 普通分支推送从与 `origin/main` 的共同祖先比较，最后一次提交只改文档也可能触发应用回归。全量任务见[分支与 CI 分工](VERSIONING.md#分支与ci分工)。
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

应用测试只使用合成数据；测试通过不代表学校链路或设备验收。保存凭据桥接另在无校园账密的隔离 Android 模拟器执行 `flutter test --no-pub integration_test/school_adapter_test.dart -d <设备>`，校验 Keystore 读写、拒绝无权请求以及禁网合成 WebView 表单提交。--all也不包含APK构建、安装、仪器测试、学校访问或预览截图。旧无参数命令也不自动增加这些动作。

在全新、仅供合成测试的模拟器上，可从 `mobile/` 执行 `flutter test --no-pub integration_test/school_adapter_test.dart -d <模拟器> --dart-define=ISOLATED_LOGOUT_TEST=true`。附加用例会连续两次调用退出通道，清除该安装的凭据、Cookie 和 WebStorage，不在有个人数据的安装上开启。默认检查还覆盖应用信息、WebView 准备、拒绝未知链接或客户端、拒绝无效图片和四个通道的未知方法回包。

## 可选合成预览与设备专项

预览：在mobile目录运行`flutter test --no-pub test/preview_capture_test.dart --dart-define=CAPTURE_PREVIEW=true`，需要该测试约定的本机字体，只生成合成图。不会用截图存在代替目检或真机体验。

方法通道按[隔离模拟器要求](#分层与触发条件)执行。R8 XLS 使用 `connectedReleaseAndroidTest -PcampusReleaseParserTest=true` 隔离目标。`scripts/check_native_media.py` 运行 14 项原生媒体检查，覆盖录播、小窗 HLS 档位与合成直播起播、[状态同步](PLAYER.md#直播状态同步)、[多路直播容错](PLAYER.md#多路直播容错)和下播。完整参数、设备限制和隔离后重建正常包名规则见 [FLUTTER](FLUTTER.md#原生合成媒体检查)。

液态玻璃底座：`flutter test --no-pub integration_test/liquid_glass_test.dart -d <指定模拟器>` 使用合成渐变背景，检查 Impeller 支持、两种尺寸/主题的采样方向与 Shader 相对普通滤镜的像素差异。测试应用直接构造公共组件，后续业务入口及物理真机性能另验。设备命令与宿主 Flutter 检查串行执行。

控件设备场景为 `integration_test/liquid_glass_controls_test.dart`，仅写合成截图至应用临时目录。使用预构建测试包配合 `flutter drive --use-application-binary` 时须显式添加 `--keep-app-running`，该命令默认结束会卸载应用，正常包名测试可能清除本机课表及学校会话。结束后覆盖安装正常入口。

焦点列表与图书馆专项分别为 `integration_test/liquid_glass_focus_test.dart` 和 `integration_test/liquid_glass_library_test.dart`。前者验证内容自然高度下的有界滤镜，后者复用宿主 FakeLibrarySeatReader 进入选座与预约票卡，断言0预约/取消调用及大字胶囊文字未省略。截图均为合成数据，不提交仓库。

底栏固定常用入口专项为 `integration_test/pinned_dock_teaching_test.dart`，在隔离模拟器离线模式下使用合成教务会话覆盖 320dp 浅色 1.5x 与深色 2.0x、考试/成绩/体测三个固定入口的切换与移除、切入/横滑零联网零认证、人工主动连接查询以及离页/移除时在途释放。

## 输出与失败定位

每次执行在忽略的build/checks/report-<随机ID>.json保存独立报告，含计划、选择理由、已运行步骤、退出码、耗时与补验提示。报告scope固定为synthetic-host-checks；status=passed仅表示选定宿主检查通过，不能据此宣布设备补验通过。dry-run没有报告。

按步骤顺序执行、遇错停止；子进程失败码传回调用方，后续步骤不继续执行，报告保持failed；人工中断返回130。控制台保留原测试输出，报告不收集通用logcat、认证数据或原始异常正文。测试报告与生成文件均不提交。

Windows公共依赖与工程同盘；Flutter命令使用--no-pub，环境准备与检查分开。单次命令只调用一次静态分析，测试集合去重，默认/直取两种配置顺序执行；不要与构建或其他会刷新Flutter插件注册表的命令并发。CI工作分支/PR按变更，main/发布候选全量，双包预览独立受门禁控制；实际远端结果另记精确SHA。
