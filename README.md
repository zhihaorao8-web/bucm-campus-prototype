<div align="center">

<img src="docs/showcase/app-icon-rounded.png" width="96" height="96" alt="小杏er 应用图标" />

# 小杏er

**面向北京中医药大学的非官方 Flutter Android 校园应用**

官方页面本人认证 · 离线课表 · 本科教务查询 · 轻新课堂录播与受控直播 · 图书馆选座 · Glisse 液态玻璃底栏

<p>
  <a href="https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.66"><img src="https://img.shields.io/badge/Release-v0.66%20Pre--release-4A7C9B?style=flat-square" alt="Release v0.66 Pre-release" /></a>
  <img src="https://img.shields.io/badge/Platform-Android%208.0%2B-3D7A5A?style=flat-square" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/Flutter-3.47.9-3B6FA8?style=flat-square" alt="Flutter 3.47.9" />
  <img src="https://img.shields.io/badge/Privacy-零凭据记录%20·%20仅合成样本-6E665E?style=flat-square" alt="Privacy" />
</p>

<p>
  <a href="#界面预览">界面预览</a> ·
  <a href="#功能列表">功能列表</a> ·
  <a href="#功能实现与架构">功能实现与架构</a> ·
  <a href="#下载安装">下载安装</a> ·
  <a href="#安全与验证范围">安全与验证范围</a> ·
  <a href="#开发与构建">开发与构建</a>
</p>

</div>

---

本应用在学校官方页面由本人完成认证，支持离线课表与找课、本科教务查询、轻新课堂录播及受控直播、图书馆座位预约。应用使用 Glisse 液态玻璃底栏。主线工程位于 `mobile/`，默认分支为 `main`，更新记录见 [CHANGELOG](CHANGELOG.md)。

## 界面预览

> 以下界面均结合**合成示例数据**导出，不含任何真实课表、个人账号或真机敏感截图（部分预览图为底栏 3/4 席改版前样式，当前实装以「今日／课表／[可选固定项]／更多」及顶栏「应用设置」为准）。

### 浅色核心页面

<table>
  <tr>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/today-light.png" width="200" alt="今日焦点 · 浅色" /><br />
      <b>今日焦点</b><br />
      <sub>本地语录 · 授课分段进度 · 时间轴</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/schedule-week-light.png" width="200" alt="课表周视图 · 浅色" /><br />
      <b>课表周视图</b><br />
      <sub>相邻错色 · 全宽层叠冲突抽屉</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/library-l2-light.png" width="200" alt="图书馆 L2 楼层平面示意图" /><br />
      <b>图书馆 L2 示意</b><br />
      <sub>楼层方位图 · 区域热区导览</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/library-l3-light.png" width="200" alt="图书馆 L3 选座与胶囊" /><br />
      <b>图书馆 L3 选座</b><br />
      <sub>等比平面选座 · 悬浮预约胶囊</sub>
    </td>
  </tr>
</table>

### 深色模式与学期内找课

<table>
  <tr>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/today-dark.png" width="200" alt="今日焦点 · 深色" /><br />
      <b>今日 · 深色</b><br />
      <sub>暗色柔光场 · 授课进度卡片</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/library-l3-dark.png" width="200" alt="图书馆 L3 选座 · 深色" /><br />
      <b>图书馆选座 · 深色</b><br />
      <sub>状态色阶 · 底部快捷预约</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/settings-dark.png" width="200" alt="设置页历史预览 · 深色" /><br />
      <b>设置页（改版前预览）</b><br />
      <sub>现已拆分为「更多」与顶栏「应用设置」</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/course-search-light.png" width="200" alt="学期内找课" /><br />
      <b>学期内找课</b><br />
      <sub>本机离线搜索 · 按日期聚合</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>展开查看：着色器背景主题预览（浅色 / 深色 · 12 套主题中的首批 4 套）</b></summary>
<br />
<p align="center">
  <img src="docs/showcase/backdrop-themes.png" width="760" alt="四套背景主题预览：柔和弥散、流光丝绸雾、极光柔幕、晨昏地平线" /><br />
  <sub>单 Pass FragmentProgram 背景主题示例（柔和弥散 / 流光丝绸雾 / 极光柔幕 / 晨昏地平线）；当前已随 <code>0.5.1–0.6</code> 交付完整 12 套浅/深色背景预设、浅深色独立偏好与持续流动动效。</sub>
