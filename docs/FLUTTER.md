# Flutter Android开发与专项验证

更新：2027-01-02。当前交付范围为「小杏er」的课表、今日速览、本科教务只读查询、轻新课堂录播及直连直播、图书馆座位预约；需求见[PROJECT_BRIEF](PROJECT_BRIEF.md)，日常入口见[DEVELOPMENT](DEVELOPMENT.md)。认证由本人在学校官方页面或 App 直连原生校园登录页完成；默认不保存密码，仅当本人主动勾选、完成学校全部验证（含短信二次验证）并匹配本次服务票据回跳后，才在本机 Android Keystore 加密保存一组账密。

## 工程与迁移边界

`mobile/`是当前Flutter工程，根src/保留7个共享Java核心，旧Java页面、提醒和原型构建器已移除。当前包名为`cn.bucm.campus_schedule`，不会覆盖早期原型或读取其课表/会话；旧应用数据不自动迁移。当前没有手工新增课程入口。根Manifest仅为版本来源，实际应用权限由mobile/android/app/src/main/AndroidManifest.xml声明。

```text
mobile/lib/
  application/       Riverpod状态管理、角标与批量队列，校验后保存再发布状态
  config/            固定业务配置、网络/域名策略、版本身份与编译开关
  data/              本机JSON原子替换存储、明确标记的合成示例
  design/            固定配色、尺寸、动效、视觉降级策略与背景主题令牌
  domain/            课程、教学周、分段授课、日历展开、图书馆领域计算与教务查询模型
  platform/          学校接入接口、受限WebView模板、会话代次守卫与HTTPS域名校验
  ui/                按域归档的 8 个业务子目录（common/、shell/、schedule/、classroom/、library/、teaching/、auth/、settings/）及原生预览目录 previews/
mobile/shaders/      8 个液态玻璃与多背景主题片段着色器（.frag）
mobile/android/      Android宿主、过渡XLS适配器、Keystore凭据桥接与Media3原生播放组
```

