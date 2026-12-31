# 播放器实现与来源

更新：2026-12-30。当前采用 Android Media3 ExoPlayer/HLS 1.11.1、Flutter 控件（`mobile/lib/ui/classroom/`）及自行实现的学校数据源。需求见[PROJECT_BRIEF](PROJECT_BRIEF.md)，组件规范见[DESIGN](../DESIGN.md)，验证和手动听音入口见[播放器验收](research/PLAYER_ACCEPTANCE.md)。

## 录播职责与边界

- 课程页恢复学校课程ID＋录播ID的原来源，核对当次权限；ClassroomPlaybackPreparation统一begin/play/prepare与移交前清理，移交后由播放器拥有会话。不能用离线目录或旧进度跳过准备。
- 每次点播使用独立准备器，调用方在 `finally` 执行 `release()`。准备器在解析画面前保留有效会话 ID，解析失败、请求失效或超时后才收到成功回包时，按 ID 发出一次 `dispose`。重复清理共用同一次操作。`cancel` 只取消准备且不带 ID，准备器须在发出前核对自己仍是该通道最近一次 `begin` 的发起方。
- Android的ClassroomPlayback持有媒体描述/会话，ClassroomPlayerGroup协调Media3播放组；Dart仅接收纹理、可用画面及受限控制状态。Cookie按每个已验证目标在原生内存使用，不回传Dart或固定转发全部节点。
- ClassroomDataSource与共享ClassroomMediaTransport逐资源/逐跳校验TLS、主机、端口、路径、Range及响应类型。直连qxkt1–4仅接受已核实HTTPS:8880；WebVPN仅接受已观察的2/3/4精确映射，1的映射未观察，保持拒绝。保留学校路径中的合法空段，拒绝穿越及未知目标。
- 媒体响应 HTTP 401 与 403 分别表示需认证和拒绝访问。收到状态码 200 的 HTML 时，仅检查前 32 KiB 是否包含匹配的 CAS 登录表单和账号、密码字段，不跟随表单地址。普通 HTML 和 JSON 按未知响应处理，不交给播放器。
- 直连不额外依赖网页跨域预请求；WebVPN通过学校包装取得实际隧道地址，不猜映射或静默转直连。学校水印按官方配置呈现，媒体地址仅本次内存使用，无磁盘视频缓存。
- 同屏一路音轨，统一暂停/跳转/倍速；共同总时长不随可见流变化。播放意图、实际播放及系统焦点抑制分别处理；后台暂停，返回释放。本机续播与学校观看记录分开，未实施观看记录上报。

## 已实现交互

默认PPT主画面、教师小窗，学生画面按实际可用集合切换。小窗独立关闭/恢复、单指拖动、双指缩放、轻点交换，位置/尺寸仅本次保留并避开水印与控制区。

Android `ClassroomPlayerGroup` 为小窗优先选择不超过 640×360、1.2 Mbps 的轨道，单一或无匹配档位的来源沿用 Media3 回退。主辅互换时即时更新轨道选择约束，主画面恢复可选高清档位。纹理按角色和视频比例更新尺寸。音频主时钟仍优先教师、其次学生、最后主画面，跨流同步阈值为 400 ms。

主画面横竖屏均可左右滑动：以开始位置预览目标，整宽最多120秒且不超过短视频总长，松手只提交一次统一seek，保持播放/暂停；取消、多指、后台、时长变化或错误不提交。进度条拖动同步在画面中央显示目标/总时长和“松手跳转”。

横屏底部透明基础控件，右上一个画面入口，抽屉最多占可用区域一半且宽不超过360。播放闲置3秒隐藏，暂停/缓冲/错误/操作/无障碍及抽屉期间常显；返回先退出全屏，再退出播放，沿用同一原生会话。方向请求不保证所有Android大屏实际旋转。

续播按学期＋学校课程＋录播身份隔离，先选继续/从头；阈值与保存间隔在PlaybackPolicy，持久化与清理复用进度仓库/会话。退出学校会话清理并拒绝迟到读写，不能将旧账号进度归给新账号。

## 直播播放底层