</p>
</details>

---

## 功能列表

### 1. 课表导入、离线阅读与学期内找课
- **高可靠官方导入**：优先读取教务官方二进制 XLS（DOM 备用），整批校验与完全重复去重（兼容全/半角括号），失败自动保留既有课表，提供备份恢复与导入变更摘要。
- **学期内离线找课**：从「课表」右上角按部分课名离线搜索当前所选学期，保留全部同名课程排课并按日期列出，复用日视图卡片、冲突标记与课程详情入口。
- **多视图课表体验**：
  - **今日**：教学周、此刻/下一节焦点大卡、授课分段波浪进度条、连接时间轴与本地 24 条语录（可选开启默认关闭的「在线一言」）。
  - **周视图 / 日视图**：默认工作日五列同屏（外观可选周末七列）、相邻错色、全列宽层叠冲突 + 底部详情抽屉、周次横滑、单层磨砂星期栏与多学期切换。

### 2. 轻新课堂与多画面播放
- **目录直取与离线翻页**：支持统一批量导入或单课刷新，按同学期精确匹配全部同名课程来源（兼容全/半角括号），完整分页成功后原子保存；离线可查看目录，点播时重新核验当次学校权限。
- **课程课堂二级页**默认显示录播，按日期和来源组织回放。切入「直播」页签后才查询当日匹配场次，支持手动校园认证后续接、刷新及打开 HTTPS 直连的官方课程中心。没有匹配场次时显示「今日暂无匹配直播」。
- **原生直播**使用 Android Media3，可按校方实际提供的来源切换画面，任一时刻只输出一路音频，并支持有界断线恢复和自然下播。
- **内置原生多画面播放器**：
  - 默认 PPT 主画面 + 教师小窗，按实际来源自由切换学生画面；支持主小画面交换、小窗单指拖动与双指缩放、独立关闭/恢复、倍速、前后 10 秒跳转、本机续播与点击播放 `280ms` 圆形扩张入场。
  - 横竖屏均支持主画面左右滑动与进度条拖动实时预览时间（松手单次跳转）；沉浸式横屏透明控件闲置自动隐藏，右上角单按钮展开不超过半屏的画面切换侧抽屉。

### 3. 图书馆座位预约
- **从更多进入，也可固定到底栏**。底栏默认是「今日／课表／更多」。从「更多」进入图书馆座位预约，点击预约页右上角的图钉，将图书馆固定在「课表」和「更多」之间。固定入口切入后按需加载，合成示例模式不发起学校请求。
- **三级渐进空间选座**：
  - **L1 楼层目录** → **L2 平面示意图**（专绘 2F 独立构图与 3–5F 含中庭、北向标识及连续 L 形西 C 区）→ **L3 区域具体座位**（`1.72:1` 等比平面选座图 / 紧凑 4 列可搜网格双视图）。
- **克制防误操作流程**：内置 `08:30–22:00` 时段轴抽屉、余位复核与防连点 `QuietSheet` 二次确认、「我的预约」焦点票卡及原生查单与取消。

### 4. 统一校园账号认证
- **独立校园登录入口**：直连提供 App 内原生登录页（账号密码、企业微信扫码、手机号，支持本人主动勾选后以 Android Keystore 加密保存一组账密及短信二次验证），并保留官方 WebView 兜底；校外 WebVPN 保留独立扫码通道（图书馆仅直连）。
- **自动回跳恢复**：课表导入、录播点播与图书馆查单触发认证时保留原业务上下文，本人完成后自动回跳目标任务并重新校验权限；写操作认证中断后仅查单，不自动重发。

### 5. 本科教务查询

- 从「更多」查看考试安排、课程成绩和体测成绩，也可用查询页右上角的图钉将其中一项固定到底栏。支持校园网直连与学校 WebVPN。切入固定页后，由用户先点击连接教务系统，再选择学期并查询。
- 考试安排合并提前与期末场次并标明来源，课程成绩可查看单学期或全部学期。体测成绩按学校计划展示总分、等级和有值单项。

