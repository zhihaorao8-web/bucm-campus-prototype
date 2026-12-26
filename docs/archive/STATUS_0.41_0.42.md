# 验证证据归档：0.41–0.42（2026-11-22 至 2026-11-30）

> 归档自 [STATUS](../STATUS.md)，原文保留历史验证记录、源码 SHA、命令与缺口，不覆盖当前状态。总索引见 [归档索引](INDEX.md)。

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
  1. `1765358`（`Extend Android login actions and native CAS QR/mobile protocol`）：更新 [AndroidManifest.xml](../../mobile/android/app/src/main/AndroidManifest.xml)（新增 `WRITE_EXTERNAL_STORAGE` `android:maxSdkVersion="28"` 及 `<queries>` 下 `com.tencent.wework`、`com.tencent.mm` 包可见性声明），新增 [CampusLoginActions.java](../../mobile/android/app/src/main/java/cn/bucm/campus_schedule/CampusLoginActions.java)（PNG 魔数与 64–2048 尺寸校验、`MediaStore` / legacy 相册写入与异常清待处理条目、白名单客户端可用性查询与 `getLaunchIntentForPackage` 拉起），更新 [MainActivity.java](../../mobile/android/app/src/main/java/cn/bucm/campus_schedule/MainActivity.java)（新增 `cn.bucm.campus/login_actions` 通道、`saveQrImage` 权限请求回调与 `onDestroy` 清理；保持 `cn.bucm.campus/credentials` 不暴露 `read`），更新 [runtime_config.dart](../../mobile/lib/config/runtime_config.dart)（`AppChannels.loginActions`）、[campus_native_login.dart](../../mobile/lib/platform/campus_native_login.dart)（`CampusQrState`、`CampusScanClient`、`CampusScanLaunchResult`、`decodePngDataUrl`、`saveQrImage`、`availableScanClients`、`launchScanClient` 及 `#qrcode` / `#loginMobile` / `#accountForm` 受限 JS 协议）与 [campus_login_page.dart](../../mobile/lib/ui/auth/campus_login_page.dart)（枚举穷举过渡分支）。
  2. `14515fb`（`Add native CampusQrForm and CampusMobileForm widgets and tests`）：在 [campus_login_forms.dart](../../mobile/lib/ui/auth/campus_login_forms.dart) 新增 `CampusQrForm`（载入/纯白二维码承载/过期刷新/显式保存/企业微信与微信按钮/无客户端提示与状态横幅）与 `CampusMobileForm`（脱敏控制器、纯白图形验证码承载与刷新、主动获取短信与倒计时、6 位验证码提交、320dp 深色 2.0x 高对比度及键盘安全适配），并在 [campus_login_forms_test.dart](../../mobile/test/campus_login_forms_test.dart) 新增 2 项合成 PNG 组件测试（全套 13/13 通过）。
  3. `ed23b3f`（`Integrate QR and mobile login flows into CampusLoginPage`）：在 [campus_login_page.dart](../../mobile/lib/ui/auth/campus_login_page.dart) 接入原生扫码与手机号流程（保持 WebView 在拉起外部客户端及切签期间存活，回前台只读检查认证回跳或刷新/倒计时状态而不自动重发短信；切换、取消、打开官方页与完成时立即清理 `_qrBytes`/`_captchaBytes` 与轮询定时器；多账号自动退回官方页；手机号登录不触发凭据保存且与账号密码 `#PM1` 短信二次验证完全隔离），同步在 [campus_native_login.dart](../../mobile/lib/platform/campus_native_login.dart) 改用 `getElementById` 选择 `#password_login`/`#qrcode_login` 以避免脚本字符串干扰现有重试计数断言，并在 [campus_login_native_test.dart](../../mobile/test/campus_login_native_test.dart) 新增 5 项单元契约及端到端合成测试。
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
  1. `962b173`（`feat(ui): add native campus login forms, container and widget tests`）：新增 [campus_login_forms.dart](../../mobile/lib/ui/auth/campus_login_forms.dart)（`CampusPasswordForm`、`CampusSmsForm`、`CampusLoginContent`）、[campus_login_forms_test.dart](../../mobile/test/campus_login_forms_test.dart)（11 项合成组件测试），并在 [check_plan.py](../../scripts/check_plan.py) 登记 `campus_login_forms`；遵循正式短信挑战无独立发送/重发入口的实测确认，`CampusSmsForm.onRequestCode` 保持可空。
  2. `1a0d228`（`feat(auth): harden Android credential store and native CAS login protocol`）：新增 [CampusCredentialStore.java](../../mobile/android/app/src/main/java/cn/bucm/campus_schedule/CampusCredentialStore.java)（`noBackupFilesDir` + `AndroidKeyStore` `AES/GCM/NoPadding`、密钥失效重建、内部 `read()`/`hasSaved()`、`clear()` 必删密文、`Credentials.toString()` 脱敏）、加固 [MainActivity.java](../../mobile/android/app/src/main/java/cn/bucm/campus_schedule/MainActivity.java)（`credentialGeneration` 与 `save`/`clear`/`hasSaved`/`clearSession` 代次防竞态，阶段 2 通道不暴露 `read`）、新增/加固 [runtime_config.dart](../../mobile/lib/config/runtime_config.dart)（`AppChannels.credentials`）、[school_adapter.dart](../../mobile/lib/platform/school_adapter.dart)（`CampusNativeLogin.clearWithSession`）与 [campus_native_login.dart](../../mobile/lib/platform/campus_native_login.dart)（`CampusCredentials` 脱敏类、区域安全的串行代次队列、CAS 顶层表单同调用检验、`ST-` 回跳校验、分类错误与严格脱敏手机号正则）。
  3. `db460b0`（`feat(ui): wire native password and SMS login into CampusLoginPage with e2e tests`）：将 `CampusLoginContent`、`CampusPasswordForm`、`CampusSmsForm` 接入 [campus_login_page.dart](../../mobile/lib/ui/auth/campus_login_page.dart)，扩展 [campus_login_webview.dart](../../mobile/test/support/campus_login_webview.dart)，新增 [campus_login_native_test.dart](../../mobile/test/campus_login_native_test.dart)（单元契约/串行队列防竞态 + Android 端到端合成测试，覆盖未勾选零保存、勾选后 `ST-` 回跳单次保存、错密保留账号清密码后重试、短信挑战隐藏标签与无重发及错码/限流/发送失败/过期/取消、现有会话及无票据返回零保存、保存失败提示、换号覆盖、`clear()`/`clearSession()` 途中及保存中阻断迟到写回、打开官方页/切换方式/未知表单兜底及退后台不自动提交），同步调整 [settings_test.dart](../../mobile/test/settings_test.dart) 切签重试断言并在 [check_plan.py](../../scripts/check_plan.py) `adapter`、`ui`、`auth-recovery` 登记 `campus_login_native`。
  4. `6a29240`（`feat(ui): add independent saved credential clear entry in PrivacyDataPage`）：在 [privacy_data_page.dart](../../mobile/lib/ui/settings/privacy_data_page.dart) 更新凭据与本地数据说明文案，新增独立中性「清除已保存的校园账号密码」确认入口及状态监听，「退出学校会话」同步标记已保存账密清除且保留离线课表；更新 [settings_test.dart](../../mobile/test/settings_test.dart) 覆盖无保存禁用、独立取消/确认/不退出会话、清除失败恢复、退出学校会话联动清除与示例模式行为。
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
- 阶段 1 合成验证和所列桌面样本已完成，等待用户审核。后续原生界面、本机加密保存及录播、图书馆的 Android 认证回跳按[开发计划](../DEVELOPMENT_PLAN.md)分阶段验收。图书馆既有的三种官方认证回跳见[前次学校验证](STATUS_0.1_0.4.md#2026-11-21-校园账号登录阶段-1-官方认证流程验证)。

## 2026-11-27 Orca 派单配置

- 在 `8139876` 的派单规则上扩展 T3 Code 和 Orca 的职责范围。在 Orca 设置页回读确认「外观与前端派单」属于 `studentsAPP`，提示词指定 Codex 协调、Antigravity 负责全部界面工作。已核对保存的完整提示词和标签栏入口。文档检查的 355 个本地文件目标及 Git 差异检查通过，实际 Worker 回传待具体任务验证。

- 基于 `c90cdc0`，在本机 Windows Orca `1.4.280` 保存「Flutter 设计派单」。设置页回读确认命令范围为 `studentsAPP`，类型为 Codex 代理提示，项目标签栏已显示该入口。
- 仓库 [Orca 派单流程](../PROJECT_MANAGEMENT.md#orca-多-agent-协作) 复用既有任务模板。用安装版 CLI 的 `--help` 核对 `worker-start`、`worker-show` 和 `worker-read` 参数。文档检查与 Git 差异检查通过。此项验收覆盖保存回读及命令参数，实际 Worker 启动和回传留待已确认的设计任务验证。

## 2026-11-27 Orca 工作树初始化

- 在 Windows Orca `1.4.280` 的 `studentsAPP` 项目核对当前 `fangtooth` 工作树（基线 `604097f`），确认 Codex 和 Antigravity 可被 Orca 发现，且两者的托管状态 Hook 已安装。项目 Setup Hook 已通过设置界面保存，CLI 回读与验证脚本一致，运行策略为默认执行、等待设置完成后启动 Agent。
- 在当前工作树用 Windows `cmd` 执行该 Setup Hook。7 个固定 SHA-256 的 XLS 依赖校验完成，生成 Flutter 依赖配置，`flutter pub get --enforce-lockfile` 通过。`pubspec.lock` 字节和修复后的 LF `pubspec.yaml` 字节及修改时间保持一致。用合成环境令依赖步骤返回 `37`，Hook 返回同一退出码且后续准备步骤未执行。验收覆盖当前工作树的初始化命令和保存回读。
- `python scripts/check.py --module docs` 的 351 个本地 Markdown 文件目标检查通过，`git diff --check` 通过。

## 0.42 发布验证

- 正式启动图标和学期内找课经 [PR #8](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/8) 合入 `main` 的 `b10f09ce27e61466d0fa88059201ddda9b44cb76`，公开预发布 `v0.42`（Android `0.42` / `code16`，Flutter `0.42.0+16`）。[GitHub 发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.42)
- 候选 `8bf789d` 与 `main` 合入提交的文件树一致。全量 `--all` 静态分析 0 问题，默认 Flutter 432 项通过、9 项跳过，直取配置 23 项通过。`main` 精确 CI 的 `quality`、`dual-preview` 均成功。[GitHub Actions](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/45993383746)
- 专用 Android 模拟器通过隔离 R8 XLS `1/1`，正常 release APK 冷启动、版本、合成搜索入口及应用抽屉图标确认。真机和真实学校课表另行验证。
- 从干净 `b10f09c` 顺序构建兼容签名双包，包身份、实际模式、公开资产及 ZIP 完整性通过核验。GitHub 四份公开附件的大小和 SHA-256 与本地归档一致。[附件和摘要](../releases/0.42.md#验证与附件)

## 历史验证汇总（0.3–0.41.1 与工程优化 A–F）

| 对象 | 已有证据 | 未完成/限制 |
|---|---|---|
| 0.41.1 修复与发布（`main@b87784a2`） | PR #6 已合入 `main` 并公开预发布 `v0.41.1`（`0.41.1/code15`，保留 `v0.41` 标签与附件不变）。修复 `v0.41` 点击课程卡片转场/Hero/周日切换全屏圆角黑块；候选全量 `--all`（52 默认套 424/9/0、直取 23/23、`report-f87c999806824ec5b3ca4697dfc5cfd7.json`）、精确 `main` CI `45400708516`、隔离 R8 XLS `1/1`、可信签名 `release` 双包（`9170362e...`/`57d96e6d...`）、模拟器 `release` 抽查及 4 份远端附件大小/SHA-256 均核对通过。[0.41.1 发布记录](../releases/0.41.1.md) · [修复详情](#2026-11-24-液态玻璃转场黑块修复) | 兼容开发签名预发布；真机 Vulkan 实测与性能功耗等独立待验 |
| 0.41 集成与发布（`main@8107fed`） | PR #4 已合入，校园账号登录、设置重排、课表/录播恢复与液态玻璃阶段1–3随v0.41预发布。精确 `quality`、`dual-preview`、隔离R8 1/1、可信签名双包及四份远端摘要均通过。[0.41发布记录](../releases/0.41.md) | 兼容开发签名预发布；真机性能、Vulkan及学校整页等独立待验 |
| 设置页重排（阶段 1–3，已审核通过并合入 `main`） | 阶段 1（`d685d9e`）、阶段 2（`b096c94`、`859bdd4`）与阶段 3（`40983d6`，用户已确认“审核通过”）均已审核通过；阶段 3 移除设置页图书馆快捷卡及空分组并同步 `DESIGN.md` / `ARCHITECTURE.md`；干净工作树 `flutter analyze --no-pub` 0 问题、7 套受影响测试 106/106 全通过；`Pixel_8_API_36`（`0.4`/code13 debug APK `99e9f735`）覆盖浅/深色、`320dp` `1.5x/2.0x` 换行与末项清栏、三子页往返与底栏直达「图书馆」；2026-11-22 在 `04a27af` 通过 `python scripts/check.py --all` 全量宿主检查。[阶段 3 记录](#2026-11-22-设置页重排阶段-3导航收尾与整页验收) | 物理真机整页目检与完整 TalkBack 仍待另行验收 |
| 校园账号登录（阶段 3，已获用户验收） | `bdcc287` debug 包中的录播原课时恢复与图书馆认证后只读恢复通过宿主检查。模拟器与真机保留数据安装，模拟器冷启动通过。用户确认阶段验收通过。[用户验收](STATUS_0.1_0.4.md#2026-11-21-校园账号登录阶段-3-用户验收) · [测试包安装](STATUS_0.1_0.4.md#2026-11-21-校园账号登录阶段-3-测试包安装) | 用户反馈为阶段汇总结果，设备、网络、是否触发重新认证及分项样本未单列。 |
| 校园账号登录（阶段 2，已获用户验收） | `f8f4125` 通过宿主合成回归及模拟器会话复用回跳复验。用户确认该修复包的重新认证、真机回跳、课表恢复和图书馆登录均通过。[用户验收](STATUS_0.1_0.4.md#2026-11-21-校园账号登录阶段-2-用户验收) · [回跳修复与复验](STATUS_0.1_0.4.md#2026-11-21-校园账号登录阶段-2-教务回跳误拦截修复) | 课表恢复为用户汇总反馈，完整学期逐项准确性单独验收。 |
| 校园账号登录（阶段 1，已审核通过） | 2026-11-21 在 `Pixel_8_API_36` 模拟器（0.4/code13 release 包 `e6256285`）完成官方认证流程验证与公开协议核查：图书馆直连实测账号密码、手机短信与企业微信扫码三种方式均完成本人登录、官方页回跳与原生只读恢复（`0` 写入）；同 CAS 会话免密复用进入教务系统（`jw.bucm.edu.cn`）；WebVPN 扫码登录与直连会话隔离并进入 `WebVPN - 资源站点`；真实「退出学校会话」验证保留离线课表且清除学校会话。[阶段 1 记录](STATUS_0.1_0.4.md#2026-11-21-校园账号登录阶段-1-官方认证流程验证) | 教务真机回跳后续已获阶段 2 验收。门户直连认证回跳及 WebVPN 扫码后恢复原课表或录播任务仍缺分项通过证据。 |
| 0.4/code13 发布 | 源码 `7a73decf` 全量 `--all` 检查、精确 `main` CI `44750357261` 成功、隔离 R8 XLS `1/1`、双包签名与 release 模拟器抽查通过。`v0.4` 已预发布，四份附件的大小和 SHA-256 已核对。同一 release 包的真实退出学校会话已在上方校园账号登录阶段 1 验证。[0.4 发布说明](../releases/0.4.md) | 物理真机性能/功耗与提交/取消、完整 TalkBack、预测返回及完整学期准确性仍待验 |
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

- **0.41.1 发布完成（2026-11-24，标签 `v0.41.1`）**：基于 `1608ab433a4b205c1c62aefb0f0f10805f91734a` 完成 `0.41.1/code15` 候选准备（`b3a88af`）并通过全量宿主检查 `python scripts/check.py --all`（报告 `report-f87c999806824ec5b3ca4697dfc5cfd7.json`：52 默认套 424 通过 / 9 跳过 / 0 失败、直取 23/23、`flutter analyze` 0 问题），经 [PR #6](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/6) 合入 `main`（精确发布提交 `b87784a2667d0e2e92557e3699b185fddf0a4824`）；远端精确 CI [Run 45400708516](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/45400708516)（`quality` 与 `dual-preview`）全部成功；`Pixel_8_API_36` 隔离 R8 XLS 测试 `ReleaseParserTest#optimizedBinaryXlsKeepsTeacherWeeksAndSegments` 通过（1/1，UTC `2026-11-24T13:33:19`）；随后顺序重建 `debug` 与 `release` 双包并通过 `verify_apks.py --kind release`（因公共 GitHub API 403 限流，由忽略包装脚本在内存中注入 `gh auth token` 保持全项核验生效），可信证书 SHA-256 为 `4584a62b3daab61954f0842f65c4d7974f9cf9bb84155b150741b7d538faf40c`，产物归档至忽略目录 `dist/release-0.41.1/`；`release` APK 在 `Pixel_8_API_36`（GLES，保留离线课表）覆盖安装后设备 APK SHA-256 核对一致（`9170362e...`），冷启动可见离线课表且 `设置 -> 项目信息` 显示 `发布构建`、`版本 0.41.1 (15)`、`b87784a2`（无测试诊断入口，`logcat` 0 崩溃/0 Flutter 异常，仅 1 条系统 `E/ashmem` 弃用提示）；已创建注释标签 `v0.41.1` 并公开 GitHub 预发布（保持 `v0.41` `8107fed` 标签与附件未改），4 份远端附件上传状态、大小与 SHA-256 逐项核对吻合。详情见[0.41.1 发布说明](../releases/0.41.1.md)。
- **用户审查通过与 0.41.1 候选准备（2026-11-24，工作分支阶段）**：基于干净提交 `1608ab433a4b205c1c62aefb0f0f10805f91734a` 经 `build_flutter_previews.ps1`（`kind: preview`）顺序构建并通过 `verify_apks.py` 静态核验双包（归档于 `build/flutter-previews/1608ab43-25df942ac2974a65beab272a8c93859b/`：`campus-schedule-0.41-android-release.apk` `69,114,992` 字节、SHA-256 `d546eff4bce33d58ade25d4deb242a3ac1517a19b36ec1e43f9366a52ff196b0`；`campus-schedule-0.41-android-debug.apk` `222,284,987` 字节、SHA-256 `45d3a4bf034f0906797cd2d651ec41c16486b7cd548535fd0a3538a44502770a`；证书 SHA-256 `4584a62b3daab61954f0842f65c4d7974f9cf9bb84155b150741b7d538faf40c` 与 `0.41` 一致）。用户回复「审查通过」并授权合入 `main` 且按 `0.41.1`（`versionCode 15`）前推发布，保持 `v0.41` 标签与附件不变。详情见[0.41.1 发布说明](../releases/0.41.1.md)。
- **问题现象与根因定位**：`v0.41`（`0baba2c`）在物理 Android 设备（Xiaomi HyperOS，Impeller Vulkan）点击「今日」课程卡切换至课程详情页时，出现按规则网格全屏平铺的黑色圆角伪影（Hero 飞行卡片正常叠加在最上层）。核对引擎源码与像素特征后确认复合根因：（1）`FadeForwardsPageTransitionsBuilder` / `ZoomPageTransitionsBuilder` 路由转场 `SaveLayer`（`OpacityLayer` / `SnapshotWidget`）内持续运行活 `BackdropFilter` 与 `ImageFilter.compose(shader, blur)`；（2）`GlassNavigation`（`dock-lens` 嵌于 `dock-blur` + `ClipRRect(40)`）与 `ClassroomSectionSwitch`（`AppSegmentIndicator(liquidGlass: true)` 嵌于 `AcrylicSurface`）存在 `BackdropFilter` 嵌套与 `AcrylicSurface` 重复 `ClipRRect`；（3）`CourseCardHero` 返回 `FocusCourseCard` 的 Hero 飞行在 Overlay 内脱离路由动画继续运行 `LiquidGlassSurface`，`ScheduleModeTransition` 与选座胶囊 `FadeTransition` 也包含活 `BackdropFilter`；（4）随附 Flutter `3.47.9`（引擎 `c197ca5199`）未包含上游 Vulkan subpass/stencil 与 `EntityPassClipStack::RecordRestore` 修复，且 `ImageFilter.blur` 未显式传 `TileMode.clamp`。
- **修复内容**：在 `mobile/lib/ui/visual_policy.dart` 新增 `isBackdropAnimationActive`、`BackdropSuspensionScope`、`BackdropSuspensionAnimation` 与 `BackdropTransitionBuilder`（以单一监听驱动开关、零逐帧重绘）；`LiquidGlassSurface` 补齐 `TileMode.clamp` 并在转场期间跳过 Shader 采样/合成与 `BackdropFilter`（保留已编译缓存与浅透底色）；重构 `GlassNavigation` 与 `AcrylicSurface` 为非嵌套兄弟模糊栈、移除 `AcrylicSurface` 重复 `ClipRRect`（为 `WeekdayTabs` 保留内容圆角裁剪）；接入 `CourseCardHero.flightShuttleBuilder`、`QuietSliverAppBar`、`QuietSheet`、主/设置 `MiuixTopAppBar`（保持半透明 tint 避免闪白）、`ScheduleModeTransition` 及选座胶囊进出场过渡暂停。在 `mobile/test/liquid_glass_test.dart` 与 `mobile/test/course_interaction_test.dart` 补齐作用域/路由推入弹出/Hero 返回飞行/零嵌套 `BackdropFilter`/`ScheduleModeTransition` 回归测试。
- **宿主与模拟器（OpenGLES）验证**：
  - 变更范围检查：`python scripts/check.py --changed --base main`（报告 `report-da14b2d9880d44a2849a77208f045c66.json`）通过：`flutter analyze --no-pub` 0 问题；`flutter-default` 38 套受影响测试 342 通过、9 个既有可选预览/探针用例跳过、0 失败（含 `liquid_glass_test.dart` 与 `course_interaction_test.dart` 10/10）；`flutter-direct` 23/23 通过。
  - 模拟器构建与运行：`mobile` 单次进程设置 `GRADLE_OPTS=-Dhttp.nonProxyHosts=* -Dhttps.nonProxyHosts=*` 绕过失效本地代理完成 `flutter build apk --debug --no-pub`（13.7s，`app-debug.apk` `222,284,987` 字节），通过 `adb -s emulator-5554 install -r` 保留现有离线数据覆盖安装，冷启动 `.MainActivity` 并完成焦点课程卡 ↔ 课程详情页（`课程课堂`/`完成`）往返及「课表」周/日切换，`logcat` 中 Flutter/Impeller/AndroidRuntime 警告与错误计数 `app_logcat_warnings_errors=0`。
- **明确边界**：`Pixel 8 API 36` 模拟器运行 Impeller **OpenGLES** 后端，不能代替物理 **Qualcomm Adreno Vulkan** 渲染管线；2026-11-24 已由用户基于上述 `1608ab4` 预览包汇总回复「审查通过」，具体机型/场景细节未单列，main CI、R8 XLS、完整 TalkBack 与功耗/性能等发布门禁仍另行核验。

## 2026-11-24 0.41 发布

- 用户授权保存当前进度、合入 main 并准备 GitHub 新版本0.41。候选版本0.41/code14，pubspec0.41.0+14。当前准备全量检查与PR，合入、候选CI及发布附件尚待核验，实际进度见[发布记录](../releases/0.41.md)。
- 已保存原有Stitch规范改动（`f471569`），版本候选提交 `7aa8f72`。本地 `python scripts/check.py --all` 全部步骤通过，含Java/Node、静态分析、默认Flutter与23项直取专项，报告 `report-8ff888b5bbd04f1e8afc6768e79febf4.json`。[PR #4](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/4) 已建立，远端CI及合入后精确提交的发布门禁继续执行。
- 发布完成于2026-11-24 18:36:45（UTC+8）。PR #4 已合入main，精确源码 `8107fedc4d4b90cdd6a7b3de44cc171e664e660d` 的 CI `45372926858` 全部成功。隔离R8 XLS实测1/1通过。最终双包由干净源码顺序重建并经发布级核验，可信签名与0.4一致；公开API限流时用现有GitHub认证为原核验器请求添加认证头，所有校验保持生效。
- `v0.41` 注释标签指向上述源码，GitHub预发布已公开，4份附件的上传状态、大小与SHA-256逐项吻合。实际release附件在Pixel8 API36覆盖安装，设备摘要与本地相同，冷启动今日页及设置→项目信息可见“发布构建 / 源码8107fedc / 版本0.41 (14)”且无测试诊断入口。当前离线课表可见，恢复完整性与学校会话未复验。完整摘要和本机构建网络修复条件见[发布记录](../releases/0.41.md)，截图与日志仅保留本机忽略目录。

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
- 独立参考从模拟器 Chrome 的教务直连官方页导出 `2026-2027-1`「学期理论课表 →（全部）」，使用 `xlrd` 在内存读出 17,408 字节二进制 XLS 的 1 张表、7 个星期列、25 个排课单元格、52 段源排课和独立的「无课表课程」区。按同星期及完整原文独立分组后得到 31 条规则和 21 个重复项。按周次集合、明确列举的节次与[作息规则](../COURSE_TIME_RULES.md)展开后，逐项对照 App 的课程名、地点、星期、周次、节次、授课分段、学期起点和来源次数，31 条均吻合。教师 30 条吻合，1 条在课名后的括号附注之后有一行疑似教师文本，两个 App 入口均留空。两次对照仅输出聚合结果。
- DOM 备用在教务直连「学期理论课表」分别验证。第 1 周筛选下拒绝读取，原 XLS 保存时间和排课数均未变化。切换到「（全部）」后约 1 秒内点击读取，页面可读、DOM 提取和结构化保存均成功，但 App 仅保存 19 段来源合并出的 10 条规则，比同一学期 XLS 少 21 条。筛选已显示全部与表格内容更新之间存在时序窗口，具体页面就绪信号待定位。
- 重新进入同一学期理论课表，待加载稳定后，DOM 独立保存 52 段来源、31 条规则和 21 个重复项。与首次官方 XLS 对照，课程名、教师字段现值、地点、星期、周次、节次、分段、学期起点与来源次数逐项一致。独立官方工作簿对照仍有上述教师字段缺口。实测结束复用官方 XLS 恢复，确认全部已保存排课记录与本阶段初次 XLS 导入一致。

## 2026-11-22 项目进度同步

- 通过 Git 远端引用和 GitHub Actions API 核对 `main` 精确提交 `76f5bca32e20388eb2bde768f9e1b87baaf97df5`。`quality` 全量宿主检查与 `dual-preview`（顺序构建 debug/release 预览）均完成且成功。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/44928859064)
- 根 Manifest 仍为 `0.4` / `13`。GitHub 最新预发布 `v0.4` 仍指向 `7a73decf`，四份附件的 GitHub API 大小及 SHA-256 字段与发布记录一致。统一登录与设置页重排位于该标签之后，已有测试包和主线 CI 预览。[0.4 发布记录](../releases/0.4.md) · [GitHub 预发布](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.4)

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

- **源码与文档同步**：工作分支 `codex/campus-account-login` 提交 `40983d66e618e32f3662a6ad98780ff81f4ae436`（`40983d6`）完成设置页重排阶段 3，涉及 [app_shell.dart](../../mobile/lib/ui/shell/app_shell.dart)、[library_seat_queries_test.dart](../../mobile/test/library_seat_queries_test.dart)、[settings_test.dart](../../mobile/test/settings_test.dart)、[DESIGN.md](../../DESIGN.md) 与 [ARCHITECTURE.md](../ARCHITECTURE.md)。工作区原有未提交调试改动 [campus_login_page.dart](../../mobile/lib/ui/auth/campus_login_page.dart) 继续保留未动、未暂存且未进入本次提交与构建。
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
- **工作区清理**：2026-11-22 经用户确认丢弃 [campus_login_page.dart](../../mobile/lib/ui/auth/campus_login_page.dart) 遗留未提交 `kDebugMode` 调试改动（`git restore`），主工作区恢复干净；在主工作区执行 `flutter analyze --no-pub` 0 问题（`No issues found!`），`test/settings_test.dart` 与 `test/library_seat_queries_test.dart` **77/77 全部通过**。
- **全量宿主检查与主线合入**：2026-11-22 在 `codex/campus-account-login`（`04a27af`）运行 `python scripts/check.py --all` 全部通过（报告 `report-bd1dbba8d6ab4f5591f10480d54121b0.json`：`docs`、`tooling` 37/37、`icons`、`examples`、`java-compile` + 5 套 Java、11 套 Node v24.22.1、`flutter analyze --no-pub` 0 问题、`flutter-default` 52 文件 `+381 ~9` 全部通过且无失败、`flutter-direct` 23/23 通过），随后按用户授权将本分支自 `a5c5b43` 快进合入并推送至 `main`（不改版本、不发版）。
- **未验证边界**：物理真机整页目检与完整 TalkBack 读屏仍按独立待验事项处理。远端 `main` CI 已通过，后续版本待发布授权。[项目进度同步](#2026-11-22-项目进度同步)

## 2026-11-22 设置页重排阶段 2：隐私与数据子页

- **源码与方案**：工作分支 `codex/campus-account-login` 提交 `b096c94d520635fea9a2a5a7d8ef0430479598b8`（`b096c94`）与测试底座修补 `859bdd47ba19e69705a1053de83a2511d31f1923`（`859bdd4`）完成设置页重排阶段 2，涉及 [app_icon_controls.dart](../../mobile/lib/ui/common/app_icon_controls.dart)、[privacy_data_page.dart](../../mobile/lib/ui/settings/privacy_data_page.dart)、[app_shell.dart](../../mobile/lib/ui/shell/app_shell.dart)、[settings_test.dart](../../mobile/test/settings_test.dart) 与 [library_seat_queries_test.dart](../../mobile/test/library_seat_queries_test.dart)（滚出悬浮底栏后点击）。工作区另保留用户未提交调试改动 [campus_login_page.dart](../../mobile/lib/ui/auth/campus_login_page.dart)，未修改、未暂存且未进入本次提交与验证构建。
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

- **源码与方案**：工作分支 `codex/campus-account-login` 提交 `d685d9ee3afc9c4d8baf5865d0cd3ea45eff8176`（`d685d9e`）按用户选定的 **方案 A** 完成设置页重排阶段 1，涉及 [schedule_sync_card.dart](../../mobile/lib/ui/schedule/schedule_sync_card.dart)、[app_shell.dart](../../mobile/lib/ui/shell/app_shell.dart)、[settings_test.dart](../../mobile/test/settings_test.dart) 与 [navigation_motion_test.dart](../../mobile/test/navigation_motion_test.dart)。工作区另存在用户预先保留的未提交调试改动 [campus_login_page.dart](../../mobile/lib/ui/auth/campus_login_page.dart)，未修改、未暂存，亦未纳入本次提交与验证包。
- **改动要点**：设置首页首行放置紧凑 `campus-account-card`（「登录校园账号 · 北京中医药大学统一身份认证 · 官方页面登录」），移除原「登录与隐私」内重复账号行；「课表与录播」分组下的 `ScheduleSyncCard` 升级为 `FilledButton.tonalIcon` 主操作并在同卡底部以细分隔线接入「导入本学期录播」（无课表提示「请先导入本学期课表」）；「外观设置」移至学习功能之后且取消重复「外观」分组标题；阶段 2–3 的「校园服务」「登录与隐私」与「项目信息」暂保留。
- **干净工作树宿主检查**：在基于 `d685d9e` 的独立干净工作树执行 `python scripts/prepare_flutter.py`（`Android 0.4, pubspec 0.4.0+13`）及 `flutter pub get --offline --enforce-lockfile`（使用 `PUB_HOSTED_URL=https://pub.flutter-io.cn`、`PUB_CACHE=C:\studentsAPP\build\pub-cache`）：
  - `flutter analyze --no-pub`：通过（`No issues found!`）。
  - `flutter test --no-pub test/settings_test.dart test/navigation_motion_test.dart test/ui_test.dart test/library_seat_queries_test.dart`：**87/87 全部通过**，覆盖阶段 1 五项布局顺序、无课表/已有课表/合成示例/忙碌状态及登录取消返回设置，以及既有导航与图书馆回归。（注：在主工作区带未提交 `campus_login_page.dart` 调试文案的环境下，`teaching campus login` 用例会因 `kDebugMode` 附加诊断字符串而与原文案断言不一致，属该未提交改动所致。）
- **模拟器默认字号目检**：从上述干净工作树 `d685d9e` 构建 `0.4`（`versionCode 13`）debug APK（SHA-256 `9691b30e5357ad03e929e3260de25f6f15340130043cd8da170b27d57ff78458`），以 `adb install -r` 保留数据安装至 `Pixel_8_API_36`（`emulator-5554`，设备 `base.apk` 摘要一致）。在默认字号 `font_scale=1.0`、浅色模式（`Night mode: no`）冷启动并进入「设置」页目检截图与 UI 节点：首屏账号卡、tonal 课表主操作按钮、合卡内录播入口及下方「外观设置」间距均匀，无文字截断、重叠或遮挡；已停止应用并清理设备 `/data/local/tmp` 临时截图与 XML。
- **未验证边界**：阶段 2（「隐私与数据」独立子页与确认流）、阶段 3（移除「图书馆座位预约」快捷入口及 320dp/1.5x–2.0x/深浅色/材质降级整页复核）、真机端到端人工认证回跳仍待后续阶段与独立实测验证。