界面、日历计算、模型与存储使用Dart。Riverpod负责状态；`flutter_inappwebview`承载可见的官方页面。无需开发者后端；本机已主动保存的账密仅按[登录技术指南](CAMPUS_LOGIN.md)与[认证规则](PROJECT_BRIEF.md#认证与数据保护)限定用于本人前台查看录播课程或图书馆座位，以及经「隐私与数据」单独授权后的本人前台主动直连三项教务查询（业务会话与官方 SSO 不可用且直连密码表单就绪时单次提交，教务登录后仅准备学期；仍不启用默认勾选保存密码、隐式后台重登/保活、提醒或未获批模块）。附带需求文档中的持久化Cookie文件、全局明文HTTP配置仍不采用。

**当前不宣称纯Dart或95%跨平台完成。** 学校官方格式是二进制XLS，暂通过Android方法通道复用已测试的Java HSSF、排课和时间规则。只传导出地址、课表候选和结构化课程；Cookie由Android下载器在内存中使用，不返回Dart、不写日志或独立Cookie文件。iOS/Windows还需要对应XLS及会话下载适配器；这两个平台尚未生成宿主、构建或验收。Flutter插件内部的原生实现与过渡适配层已明确隔离。

## 配置与构建

Android构建自动从本地Git读取HEAD与工作区状态，写入只读资源供项目信息显示；不需要手工传入SHA。干净工作区对应精确提交，存在未提交/未跟踪文件时显示“含未提交修改”，无Git归档构建显示未知。构建类型由Flutter实际模式确定，版本仍读取安装包。准备验收/发布包时先提交源码再构建；含未提交修改的包不能仅凭其HEAD声称源码完全一致。

已使用Flutter 3.47.9、Dart 3.13.7准备工程；实际依赖见`mobile/pubspec.lock`。Android宿主使用Gradle 9.5.0、AGP 8.11.1、Kotlin 2.3.21、JDK 17+（本机Android Studio JBR 25）；插件运行要求Android 8以上。稳定版WebView插件尚不兼容AGP9，暂固定此兼容组合；Flutter会提示未来升级AGP，目前未绕过版本检查。Gradle分发SHA-256已固定。Maven镜像只用于公开构建依赖，与学校请求无关。

Windows 命令与脚本统一在 PowerShell 7（`pwsh`）中执行，不使用系统默认 Windows PowerShell 5.1（`powershell.exe`）。首次需要Flutter SDK、Android SDK与联网获取公开依赖：

```powershell
python scripts/dependencies.py
python scripts/prepare_flutter.py
cd mobile
flutter pub get --enforce-lockfile
cd ..
python scripts/check.py --module schedule
cd mobile
flutter build apk --debug
flutter run -d emulator-5554
```

本机SDK位于被忽略的`build/toolchain/flutter`。若Flutter未加入PATH，可在`mobile`中使用`..\build\toolchain\flutter\bin\flutter.bat`。当前网络使用Flutter文档列出的中国镜像：

```powershell
$env:FLUTTER_STORAGE_BASE_URL='https://storage.flutter-io.cn'
$env:PUB_HOSTED_URL='https://pub.flutter-io.cn'
$env:PUB_CACHE='C:\studentsAPP\build\pub-cache'
$env:JAVA_HOME='D:\AndroidStudio\jbr'
```

`prepare_flutter.py`只同步公开JS、7个共享Java核心源文件、SHA-256验证过的HSSF依赖和第三方许可；生成文件不入Git。解析器唯一维护源仍在根`src/`。修改它们后先运行`python scripts/check.py`，再重新prepare。Flutter应用依赖锁文件、宿主和Gradle wrapper应提交，SDK、缓存、JAR、密钥和APK不提交。

Windows 上的 Orca `studentsAPP` 项目通过「项目设置 → 工作树挂钩 → 设置脚本」初始化新工作树，默认运行并在设置完成后启动 Agent。脚本使用 `ORCA_WORKTREE_PATH` 定位新工作树，从 `ORCA_ROOT_PATH` 复用 Flutter SDK。`PUB_CACHE` 与新工作树同盘时复用，跨盘时改用新工作树下的 `build/pub-cache`。脚本依次运行 `scripts/dependencies.py`、`scripts/prepare_flutter.py` 和 `flutter pub get --enforce-lockfile`，遇到失败立即返回退出码。SDK 和 Python 路径由本机 Orca 设置管理。排查时可在新工作树复跑这三步，核对 `mobile/.dart_tool/package_config.json` 已生成，以及 `pubspec.yaml` 和 `pubspec.lock` 的 Git 状态。

Hook 的环境变量仅在初始化期间生效。若工作树终端未将 Flutter 加入 PATH，可从工作树根目录执行 `python scripts/check.py --module ui --flutter C:\studentsAPP\build\toolchain\flutter\bin\flutter.bat`，按改动范围替换 `--module`。

应用版本从根 [AndroidManifest.xml](../AndroidManifest.xml) 读取。prepare 同步 pubspec，Android 构建直接读取根版本。源码版本与已发布版本分开核对，见[版本与标签规则](VERSIONING.md)和[当前发布基线](DEVELOPMENT_PLAN.md#当前基线)。

本机预览使用`flutter build apk --release --dart-define=CAMPUS_DIRECT_CATALOG=true --dart-define=CAMPUS_TEST_DIAGNOSTICS=false`，debug改为`--debug`及诊断true。发布附件必须走[双包脚本](BUILD_VARIANTS.md#当前构建入口)的 `-Kind release`，才能带入核定的正式更新公钥。两包顺序构建且来源相同。构建时重新生成对应插件注册表。当前沿用本机兼容开发签名、标记预发布，其他机器的密钥不能保证覆盖安装。

release压缩规则仅保留解析边界、HSSF反射记录和Log4j服务发现；对未使用的桌面绘图、OSGi与编译期注解设置精确的缺类规则，不关闭全部R8检查，也不关闭压缩。读取仅使用原始字符串/数值单元格，不调用桌面绘图和格式化。

R8 后的二进制 XLS 解析用独立测试包验证，避免测试安装和清理影响本人应用数据。先从仓库根目录切到 Flutter 工程，按 Release 模式刷新插件注册表。尤其在 Debug 集成测试后，当前 Flutter 的 `--no-pub` 会跳过刷新，导致 Release 编译引用仅测试可用的 `IntegrationTestPlugin`。

```powershell
Set-Location mobile
flutter build apk --release --config-only
if ($LASTEXITCODE -ne 0) { throw 'Release 配置生成失败' }
Set-Location android
.\gradlew.bat :app:connectedReleaseAndroidTest -PcampusReleaseParserTest=true
```

该命令仅针对合成工作簿，应用 ID 为 `cn.bucm.campus_schedule.releasetest`。任务在未指定隔离参数时拒绝执行。测试工作簿由 `tests/ReleaseFixture.java` 生成，只打包进测试 APK。

隔离测试结束后，回到仓库根目录，按[双包构建与核验流程](BUILD_VARIANTS.md#可复用的双包与只读核验)顺序重建正常包名的 debug 和 release。两包均启用目录直取，只有 debug 开启诊断。单独执行 `flutter build apk --release` 会沿用目录直取默认关闭的配置，不能直接用作发布附件。不要并发刷新插件注册表。发布前另按[版本规范](VERSIONING.md)核验源码、签名和摘要。

## 导入与数据规则

1. 本人在可见学校页面登录，点击自动导入；自动导航选择学期理论课表与全部周次，接收官方XLS。
2. 下载最多4MiB，正常TLS校验，逐跳校验学校HTTPS域名，不保存原始文件。
3. 整批解析、教学周、节次、作息校验和完全重复去重通过后，才替换同学期自动导入数据；保留其他学期。失败不发布新状态。支持同一时段多门课程，不做语义合并。
4. 新学期首次设置第1周周一，之后按课程保存；2026-2027-1沿用用户已确认的2026-09-07。
5. DOM备用路径要求确认学期理论课表中存在已选择的“全部”选项，避免直接用当前周覆盖整学期。这仍是页面控件证据，不是完整学期准确性证明。
6. 白天授课按实际分段展示；全部晚间组合统一18:00–20:25，第12节不延长。周末线上标记来自用户说明；原地点不改写。
7. “无课表课程”只在摘要提示，不猜测时间，不排入日历。
8. 本机私有目录保存结构化课表JSON，临时文件flush后rename替换；损坏文件保留并提示重试。清空课程需确认。会话清除与课表删除为独立操作。

界面随系统切换深色模式。合成示例仅内存展示，始终显示标记；退出示例恢复本人课表。课程详情展示教师原文，缺失时明确提示，不从其他字段猜测教师。

界面已按用户要求更新为`flutter_miuix 1.3.0`，最低Dart版本随组件要求提高至3.12.2。主页面使用MIUIX可折叠大标题、卡片、按钮、标签和分组偏好设置。底栏为默认 3 席（「今日／课表／更多」）、可选固定 1 项常用入口（图书馆 / 考试 / 成绩 / 体测）的悬浮液态玻璃胶囊（`LiquidGlassSurface`），顶栏右侧提供独立「应用设置」入口；顶栏和底栏都仅对身后内容做有界模糊。列表保留可滚动安全间距，高对比度时改用不透明栏，减少动画时立即切换指示器；设计与参考来源见`DESIGN.md`。

课程与“下一节课”判断固定使用北京时间（UTC+8），不采用设备本地时区；周次日期使用日历天计算，避免设备夏令时影响排课日。

## 验证与隐私

### 原生合成媒体检查

原生播放组已与WebView认证协调分离，正式入口继续校验学校描述并只使用受限`ClassroomDataSource`。设备检查使用独立`cn.bucm.campus_schedule.mediatest`包及测试APK中的合成H264/AAC HLS，通过`AssetDataSource`读取，不访问学校或修改本人应用数据。

在项目根目录执行（FFmpeg路径替换为本机可执行文件）：

```powershell
python scripts/check_native_media.py --ffmpeg 'C:\tools\ffmpeg.exe' --device emulator-5554
```

沿用上方 `JAVA_HOME`、`PUB_CACHE` 配置及既有 Android SDK。脚本只接受唯一在线的指定模拟器，在忽略的 `mobile/build/app/generated/synthetic-media/` 生成合成录播与直播 HLS 素材及 SHA 清单，执行 `:app:connectedDebugAndroidTest -PcampusMediaTest=true`。16 项 JUnit 检查包括双档 HLS 主辅互换、单档源回退、事件驱动的直播起播、稳定播放去重、双路校时与退避、单路故障与恢复、音频移交及清单关闭后停止。脚本校验报告新鲜度及原生源码完整性，并将汇总写入本地 `build/native-media-summary.json`。

Flutter `integration_test` 插件和消费它的 Debug 应用使用同一组 AndroidX 版本，隔离媒体构建也对齐仪器测试配置。缓存已备齐时可在脚本命令中加 `--offline`。素材只属于媒体仪器测试源集，正常应用的 Release 运行时依赖图独立。检查结束后恢复普通 Debug 包名产物，安装前验证包名与素材排除。发布另按 Release 检查。

实际覆盖范围与完整课时/听音/水印检查见[播放器验收清单](research/PLAYER_ACCEPTANCE.md)。本机模拟器通过不代表远程CI或真实学校全链路通过。

### 图书馆无头 WebView 设备检查

`integration_test/library_webview_lifecycle_test.dart` 在 Android 原生 WebView 中运行实际读取脚本。测试拦截所有资源请求并返回合成响应，复用独立 `cn.bucm.campus_schedule.mediatest` 包。以下命令从 `mobile/` 开始，以 x86_64 模拟器为例。已有依赖缓存时可保留 `--offline`。

```powershell
$libraryTestDefine = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('CAMPUS_WEBVIEW_OS_BACKGROUND=true'))
Push-Location android
.\gradlew.bat :app:assembleDebug --offline -PcampusMediaTest=true '-Ptarget=integration_test/library_webview_lifecycle_test.dart' '-Ptarget-platform=android-x64' '-Pbase-application-name=android.app.Application' "-Pdart-defines=$libraryTestDefine"
Pop-Location
flutter drive --no-pub -d <指定模拟器> --driver=test_driver/integration_test.dart --target=integration_test/library_webview_lifecycle_test.dart --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk --keep-app-running
```

启动前确认 APK 包名为 `cn.bucm.campus_schedule.mediatest`。测试等待实际两分钟空闲期，并验证在途读取期间的内存压力处理。看到 `CAMPUS_WEBVIEW_BACKGROUND_READY` 后让专用模拟器回到桌面，看到 `CAMPUS_WEBVIEW_BACKGROUND_RELEASED` 后再打开隔离应用。测试继续确认原生实例已释放，回前台后的新请求可重建。省略上面的 Dart 定义时，可用测试绑定产生生命周期事件，仍执行原生 WebView 的打开和释放。

### 本地状态与宿主检查

外观偏好位于独立`appearance-v1.json`（schema 1），以临时文件flush/rename原子保存并串行处理修改；清空课程不删除外观偏好，退出学校会话不删除离线课表。应用主题、Material 3 风格、背景开关、12 套浅/深色背景主题及独立亮/暗模式偏好、纸张质感、柔卡、顶/底栏模糊、悬浮/普通底栏、玻璃高光、底栏固定常用入口（`pinnedDockFeature`）、周末显示、在线语录开关、主页面横滑与80%–120%整体缩放均读取该状态。「背景」沿用 `aurora` 字段，关闭时保留主题和纹理偏好。旧版 `contrast` 字段在读取时忽略，下次保存不再写入。系统字号在整体缩放之外继续生效。系统Monet种子通过只读原生通道读取Android 12及以上动态强调色，无动态色时提供手动选择；不读取壁纸图像。子页面的预测性返回动画要求Android 14及以上及系统手势支持，左边缘返回仅作用于二级子页，不拦截学校WebView的网页手势。

项目信息版本来自 Android 实际包信息，由根 Manifest 构建。`prepare_flutter.py` 将 `design/branding/` 下的应用图标、开发者头像与 [ChatGPT、Gemini、DeepSeek、MiniMax 产品图标](../design/branding/README.md#项目信息中的产品标志)同步到 Flutter 的离线资产目录。开发者主页和项目仓库使用固定的 HTTPS 外链，由原生通道校验链接目标后交给浏览器。

`python scripts/check.py`检查已登记的全部 Java/Node 合成套件（课表解析、教师原文、DOM范围控件、录播目录/桥接、图书馆读写、教务查询、媒体传输）、图标资产与合成示例；`flutter test`检查单双周、分段、冲突布局、同学期替换、重复批次拒绝、本机缓存重读、写入失败状态保留、域名、小屏大字与深浅色。全部用合成数据，不访问学校。

方法通道测试会读写 Keystore 合成凭据并使用禁网 WebView，必须在无个人数据和校园账密的隔离模拟器上运行。可选的 `ISOLATED_LOGOUT_TEST=true` 还会连续退出两次，清除该安装的凭据、Cookie 和 WebStorage，仅限全新专用模拟器。命令及覆盖范围见[分层测试](TESTING.md#分层与触发条件)。

可选预览测试 `flutter test test/preview_capture_test.dart --dart-define=CAPTURE_PREVIEW=true` 使用本机 Windows 中文字体和 SDK 图标字体渲染合成 PNG 到 `dist/flutter-preview/`，默认在普通测试与 CI 跳过，不会捕获真实学校页面。

### 组件与动效实时预览（`flutter widget-preview`）

后续动效调优及公共/业务 UI 组件的交互预览统一在 Flutter 3.47 原生 `flutter widget-preview` 中维护和验证：

- **预览入口与规范**：集中放在 `mobile/lib/ui/previews/`（动效与基础控件预览入口为 [motion_previews.dart](../mobile/lib/ui/previews/motion_previews.dart)），使用 `package:flutter/widget_previews.dart` 的 `@Preview` / `AppMotionPreview`（默认自动生成浅色与深色双预览），并通过 `appPreviewWrapper` 注入内存态 `AppearanceRepository` 与 `_PreviewPackageAssetBundle`（将 `assets/...` 离线图标路径映射至 `packages/campus_schedule/assets/...`，不改动生产代码）。
- **启动命令（`pwsh`）**：

```powershell
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
$env:PUB_CACHE = 'C:\studentsAPP\build\pub-cache'
Set-Location mobile
flutter widget-preview start
# 若仅需后台服务链接（不自动弹浏览器），改为：
flutter widget-preview start --web-server
```

- **Web 兼容与边界**：
  - 预览编译缓存位于被 `.gitignore` 忽略的 `mobile/.widget_preview/`，严禁提交。
  - 被预览的公共 UI 与状态层须保持对 Flutter Web 友好（避免直接或传递依赖 `dart:io` / 原生插件，参考 `appearance_repository_{io,web}.dart` 的条件导出）；所有预览仅使用合成数据，不访问学校接口。
  - `flutter widget-preview` 运行在浏览器 Web 环境，用于快速实时热重载验证弹簧曲线、时长节奏、缩放/锚定浮层、深浅色与交互状态；涉及 `liquid_glass.frag` 真实 Impeller 折射色散光学效果、硬件触觉反馈（`AppHaptics`）与 120Hz 性能时，仍须在 Android 模拟器或物理真机补充实测。

插件调试事件日志已关闭，避免导航URL或网页消息进入日志；不启用WebView调试，不记录密码、验证码、Cookie或令牌。学校会话仅由本机WebView管理，保留会话与额外导出会话文件是不同操作。

**旧Java原型的真实学校验证记录不能直接算作Flutter版本通过。** Flutter新应用的官方认证、WebVPN、弹窗导出和全学期逐条准确性必须在本人授权会话中另行验证，不进入CI。最新执行结果见`docs/STATUS.md`。