### 6. 柔光视觉系统、品牌图标与无障碍
- **材质与动效**：MIUIX 界面体系、12 套浅/深色单 Pass 背景主题（含持续流动与切页加速动效）、Glisse 双状态悬浮液态玻璃底栏（静止时单 Pass 模糊外壳，按压或拖动时由独立放大透镜跟随并预览高亮，含路由/Hero 转场滤镜暂停保护），支持 Monet 动态配色、系统字号/缩放、高对比度与减少动画完整降级。
- **原创艺术标题与品牌素材**：「今日」「课表」「图书馆」展开大标题采用自研 **B1 Macintosh Skeletal Filled** 矢量轮廓与 `1350ms` 逐笔描边入场动效（上滑折叠、「更多」、「应用设置」与固定教务页保持系统字体）；全新宣纸米暖底双杏仁嫩芽应用启动图标（`28B-1`），全应用统一 50 个离线 IconMCP SVG 功能图标，许可随包提供。

> [!NOTE]
> 活跃校方直播场次与物理 Android 真机整版实播待实际开播后验证。
>
> **当前未开放范围**包括学校观看记录上报、图书馆其他业务、课程提醒、社区、视频下载、后台播放及 iOS / Windows 交付。

---

## 功能实现与架构

应用采用 **Flutter + Riverpod 主工程 + 共享 Java 解析核心 + 受控公开网页脚本 + Android 原生媒体播放组** 的分层混合架构：

```mermaid
flowchart LR
  UI["Flutter UI & Design Tokens<br/>(mobile/lib/ui, design, shaders)"]
  APP["Riverpod 状态与业务协调<br/>(application, domain, data)"]
  PLAT["受控桥接与公开网页脚本<br/>(mobile/lib/platform, assets/*.js)"]
  NATIVE["Android 宿主与原生能力<br/>(mobile/android, WebView, Media3)"]
  JAVA["7 个共享 Java 核心<br/>(src/cn/bucm/campusprobe)"]

  UI --> APP
  APP --> PLAT
  PLAT --> NATIVE
  NATIVE --> JAVA
```

| 核心模块 | 简要实现机制 |
|---|---|
| **课表解析与离线找课** | 复用根目录 `src/` 下 7 个共享 Java 核心（基于 Apache POI HSSF 解析官方二进制 XLS、处理北京时间作息分段与周次），通过 Android 方法通道返回结构化结果；DOM 备用由 `assets/coverage-check.js` 与 `assets/extract.js` 同次校验提取，原子持久化并保留有效备份；`searchCourseOccurrences` 复用教学周与授课分段在本地完成当前学期课名检索。 |
| **录播直取与多画面播放** | 自动按服务可达性选择校园直连或官方 WebVPN（保留手动切换，不读取 Wi-Fi 名称）；在已认证官方会话内直取完整分页并原子归档。点播时按原学校课程 ID + 录播 ID 核验当次权限与媒体边界，移交 Android 原生 Media3 `ClassroomPlayerGroup` 多路同步解码与单音频焦点管理。 |
| **受控课堂直播** | `classroom_live_*` 负责课时匹配、学生权限复核与手动认证续接。直播查询使用独立受限 HTTPS 直连会话，与录播 WebVPN 路径隔离。`ClassroomPlayerGroup` 复用原生纹理、画面选择和音频焦点管理，并处理实时起播、恢复和下播。 |
| **图书馆三级空间选座** | L1/L2 仅同源只读拉取 `/ic-web/seatMenu` 构建楼层与区域模型，进入 L3 后按需加载座位并依据归一化坐标与 `1.72:1` 校方画布比例等比布局（缺坐标自动回落可搜网格）；预约/取消由学校平台校验资格与余位，仅在用户确认后单次提交。 |
| **Glisse 双状态底栏与无障碍** | `GlassNavigation` 和 `AppLiquidGlass` 管理单 Pass 静止外壳、独立 `liftedLens`、闭式阻尼弹簧和滑动预览高亮。`AppVisualPolicy` 统一处理高对比度、减少动画与关闭模糊，转场由 `BackdropSuspensionScope` 暂停采样。 |
| **界面与大档案性能** | 首轮优化已缩小录播状态更新范围、限制双路播放小窗画质并按需回收图书馆 WebView。第二轮将多数动态背景的离屏贴图宽高降为原画面的 1/4，稳态共用 33 ms 脉冲。大课表及录播目录交由 Worker Isolate 处理，录播角标复用内存索引。固定底栏复用滤镜，成绩、考试和体测结果使用 Sliver 按需构建。WebView 首用前由主线程守卫禁用调试，课表切周、选座布局、找课与录播时间线减少重复计算。 |

