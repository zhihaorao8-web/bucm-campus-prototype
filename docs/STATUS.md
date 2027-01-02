# 当前验证概览

更新：2027-01-02。当前任务见[开发进度](DEVELOPMENT_PLAN.md)，业务规则见[PROJECT_BRIEF](PROJECT_BRIEF.md)。本页保留当前进行中工作、0.7、0.68、0.67 和 0.66 发布验证记录，更早历史见[历史验证归档索引](#历史验证归档索引)与[归档总索引](archive/INDEX.md)。下方按日期保留的实施记录只说明当时状态；“待审核/未合入/未发布”等历史用语不覆盖本概览。

## 0.7 发布验证

- [候选 37dd5f1](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/53251529915) 在 `main@4fe9ff7` 上仅调整版本与说明。本地 docs、tooling（70 项）通过，候选 quality 全量检查与 dual-preview 通过。隔离模拟器离线验证 Android 学校接口 4 项、R8 XLS 解析 1 项、合成媒体 16 项通过。
- GitHub `v0.7` 指向 `37dd5f1647afccb4fe3bca18d7150ffce41273d2`。本机顺序构建的 Android 0.7（29）正式双包核对包名、源码、模式、签名、资源和更新配置。四份附件的名称、字节数和 SHA-256 已与 GitHub 返回值比对，见[大小与 SHA-256](releases/0.7.md#发布附件)。
- CNB 下载仓库 `v0.7` 指向 `5c739ad`。本机当前网络下两份 APK 匿名分段回读与原件一致，两条清单在 `03ff1e1` 同步至序号 6，回读与验签通过。
- 隔离 Android 模拟器上正常版和调试版分别从 0.68 同类型离线覆盖到 0.7，核对 APK 摘要、首次安装时间、深色偏好和诊断入口差异。两种构建还分别从 0.68 在应用内发现 0.7，切到后台时正常版在 8%、调试版在 2% 暂停。两者均续传并通过包校验，系统授权返回后再次确认安装。覆盖升级后分别核对首次安装时间、APK 摘要及深色偏好，手动检查均显示「当前已是最新版本」。
- 本版未做物理真机、真实学校、TalkBack 或多运营商验收。当前客户端未提供 Stitch Loop 仓库巡检。

## 课表换周与学期入口

基于 `0c795c6`，合成课表在 420dp 从第 10 周切至第 9 周复现周/日控件下移 46dp。修复后 `week_grid`、`week_stack`、`schedule_motion` 共 38 项通过。新回归覆盖 420/360dp 常规及 320dp 深色双倍字号，切换第 8–11 周、跨月与回到本周时，日期单行未截断，分段与网格顶边位置稳定。

在 `0d9ecbd` 上移除课表页学期入口，复验上述三组及 `artistic_title`、`schedule_search`、`ui`、`navigation_motion`，合计 92 项通过，宿主不支持着色器滤镜，跳过 1 项 Impeller 检查。覆盖今日切换学期后找课、返回再进入、刷新入口与窄屏布局。8 个改动 Dart 文件静态分析通过。中文字体合成预览核对 369dp 浅色第 9、10 周及 360dp 深色、320dp 深色双倍字号长日期和日视图。未实测修复后真机、TalkBack；当前客户端未提供 Stitch Loop 仓库巡检。

修复提交 `a42e86f` 的[分支质量检查](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/53171993340)通过。正常版 0.68（28）预览 APK 已核对源码标识、签名、三个 ABI、84 项资源和完整性，SHA-256 为 `5002e5e5e5f9545661eda64fbcd81e19b61a4bf69654b19b3391b057897fa57d`。用户已审核通过，未单独记录真机测试结果。合入前仅补充文档，主线检查以 PR #59 合并提交为准。

## 课表与设置界面合入

2027-01-02，`main` 基线 `08ea15f`，界面提交截至 `9143c19`，含周表、日表、更多与账号卡、外观设置、材质 02 和项目信息 04。提交范围通过 `git diff --check`。最近一次本地选测已覆盖 85 个 Flutter 文件，见[项目信息验证](#项目信息-04)。本次收口只更新进度、验证与交接，执行 `python scripts/check.py --module docs`。PR 检查验证最终分支头，主线集成结果另看合并提交的 `quality`。真机性能、TalkBack 和真实学校验证仍待补，不涉及版本、标签或发布。

## 项目信息 04

2027-01-02，基于 `11056b9`。检查了品牌文件与 Flutter 离线副本的一致性。变更涉及资源清单和准备脚本，按选测计划验证工具、图标、样例、文档、5 项 Java 和 16 项 Node 合成检查。Flutter 静态分析通过，85 个测试文件共 1075 项通过、16 项按条件跳过，直连配置另有 25 项通过。构建信息展开样式调整后复验设置和更新 UI 共 54 项通过。

关闭测试诊断入口，在空闲更新状态下使用合成版本信息做布局验证。400×880 浅色和深色下，应用图标 92dp，更新卡 352×188dp，工具卡 170×48dp，仓库卡顶边 y=771。另检视 360dp、320dp 双倍字号及构建信息展开。窄屏大字下允许滚动，工具卡单列。未构建安装包，未实测真机、TalkBack、线上升级或真实学校。当前工具未提供 Stitch Loop 仓库巡检。

## 亚克力材质 02

2027-01-02，基于 `7c6f64c`。Flutter 静态分析通过，变更计划覆盖 62 个测试文件，893 项通过、16 项按条件跳过。另启用 `CAMPUS_DIRECT_CATALOG=true` 复验两个文件，25 项通过。四组合成渲染通过，抽查今日、周表、日表和更多的浅深色、关闭背景及窄屏大字样本，设计稿和预览保存在仓库外。

`quiet_design_test` 验证 100 项列表滑动中与停稳后都无背景滤镜，覆盖浅深色填充、主题取色及材质降级。`week_grid_test` 验证七天周板仅共用一个无阴影表面且无背景滤镜。今日已结束卡片没有整卡透明层。以上为组件结构检查，未实测 Android 真机 UI/Raster 帧耗、掉帧率或功耗。未进行 TalkBack 或真实学校验证。当前工具未提供 Stitch Loop 仓库巡检。

## 外观设置精简

2027-01-02，基于 `b8e0f69`。按变更计划运行 Flutter 静态分析和 61 个测试文件，878 项通过，16 项因构建开关、截图配置或宿主能力等条件跳过。另启用 `CAMPUS_DIRECT_CATALOG=true` 复验计划中的两个测试文件，25 项通过。修正顶栏测试的可滚动视口与控件定位后，浅深色用例均通过。

合成验证涵盖旧偏好中的 `contrast` 不再影响配色且再次保存时移除、其他设置保留、背景关闭时停用主题和微纹理、重开后恢复选择。Pen 外观页与 Flutter 默认浅色渲染均为 400×2033，背景行高 60。已目检背景开关两态、深色和 320 dp 双倍字号。未做 Android 真机及 TalkBack 验收，未连接校方。当前客户端未提供 Stitch Loop 仓库巡检工具。

## 更多布局 03

2027-01-01，基于 `0ba0e3d`。Flutter 静态分析通过。19 个定向测试文件覆盖账号卡、取消与过期回跳、退出确认和清理失败、设置与教务授权、图书馆和教务入口、课表导入、底栏固定、公共顶栏与导航。401 项通过，1 项 Impeller 着色器滤镜测试因宿主不支持跳过。

仓库外以合成数据渲染 9 张 Flutter 预览，覆盖 400×880 浅深色登录前后、空课表、360×800 和 320×720 双倍字号高对比度的顶部与滚动到底状态。核对按钮继承中文字体，较矮屏幕滚动后操作位于底栏上方。未连接校方，未做 Android 真机或 TalkBack 验收。当前客户端未提供 Stitch Loop 仓库巡检工具。

## 课表布局 01

2027-01-01，日视图基于 `d10e0f6`，对应同组 Pen「03 · 日课表 · 周三」。Flutter 静态分析通过。日期条、课表动效、周表、找课、录播角标、课程交互、今日焦点、公共视觉、应用、导航和叠课 11 个测试文件共 138 项通过，宿主不支持着色器滤镜，跳过 1 项 Impeller 底栏测试。新增检查覆盖 360dp 七天同屏、跨月日期、有课标记、选中动效与减少动画、分段计数、跨周空态和周末课程。

Flutter 合成渲染覆盖 400dp 日课表、深色、390dp、360dp、320dp 双倍字号高对比、柔和全底、冲突和无课日。录播标记使用合成目录数据。预览保存在仓库外。未做 Android 真机、TalkBack 或校方服务验收，当前无 Stitch Loop 仓库巡检工具。

2027-01-01，基于 `08ea15f`。修改涉及的 7 个 Dart 文件静态分析通过。周表、叠课、切周、搜索、艺术标题、顶栏布局、课程交互、公共视觉、导航动效、应用与设置共 11 个测试文件，152 项通过。宿主不支持着色器滤镜，跳过 1 项 Impeller 底栏测试。新增测试核对星期日期、今日列、在上课程的水平中心，以及切周后高亮消失。

Flutter 合成数据渲染覆盖五列、七列、日视图、柔和全底、深色、360dp、390dp 和 320dp 双倍字号高对比。预览仅保存在本地。未做 Android 真机、TalkBack 或校方服务验收，当前会话未提供 Stitch Loop 仓库巡检工具。

## 骨架屏与录播分页合入

2027-01-01，工作分支 `a1c5c62` 与主线 `b53f014` 预合并无冲突，合并树与工作分支一致。变更检查发现 `classroom_recording_skeleton_test.dart` 未登记，已补入 `scripts/check_plan.py` 的课堂模块。重新选择覆盖 9 个模块、85 个 Flutter 测试文件及直取专项，70 项工具测试通过。后续完整检查与合入结果以 PR 和对应提交的 CI 为准。未改版本或发布，真机、TalkBack 和真实学校验收仍待补。

## 今日直播骨架屏第四批

2027-01-01，基于 `d9ebe1b`，按 A 版将场次骨架接入今日直播查询。3 个 Dart 文件格式和定向静态分析通过。直播面板、入口、控制器与播放器、录播骨架和通用界面测试共 96 项通过。覆盖旧场次隐藏、取消与打开课程中心、切回录播后迟到响应、无匹配、认证、准备播放、减少动画与 `TickerMode`。

仓库外以正式界面代码、合成数据和预览中文字体运行 7 项隔离渲染检查，均通过。浅色、深色、320dp 大字、两倍字号高对比减动效、常规减动效和 RTL 下，时间占位与查询结果顶部偏移均为 0dp。24 张状态图和 80 帧流光与 A 版逐一一致。未做 Android 真机、TalkBack 或真实学校直播验收。当前客户端未提供 Stitch Loop 巡检工具。

## 录播分页大字号修复

2027-01-01，基于 `34aa6b7`。在 320dp、两倍字号下复现「本次课回放」分页栏右侧溢出 49px。紧凑模式下按钮按实际宽度换行，保留原字号、完整标签和翻页回调。定向格式检查、静态分析通过，时间线、录播骨架、课程页、界面细节、同名合并与通用界面测试共 72 项通过，2 项可选截图未开启。新增测试覆盖两组分页标签、前后翻页和常规宽度并排。

隔离 Flutter 合成渲染 13 项通过，修复前后 36 张截图中仅上述两倍字号结果图变化，未再捕获溢出。未做 Android 真机、TalkBack 或真实学校验收。当前客户端未提供 Stitch Loop 巡检工具。

## 单课录播骨架屏第三批

2027-01-01，基于 `f4bbf93`，按 A 版接入课程回放和本次课回放。4 个 Dart 文件格式及定向静态分析通过。录播骨架、课程页、时间线、恢复、直播面板、界面细节、同名合并和 `quiet_design_test.dart` 合计 124 项通过，另有 2 项可选截图用例未开启。新增 4 项复跑通过。

正式源码在仓库外使用合成数据与预览中文字体渲染，覆盖两个入口的浅色、深色、320dp 大字、高对比减动效、常规减动效和 RTL。12 组首卡顶部偏移均为 0dp，两个加载时刻及结果共 36 张图片与 A 版逐一一致。默认测试字体下也验证了按钮换行与首卡对齐。

原版「本次课回放」结果页在 320dp 两倍字号下的分页按钮向右溢出 49px，关闭骨架仍能复现。隔离渲染单独记录该已知异常，本批未改分页。未做 Android 真机、TalkBack 或真实学校验收。当前客户端未提供 Stitch Loop 巡检工具。

## 图书馆骨架屏第二批

2027-01-01，基于 `67679a7`，按 A 版接入图书馆三处加载骨架。7 个 Dart 文件格式和定向静态分析通过。`library_seat_queries_test.dart`、`library_seat_navigation_test.dart` 和 `library_seat_reuse_test.dart` 合计 122 项通过。新增用例覆盖动画与高对比减动效、单次加载语义、已有楼层刷新、空预约、切换和零写入。补跑 `quiet_design_test.dart`、`settings_test.dart` 50 项通过，五组共 172 项通过。

隔离副本使用正式界面源码、中文测试字体和合成数据。独立页 15 项、底栏嵌入页 6 项通过，包括 RTL 和空预约。390dp 浅色、深色、减少动画与 320dp 1.5 倍字、2 倍字高对比减动效共 15 组。按同一流光时刻采集，每组两张加载帧及一张结果帧，共 45 张与 A 版对应文件哈希一致。各组首块内容顶部与结果对齐。座位坐标和预约条目数变化时实际高度可能不同。320dp 大字下原有导航标题和部分选项可能省略。

未做 Android 构建、模拟器、真机、TalkBack 或真实学校验收。Stitch Loop 工具不可用，云端建议未复核。

## 教务查询骨架屏第一批

2027-01-01，基于 `afc33a9`。课程成绩与考试安排页面、顶栏布局、考试会话四组 Flutter 合成测试 45 项通过，涉及的六个 Dart 文件格式与静态分析通过。覆盖准备学期、手动查询、取消、考试部分来源失败、底栏切走、读屏标签及大字与减少动画。考试安排与公共组件已在 `9f3537b` 推送。

体测页面、体测会话、教务恢复及通用加载视图四组追加 25 项通过，包含取消后拒绝迟到结果。两轮共 70 项通过，8 个变更 Dart 文件格式与静态分析通过。使用中文测试字体和合成记录隔离渲染三页，27 项通过。浅色、深色、320dp 1.5 倍字、320dp 2 倍字高对比减动效、常规减动效各核对两张等待帧和一张结果帧，45 张均与 A 版对应文件哈希一致。考试和体测样本首卡顶部与高度均与结果一致，真实长文和不同项目数的卡高可变。

后续按用户要求在 `a27bb2c` 上调整三页标题行。验证同排基线、右侧间距及 320dp 双倍字号换行。九组 Flutter 合成测试 72 项通过，5 个变更 Dart 文件格式与静态分析通过，中文隔离渲染 27 项通过。上面的 45 张对照图对应调整前的 A 版。

基于 `bfa78f0` 删除三页骨架标题旁的「正在读取…」，保留读屏状态和查询完成后的条数。九组 Flutter 合成测试 72 项通过，7 个变更 Dart 文件格式与静态分析通过，中文隔离渲染 27 项通过。三页共 15 张结果截图与 `bfa78f0` 对应文件哈希一致。

Stitch Loop 工具不可用，云端建议待复核。未做 Android 构建、模拟器、真机、TalkBack 或真实学校验收。

## UI 专项合入

2027-01-01，用户在收到 UI 分支 Debug 预览包后反馈审核通过，授权合入 `main`。该包为 `fd2a14c` 的 0.68（28），正常包名，开启目录直取与测试诊断。构建时将生成目录中的图标清单换行与 Git 原文对齐后重新打包。签名、源码标识、三种 ABI 的 Debug 引擎、76 项资源及 ZIP 完整性通过，SHA-256 为 `75c539aef4e84e1e8bd06191762e7c18424360db81d30f86764d733e9bb42bd0`。未逐项记录设备场景。

该预览早于本分支与主线 `0764f10` 的集成。学校网页退场修复的独立真机反馈见[原验证记录](#学校网页退场闪现)。集成后复验课表导入、登录表单、原生登录、录播恢复、座位查询与考试页面 6 组 Flutter 测试，262 项通过。相对主线变更的 103 个 Dart 文件格式检查及文档链接检查通过。合并后的代码尚未单独实机验收，真实校方业务覆盖范围不变。

[PR #55](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/55) 首轮检查在导航顶栏渐变测试失败。本地复现当日合成课表不足一屏，最大滚动距离为 0。改用同一固定校时与每日六节课样本，保留原渐变距离和操作列表复用断言，并验证折叠切页前确实已滚动。仅调整测试，导航文件格式及静态分析通过，30 项通过、1 项着色器环境限制跳过。PR 与主线检查结果分别以对应提交的 GitHub Actions 为准。

## UI 专项第三批次

审核反馈复验：座位页恢复原地图和网格图标，保留 48dp 热区、选中语义与无坐标禁用提示。两个相关 Dart 文件格式和静态分析通过，`library_seat_queries` 101 项通过，已更新 C 组 6 对合成图。

2026-12-31，在 `00835ce` 基线上完成 06、08–20。保留今日页方案 B、默认五列与既有成绩骨架屏。用户已审核通过第三批次，包含下述验证结果及座位页图标调整。

- Flutter 3.47.9 主机检查。58 个变更 Dart 文件格式通过。`python -B scripts/check.py --changed --base 00835ce` 先核对 dry-run，再使用锁定 SDK 执行。全工程分析无问题，84 组默认 Flutter 测试 1050 通过、16 条件跳过、0 失败，2 组直连目录测试另有 25 通过。默认跳过项涉及单独启用的直连目录、抓图开关及主机不支持的着色器滤镜。70 项工具测试、5 组 Java、16 组 Node、文档、52 个离线 SVG 与合成样本检查通过。
- 回归覆盖周一选择和登录后手动导入、日期与课次、同名教师区分、考试缺值时跳转与返回不自动查询、预约取消关闭零写入、地图控件热区、直播手动登录及播放帮助、清理范围和更新状态。高对比度展开项用透明 Material 承载点击反馈。未改学校接口、凭据存储或应用版本。
- 仓库外隔离渲染前后各 30 张，中文字体，2 倍输出。对照页在本机文档目录 `XiaoXing-Pen/Batch3/index.html`，A–E 为 5 张分组长图。抽样包含 320dp 大字、360dp 时段与取消、390dp 浅深色和 400dp 直播。窄周表仍可能缩略长课名，可点日期查看完整列表。图形码和视频均用合成占位。
- 未构建 APK，未实测模拟器、真机 Impeller、TalkBack、横屏小窗与视频水印或真实校方服务。当前无可用 Stitch Loop 巡检工具，云端建议待复核。

## 今日首页方案 B

2026-12-31，基于 `32d040f` 修复时间线圆点偏上。旧版在普通课程行偏上 10dp，窄屏大字和长课名也能复现。调整后，已结束、进行中、未开始和单门长课名的中心坐标断言通过。复核 400dp 合成课表的 Flutter 渲染前后对照，首尾连线到圆点为止。两个改动 Dart 文件格式和静态分析通过，`today_focus`、`recording_badge`、`ui`、`course_interaction` 四组 40 项测试通过。未做设备验证，Stitch Loop 工具仍不可用。

2026-12-31，在 `4db420f` 上按 Pen 方案 B 调整今日页。使用 Flutter 3.47.9 和合成课表，修改前后均以 10 月 14 日 10:30 为固定时间，导出 400dp 浅色、深色、深色高对比度及 320dp 1.5 倍字号、2 倍字号高对比度的中文预览。对照页在仓库外，未引入课表或字体文件。

- 11 个改动 Dart 文件通过格式检查。`python scripts/check.py --changed --base HEAD` 以修改前的 `4db420f` 为基线，静态分析无问题。日期与星期分列后已更新跨日断言并复跑 27 个相关测试文件，425 通过、1 跳过、0 失败。主机不支持着色器滤镜，跳过底栏抬升透镜专项。
- 覆盖同排标题与大字回退、学期切换、语录刷新和高对比度、时间线与详情、录播角标及应用恢复。未运行 Android 模拟器、真机、TalkBack 或真实学校验证。当前客户端无 Stitch Loop 巡检工具，云端建议待复核。未合入、未发版。

## UI 专项第二批次（01–05）与零解释文案精简

2026-12-31，基于 `f81c388` 在分支 `zhihaorao8-web/audit-app-wide-ui` 完成第二批次（`01–05`）实施、零解释性文案精简、主机合成回归与修改前后高清视觉对比：

- **规范与静态检查**：同步更新 [DESIGN.md](../DESIGN.md#文案分级与合规零解释性文案原则) 与 [AGENTS.md](../AGENTS.md) 确立「零解释性文案原则」；31 个改动 Dart 文件 `dart format`、`dart analyze` 与全量 `flutter analyze --no-pub` 均零问题（退出 0）；`git diff --check` 与 `python -B scripts/check.py --changed --base f81c388 --dry-run` 均退出 0；`python -B scripts/check.py --module docs --module tooling` 通过（70/70 工具测试、全部本地路径与标题链接、图标与合成检查）。
- **主机 Flutter 合成回归**：锁定 Flutter 3.47.9 SDK 跑通 `check.py --changed --base f81c388` 覆盖的全部 55 组 Flutter 测试——36 组定向核心测试 **557 通过 / 9 跳过 / 0 失败**（含登录 `(i)` 与独立 `CustomSemanticsAction` 不误勾选保存、无规则隐藏标题仍保签到风险、教务手动查询与成绩骨架屏 A、预约零自动重发等断言），补跑 19 组消费方测试 **234/234 通过**；开启 `CAMPUS_DIRECT_CATALOG=true` 的 2 组直连目录测试 **25 通过**。跳过项仅为主机未开 `CAPTURE_PREVIEW` 与无 GPU Shader 滤镜。
- **修改前后合成视觉对照（仓库外）**：离线渲染 `f81c388` 与当前工作区共 25 组合成场景（真实中文字体 `msyh.ttc`，2.0× DPR），两轮生成并经视觉审查通过 5 张高清对照图（`compare-01-today.png` 至 `compare-05-reservation.png`，覆盖 320dp 1.5×/2.0×、360dp/390dp、浅深色与高对比度，0 阻断缺陷、零方块字/缺失图标/重叠截断），全部临时工作树与抓图脚本已清理，未入库。
- **范围边界与未验项**：`teaching_grade_skeleton.dart`、`app_icons.g.dart`、`liquid_glass.frag` 及凭据存储/校方协议均未改动；未构建 APK、未执行 Android 模拟器/真机 Impeller 与 TalkBack 实测，未访问真实学校，Stitch Loop 云端建议待复核。

## UI 专项第一批次公共底座与 320dp 顶栏

2026-12-30，基于 `a0de19c` 在分支 `zhihaorao8-web/audit-app-wide-ui` 完成第一批次（`F1–F5` 公共底座 + 320dp 大字公共顶栏）实现、视觉审阅微调与主机合成回归：

- **静态分析与脚本登记**：41 个改动/新增 Dart 文件 `dart format`、`dart analyze` 零问题（退出 0）；4 个新增单测（`app_semantic_colors_test`、`app_common_components_test`、`app_header_layout_test`、`adaptive_top_bar_test`）已登记至 `scripts/check_plan.py`；`python -B scripts/check.py --changed --base a0de19c --dry-run` 退出 0（`unassigned 0` / `missing 0`）；`python -B scripts/check.py --module docs --module tooling` 通过（70/70 工具测试、1,282+ 本地路径、477+ 标题链接、图标与合成检查）；`git diff --check` 退出 0；`mobile/lib/ui/` 内 `Color(0x...)` 清零。
- **主机 Flutter 合成回归**：使用锁定 Flutter 3.47.9 SDK 执行 18 组核心测试（326 通过、0 失败、2 跳过，为主机未开 `CAPTURE_PREVIEW` 与无 GPU Shader 滤镜）及 14 组受影响 UI/消费方测试（初跑定位并修复 `weekday_tabs_test`、`week_stack_test`、`campus_login_native_test` 后 79/79 全绿）；视觉审阅 4 项微调（`AppInfoDisclosure` 浅/深/高对比表面与描边、`AppToneColors.accent` 深色无容器成功绿 `#5EE0A8`、`AppHeaderLayout` 1.5× 4+2 均衡折行避孤字与折叠底距 12dp、`AppKeyValueGroup` 堆叠 4/12dp 层次）后复跑 7 组定向测试 172/172 全部通过。
- **修改前后合成视觉对照（仓库外）**：以隔离分离 worktree 离线渲染 `a0de19c` 与当前实现同组合成数据（真实中文字体 `msyh.ttc`），完成 3 张高清对照图（320dp 顶栏、窄屏边距/连续圆角/深色语义色、浅深高对比公共组件全景）两轮目视复验通过，临时 worktree 与抓图脚本均已清理。
- **范围边界与未验项**：保护待审项 `teaching_grade_skeleton.dart` / `teaching_grade_page.dart`、`app_icons.g.dart`、`liquid_glass.frag` 未改动；未构建 APK、未执行 Android 模拟器/真机 Impeller 与 TalkBack 实测，未访问真实学校，Stitch Loop 云端建议待复核。

## 课程成绩查询骨架屏

2026-12-30，基于 `58083c0`。在 `mobile/` 使用 `flutter test --no-pub` 运行 `teaching_grade_page`、`teaching_grade_session`、`teaching_exam_page`、`teaching_fitness_page`、`teaching_recovery` 和 `school_loading_view` 六组测试，61 项全部通过。五个改动 Dart 文件的格式检查、教务界面目录及相关参数和测试的定向静态分析通过。覆盖准备学期、单学期与全部学期、取消、结果替换、底栏切走、读屏语义、触控尺寸和停用动画。

使用隔离副本、中文测试字体和合成会话对照浅深色、320dp 大字及高对比减动效，验证查询失败后手动重试并收到空记录。缩短窄屏大字下的操作文案后，390dp 浅色与深色、320dp 1.5 倍和 2 倍字号四组全部学期样本的首张骨架与结果卡顶部均对齐。间隔 250ms 截帧，浅深色流光变化，减动效样本两帧相同。320dp 大字下原有顶栏标题可能被裁切或省略，本次未调整公共顶栏。未做 Android 构建、模拟器、真机或真实学校验收。Stitch Loop 工具不可用，云端建议待复核。

## 学校网页退场闪现

2026-12-31，基线 `58083c0`。在教务和图书馆官方页加载期间返回，再送达合成加载完成回调，修复前第 16 和 64 毫秒可见替身网页颜色，无回调的对照组保持遮挡。直播登录进入课堂中转页也能复现。普通教务登录成功和取消补登的对照未复现相同问题。

- 修复后执行 `python scripts/check.py --changed`，报告 `report-f7874b4a247e41c4996bbb0e0e038a9b.json`。文档及静态分析通过，默认 Flutter 39 文件 698 项通过、8 项跳过。课堂直取专项 25 项通过，单独计数。覆盖返回中途加载完成、直播中转、补登取消、图书馆离页、录播 WebVPN 二次认证及主动显示同一网页。
- 在隔离 Android 36.1 x86_64 模拟器，用独立 Debug 包运行应用主题、`CampusLoginContent` 和真实 Android WebView。测试网页禁网，使用本地纯绿色 HTML。首轮显式显示后再次隐藏，其余三轮全程隐藏。每轮退出前只创建一次 WebView，四次均能读取合成文档标记。
- 录屏解码 296 帧，以正文区域识别网页颜色。仅显式显示的连续 13 帧命中，四次返回均未检出绿色。独立入口验证了公共层和普通路由退出，未覆盖所有业务的 Android 路径、预测返回手势、物理设备或真实学校。Stitch Loop 工具不可用，云端建议待复核。
- 用户真机反馈。正常包名的 0.68（28）Debug 预览包对应修复提交 `0e51f45`，已核对签名和嵌入的源码标识。用户反馈真机测试未再发现网页闪现，同意合入 `main`。未逐项记录所测页面与返回方式，其他校方业务验收状态不变。

## 发布流程与 CI 分流精简

2026-12-30，基于 `main@d15c914` 在独立分支 `codex/streamline-release-flow` 落实发布流程精简（方案 A + 全部四项改造）：

- **CI 与选测去重**：[flutter.yml](../.github/workflows/flutter.yml) 取消 `main` push 的并发中断（防止纯文档合入取消在途代码检查）；[ci_plan.py](../scripts/ci_plan.py) 将常规双包预览收口到 `codex/release/*` 与显式 `workflow_dispatch(preview)`，`main` push 仅改 Markdown 及 `docs/showcase/*.svg|.png` 时只跑 `docs` 检查，代码改动跑全量 `quality` 且不默认编包。
- **纯版本递增与细粒度 L3**：[check_plan.py](../scripts/check_plan.py) 与 [check.py](../scripts/check.py) 将 `docs/showcase/*.svg|.png` 归入 `docs`，对经 Git diff 确认为纯版本号递增的 `AndroidManifest.xml` / `mobile/pubspec.yaml` 仅选 `tooling` 并输出 L4 提醒（其余变更保持 fail-closed 全量回退），按方法通道、原生媒体、R8 解析与更新验签拆分 Android L3 提示。
- **发布文档同步**：同步更新 [VERSIONING](VERSIONING.md)、[BUILD_VARIANTS](BUILD_VARIANTS.md)、[TESTING](TESTING.md) 与 [APP_UPDATE](APP_UPDATE.md)，明确功能阶段收尾默认不另打预览双包、候选期不提前改 `README` 公开徽标与展示图、发版收尾合并单 PR 回 `main`。保留 `verify_apks.py` 严禁跳过开关的安全边界。
- **本地验证与范围边界**：`python scripts/check.py --module tooling --module docs` 通过（70 项工具单元测试、1,279 个本地路径、471 个标题链接、图标与示例检查）；`python scripts/check.py --changed --base v0.67 --dry-run` 确认仅输出对应 L3（方法通道、原生媒体）与 L4，不再误报未改动的 R8 XLS；`git diff --check` 通过。未改动应用业务源码或版本号，未执行 APK 构建、模拟器、真机或学校验证；已合入 [main@7f16ebb](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52715586366)，主线检查通过。

## 0.68 发布验证

2026-12-30。按 [PR #52](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/52) 合入的发布流程复用[候选验证](#068-候选验证)中的原件。发布时没有重新构建双包。两份 APK 的最低系统均为 API 26，沿用兼容开发签名。

- GitHub 预发布 `v0.68` 指向 `aed895c24d9e3aaefa498e25e43cff765493bb87`。精确提交的 [quality 与 dual-preview](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52701649752) 成功。`verify_apks.py --kind release` 复核报告与归档逐字节相同，公开前后四份附件的大小和 SHA-256 均与[原件](releases/0.68.md#发布附件)一致。GitHub 发布时间为 `2026-12-30T09:07:51Z`。
- CNB 下载仓库 `v0.68` 指向该仓库的 `d0dbd03`。正常版、调试版匿名分段回读均为 206 + 206，完整摘要与原件相同。旧版两条清单验签序号均为 4。提交 `5c739ad` 同步切换两条清单至序号 5，匿名回读与本机签发文件逐字节一致，验签通过。
- 隔离 Android 模拟器从 0.67 正常版应用内发现 0.68，退后台暂停并保留 8% 进度，继续下载后校验通过。系统授权后再次确认安装，升级后首次安装时间不变，版本码 28，设备 APK 摘要和发布原件一致。0.68 正常版、调试版分别手动检查均显示「当前已是最新版本」。调试版未单独做线上跨版下载升级。
- 仅覆盖发布机当前网络和隔离模拟器，未测多运营商、物理设备或真实学校。真机登录、短信切换、关闭重开及自然失效恢复暂缓。Stitch Loop 云端建议待复核。

## 0.68 候选验证

2026-12-30。候选分支 `codex/release/0.68` 基于 [main@a79be8f](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52697987945)。根 Manifest 调整至 0.68（28），同步 Flutter 0.68.0+28。[发布说明](releases/0.68.md)。

- 基线全量宿主检查、quality 和 dual-preview 通过。已核对 0.67 四份附件的大小和摘要，CNB 两条线上清单均与留存文件一致，验签通过，序号均为 4。未改动公开附件或清单。
- 调整版本后本地 `scripts/check.py --all` 通过。静态分析无问题，工具测试 63 项、Java 5 组、Node 16 组通过。Flutter 默认 1,017 项通过、16 项跳过，直取专项 25 项通过，分组不累加。报告 `report-99b59f46fb5745fda2f928b736c6d89d.json`。
- 冻结提交 `aed895c24d9e3aaefa498e25e43cff765493bb87` 已推送，[精确 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52701649752) 的 quality 和 dual-preview 均通过。CI 预览包未用作候选附件。
- 全新离线 Android 16 x86_64 模拟器执行 `school_adapter_test.dart`，开启隔离退出用例，4 项通过。覆盖方法通道、Keystore 跨业务占用与确认、撤销和清理、合成 WebView 表单以及课表解析。首次启动 Gradle 时临时代理参数中的竖线被 Windows 批处理解释为管道，移除该参数后通过，未修改构建配置。
- 首次原生媒体测试中模拟器进程崩溃，ADB 中断，无有效结论。切换至宿主 GPU 并关闭模拟器 Vulkan 后，`check_native_media.py --offline` 复验 16/16 通过，报告 `build/native-media-summary.json`。重新生成 Release 配置，隔离 `connectedReleaseAndroidTest` 通过合成二进制 XLS 的教师、周次及节次断言（1/1）。均未使用真实学校数据。
- 隔离测试后在干净候选提交执行 `build_flutter_previews.ps1 -Kind release`，顺序重建正常包名 `cn.bucm.campus_schedule` 的 Debug 和 Release。构建前后核对 CI。版本、源码标识、0.67 兼容证书、三种 ABI 引擎、正式更新配置、许可及公开资产、测试素材排除、ZIP 和 SHA-256 均通过。原件目录 `build/flutter-previews/aed895c2-630d4a8126084aa89ac48b4e6327ba40/`，见[附件摘要](releases/0.68.md#发布附件)。
- 两次从空白安装状态分别安装经核验的 0.67 同类型原包，设置深色偏好，再用 `adb install -r` 原地升级到 0.68。两组安装前后均校验版本和设备 APK 摘要，首次安装时间与深色设置保留。项目信息显示 0.68，只有 Debug 显示测试诊断入口。模拟器已关闭。
- 候选期未访问学校，未验证物理设备。后续线上应用内升级与清单切换结果见[发布验证](#068-发布验证)。

### 0.68 项目文档与合入范围

在 [PR #51](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/51) 中，Antigravity 更新项目主页、开发进度、登录要求、验证概览和候选说明，随后同步 README 徽标及四份深浅色 SVG。Codex 对照登录指南、历史样本和候选证据复核。相对冻结提交 `aed895c` 仅有 Markdown 和文档展示图变更，0.67 的四个 APK 下载地址保持不变。

四份 SVG 的 XML 解析、深浅色文字一致性、图形路径比对和离线渲染检查通过。图中性能指标来自 0.63 与 0.66 历史样本。文档检查通过（1,271 个本地路径、471 个标题链接），`git diff --check` 通过。候选验证结果仅对应原件，合并后的集成检查另以主线 CI 为准。

## 文档管理与知识沉淀规范优化

2026-12-30，基于 `8759a91` 建立 [DOCUMENTATION_STANDARDS](DOCUMENTATION_STANDARDS.md) 作为文档治理与知识沉淀的单一规范，明确单一真相源（SSOT）+ 链接引用、新功能 5 阶段文档同步门禁、模块维护指南（`docs/<MODULE>.md`）与调研决策报告（`docs/research/<TOPIC>.md`）精简模板，以及按经验性质分流沉淀的去向表，同步接入 [AGENTS](../AGENTS.md)、[PROJECT_MANAGEMENT](PROJECT_MANAGEMENT.md)、[PR 模板](../.github/PULL_REQUEST_TEMPLATE.md)、[README](../README.md#文档索引) 与 [MAINTENANCE_PLAN](MAINTENANCE_PLAN.md)。

- **本地验证与范围边界**：`python scripts/check.py --module docs`（1,246 个本地路径、456 个标题链接）与 `git diff --check` 通过。仅文档与 PR 模板修改，未改动应用代码、构建配置或版本，未执行 Flutter/Android 构建、模拟器、真机或学校验证。当前会话未提供 Stitch Loop 查询工具，云端建议待复核。

## 模块维护文档审查与校准

2026-12-30，以主线 `c34ce36` 为基线对照全仓模块（161 个 Dart 文件、17 个 Android 宿主 Java 类、7 个共享 Java 核心、16 份网页脚本、8 个着色器与测试清单）完成文档校准，未修改应用代码、认证策略或版本。

- **规则对齐与模块协议补齐**：对齐 [ARCHITECTURE_STANDARDS](ARCHITECTURE_STANDARDS.md)、[FLUTTER](FLUTTER.md) 与 [README](../README.md) 中关于教务前台恢复单独授权的边界；新增 [LIBRARY](LIBRARY.md) 集中记录图书馆 `/ic-web/*` 读写脚本契约、无头 WebView 生命周期与写后查单回归；补全 [ARCHITECTURE](ARCHITECTURE.md) 的配置表（`update_config.dart` 与 `network_policy.dart` 范围）、缺失脚本/文件索引、Android 五通道方法职责、正确集成测试路径与 `c34ce36` 超千行文件清单；补录 [TEST_DIAGNOSTICS](TEST_DIAGNOSTICS.md) 缺失的 3 项录播读取诊断事件，更新 [TEACHING_QUERIES](research/TEACHING_QUERIES.md) 现行入口注记。
- **基线同步与归档整理**：同步 [PROJECT_BRIEF](PROJECT_BRIEF.md)、[README](../README.md) 及 4 份 Showcase SVG 至 `v0.67 / code27`，修正 [APP_UPDATE](APP_UPDATE.md)、[PLAYER](PLAYER.md)、[THIRD_PARTY](THIRD_PARTY.md)、[MAINTENANCE_PLAN](MAINTENANCE_PLAN.md) 与 [ARCHITECTURE_PLAN](ARCHITECTURE_PLAN.md) 中的过时指向；将已合入发布的 5 项阶段从 [DEVELOPMENT_PLAN](DEVELOPMENT_PLAN.md) 原文归档至 [DEVELOPMENT_PLAN_HISTORY](archive/DEVELOPMENT_PLAN_HISTORY.md) 并更新 [归档索引](archive/INDEX.md) 与 [STITCH_LOOP](STITCH_LOOP.md) 链接。
- **本地验证与范围边界**：`python scripts/check.py --module docs`（1,176 个本地路径、449 个标题链接）与 `git diff --check` 通过；`python scripts/check.py --changed --base origin/main --dry-run` 因包含 4 份 `docs/showcase/*.svg` 展示图按规则保守回退至全量宿主计划（应用源码、配置与测试均零改动）。仅执行文档链接与差异核对，未运行 Flutter/Android 构建、模拟器、真机或学校验证。当前会话未提供 Stitch Loop 查询工具，云端建议待复核。

## 直播维护文档核对

2026-12-30，对照 `f202c87` 和 `897a766` 整理[直播故障定位](CLASSROOM.md#直播故障定位)。`node tests/classroom-live-test.cjs`、`python scripts/check.py --module docs` 和 `git diff --check` 通过。仅复核既有实播记录，本次未访问学校、运行设备或重测 Flutter。当前会话未提供 Stitch Loop 查询工具，相关建议待复核。

## 校园登录专项文档

2026-12-30。以 `70e7d53` 的集成实现为依据，核对登录协调、前台补登、教务授权、原业务恢复与退出清理，整理[技术指南](CAMPUS_LOGIN.md)。将 R0–R7、同类项目对照、历史会话样本和离线实验汇入[调研与技术决策](research/CAMPUS_LOGIN_RESEARCH.md)。仅维护文档，未重新运行应用、访问设备或学校。既有 S3 现场未验项保持不变。

## 校园登录 V2 计划切换

2026-12-30 [S1](DEVELOPMENT_PLAN.md#s1-主线整合与能力确认) 开工。GitHub 分支引用与本地比对一致。共同祖先 `0b53669`，`git rev-list --left-right --count 4c1f82e...9659179` 为 26 / 60。两侧相对祖先的改动有 32 个共同路径，含 12 个生产文件。Orca 独立工作树起点为 `9659179`。未提供 Stitch Loop 查询工具，云端建议及分析基线待复核。

| 对照项 | 主线现有能力 | S1 处理与验收边界 |
|---|---|---|
| 登录与加密保存 | 原生表单、短信分步提示、Keystore | 保留主线提示与验证条件，整合单一登录流程、取消保护和已验证保存的队列处理 |
| 补登与教务 | 默认关闭的独立授权、撤销及账号绑定 | 按用户决定保留，叠加同一凭据跨业务单次占用。通用登录、课表、设置、WebVPN 和直播零读取，教务不自动查成绩等数据 |
| 课表和设置退出 | 手动刷新、退出清理并保留离线课表 | 复用主线，回跳后由本人再次刷新，退出后旧回执无效 |
| 录播目录 | 页面读取限时、通知合并 | 对齐直连入口、失败分类、原课程恢复与权限复验，保留已有超时保护 |
| 直播 | 课堂专用 HTTPS 认证、场次恢复和媒体白名单 | 保留主线手动认证及播放边界，避免录播路径覆盖 |
| 图书馆 | 预约与取消、查单、座位图 | 整合会话复用与前台恢复，写操作中断仅查单，保持主线座位图 |

以上为整合决策，回归结果分项记录。来源分支 P4.2 仅有短期同入口样本，P4.3 通用登录后图书馆多一次点击、教务反向未判定、录播首次自动导入仅单次成功。保留这些限制，不重启原生落盘实验或接入登录成功显式 flush。

### S1 登录凭据与教务

2026-12-30，在 `b74e6cd` 上整合 `4c1f82e` 的登录业务及界面。保留主线的教务授权、短信分步反馈及直播手动登录。验证提交后撤销教务授权时，旧确认不能解除暂停。会话失效可返回重新登录，普通错误可在页内重试。

- `python scripts/check.py --changed --base origin/main --dry-run` 提示跨模块影响。按[测试说明](TESTING.md)单跑 CredentialRecoveryTest、test_teaching_consent.py、test_debug_flows.py、campus-sms-test.cjs 通过。Android 36 与本机匹配的 Flutter embedding 下，四个原生凭据及授权类通过 javac 编译。未运行 Android 设备测试。
- `mobile` 下 `flutter analyze --no-pub` 通过。Flutter 合成测试覆盖 campus_login_contract、campus_login_native、campus_login_save_queue、teaching_recovery、teaching_consent_settings、三项教务页面、schedule_import、classroom_live_entry、library_seat_queries 和 classroom_recovery_page。首轮 254 通过、38 失败均在 campus_login_native。并发测试未等登录路由入场就取上下文，修正测试等待后该文件 62 项全部通过。Antigravity 另验 settings 与 campus_login_forms 共 51 项通过。
- 本项未实测学校、Android Keystore 或设备，不推断会话时长。文档起点 `b74e6cd` 远端检查通过，仅代表该次文档提交。

### S1 图书馆复用与查单

2026-12-30，起点 `530c6a4`。对照 `4c1f82e`，整合图书馆认证挑战分类、前台恢复和中断查单。保留主线高对比度座位图及其回归，不重试预约或取消写入。

- `python scripts/prepare_flutter.py` 同步公共资产，`python scripts/check.py --changed --base HEAD --dry-run` 复核影响范围。Node 运行 `library-seat-read-test.cjs` 9 项、`library-seat-write-test.cjs` 12 项通过。
- Antigravity 在 `mobile` 运行 Flutter 合成测试 library_seat_queries、library_seat_reuse、library_seat_navigation、restricted_webview，回执与日志均为 144 项通过。核对两个界面文件与来源一致，主线两项高对比度用例仍在。总协调执行 `flutter analyze --no-pub` 和文档检查通过。未启动设备或访问学校，未判定通用登录后的实际点击次数。

### S1 课堂整合与阶段复核

2026-12-30，课堂分项起点 `c15c35f`，比较基线 `9659179`。保留主线的读取次数限制、轮询合并、直取期间认证探测和直播专用手动认证。手选与自动直连统一从课堂 `/cc/` 进入，明确没有入口时复核当前页面后仅恢复一次。中断丢弃未完成分页，点播重验原课时权限。普通 HTML、JSON、403 或网络错误不当作登录失效。直播仍按四个节点逐跳检查 HTTPS、端口和路径。

- Antigravity 运行 classroom_recovery_page、classroom_coordinator 和 classroom_live_entry，合成测试 67 项通过。总协调另验 ClassroomMediaTest 和课堂入口、目录、直取、桥接、直播及播放器脚本，均通过。未导入持久化实验、旧交接或研究材料。
- 先执行 `python scripts/check.py --changed --base origin/main --dry-run`。共享原生凭据类触发全部主机检查，执行同一选择并指定本地 `--flutter`。本机报告 `report-d99760c7850040099d6c9946ac7f1fc2.json` 的 29 步退出码均为 0。工具测试 63 项、Java 5 组、Node 16 组、文档、资产、合成样例和 Flutter 静态分析通过。默认 Flutter 80 个测试文件，1,017 项通过、16 项跳过。开启 `CAMPUS_DIRECT_CATALOG=true` 的两文件专项 25 项通过。两组有重合，不相加。未执行截图采集，宿主不支持的着色器场景不计通过。
- 本阶段 `b74e6cd` 文档 CI 通过。`530c6a4` 登录提交的 CI 在后续推送后取消；包含该项的 `c15c35f` 图书馆提交质量检查通过，双包预览跳过。收尾提交的独立分支同步及 CI 以其实际 SHA 和 GitHub 回执为准。当前会话无 Stitch Loop 查询接口，相关云端建议仍待复核。
- 遗留体验问题和验证缺口包括通用登录后图书馆多一次点击、教务反向复用未判定、首次录播目录导入样本有限、正常重开和自然失效后的重复验证及等待情况未复核。仅记录，未进入 S2。未运行模拟器、真机或学校网络验收，未构建、安装或发布 APK，未验证跨天体验。

### S2 日常登录体验

2026-12-30。用户授权 S2、S3 连续执行，三阶段统一审核。起点 [S1 收尾 0729ff9](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52664712464) 的 quality 通过，dual-preview 跳过。仅图书馆发现需要改动的已知日常问题。DeepSeek Flash 只读核对其余路径，未发现其他可确认的普通缺陷。

| 项目 | 正常路径及必要安全回归 | 本轮未覆盖 |
|---|---|---|
| S2-1 | 旧版在复用前检查已保存凭据，未保存时需多点一次。现在前台目录、座位读取遇认证挑战先复用 CAS，成功后自动恢复原读。合成用例确认未保存也能零点击、零凭据检查、不弹登录页。仅明确需要认证才查补登资格，无资格等待手动。教务复用只准备学期，录播进入目录。 | 真实跨业务会话、学校目录完整性 |
| S2-2 | 复用期间只显示原进度条。单文档不重复探测，失败可重试，网络错误和禁止访问不触发补登。录播读取限时、保留原目录及恢复重试沿用现有实现。 | 首屏耗时及校方响应，未把 1–3 秒参考值视为实测 |
| S2-3 | 合成凭据文件重新读盘仍保持暂停，重复确认和旧授权失效。仅授权的前台恢复提交一次，短信由本人完成，失败不循环。未改落盘策略。 | Android Keystore、进程重启及自然失效后的真实提示次数 |
| S2-4 | 覆盖原录播任务和权限复验、图书馆短信后续读、预约和取消中断只查单。教务不自动查数据，课表保留回跳后再点刷新。退出、切页或后台中断复用后丢弃迟到结果。 | 真实短信应用切换、首次导入和自然跨天 |

- Antigravity 在 mobile 下运行 library_seat_queries、library_seat_reuse、library_seat_navigation 与 restricted_webview，共 144 项通过。总协调复核差异及日志。运行 `python scripts/check.py --flow auth-recovery` 并指定本地 Flutter，静态分析通过，默认测试 251 项通过，目录直取专项 25 项通过。报告 `report-1f6b9ef882b04f5b89e674de15ada679.json`。各组不累加。
- 单独执行 CredentialRecoveryTest、test_teaching_consent.py、campus-sms、classroom-entry、recording-api、图书馆读 9 项与写 12 项合成检查，均通过。未启动设备、访问学校或重启历史实验。当前没有 Stitch Loop 查询工具，云端建议待复核。

### S3 集成检查与日常验收

2026-12-30。应用源码为 `70e7d532c4cdf6e0967a34a71163b1482939c19b`，版本 0.67（27）。[该提交的 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52667613749) quality 通过，工作分支按规则跳过 dual-preview。收尾提交只更新文档，远端检查以其实际 SHA 为准。

- 本机 `python scripts/check.py --all` 使用固定 Flutter SDK，报告 `report-41d25e2c68fa4fa59280fea08a6c4239.json` 共 29 步全部通过。含静态分析、文档、工具测试 63 项、Java 5 组、Node 16 组、图标与合成样例。Flutter 默认 80 文件共 1,017 项通过、16 项跳过。开启直取的两文件专项 25 项通过，不与默认结果累加。未将跳过的预览、宿主受限场景计入通过数。
- 本机 Gradle 默认代理拒绝连接，改为临时离线配置后 Debug 成功，Release 的 AndroidX 依赖未能离线解析。仅在本轮临时 Gradle 配置使用 Windows 当前代理，按[双包流程](BUILD_VARIANTS.md#可复用的双包与只读核验)重新顺序构建。 两包均通过 `verify_apks.py`，正常包名 `cn.bucm.campus_schedule`，内嵌源码与上述 SHA 完全一致，签名匹配项目配置。Release 已执行 R8。模式、三种 ABI 的引擎、公开资产、许可、更新配置隔离和 ZIP 完整性检查通过。
- 本地预览目录 `build/flutter-previews/70e7d532-053389124d5144a5b9f4c5d9e837cf79/`。同目录含 `build-metadata.json` 与 `SHA256SUMS.txt`。按 Windows 换行读取后重新计算，两包均匹配。未上传 APK，未改版，预览包没有正式更新配置。

| 预览包 | 字节 | SHA-256 |
|---|---:|---|
| Debug | 185056769 | `793cb46113de2ffe70b486124a1f3a12885b1f23047dade7b7c0176c0db2ba08` |
| Release | 71498432 | `7d1c2709934e49ae1d34f93696a49060aee46bed7d56900fc30935e77185f91d` |

**现场未验。** 本轮没有设备或学校访问授权。未安装、未测试 Android Keystore、真实 WebView 会话、R8 下的 XLS 运行、媒体播放及实际网络耗时。单台物理手机正常包的首次登录、教务准备、图书馆免多点、课表导入后取得录播来源、关闭重开、短信切换、自然失效及独立环境退出清理均未覆盖。旧样本和合成测试不代替现场结论。

建议日常使用 3–7 天，仅统计手输账密、短信验证、多余登录提示、长时间等待和恢复失败次数。五项均未观察，不能填零。不制造失效、不定时采样、不保留敏感数据。Stitch Loop 本次不可用，云端建议待复核。待用户统一审核，未转正常维护、未合入或发布。

后续进展见 [PR #47](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/47) 和 [0.68 候选验证](#068-候选验证)。S1–S3 已于同日合入 `main@897a766`，现场与日常观察仍待验证。

## 当前总览

### 开发会话交接阶段三

2026-12-27，起点 `827e24b`（阶段一 `08f6237` 与阶段二 `827e24b` 均已审核通过）。本次落实用户确认的[Orca 自动新开会话交接](PROJECT_MANAGEMENT.md#orca-自动新开会话交接)规范（覆盖阶段收尾推送后自动打开只读待审新窗口，以及中途上下文过长或切模块时先停写落盘交接再自动换新窗），同步更新 [AGENTS](../AGENTS.md)、[DEVELOPMENT_PLAN_HISTORY](archive/DEVELOPMENT_PLAN_HISTORY.md#开发会话与上下文用量) 与 [HANDOFF](HANDOFF.md)，不改应用代码或认证策略。开工时会话未提供 Stitch Loop 查询工具，云端建议与分析基线待复核。阶段三交付 `2cc7134` 已审核通过，用户已授权三阶段成果合入 `main`。

- **Orca 真实接续实测。** 本机 Orca `1.4.323`（工作区 `9e7d8f10-bb83-41e8-b8de-5948fb776990::C:/Users/muzhi/orca/workspaces/studentsAPP/jawfish`，已安装默认代理 `codex`）实测执行 `orca agent launch --agent codex --worktree current --surface chat --prompt '<只读接续实测>' --json`：回执 `ok=true`、`outcome.kind=structured`、`sessionId=088efa32-57f2-4d1f-8aaf-3836a997ac6d`、`prompt.outcome=journaled`。通过 `orca agent read` 回读确认新会话单轮结束（`state=done`），在不带原会话历史的前提下准确识别分支、`HEAD=827e24b`、工作区 5 份未提交改动、阶段一/二已审与阶段三待审状态，明确拒绝仅凭“继续”合入 `main` 或在只读待审模式下再次调用 `orca agent launch`，未修改任何文件。
- **上下文与用量对照口径。** 经三阶段整理后，四份核心活跃文档合计 UTF-8 体积由 529,539 B 降至约 104 KB（约 -80%），其中 `STATUS.md` 约 38 KB、`DEVELOPMENT_PLAN.md` 15.8 KB；只读接手最小样本（`HANDOFF.md` + `DEVELOPMENT_PLAN.md` 前 15 行 + `STATUS.md` 前 30 行）约 9.2 KB，新开 Orca 会话从 0 历史对话启动，避免长会话逐轮重传旧历史。已核对 `orca --help`，本机与 Orca CLI 不提供账户级剩余额度、计费或跨会话总消耗接口，实际账户额度节省比例需由用户结合后续多阶段开发与账户账单自行观察。
- **本地验证与收尾动作。** `python scripts/check.py --module docs`（958 个本地路径、384 个标题链接）、`python scripts/check.py --changed --base origin/main --dry-run`（仅命中 `docs` 模块）与 `git diff --check` 均通过。提交推送后将按新规范在当前工作区自动启动一次带 `--focus` 的只读待审新会话并停止旧会话。未进行应用构建、模拟器或真机/学校验收。

### 开发会话交接阶段二

2026-12-27，起点 `08f6237`（阶段一已审核通过）。本次仅精简核心活跃文档、原文归档历史记录并建立归档索引，未改应用代码、认证策略或开展用量统计。开工时会话未提供 Stitch Loop 查询工具，云端建议与分析基线待复核。

- **归档范围与无损核验。** 将 `STATUS.md` 中 0.66 发布验证之前的历史分阶段记录按版本区间原文迁入 `docs/archive/STATUS_*.md`（5 份，53–110 KB/份）；将 `DEVELOPMENT_PLAN.md` 中已合入发布的里程碑明细原文迁入 [DEVELOPMENT_PLAN_HISTORY](archive/DEVELOPMENT_PLAN_HISTORY.md)，保留活跃待办、`当前基线`、简明[轻新课堂直播](DEVELOPMENT_PLAN.md#轻新课堂直播)真机待验入口与`独立待验与待确认事项`（同步修正已合入的 AO-1–AO-7 状态表述）。新建[归档总索引](archive/INDEX.md)，并在[README](../README.md#文档索引)、[项目管理](PROJECT_MANAGEMENT.md#文档与证据分工)与[维护台账](MAINTENANCE_PLAN.md#文档定位与后续整理规则)登记归档边界。对照 `HEAD` 脚本核验：`STATUS.md` 原 209 项标题、92 个 SHA-256、55 个 40 位 SHA、215 个短 SHA、77 条外链、33 个日期均为 0 丢失；`DEVELOPMENT_PLAN.md` 原 20 项标题、46 个短 SHA、25 条外链均为 0 丢失。
- **体积对比。** 四份核心活跃文档合计 UTF-8 体积由 529,539 B 降至约 99.6 KB（约 -81.2%）：`STATUS.md` 由 439,068 B 降至约 35.8 KB（-91.8%），`DEVELOPMENT_PLAN.md` 由 42,880 B 降至 15,422 B（-64.0%）。此数为文件体积变化，不代表实际账户额度节省比例。
- **本地检查与独立复核。** `python scripts/check.py --module docs`（946 个本地路径、376 个标题链接）、`python scripts/check.py --changed --base origin/main --dry-run`（仅命中 `docs` 模块）与 `git diff --check` 均通过。无原对话只读复核（`deepseek-official / deepseek-flash`，只读 `reviewer` 角色）确认分支、基线 `08f6237`、阶段一已审/阶段二待审/阶段三未授权边界，判定仅凭“继续”不可进入阶段三，并通过 [归档总索引](archive/INDEX.md) 抽查定位 `0.65 发布验证` 与 `R14` 摘要（`d20c1dc5bd45`）均与原 `HEAD` 一致；并已采纳其建议在快速定位表补充 `R1–R14 本机测试包身份` 直达锚点。未进行 Orca 自动接续、实际账户用量测量或应用/设备验收。

### 开发会话交接阶段一

2026-12-27，起点 `8fa1038`。本次仅调整开工、按需读取和交接文档，复用[分阶段审核流程](PROJECT_MANAGEMENT.md#每个分项的固定顺序)。开工时未提供 Stitch Loop 查询工具，云端建议与分析基线待复核。未改应用、拆分历史记录或测量账户用量。

- **接手演练。** 无原对话的只读任务（`deepseek-official / deepseek-flash`）从工作区识别出分支、起点、阶段一范围和待审核状态，未把“继续”或未提交内容视为授权或推送凭据。分支不符时先重建状态。复核发现其另报的 296 项为索引 LF、工作区 CRLF，Git 仅列出本项 6 份修改和 1 份新增。已补充只读检索停止条件。
- **本地验证。** `python scripts/check.py --module docs` 与 `git diff --check` 通过。以维护说明、交接、开工与分工要求、需求授权和数据保护、当前计划与证据小节为样本，UTF-8 文本约 28 KB。此数只描述选段大小，未计入工具调用或模型用量。未进行 Orca 自动接续或应用验收。

### 2026-12-22 协作接入阶段 6

阶段 5 已审核通过。基线 `26a4374`。本次仅启用[每周巡检](STITCH_LOOP.md#每周巡检)并评估协作效果，不改应用或 Loop 配置。阶段 6 交付 `2aa77c6` 已审核通过，用户已授权六阶段成果合入 main。

**调度核验。** 在 Orca 核对无同类任务后，先禁用创建，再逐项核对并启用。回读确认使用本机现有项目工作区、Codex 独立终端，时区 `Asia/Shanghai`，每周五 18:00，首次计划为 2026-12-25 18:00。下方为手动试算，截至 12 月 22 日，尚未验证定时唤起、无人值守网络访问和报告交付。

**首期汇总。** 本次沿用系统代理只读查询已注册的 Loop MCP。仓库唯一匹配，六项均未阻塞，仅生成建议。列表完整，48 个不同标识均为活动状态，创建和最后实质更新时间均落在本周统计窗口内（北京时间 12 月 22 日 14:22 至 16:20）。两个时间口径重叠。云端未注明分析分支或 SHA，无法确认覆盖 `26a4374`。

| 专项 | P1 | P2 | P3 | 活动合计 |
|---|---:|---:|---:|---:|
| 应用性能 | 0 | 10 | 0 | 10 |
| 安全与隐私 | 0 | 0 | 0 | 0 |
| 无障碍与适配 | 4 | 4 | 0 | 8 |
| 资源与续航 | 2 | 7 | 2 | 11 |
| 架构与可维护性 | 1 | 9 | 0 | 10 |
| 业务可靠性 | 3 | 6 | 0 | 9 |
| 合计 | 10 | 36 | 2 | 48 |

- **新增与重复。** 相对[首批 18 条](research/STITCH_LOOP_REVIEW.md)新增 30 条（6 P1、22 P2、2 P3），原 18 条保留。与阶段 5 最终推送后逐条比对，新增、移除、变更均为 0。性能 03 和资源专项都提到录播暂停后的 400 ms 状态轮询，合并跟踪，最高原等级 P1。进度保存使用独立定时器，另行核验。原始条数不能直接当作独立缺陷数。
- **已验证解决。** 本轮试点整条关闭 0 项。首批 15 的五态辨识已按[阶段 5 证据](#2026-12-22-协作接入阶段-5)完成局部修复（`ad9ab22`、`26a4374`）。统一视觉策略的另一条线索帮助发现应用内对比度入口遗漏。焦点跟随、真机读屏等仍待验。
- **未解高优先级。** 首批项目 P1 仍跟踪 15 的剩余范围和 16 的星期栏键盘可达性。新增云端 P1 涉及课表写入隔离、录播与进度清理、预约读写并发、录播准备退后台、暂停轮询、受限 WebView 配置差异，均需按触发条件复核。安全专项无条目不代表安全验证通过。
- **误报与反证。** 首批 14 的“所有模块都缺少播报”与现有语义标记不符。18 的禁用自动填充符合已确认隐私约束，输入标签仍需单独验证。详见[逐项复核](research/STITCH_LOOP_REVIEW.md#界面与无障碍)。
- **下周建议。** 优先用合成乱序回包核对过期查询能否干扰预约写入，再检查登出失败后的本地数据隔离，另以键盘合成操作验证星期栏。均未开工。

**协作效果。** 启动本机 Harness 后，新连接的 DSH Adapter 0.2.34 返回官方 `deepseek-flash` 任务完成，脱敏计数与本地核算一致。Codex 保留跨专项重叠中的独立子项。试点中 Loop 提供线索，Antigravity 实现界面，Codex 用旧版失败与新版通过的测试确认改进。现有样本仅支持评估这一项，尚不足以推算总体命中率或节省工时。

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
| 最新公开发布 | Android 预发布 **小杏er `0.68 / code28`**（`v0.68@aed895c`）。[GitHub](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.68) · [CNB](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.68) · [精确提交 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52701649752) · [发布验证](#068-发布验证) |
| 上一公开发布 | [小杏er 0.67（27）](releases/0.67.md) · [发布验证](#067-发布验证) |
| 0.64 的主线起点 | `main@a44b0fc` 包含 Glisse 液态玻璃底栏和轻新课堂直播。[PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31) · [PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32) |
| 0.63 的主线起点 | `main@6f0451b` 已合入首轮及第二轮性能优化，包含既有的自选底栏、代码结构整理及教务顶栏调整。[PR #28](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/28) · [PR #29](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/29) |
| 分支保护与签发 | GitHub `main` 已启用分支保护（`protected=true`，强制 `quality` 检查通过）；正式生产签名与后续发布待用户对应授权 |

## 0.67 发布验证

2026-12-28，用户反馈本轮 0.66 真机测试包通过，授权合入主线并发布新版。未单列听音、断网恢复、自然下播等项目的实测结论。集成基线为 `f409973` 与 `d2c5119`，直播认证不读取已保存账密，教务恢复继续传递查询授权。正式双包均已核验，详见[附件清单](releases/0.67.md)。

- [PR #45](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/45) 合入后，主线 `f202c87` 与候选 `27aff84` 文件树一致。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52253995630) 的 quality 和 dual-preview 均通过。本地全量分析通过，Flutter 默认 863 通过、16 跳过，直取 24 通过。隔离 Android 原生媒体 16 项和压缩版 XLS 解析 1 项通过，随后重建正常包名双包。
- GitHub 草稿及公开后四份附件的字节数和摘要均匹配本地。CNB 双包在本机网络匿名分段下载（各 206 + 206），摘要匹配后才切换清单。Release 与 Debug 的序号均从 3 升至 4，匿名回读与签发文件逐字节一致，验签通过。
- 两个隔离模拟器分别从 0.66 同类型原包覆盖至 0.67，首次安装时间、深色主题保留，安装摘要匹配。切换前新版拒绝旧目标，切换后两包手动检查均显示「当前已是最新版本」。
- 另一隔离模拟器从 0.66 正常版应用内发现新版，退后台后保留 67% 进度，继续下载并通过校验。系统授权后再次确认，完成系统覆盖安装，版本、摘要和首次安装时间核对通过，测试安装授权已恢复。未覆盖物理真机应用内升级、调试版应用内完整下载、其他网络或 0.67 发布包完整课时实播。

## 模拟器校方实播复测

2026-12-28，Android API 36 模拟器现装 0.66/code26 x64 Debug 的 SHA-256 与[三项联合验收包](#直播三项联合验收)一致，未重装或清除数据。仅验证本人当日一场有权访问的真实直播。

- 首次显示「课程中心加载失败」，重试后进入登录页。本人完成认证后显示「可进入直播」。首次失败的具体原因未确定。
- 两次进入均显示「正在直播」，应用进程有两路 H.264、一路 AAC 解码和一路活动音频。验证 PPT 与教师画面互换、横屏全屏和返回竖屏、回到实时。关闭小窗后视频解码器从两路降至一路，恢复后回到两路。暂停时活动音频归零，恢复后回到一路。
- 首次返回课程页后，重新查询时一度无法从系统无障碍树读取应用控件，未能确认当时的页面状态。冷重启应用后无需重新登录，查询、重新查询及再次进入直播均成功。
- 返回课程页或切至后台后，应用的活动音频和解码器均归零。回前台未自动续播，返回课程页手动查询后再次就绪。
- 依据应用状态和系统媒体计数验收。未核实实际分配的节点、画面同步误差或人工听感，未做断网恢复、自然下播及物理真机测试。

## 直播三项联合验收

2026-12-21，第三项已审核通过。在 Android API 36 模拟器用 `adb install -r` 覆盖安装第三项提交前构建的正常包名 0.66/code26 x64 Debug。安装前核对原包为[会话恢复版本](#直播课堂会话恢复)，安装后设备 APK 与本地验收包的 SHA-256 均为 `72e5f2c923bf8a5bcba89cb8eec05af5fcadf300784d0019f24ee046dfdf8cc8`。冷启动成功，原课表仍可用。

- **校方查询。** 从今日页进入最近一节已结束课程，首次查询和重新查询均显示「本节直播已结束」。官方课程中心加载出已结束场次，未复现跳转拦截。返回课程、切至录播再切回直播仍显示已结束，返回今日页正常，全程未要求重新登录。
- **宿主联合回归。** 以三项修改共同基线 `344fa89` 执行 `scripts/check.py --changed --base 344fa89`，28 步通过。含直播节点与跨节点重定向、直播面板和播放器交互测试。Flutter 默认组 837 项通过、16 项跳过，直取组 24 项通过。
- **隔离模拟器。** 在 `0816d48` 复跑原生合成媒体检查，16 项全部通过，无跳过。覆盖双路校时与退避、布局切换、音频移交、故障重试、权限终止、清单关闭和录播回归。核对源码与合成素材摘要，独立测试包已移除，原应用仍在今日页，安装摘要不变。
- **构建标记。** 验收包保存在本地 `build/acceptance/0816d48/app-debug.apk`。隔离测试后恢复普通 Debug 构建时工作树仅有验收文档变更。逐项比对两个 APK，解压后仅 `resources.arsc` 不同，`aapt2 dump resources` 仅见 Git 标记从 `a45406f…-modified` 变为 `0816d48…-modified`。未用重建包再次安装。
- **实播边界。** 当日课表没有进行中的课程，未取得该构建的真实直播节点、首帧、听音、双路同步、全屏和小窗操作证据。历史构建实播与本次合成测试分别记录，物理真机验收仍待完成。

## 直播播放器界面回收

2026-12-21，第二项 `a45406f` 已审核通过。第三项由 Antigravity（Gemini Neon High）对照 `18cc66e` 适配 0.66。横屏非全屏时限制视频高度，为播放控件留出空间。直播全屏使用底部渐变遮罩，错误文字读取覆盖层的深色主题。画中画边框在视频上方绘制，标签与关闭按钮居中对齐。「回到实时」增加描边，直播状态面板复用视觉策略，保留分类失败重试、官方课程中心入口和单路降级行为。

- `scripts/check.py --module classroom --module player --module ui` 通过 11 步，含静态分析及 52 个 Flutter 测试文件（662 项通过、16 项跳过）。按变更清单补测该组合未覆盖的 6 个默认测试文件（57 项通过）和 2 个目录直取测试文件（24 项通过）。定向用例与模块测试有重叠，不重复累计。
- 复核 10 张本地合成图，覆盖浅深色就绪与失败、320 dp 双倍字号和高对比、竖屏、横屏非全屏、浅色进入深色全屏及网络错误、小窗、单路降级和录播全屏。未发现遮挡操作或文字截断。视频区域为合成占位，亮色课件上的对比度、系统旋转与手势、TalkBack、真机和学校实播仍待验证。合成证据仅保留在本地 `build/visual-qa/classroom-live-item3/`。
- 三项修改合并验证使用正常包名 0.66/code26 x64 Debug，SHA-256 为 `72e5f2c923bf8a5bcba89cb8eec05af5fcadf300784d0019f24ee046dfdf8cc8`。包内直播脚本与源码一致，无合成媒体。仅完成构建和包内容检查，未覆盖安装、合入主线或发布。

## 双路直播校时与退避

2026-12-21，第一项媒体节点修复 `8091e81` 已审核通过。第二项回收 `d1ef88e` 中的[直播校时规则](PLAYER.md#直播状态同步)，保留现有事件驱动、单路重试次数、2 秒时钟移交和录播同步。每次仅调整跟随画面，校时退避不影响事件通知或故障恢复。

- 宿主 `python scripts/check.py --changed --base HEAD` 通过 28 步。Flutter 默认组 833 项通过、16 项跳过，直连组 24 项通过。未改学校方法通道、解析依赖或压缩规则，未在有校园会话的模拟器执行凭据桥接或退出测试。
- 首轮两项校时用例无法取得初始偏差，原合成清单缺少 `EXT-X-PROGRAM-DATE-TIME`。为校时用例单独生成带共同时间戳的 `live-sync.m3u8`，保留其他用例的无时间戳清单。模拟器已验证 6 秒偏差下仅跟随画面发生纠偏，交换主辅画面后可再次纠偏，时钟画面零跳转。
- Android API 36 独立测试包复跑 [16 项原生合成媒体检查](FLUTTER.md#原生合成媒体检查)，全部通过、无跳过。Media3 双路相差 2 秒时连续观察 7.3 秒，两路均推进、零跳转、无新增状态回包。固定输入用例验证 3 秒容差、窗口末端 4 秒保护、最小改善量和退避重置。单路重试、音频移交、权限失败停播和清单关闭回归通过。
- 已核对测试报告的源码与素材摘要。恢复正常包名的 0.66/code26 x64 Debug 构建，SHA-256 为 `aea3a4119e8bed63f5dfded3bc8a38f05c61d5d594d47213144fb0ecad9fe808`，包内无合成媒体。独立测试包已移除，模拟器原应用摘要不变。本项未覆盖安装、实播、人工听音或做物理真机验收。

## 直播媒体节点覆盖

2026-12-21，基于 `344fa89`，完成[旧分支回收第一项](DEVELOPMENT_PLAN.md#轻新课堂直播)。普通校园导航和导出已覆盖学校主域及其子域。直播查询与原生传输原先只接受 `qxkt3`，现按 `d1ef88e` 支持[四个直连节点](CLASSROOM.md#直播接入契约)。Dart 录播辅助规则补齐 `qxkt1` 的 HTTPS 8880。未扩大登录、教务、图书馆或 WebVPN 的访问范围。

- 宿主 `python scripts/check.py --changed --base HEAD` 在七个代码和测试文件上通过 28 步，包括 Java、Node、Flutter 分析和默认、直连两组测试。合成用例覆盖四个节点、跨节点重定向、按目标重新选择凭据，以及拒绝伪造域名、明文降级、异常端口和路径。
- Android API 36 模拟器使用独立测试包运行 `scripts/check_native_media.py`，14/14 项本地合成媒体测试通过，无跳过。已核对 `build/native-media-summary.json` 的源码摘要。该检查覆盖播放器行为，未向学校节点发送请求。
- 随后重建正常包名 0.66/code26 x64 Debug，SHA-256 为 `44877142989e8fc666c13cb9c8ffa8edcfdd74e162e5176a08f4d96b7546a878`。包内直播脚本与源码一致，无合成媒体素材。未覆盖安装，模拟器原应用摘要仍与下节一致。
- [旧分支 `a4de685` 的验收原文](archive/STATUS_0.64_live.md)记录的 `qxkt2` 来自当时的模拟器诊断包。下节的实播属于会话恢复修复。本项未用新包复测校方场次，仍待实际节点分配和物理真机验收。

## 直播课堂会话恢复

2026-12-21，基于 `caf8628` 的修复工作树。0.66 Debug 在 Android API 36 模拟器上复现课程中心加载失败和权限核实失败。临时诊断仅按固定类别确认校方页面在 HTTPS 课程中心加载后要求跳往同站点明文登录壳。保留拦截，改走[课堂专用认证](CLASSROOM.md#直播接入契约)。

- 真实学校会话在课堂专用 CAS 认证后可查询同一场次。为保留会话，另用临时包模拟一次需要登录，验证真实课堂认证、首页跳回、目录就绪及自动续查。未再次制造自然过期，未复测短信或扫码。
- 去除诊断及模拟提示后，正常包名 0.66/code26 Debug 模拟器构建 SHA-256 为 `3f5a28048f1bf389ac797f4b9d21cb1be5de12551ed6a32c754d9444b343b583`，覆盖安装后摘要一致。今日课程进入真实直播，约 90 秒后仍显示正在直播，系统检测到 H.264、AAC 解码和一路活动音频，返回后音频停止。未人工听音，未做物理真机、断网恢复或自然下播验收。
- 课堂与认证 9 个 Flutter 测试文件共 145 项通过，课堂入口、目录、直播、播放准备 4 组 Node 合成检查通过。未修改版本或发布附件。

## 0.66 发布验证

2026-12-14，直播优化经 [PR #38](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/38) 合入 `main@827c945`。合并后的文件树与审核分支一致，[主线全量宿主检查](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49272315200) 28 步通过。

- **构建与检查**。`python scripts/check.py --all` 通过，Python 62 项、Java 5 组、Node 15 组通过。Flutter 静态分析无问题，默认 830 通过、16 跳过，直取专项 24 通过。模拟器上 Media3 合成测试 14 项、R8 压缩后的 XLS 解析测试 1 项通过。发布提交 `225bb13` 的 [quality 和 dual-preview](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/49274933332) 均通过。从同一干净提交顺序重建正常版和测试版，复核报告与归档逐字节一致。
- **发布与更新源**。GitHub 标签 `v0.66` 指向发布提交，四份附件与[发布记录](releases/0.66.md#验证范围)的大小和 SHA-256 一致。CNB 两个 APK 均经匿名分段下载（206 + 206）拼接核验，摘要与 GitHub 一致。随后分别切换[正常版清单](https://cnb.cool/xiaoxinger/releases/-/commit/be21a8c86a9dc52abb6a9a89a7fac7bf35beabbb)和[测试版清单](https://cnb.cool/xiaoxinger/releases/-/commit/4c7dc5471462e9fc44fa1f1d3ba6f328a0320950)至序号 3，匿名回读与本地签名文件逐字节一致。客户端验签及版本判断覆盖发现新版、已是最新、降级、重放和类型不匹配。
- **模拟器覆盖升级**。两个独立模拟器分别从 0.65 原包覆盖到同类型的 0.66。安装包摘要、首次安装时间、深色偏好和启动结果均符合预期。切换更新源后，两种构建手动检查均显示「当前已是最新版本」。
- **正常版应用内升级**。独立模拟器上的 0.65 从 CNB 发现并下载 0.66，完成大小、摘要和证书校验。首次确认后进入系统授权，返回应用后需再次确认才调起 Android 安装器。系统升级完成后核实版本码为 26，APK 摘要与公开正常版一致，首次安装时间不变，应用正常启动。已撤回测试时授予的安装权限。
- **下载暂停与恢复**。另一台隔离模拟器上的 0.65 正常版两次切到后台，再返回时分别显示「下载已暂停」并保留 11% 和 55% 的进度。两次手动继续后，67.8 MB 安装包通过大小、摘要和证书校验，停留在「确认安装」。

校方实播范围见下方各阶段记录。公开双包未另做完整课时、跨网络或物理真机验收。
## 历史验证归档索引

2026-12-14（0.66 发布验证）之前的分阶段验证记录已原文移入 `docs/archive/`，保留全部源码 SHA、APK 摘要、命令与缺口；总检索入口见 [历史进度与证据归档索引](archive/INDEX.md)。

| 归档文件 | 版本与时间范围 | 主要覆盖内容 |
|---|---|---|
| [STATUS_0.65_0.66.md](archive/STATUS_0.65_0.66.md) | 0.65–0.66（2026-12-12 至 2026-12-14） | 直播优化阶段 1–4、0.65 发布、CNB 应用更新 U1–U5、架构优化 AO-1–AO-7、文档治理与架构审查 |
| [STATUS_0.61_0.64.md](archive/STATUS_0.61_0.64.md) | 0.61–0.64（2026-12-03 至 2026-12-08） | 0.64/0.63/0.61 发布、Glisse 液态玻璃底栏 LG-1–LG-4、轻新课堂直播首版、性能优化首轮与第二轮 |
| [STATUS_0.5_0.6.md](archive/STATUS_0.5_0.6.md) | 0.5–0.6（2026-11-30 至 2026-12-03） | 代码结构优化 1–4B、自选常用入口与底栏实看、本科教务查询、12 套背景主题与动效、0.5–0.6 发布、直播调研 |
| [STATUS_0.41_0.42.md](archive/STATUS_0.41_0.42.md) | 0.41–0.42（2026-11-22 至 2026-11-30） | 原生校园登录阶段 1–5、Orca 协作、0.42/0.41 发布、液态玻璃阶段 1–3 与黑块修复、课表/录播 WebVPN 验收、设置页重排 |
| [STATUS_0.1_0.4.md](archive/STATUS_0.1_0.4.md) | 0.1–0.4（2026-11-09 至 2026-11-21） | 校园账号登录阶段 1–3、0.4 发布、图书馆三级选座与真实验收、工程优化 A–F、早期按链路归并证据 |
