# 0.64 直播修复分支验证补录

以下两节原文取自 [旧分支验证提交](https://github.com/zhihaorao8-web/bucm-campus-prototype/blob/a4de685f1cd3606716d25dbc0b325ff19565826d/docs/STATUS.md)，归档标签为 `archive/live-playback-fixes-20261209`。记录时间为 2026-12-09，晚于 0.64 发布。三路首帧和「回到实时」来自模拟器诊断候选包，未据此认定发布包或物理真机通过。

后续主线分三项适配了[媒体节点](../STATUS.md#直播媒体节点覆盖)、[双路校时](../STATUS.md#双路直播校时与退避)和[播放器界面](../STATUS.md#直播播放器界面回收)。维护时请以[现行排障说明](../CLASSROOM.md#直播故障定位)为准。

## 2026-12-09 0.64 直播播放修复 Item 1

- `d1ef88e7` 将直播清单和分片的白名单扩展至四个课堂媒体节点（`qxkt1.bucm.edu.cn` 至 `qxkt4.bucm.edu.cn`），仅允许 HTTPS 443。直播播放组每 7 秒检查偏移，偏移超过 3 秒时才考虑校正，自动跳转目标与窗口尾部至少相隔 4 秒。若下一次检查仍超阈值且偏移未缩小至少 1 秒，暂停该流的自动校正，切换画面或「回到实时」时重置。
- `python scripts/check.py --module classroom --module player` 通过。Java 媒体传输和 6 组 Node 合成测试通过，31 个 Flutter 测试文件共 232 项通过、8 项条件跳过，两项 Flutter 静态分析均无问题。宿主报告为 `build/checks/report-5348df6497f7411c926605d37a5ae8fd.json`。
- Android 16 `Pixel_8_API_36` 上运行 `check_native_media.py`，8/8 项隔离 Media3 检查通过（130.72 秒），包含双流出现 2 秒偏移后继续播放且未触发校正跳转、实时起播与清单关闭后停止。
- 同一 AVD 的诊断候选包在一次真实活跃课堂中观察到 `qxkt2.bucm.edu.cn:443`，PPT、教师和学生三路均出现首帧，并验证了「回到实时」（`liveEdge`），观察期间 0 崩溃、0 异常。干净分支构建的真实活跃课堂播放及物理 Android 真机验收仍待完成。

## 2026-12-09 0.64 直播界面修复 Item 2

- `18cc66ed918ab1e1b1c882b729d3b00c4cf263af` 限制横屏非全屏态的视频视口高度。直播全屏底部控件采用半透明渐变遮罩和 `MaterialType.transparency`。小窗前景绘制细边框，「教师」标签与关闭按钮垂直居中对齐。
- 提高深色就绪态的强调色对比度；直播错误使用对应主题的 `colorScheme.error`，全屏采用全屏覆盖层主题。「回到实时」沿用主题字体并增加描边胶囊样式。
- `python scripts/check.py --module classroom --module player --module ui` 的 11 个步骤全部通过，含图标、Java 编译和媒体传输测试及 6 组 Node 合成测试。51 个 Flutter 测试文件共 580 项通过、15 项条件跳过、0 失败。Flutter 主工程和 `integration_test/` 的静态分析均为 0 问题，`git diff --check` 通过。
- Antigravity 的 7 张合成界面截图复核为 0 P0 / 0 P1，返修后补验浅色页面进入全屏的直播错误态，结果通过。8 组定向 Flutter 测试共 72/72 通过。