设计改动时，先用[项目架构设计规范](docs/ARCHITECTURE_STANDARDS.md)确定职责、提交条件和清理责任，再从[架构与复用索引](docs/ARCHITECTURE.md)查找已有实现。专项规则见[课堂协议与恢复](docs/CLASSROOM.md)、[播放器与来源](docs/PLAYER.md)和[界面与交互规范](DESIGN.md)。

---

## 下载安装

**小杏er 0.66 已预发布，适用于 Android 8.0 及以上。** 从 0.65 升级或检查新版本，请看[应用内更新](#应用内更新)。

| 安装包 | 适用场景 | 下载链接 |
|---|---|---|
| **正常版（release）** | 日常使用，关闭测试诊断与测试入口 | [下载 0.66 正常版 APK](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/download/v0.66/campus-schedule-0.66-android-release.apk) |
| **测试版（debug）** | 问题排查，内置可复制、可清空的白名单内存诊断 | [下载 0.66 测试版 APK](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/download/v0.66/campus-schedule-0.66-android-debug.apk) |

[CNB 国内下载](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.66) · [GitHub 发布页与 SHA-256 校验文件](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.66) · [0.66 详细版本说明](docs/releases/0.66.md) · [完整变更记录](CHANGELOG.md)

> [!TIP]
> 两包均启用录播目录直取，包名与兼容开发签名相同。手动安装可在同签名的两种构建间切换，应用内更新只推荐同类型版本。早期 Java 原型使用不同包名。

### 应用内更新

1. **首次升级**。0.65 用户可直接在应用内检查更新。使用 0.64 或更早版本时，请从上方 CNB 或 GitHub 下载同类型的 0.66 APK，直接覆盖安装，无需卸载。普通开发包与 CI 预览包未启用正式更新。
2. **检查版本**。打开「应用设置 → 项目信息 → 检查更新」。应用在前台默认每 24 小时至多自动检查一次。关闭自动检查后仍可手动检查。「稍后提醒」仅本次运行有效，跳过版本后可在同页恢复提醒。
3. **下载更新**。发现新版后查看说明，点「下载更新」。切到后台会暂停，回到前台可从「项目信息」继续下载。也可选「前往浏览器下载」。
4. **确认安装**。校验通过后点「确认安装」。如 Android 要求授权，点「前往系统授权」，允许小杏er安装未知应用，返回后再次确认。取消系统安装后可以重试或清理安装包。
5. **核对结果**。重新打开应用，在「项目信息」核对版本。若提示校验失败，请重新检查或通过上方发布页核对版本和摘要，勿安装校验失败的文件。

---

## 安全与验证范围

> [!IMPORTANT]
> **认证与数据保护底线**
> - 本人在 App 原生校园登录页或学校官方页面完成认证。主动勾选并完成校方验证后，App 才在 Android Keystore 保护下保存一组账密，可在「隐私与数据」独立清除。录播和图书馆仅在本人前台查看且需要重新认证时，使用保存的账密提交一次。验证码仅用于本次验证，认证不经开发者服务器。
> - 始终保持正常 TLS 校验、逐跳域名与媒体路径检查；自动网络路径按服务可达性判断，**不读取 Wi-Fi 名称**或申请位置权限。
> - 课表、录播目录及续播元数据保存在本机。成功退出学校会话后，已保存的账密、录播上下文与续播进度会清除，离线课表保留。若提示「退出未完成」，部分数据可能已清除。请再次点击「退出学校会话」并确认重试。
> - 测试诊断仅在 `debug` 包内存中保留阶段、类别、计数和耗时，不含学校地址、课程或认证内容，不自动上传。

### 验证状态概览

| 维度 | 已有验证证据 | 仍待独立验证 |
|---|---|---|
| **课表、导入与找课** | 官方 XLS 与稳定 DOM 各 31 条整学期逐项对照（0 差异）、单周切换保护、WebVPN 扫码回跳后手动继续导入、隔离 R8 XLS 实测、学期内离线找课 | 「无课表课程」独立列表待产品确认 |
| **校园认证** | 真机原生密码与短信、本机加密保存、图书馆使用保存账密接续短信并恢复楼层查询 | 直连 CAS 扫码与手机号、录播自然失效后的重登、长期会话采样 |
| **本科教务查询** | 模拟器和真机验证校园网直连与学校 WebVPN，全部学期课程成绩 47 条与校方逐字段核对 | 非空期末考试、真实课程成绩分页、有值体测单项及补测和免测样本 |
| **轻新课堂录播及直播** | 录播的校园直连目录、WebVPN 回跳、双流与续播已有验证，录播真机听音和完整课时已通过。直播阶段 0–4 已完成宿主检查、8/8 原生媒体模拟器检查、双预览包和授权非直播校方会话验证 | 活跃校方直播与物理真机实播待实际开播。录播仍待覆盖水印组合、门户直连回跳、自然会话失效恢复和 7 天跨天会话 |
| **图书馆座位预约** | 模拟器真实校园会话下通过原生提交、非空查单、原生取消、三级空间示意图、双视图及退出会话清理 | 物理真机提交、查单与取消 |
| **首轮性能优化** | 已合入主线。Android 17 真机 Release 合成样本覆盖分档小窗播放、图书馆 WebView 驻留与固定底栏成绩列表 | 各网络及设备组合的性能、实播功耗及长时驻留 |
| **第二轮性能优化** | 已合入主线。Android 17 真机 120 Hz 隔离 Release 合成对照中，三个稳态背景 GPU 均频由约 827–1,004 MHz 降至 192–196 MHz，冷启动总 PSS 由 223.54 降至 171.39 MiB，固定底栏 400 条成绩滚动的 Raster p95 由 8.80 降至 7.32 ms。切周 UI p99 下降，Raster p95 与超预算帧占比上升 | 60/90 Hz 同档切周与滚动、动态背景视觉连续性目检和长时温升、首次打开真实学校页面 |
| **Glisse 液态玻璃底栏** | LG-1–LG-4 已获审核。`25102RKBEC`（Android 17，120 Hz Impeller Vulkan）配对合成实测及视觉评分 94/100。`Pixel_8_API_36` 上的 LG-4 合成视觉评分 95/100 | 更多设备与刷新率组合的独立验证 |
| **界面与无障碍** | 柔光亚克力、液态玻璃阶段 1–3、`0.41.1` 转场黑块修复、B1 艺术标题及 `0.42` 新启动图标已有验证记录 | 更多真机 Vulkan 渲染样本、完整 TalkBack、系统预测返回预览与取消 |

精确源码 SHA、CI 记录、双包核验与各阶段实测证据见 [STATUS](docs/STATUS.md)、[第二轮真机对照](docs/STATUS.md#性能优化第二轮真机合并验收)、[0.66 发布说明](docs/releases/0.66.md) 与 [当前开发进度](docs/DEVELOPMENT_PLAN.md)。

---

## 开发与构建

Flutter SDK 固定为 `3.47.9`（引擎提交 `c197ca5199e9ee5661e865596c9c07294dfab51c`）。根目录**不是 Gradle 工程**，Android 主工程位于 `mobile/android/`；根目录共享 Java 核心与 `AndroidManifest.xml`（唯一版本来源）仍参与构建，请勿删除。

```powershell
# 1. 校验锁定依赖并同步共享核心与公开资产
python scripts/dependencies.py
python scripts/prepare_flutter.py

# 2. 获取 Flutter 锁定依赖
cd mobile
flutter pub get --enforce-lockfile
cd ..

# 3. 查看受影响的分层检查计划并按模块运行合成检查
python scripts/check.py --changed --base origin/main --dry-run
python scripts/check.py --module classroom --direct-catalog
```

<details>
<summary><b>展开查看：工程结构、发布构建命令、分支说明与完整文档索引</b></summary>

### 工程结构

```text
mobile/                      Flutter Android 主应用、着色器与合成测试
src/cn/bucm/campusprobe/     7 个共享 Java XLS / 作息 / 媒体核心
assets/                      受控公开网页脚本与第三方许可
scripts/                     依赖准备、分层检查与双包构建核验工具
design/                      品牌图标与离线 IconMCP SVG 素材
docs/                        生效需求、进度、架构、验证证据、发布记录与界面预览
AndroidManifest.xml          应用唯一版本来源
```

### 双包构建与 CI 说明

- **发布候选检查**：运行 `python scripts/check.py --all` 并补齐专项验证。
- **双包构建**（在 `mobile/` 目录顺序执行，避免插件注册表冲突）：
  - 正常版：`flutter build apk --release --dart-define=CAMPUS_DIRECT_CATALOG=true --dart-define=CAMPUS_TEST_DIAGNOSTICS=false`
  - 测试版：`flutter build apk --debug --dart-define=CAMPUS_DIRECT_CATALOG=true --dart-define=CAMPUS_TEST_DIAGNOSTICS=true`
- Windows 建议将 pub 缓存与工程置于同盘，本地依赖源与锁文件匹配；GitHub Actions 按分支分层检查，详情见 [Flutter 开发说明](docs/FLUTTER.md) 与 [双包规范](docs/BUILD_VARIANTS.md)。

### 分支说明

- `main` 为 Flutter Android 主线。预发布 `v0.6` 将应用更名为「小杏er」，新增本科教务查询。
- [`codex/legacy-java-prototype`](https://github.com/zhihaorao8-web/bucm-campus-prototype/tree/codex/legacy-java-prototype)：早期 Java 测试原型，固定保留原主线 `611ec8e` 与历史发布附件。
- 日常功能迭代在独立工作分支推进，阶段进展见 [当前开发进度](docs/DEVELOPMENT_PLAN.md)。

### 文档索引

| 类别 | 文档入口 |
|---|---|
| **需求与进度** | [生效需求与授权](docs/PROJECT_BRIEF.md) · [开发进度与公开版本](docs/DEVELOPMENT_PLAN.md) · [验证证据](docs/STATUS.md) · [架构优化任务单](docs/ARCHITECTURE_PLAN.md) |
| **设计与架构** | [项目架构设计规范](docs/ARCHITECTURE_STANDARDS.md) · [架构与复用索引](docs/ARCHITECTURE.md) · [界面与交互规范](DESIGN.md) · [图标系统](docs/ICON_SYSTEM.md) · [品牌素材](design/branding/README.md) |
| **业务规则** | [课程时间](docs/COURSE_TIME_RULES.md) · [课堂协议与恢复](docs/CLASSROOM.md) · [播放器与来源](docs/PLAYER.md) |
| **开发与协作** | [开发入口](docs/DEVELOPMENT.md) · [Flutter 工程](mobile/README.md) · [维护说明](AGENTS.md) · [项目管理与文档分工](docs/PROJECT_MANAGEMENT.md#文档与证据分工) · [PR 模板](.github/PULL_REQUEST_TEMPLATE.md) |
| **构建与验证** | [Android 构建与专项验证](docs/FLUTTER.md) · [分层测试](docs/TESTING.md) · [测试版诊断](docs/TEST_DIAGNOSTICS.md) · [双包规范](docs/BUILD_VARIANTS.md) · [版本规范](docs/VERSIONING.md) · [应用更新协议](docs/APP_UPDATE.md) · [GitHub 与 CNB 发布流程](docs/APP_UPDATE.md#u5-正式镜像操作顺序) · [第三方许可](docs/THIRD_PARTY.md) |
| **调研与验收方法** | [教务查询调研](docs/research/TEACHING_QUERIES.md) · [会话跨天验证](docs/research/SESSION_LONGEVITY_TEST.md) · [播放器验收](docs/research/PLAYER_ACCEPTANCE.md) |
| **版本与历史资料** | [更新日志](CHANGELOG.md) · [历版说明与复盘](docs/releases/) · [原始需求](docs/requirements/) · [A–F 优化台账](docs/MAINTENANCE_PLAN.md) · [早期 UI 验证](docs/research/UI_VALIDATION.md) |

</details>

---

<sub>本项目为非官方研究与个人使用预发布，不代表学校开放了第三方 API 或正式单点登录接入。仓库与 CI 仅允许合成样本，真实课程、截图、HAR、学校会话、设备标识及签名密钥均不提交。</sub>