尚未出首帧时，先按[直播故障定位](CLASSROOM.md#直播故障定位)区分认证、场次、媒体和水印失败。双路校时用例的时间戳要求见[最小回归路径](CLASSROOM.md#最小回归路径)。

[直播业务控制器](../mobile/lib/application/classroom_live_controller.dart)复核场次和权限后，将临时媒体描述交给 `prepareLive`。Android 仅在前台接受直播准备，按[直播专用来源规则](CLASSROOM.md#直播接入契约)（`qxkt1`–`qxkt4` HTTPS 443 及 `/live/` 路径）逐资源、逐跳校验。播放器状态只返回纹理、画面角色及控制字段。播放退到后台即释放直播组。

[ClassroomPlayerState](../mobile/lib/platform/classroom_player.dart) 仅为录播解析并校验非负的 `position`、`duration`。直播位置相对于移动窗口，实测可短暂为负。直播不建立录播时间轴，两个兼容读数均为 0，原生同步仍使用 Media3 的实时偏移。准备、轮询和操作回包共用这一规则。同一会话不能切换播放模式，播放、重连、结束及错误状态独立于位置判断。[实播对照](archive/STATUS_0.65_0.66.md#直播移动窗口第一阶段)

`ClassroomPlayerPage` 的直播模式隐藏录播的进度条、快退快进、滑动跳转和倍速控件，不读取或保存录播续播进度。界面显示「连接中」「正在直播」「重连中」「已结束」「已暂停」「暂不可播」及相应的直播错误提示。「回到实时」通过 `liveEdge` 回到媒体的默认实时位置。退到后台时，`stopLiveForBackground()` 停止接收更新并释放会话。直播复用 PPT、教师和学生画面切换、小窗、水印、全屏控件和单路音频规则，按可用流显示画面。

### 直播状态同步

[ClassroomPlayback](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/ClassroomPlayback.java) 继续使用播放方法通道。直播准备返回 `liveUpdates: true` 和从 1 开始的 `liveRevision`。Flutter 以会话 ID 调用 `watchLive`，等待下一次变化。每个会话仅允许一个等待，收到结果后才继续等待。暂停、播放、切换画面和回到实时都能独立返回。录播和未声明此能力的旧回包沿用 `PlaybackPolicy.statePoll`。

- [ClassroomLiveUpdates](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/ClassroomLiveUpdates.java) 在主线程合并同一轮 Media3 事件，等监听器返回后再协调播放组。每次开始等待时立即复核，覆盖准备、命令和再次等待之间的变化。直播对外位置与时长均为零，窗口滚动不单独触发通知。
- 播放中的双路画面保留原生校时和缓冲移交检查。稳定单路、暂停和终态不安排周期检查。真实播放状态、首帧、尺寸、焦点和错误由事件驱动，画面帧仍通过原生纹理传递。
- 双路均就绪且未重连时，以各自距直播边缘的时间差校时。首次可比较时检查，随后至少间隔 7 秒。偏差超过 3 秒才考虑调整非时钟画面。目标必须在可跳转的窗口内，距窗口末端至少 4 秒。时钟画面和录播时间轴不受此次调整影响。
- 纠偏后若下次有效检查仍超出容差，且偏差缩小不足 1 秒，暂停这一对画面的自动校时。切换布局、回到实时、单路重试或时钟移交会重置校时记录。退避期间仍响应播放器事件和下方的 2 秒音频移交期限。
- 对外状态变化才递增版本。命令与等待的回包共用该版本，迟到的低版本不能覆盖新状态。等待返回会话不符、格式错误或无进展时终止当前连接。下播或错误后不再发起等待。退后台、替换会话、清除登录或销毁播放器均解除监听并结束未完成的等待。

### 多路直播容错

[ClassroomPlayerGroup](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/ClassroomPlayerGroup.java) 仅管理已选择的主画面和小窗。每路监听自己的 Media3 事件，播放组在返回状态或处理画面选择前统一处理变化，避免在监听回调中释放正在派发事件的播放器。

- 网络错误、清单停更或重置、滑出直播窗口时，播放中仅将故障路移到默认实时位置并重新准备。同一会话内每个画面角色最多自动重试一次，切换布局不重置次数。录播仍按原有共同时间轴同步。
- 小窗先结束或媒体故障无法恢复时，释放该路并移除对应选项。主画面先失效时，原小窗接替主画面，沿用其播放器和纹理。未选中的画面不会自动打开。最后一路正常结束才显示已结束。没有可继续播放的活动画面且有错误时显示失败。
- 播放时钟优先选择教师、学生、主画面。短暂重试保留原有音频归属。优先路连续缓冲达到 2 秒且另一路就绪时，临时移交时钟和音频，恢复后交回。仅时钟路启用音轨，旧时钟迟到的音频焦点回调不能暂停全组。素材没有音轨时不保证有声。
- 认证失效、明确拒绝、证书或来源校验失败等终止整个直播组，停止清单加载。已移除画面的迟到回调和过期菜单操作不能重新开流。

课程页接线与真机验证见[直播开发计划](DEVELOPMENT_PLAN.md#轻新课堂直播)。[Media3 直播说明](https://developer.android.com/media/media3/exoplayer/live-streaming)

## 来源与许可

| 来源 | 使用情况 |
|---|---|
| [AndroidX Media3](https://github.com/androidx/media)、[HLS](https://developer.android.com/media/media3/exoplayer/hls) | 实际播放依赖Apache-2.0；原LICENSE随包，见[THIRD_PARTY](THIRD_PARTY.md) |
| [Flutter video_player](https://github.com/flutter/packages/tree/main/packages/video_player) | BSD-3-Clause；仅参考纹理/桥接/生命周期，未安装或复制；不沿用其宽泛网络默认配置 |
| [media-kit控制实现](https://github.com/media-kit/media-kit/blob/c533e446755f51cf53c7e57aea873f2aa5355f81/media_kit_video/lib/media_kit_video_controls/src/controls/material.dart) | MIT控制层；仅参考预览后单次seek与显隐。未安装media_kit，不把其全部原生依赖统称MIT |
| [Chewie方向与恢复](https://github.com/fluttercommunity/chewie/blob/060f54714fa95cb4f941c96ab9d83df0536f639a/lib/src/chewie_player.dart) | MIT；仅参考全屏/恢复组织，未安装或复制 |

学校桥接、传输、同步与手势代码自行实现。将来复制上游代码须在对应文件保留来源/版权及许可，不由“参考”一词代替许可证处理。
