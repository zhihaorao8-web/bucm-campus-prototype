# 验证证据归档：0.61–0.64（2026-12-03 至 2026-12-08）

> 归档自 [STATUS](../STATUS.md)，原文保留历史验证记录、源码 SHA、命令与缺口，不覆盖当前状态。总索引见 [归档索引](INDEX.md)。

## 0.64 发布验证

- GitHub 预发布 `v0.64` 指向 `7559828b865678378c1ce09e8588f92293ecef45`，其父提交为 `a44b0fc8ae54261be4fa6a34ab8d7cf19698844b`。Android 为 `0.64 / code24`，Flutter 为 `0.64.0+24`。[0.64 发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.64)
- 版本同步后运行本地 `python scripts/check.py --all`，28 个宿主步骤全部退出 0。Flutter 默认组 705 通过、15 条件跳过、0 失败，目录直取组 23 通过、0 失败。`flutter analyze --no-pub` 与 `flutter analyze --no-pub integration_test/` 均为 0 问题，484 个 Markdown 本地文件链接目标通过。报告为 `build/checks/report-24ab89cac7574fdeab756bbd68a7776d.json`。
- 精确源码的 `quality` 和 `dual-preview` 均通过，`verify_apks.py ci` 复核成功。按兼容开发签名顺序构建的两个 APK 通过完整发布核验，包名、版本、构建号、模式、签名及内嵌源码标识均已核对。[精确提交 CI 47893896417](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/47893896417)
- GitHub 回读 `v0.64` 为公开预发布，四份附件名称、字节数和 SHA-256 均与本地验签结果一致。[发布说明](../releases/0.64.md#发布与校验)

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
- 已同步 [DESIGN.md](../../DESIGN.md)。`python scripts/check.py --module docs` 检查 **444** 个本地文件链接目标，零错误。`git diff --check` 通过。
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
- 更新 `mobile/shaders/liquid_glass.frag` 的圆弧边缘折射、色散、色彩和高光，在 `mobile/lib/ui/common/liquid_glass_surface.dart` 绑定光学参数，在 `mobile/lib/design/app_tokens.dart` 添加底栏和抬升透镜令牌。`mobile/test/liquid_glass_test.dart` 覆盖参数、回退及 Impeller 滤镜缓存。[0kzh/glisse MIT 归属](../THIRD_PARTY.md)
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
- GitHub 回读确认 `v0.63` 为预发布。正常版、测试版、`SHA256SUMS.txt` 与 `build-metadata.json` 的名称、大小和 SHA-256 均与本地文件一致。[四份附件的校验记录](../releases/0.63.md#发布与校验)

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
- GitHub 上的两份 APK、校验文件及构建元数据均已逐项核对大小与 SHA-256。[发布页](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.61) · [附件摘要](../releases/0.61.md#发布与校验)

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
