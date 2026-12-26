# 验证证据归档：0.5–0.6（2026-11-30 至 2026-12-03）

> 归档自 [STATUS](../STATUS.md)，原文保留历史验证记录、源码 SHA、命令与缺口，不覆盖当前状态。总索引见 [归档索引](INDEX.md)。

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
- 项目信息使用 [ChatGPT 与 Gemini 官网产品图标](../../design/branding/README.md#项目信息中的产品标志)。已核对原始 PNG 和本地打包源摘要一致。静态分析、设置及图标 40 项合成测试（含两张图的离线解码）、文档与工具检查通过。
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
- `v0.6` 已公开预发布。标签指向主线构建提交，四份远端附件的大小和 SHA-256 与本机一致。[GitHub 预发布](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.6) · [附件明细](../releases/0.6.md)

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
- 对同筛选的提前考试 2 行、历史课程成绩 10 行和历史体测 1 行，分别在浏览器内比较两条线路的表头与结果行，忽略行序和空白格式，三项均一致。记录保留数量、表头和比较结论。期末非空样本、体测非空单项和 Android 仍待验证。[调研与读取约定](../research/TEACHING_QUERIES.md)

## 2026-12-01 本科教务与体测查询直连核验

- 以 `5ad333aa0845a92f47d0d87e4750de145bf527ae` 为工作基线。本人在官方 CAS 完成认证，桌面 Ego 的直连会话到达本科教务学生主页。仅操作本人查询菜单和官方只读表单，记录框架路径、表头、空状态及聚合对照结果。[核实的菜单及路径](../research/TEACHING_QUERIES.md#直连页面与读取约定)
- 考试安排的期末筛选对当前和抽查的历史学期均提示「未查询到数据」。独立「提前考试」筛选在当前学期返回两条记录，日期与起止时间字段均有值。待补期末非空样本、来源完整性和 Android 验收。
- 课程成绩「显示全部成绩」下，以全部学期表作为对照。当前、一个历史学期分别筛选得 1 行、10 行，两次都与同学期对照行逐字段一致。此处为官方网页筛选对照，App 解析与 Android 待验。
- 体测成绩当前学期为明确空结果。四个历史学期均有总成绩和等级记录，所见单项为空。单项有值时的格式、单位及补测/免测状态待验。

## 2026-12-01 本科教务与体测查询前期调研

- 基于 `45c9c89ff3510d85c58cdeb7133866a9df2343a5` 核对教务配置、认证及课表读取入口。以默认 TLS 校验、无 Cookie、关闭自动重定向的 HTTPS GET 检查公开入口。本机访问教务 `/` 和 `/jsxsd/` 均返回 200；WebVPN `/` 返回 302 指向同域 `/login`；数字北中医门户此次连接报 `SocketException`，当前网络可达性未确认。
- 教务处及国际学院公开资料支持从教务系统查找考试安排与课程成绩；体育部公开栏目查到测试介绍与评价标准。三个目标页的登录后菜单、DOM/只读接口、真实样本和 Android 运行均未验证。[来源与待查项](../research/TEACHING_QUERIES.md#学校入口与证据)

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
- `v0.5.2` 已公开预发布，标签指向上述主线提交，四份远端附件大小与 SHA-256 同本地一致。原 `v0.5.1` 仍可下载，标签和附件摘要核对一致。[GitHub 发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.5.2) · [附件明细](../releases/0.5.2.md)

## 2026-11-30 翡翠极光替换与复验

- 在 `e1eb7bd` 的八款预设基础上，按用户参考独立绘制深蓝星空和青绿光帘，替换墨灰环纹。旧 `inkRings` 选择回读为 `emeraldNight`。今日前台轻微漂移，减少动画时保持静帧，课表使用较弱光帘。八款集成基线的远端 `quality` 已通过。[基线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46432557626) · [预设来源](../THIRD_PARTY.md)
- `flutter analyze --no-pub` 无问题，外观、背景、导航、液态玻璃、今日、设置与公共材质共七套 90 项通过，覆盖旧选择映射、极光动静帧以及既有亮度、可读性降级和着色器加载检查。
- 隔离 Android API 36.1 模拟器用 Impeller OpenGLES 重拍四款深色的纯背景、今日和课表，共 12 张 1080×2400 合成预览。翡翠极光三种效果完成目检，审核产物与已有浅色预览一起留在本地。测试 debug APK SHA-256 为 `2e8e84e4358dbbb44c14d2294d7f98f9ccfbe8a1fb8e002300bd2d914be484ca`。真机 Vulkan 与功耗待验。[当前开发进度](../DEVELOPMENT_PLAN.md)

## 2026-11-30 背景预设八款集成验收

- 用户在 `941fd48` 的青屿水彩之后确认继续，并将余下六款改为同批完成后统一审核。`941fd48` 的远端 `quality` 通过。[阶段 2 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46430115763)
- 蜜桃水彩复用湿边着色器并调节方向和速度，蓝天云雾使用分层云带，四款深色共用单 Pass 着色器中的月弧、旋涡、环纹和锥形色场。浅深色分别持久化主题，旧 `backdropTheme` 继续作为对应亮度的回读来源。前台动效、切页、纸纹和无障碍降级复用现有 `QuietBackdrop`。[参考来源](../THIRD_PARTY.md)
- Flutter 静态分析无问题，外观、背景、导航、液态玻璃、今日、设置与公共材质共七套 89 项通过。覆盖旧设置、浅深色独立读写、各主题色场/页间差异、减少动画、高对比度和着色器回落。文档链接和差异检查通过。
- 隔离 Android API 36.1 模拟器（Impeller OpenGLES）用同一实现捕获八款独立背景及实际应用的「今日」「课表」，共 24 张 1080×2400 合成截图。八款均完成着色器渲染和目检，截图仅保存在本地审核产物。真机 Vulkan 与功耗待验，当前停在统一审核。

## 2026-11-30 背景预设独立实现阶段 2

- 第一阶段 `84ff590` 已获用户审核通过，该提交的远端 `quality` 已通过。[阶段 1 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46428717388)
- 青屿水彩独立实现单 Pass Flutter 着色器，以多尺度噪声形成湿边和颜料沉积，沿用纸纹开关。今日使用现有前台时钟驱动轻微流动，课表使用更淡的纸底，减少动画时背景维持静帧。[参考来源](../THIRD_PARTY.md)
- Flutter 静态分析无问题，`appearance`、`atmosphere`、`navigation_motion`、`liquid_glass`、`today_focus` 49 项通过，覆盖浅色选择保存、深色回落、页间差异、正常动效帧变化与减少动画。隔离 Android API 36.1 模拟器（Impeller OpenGLES）捕获同一着色器的独立背景及「今日」「课表」合成示例，三张 1080×2400 预览已目检。真机 Vulkan 与功耗待验，用户同意继续。

## 2026-11-30 背景预设独立实现阶段 1

- 以 `7ad8321` 为基线独立实现浅色紫藤薄雾着色器，使用四个宽色场、静态颗粒和各页位置/强度参数。接入「外观设置 → 背景主题」，深色时显示柔和弥散并保留已存选择。减少动画、关闭柔光、高对比度及着色器失败继续由公共策略处理。[参考来源](../THIRD_PARTY.md)
- Flutter 静态分析无问题，`appearance`、`atmosphere`、`navigation_motion`、`liquid_glass`、`today_focus` 49 项通过。覆盖颜色采样、页间差异、浅色选择保存、深色回落及既有降级。差异检查和文档链接检查通过。
- 隔离 Android API 36.1 模拟器（Impeller OpenGLES）使用相同着色器捕获 1080×2400 独立背景和实际应用「今日」「课表」的合成示例，目检色场与前景可读性。截图和日志保存在本地，真机 Vulkan 和功耗待验。用户已审核通过这一款。

## 0.5.1 发布验证

- 发布源码 `70c0a5c4755f8c7e0b36aa93227cf87f7eb5d6e4` 经 PR #15 合入 `main`，精确 `quality`、`dual-preview` 均通过。隔离 Android API 36.1 模拟器上 R8 XLS 合成测试 1/1 通过，之后从同一干净源码顺序重建正常包名双包，核对兼容证书、版本、模式、固定引擎、公开资产和 ZIP 完整性。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46385899146)
- 隔离模拟器离线用 `adb install -r` 从已核对摘要的公开 `0.5` 升级到最终 `0.5.1` 正常版，初次安装时间维持一致，设备 APK 摘要与发布文件一致。用合成示例观察到今日波浪进度条、四项背景选择及选用「极光柔幕」后今日页渲染变化。真机 Vulkan 与功耗未复验。
- `v0.5` 已撤回为草稿，原标签对象与四个附件摘要核对一致，公开 APK 请求返回 404。`v0.5.1` 已公开预发布，四个附件大小及远端 SHA-256 与本机归档一致。[发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.5.1) · [附件明细](../releases/0.5.1.md)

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
- **桌面播放实测。** 三路均解码出视频帧，24 个不同 HLS 分片均为 HTTP 200。观察到默认 HTTPS 端口 443 的 `qxkt3.bucm.edu.cn/live/`，一份媒体清单的目标分片长度为 2 秒，含媒体序列且无结束标记。校方播放器脚本配置观看记录请求，本轮采样未观察到实际提交。记录仅保留脱敏的契约和汇总状态。[直播接入契约](../CLASSROOM.md#直播接入契约)
- **验收状态。** 用户已确认首版为 HTTPS 直连和整版验收。WebVPN 实测仅到独立登录页。当前是桌面调研和开发交接，尚无直播功能实现、App 合成测试、模拟器播放或 Android 真机播放证据。真实权限拒绝、同一场自然下播，以及真机出声和生命周期留待候选验证。[开发计划](../DEVELOPMENT_PLAN.md#轻新课堂直播)
- **交接文档检查。** `python scripts/check.py --module docs` 核对 424 个本地文件目标通过，本次新增章节锚点与 `git diff --check` 另行核对通过。

## 0.5 发布验证

- 2026-11-30 按用户授权通过 [PR #12](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/12) 合入 `main`。发布候选 `f9869db` 与最终提交 `e5e3bd44d390c7b2b12b8583d368ff6c08c55ee0` 文件树一致。全量宿主检查通过，Flutter 静态分析 0 问题、默认组 485 项通过和 9 项跳过、直取组 23 项通过。PR 检查通过，精确主线提交的 `quality` 和 `dual-preview` 均成功。[主线 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/46352156577)
- 在隔离 Android API 36.1 模拟器验证最终源码，`school_adapter_test.dart` 的 3 项合成用例通过，隔离 R8 XLS 用例 1/1 通过。隔离测试后重建正常包名双包。正常版从已核对摘要的公开 `0.42` 覆盖升级，切换到主机 GPU 并关闭模拟器 Vulkan 后完成离线冷启动，四个一级导航入口可见。设备 APK 摘要与最终上传的正常版一致。
- 从同一干净提交以发布模式顺序构建双包。核对 `0.5` / `code17`、正常包名、debug 与 release 模式、兼容证书、固定 Flutter 引擎、公开资产及 ZIP 完整性。匿名 GitHub API 限额时，经授权登录的 GitHub CLI 读取同一精确运行与作业响应，原验证器仍执行同样的校验。
- `v0.5` 已公开预发布。标签指向合入提交，四个附件的状态、大小和 SHA-256 与验签归档一致。真实学校阶段 5 验收继续按分项记录。[发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.5) · [附件明细](../releases/0.5.md)

## 2026-11-30 0.5 发布准备

用户授权保存当前进度、合入 `main` 并公开预发布 0.5。本次以阶段 5 真机隔夜复测后的 `ba600a1` 为功能基线，增加 `0.5` / `code17` 版本与发布说明。阶段 5 的待验项继续保留。 [发布说明](../releases/0.5.md)
