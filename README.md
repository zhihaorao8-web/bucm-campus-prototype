<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/showcase/readme-hero-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="docs/showcase/readme-hero-light.svg" />
  <img src="docs/showcase/readme-hero-light.svg" width="100%" alt="小杏er v0.68 候选（未发布）— 面向北京中医药大学的非官方 Flutter Android 校园应用" />
</picture>

<br />

<p>
  <a href="docs/releases/0.68.md"><img src="https://img.shields.io/badge/Candidate-v0.68%20未发布-B65B3A?style=flat-square" alt="v0.68 候选（未发布）" /></a>
  <a href="https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.67"><img src="https://img.shields.io/badge/CNB%20国内下载-公开版%20v0.67-257A54?style=flat-square" alt="CNB 国内下载 公开版 v0.67" /></a>
  <img src="https://img.shields.io/badge/Platform-Android%208.0%2B-3482FF?style=flat-square" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/Flutter-3.47.9-3B6FA8?style=flat-square" alt="Flutter 3.47.9" />
  <img src="https://img.shields.io/badge/Privacy-零凭据记录%20·%20仅合成样本-5C6168?style=flat-square" alt="Privacy 零凭据记录 · 仅合成样本" />
</p>

<p>
  <a href="#界面预览">界面预览</a> ·
  <a href="#核心能力">核心能力</a> ·
  <a href="#开发进度与演进">开发进度与演进</a> ·
  <a href="#下载安装">下载安装</a> ·
  <a href="#技术架构">技术架构</a> ·
  <a href="#安全与验证边界">安全与验证边界</a> ·
  <a href="#开发与构建">开发与构建</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/showcase/readme-highlights-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="docs/showcase/readme-highlights-light.svg" />
  <img src="docs/showcase/readme-highlights-light.svg" width="100%" alt="小杏er v0.68 候选（未发布）版本状态与历史实测性能指标摘要" />
</picture>

<sub>当前源码为 v0.68 候选（版本码 28，尚未公开发布），最新公开版仍为 v0.67（版本码 27）；右侧性能指标源自 v0.63 隔离 Release 真机合成对照（Android 17 / 120 Hz）与 v0.66 Android 16 模拟器合成双流媒体测试，不代表 0.68 实测，完整对照条件与物理真机待验边界见<a href="#安全与验证边界">安全与验证边界</a>。</sub>

</div>

<br />

**小杏er** 是一款克制、静谧的第三方 Flutter Android 校园应用。认证全部在学校官方页面或 App 直连原生校园登录页由本人完成，当前交付 **离线课表与找课**、**本科教务查询**、**轻新课堂录播与受控直播**、**图书馆三级空间选座** 及 **Glisse 液态玻璃底栏**；主线工程位于 `mobile/`，默认分支为 `main`，完整迭代记录见 [CHANGELOG](CHANGELOG.md)。

---

## 界面预览

> [!NOTE]
> 以下界面全部基于**合成示例数据**导出，不含任何真实课表、个人账号或真机敏感截图。部分旧预览图拍摄于底栏 3/4 席可固定改版前，当前实装以「今日／课表／[可选固定项]／更多」及顶栏「应用设置」为准。

### 浅色核心体验

<table>
  <tr>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/today-light.png" width="196" alt="今日焦点 · 浅色" /><br />
      <b>今日焦点</b><br />
      <sub>本地语录 · 分段波浪进度 · 时间轴</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/schedule-week-light.png" width="196" alt="课表周视图 · 浅色" /><br />
      <b>课表周视图</b><br />
      <sub>相邻错色 · 全宽层叠冲突抽屉</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/library-l2-light.png" width="196" alt="图书馆 L2 楼层平面示意图" /><br />
      <b>图书馆 L2 示意</b><br />
      <sub>专绘楼层方位 · 区域热区导览</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/library-l3-light.png" width="196" alt="图书馆 L3 选座与胶囊" /><br />
      <b>图书馆 L3 选座</b><br />
      <sub>1.72:1 等比选座 · 悬浮预约胶囊</sub>
    </td>
  </tr>
</table>

### 深色模式与学期内找课

<table>
  <tr>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/today-dark.png" width="196" alt="今日焦点 · 深色" /><br />
      <b>今日 · 深色</b><br />
      <sub>暗色柔光场 · 授课进度焦点卡</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/library-l3-dark.png" width="196" alt="图书馆 L3 选座 · 深色" /><br />
      <b>图书馆选座 · 深色</b><br />
      <sub>状态色阶 · 时段轴快捷预约</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/course-search-light.png" width="196" alt="学期内找课" /><br />
      <b>学期内找课</b><br />
      <sub>本机离线搜索 · 按日期聚合排课</sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="docs/showcase/settings-dark.png" width="196" alt="设置页改版前预览 · 深色" /><br />
      <b>设置页（改版前预览）</b><br />
      <sub>现已拆分为「更多」与顶栏「应用设置」</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>展开查看：12 套着色器背景主题与「宣纸双杏」品牌图标（28B-1）</b></summary>
<br />
<p align="center">
  <img src="docs/showcase/backdrop-themes.png" width="760" alt="四套背景主题预览：柔和弥散、流光丝绸雾、极光柔幕、晨昏地平线" /><br />
  <sub>单 Pass <code>FragmentProgram</code> 背景主题首批示例（柔和弥散 / 流光丝绸雾 / 极光柔幕 / 晨昏地平线）；当前已交付完整 12 套浅/深色背景预设、浅深色独立偏好保存、前台持续流动与切页 400 ms 最高 1.9× 加速。</sub>
</p>

| 适用亮度 | 主题预设 | 视觉特征 |
|---|---|---|
| **浅 / 深色自适应（4 套）** | `柔和弥散`（默认） · `流光丝绸雾` · `极光柔幕` · `晨昏地平线` | 四色光场、域扭曲丝绸柔雾、垂幕光带、弧形天际线 |
| **浅色专属（4 套）** | `紫藤薄雾` · `青屿水彩` · `蜜桃水彩` · `蓝天云雾` | 雾紫网格渐变、纸纹湿边水彩、晴空疏云 |
| **深色专属（4 套）** | `月弧微光`（静态） · `深海涡流` · `翡翠极光` · `黑灰轨迹` | 冷月夜幕、青蓝漩涡、星光极光帘、墨黑锥形光轨 |

<br />
<p align="center">
  <img src="docs/showcase/app-icon-rounded.png" width="72" height="72" alt="小杏er 宣纸米暖底双杏仁嫩芽启动图标" /><br />
  <sub>应用启动图标 <code>28B-1</code>：宣纸米暖底（<code>#F7EEDF</code>）镂空双杏仁与夹缝嫩芽，矢量原稿见 <a href="design/app-icon-v28b-paper.svg">app-icon-v28b-paper.svg</a>。</sub>
</p>
</details>

---

## 核心能力

<table>
  <tr>
    <td valign="top" width="50%">
      <h4>课表导入、多视图与离线找课</h4>
      <ul>
        <li><strong>官方导出优先</strong>：优先解析教务二进制 XLS（DOM 同次校验备用），整批校核与完全重复去重（兼容全/半角括号），失败自动保留既有课表与备份。</li>
        <li><strong>今日 / 周 / 日视图</strong>：「今日」汇聚教学周、此刻/下一节焦点卡、分段波浪进度、时间轴与 24 条离线语录（可选「在线一言」）；周表默认五列同屏（可选周末七列）、相邻错色与全宽层叠冲突抽屉。</li>
        <li><strong>学期内离线找课</strong>：在「课表」顶栏按部分课名检索当前所选学期，保留全部同名排课并按日期列出，直达详情与课堂入口。</li>
      </ul>
    </td>
    <td valign="top" width="50%">
      <h4>轻新课堂录播与受控直播</h4>
      <ul>
        <li><strong>目录直取与离线浏览</strong>：支持批量导入或单课刷新，按同学期精确汇总全部同名课程来源；分页完整后原子入库，点播前再核验当次学校权限。</li>
        <li><strong>0.66–0.67 受控直连直播</strong>：默认显示录播，切入「直播」按需走受限 HTTPS 直连查询；支持会话失效重登续查、四直连节点（<code>qxkt1</code>–<code>qxkt4</code>）逐跳校验、双路直播校时与退避、单路重试与小窗自动补位及安全音频移交，稳定播放由 Media3 事件驱动同步。</li>
        <li><strong>原生多画面播放器</strong>：默认 PPT 主画面 + 教师小窗（可切学生画面），支持小窗拖放与双指缩放、主辅互换、横竖屏滑动/拖动居中预览时间、单音频焦点及本机续播。</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td valign="top" width="50%">
      <h4>图书馆三级空间选座</h4>
      <ul>
        <li><strong>可固定常用入口</strong>：从「更多」进入，或点击右上角图钉固定在底栏第 3 席；固定页切入后按需加载，合成示例零学校请求。</li>
        <li><strong>L1 → L2 → L3 渐进选座</strong>：L1 楼层目录 → L2 专绘平面示意图（独立 2F 构图与 3–5F 含中庭、北向及连续 L 形西 C 区）→ L3 等比 <code>1.72:1</code> 平面选座图 / 4 列可搜网格双视图。</li>
        <li><strong>防误触确认流</strong>：内置 <code>08:30–22:00</code> 时段轴、余位复核与防连点 <code>QuietSheet</code> 二次确认、「我的预约」焦点票卡及原生取消。</li>
      </ul>
    </td>
    <td valign="top" width="50%">
      <h4>本科教务三项只读查询</h4>
      <ul>
        <li><strong>三项查询入口</strong>：覆盖<strong>考试安排</strong>（合并提前与期末场次并标明来源）、<strong>课程成绩</strong>（单学期或全部学期，含分页完整性校验）与<strong>体测成绩</strong>（展示总分、等级及有值单项原文）。</li>
        <li><strong>顶栏双线路切换</strong>：校园网直连与学校 WebVPN 一键切换，独立会话隔离与受限官方网页回退；查询后自动折叠为页顶紧凑筛选卡。</li>
        <li><strong>固定席零自动联网</strong>：固定到底栏的教务页在恢复、横滑经过与切入时保持零自动联网、零查询、零认证，仅由本人点击「连接教务系统」后手动发起。</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td valign="top" width="50%">
      <h4>原生校园认证与双源应用更新</h4>
      <ul>
        <li><strong>直连原生登录</strong>：提供账号密码、6 位短信二次验证、企业微信扫码（仅主动点击后导出相册）与手机号登录，保留官方 WebView 兜底及 WebVPN 扫码。</li>
        <li><strong>登录与会话复用</strong>：图书馆查询优先复用校园会话，无需先保存密码。预约或取消中断后只查结果，不重复提交。默认不保存密码。仅本人主动勾选并完成学校验证和票据回跳后，才用 Android Keystore 在本机加密保存一组账密。前台补登仅限录播、图书馆和另行授权的教务直连查询，详见<a href="docs/CAMPUS_LOGIN.md">校园登录指南</a>。</li>
        <li><strong>CNB + GitHub 双源更新</strong>：0.65 起正式双包启用 P-256 签名清单检测、前台断点续传（HTTP 206）、包身份复验与双确认系统安装。</li>
      </ul>
    </td>
    <td valign="top" width="50%">
      <h4>柔光视觉、Glisse 底栏与无障碍</h4>
      <ul>
        <li><strong>Glisse 液态玻璃底栏</strong>：静止态单 Pass 模糊外壳配上下边缘高光；按压或横向拖动由闭式阻尼弹簧驱动 <code>1.06×</code> 零模糊放大透镜 <code>liftedLens</code> 与滑动预览高亮，路由与 Hero 期间暂停采样。</li>
        <li><strong>原创字体与图标体系</strong>：「今日」「课表」「图书馆」展开大标题采用自研 <strong>B1 Macintosh Skeletal Filled</strong> 矢量轮廓及 <code>1350 ms</code> 逐笔描边；全应用统一 50 个离线 IconMCP SVG 图标。</li>
        <li><strong>完整降级与适配</strong>：支持 Monet 动态配色、系统字号/整体缩放（<code>320dp</code> + <code>2.0×</code>）、高对比度实底轮廓及减少动画静帧切换。</li>
      </ul>
    </td>
  </tr>
</table>

---

## 开发进度与演进

当前最新源码为 **小杏er 0.68 候选（版本码 28，尚未公开发布）**，最新公开预发布仍为 **小杏er 0.67（版本码 27）**（2026-12-28 预发布）。主线已启用 `quality` 必过保护，详见[0.68 候选说明](docs/releases/0.68.md)与[0.68 候选验证](docs/STATUS.md#068-候选验证)。

### 版本与里程碑演进

| 阶段 / 版本 | 主要交付与合入线索 | 验证与当前状态 |
|---|---|---|
| **v0.68（候选 · 未发布）** | [校园登录优化 V2](docs/releases/0.68.md) 已随 [PR #47](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/47) 合入。改进图书馆会话复用、录播恢复和前台补登保护 | 冻结源码 `aed895c` 的[候选 CI](https://github.com/zhihaorao8-web/bucm-campus-prototype/actions/runs/52701649752)、全量宿主、离线模拟器隔离测试、本地双包核验及同类型 0.67 覆盖升级通过；真机登录、短信切换、关闭重开及自然失效恢复按用户要求暂缓。详见[验证范围](docs/STATUS.md#068-候选验证) |
| **v0.67（最新公开预发布）** | [直播会话恢复、四节点支持和播放器改进](docs/releases/0.67.md) | [PR #45](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/45) 已合入，GitHub 与 CNB 双源发布，双通道更新清单已验签 |
| **v0.66** | 课堂直播四阶段优化（[PR #38](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/38) · [PR #39](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/39)）：窗口与录播分离、课程中心复用与失败分类、单路重试与小窗补位、Media3 事件驱动状态同步 | 已合入 `main` 并双源预发布；宿主全量、14 项模拟器 Media3 合成测试及 0.65→0.66 升级验证通过；物理真机实播待校方开播后验 |
| **v0.65 & CNB 更新体系** | Android 应用内更新 U1–U5（[PR #36](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/36) · [PR #37](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/37)）：P-256 离线验签清单、前台检查、HTTP 206 断点续传与退后台恢复、授权后二次确认安装 | 已合入 `main`；GitHub 归档，CNB 正式清单随 0.65 启用序号 2；模拟器双通道升级与暂停恢复通过 |
| **架构优化 AO-1–AO-7** | 会话代次与清理协调、部分退出重试提示、教务结果绑定、课堂点播/登录恢复/图书馆写后查单/课表导入隔离、原生通道拆分与资源清单校验（[PR #35](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/35)） | 已合入 `main@0b53669`；全量宿主回归、集成测试分析、4 项原生通道隔离测试与 R8 XLS 验证通过 |
| **v0.64** | Glisse 双状态液态玻璃底栏 LG-1–LG-4（[PR #31](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/31)）+ 轻新课堂 HTTPS 直连直播首版（[PR #32](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/32)） | 已合入 `main@a44b0fc`；`25102RKBEC` 真机与 `Pixel_8_API_36` 底栏视觉评分 94–95/100 |
| **v0.62–v0.63** | 性能优化首轮与第二轮（[PR #28](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/28) · [PR #29](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/29)）：1/4 离屏动态背景与 33 ms 共享脉冲、Worker Isolate 大档案处理、成绩按需构建、WebView 延后初始化 | 已合入 `main@6f0451b`；Android 17 真机冷启动 PSS 223.54→171.39 MiB，稳态背景 GPU 192–196 MHz；切周 Raster 与 60/90 Hz 复测见进度文档 |
| **v0.6–v0.61** | 更名「小杏er」、本科三项教务查询、3/4 席可自选固定底栏、UI 目录 8 域归档与代码结构阶段 1–4B（[PR #23](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/23) · [PR #24](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/24) · [PR #26](https://github.com/zhihaorao8-web/bucm-campus-prototype/pull/26)） | 已合入 `main`；模拟器与真机完成校园网/WebVPN 双线教务核验 |
| **v0.1–v0.5.2** | 共享 Java XLS 核心、录播直取与原生双流播放器、图书馆三级空间选座、原生校园登录、柔光亚克力、B1 艺术字、12 套主题与 `28B-1` 图标 | 已随历次预发布交付；详见[开发进度与下一步](docs/DEVELOPMENT_PLAN.md) |

> [!NOTE]
> **持续待验与未开放范围**
> - **独立待验**：校园登录 V2 现场与日常观察（本轮 0.68 候选按用户要求暂缓真机登录、短信切换、关闭重开及自然失效恢复，另含直连扫码与手机号真机实测）、活跃校方直播物理真机整版实播、图书馆物理真机提交/取消、完整 TalkBack 与系统预测返回、以及正式生产签名建立（跟踪清单见 [DEVELOPMENT_PLAN](docs/DEVELOPMENT_PLAN.md#独立待验与待确认事项)）。
> - **当前未开放**：WebVPN 直播、校方观看记录上报、线上互动、图书馆其他业务、课程提醒、社区、视频离线下载、后台播放及 iOS / Windows 交付。

---

## 下载安装

**当前最新公开下载为小杏er 0.67（版本码 27，适用于 Android 8.0 及以上 / API 26+）。** 当前源码已推进至 **0.68 候选（版本码 28，尚未公开发布，暂无公开安装包或应用内推送，见[0.68 候选说明](docs/releases/0.68.md)）**。若已安装 0.65 或 0.66，可直接在应用内升级至 0.67，详见[应用内更新](#应用内更新)。

| 安装包类型 | 适用场景 | 大小 | CNB 国内直连（推荐） | GitHub 归档 |
|---|---|---|---|---|
| **正常版（release）** | 日常使用，关闭测试诊断与测试入口 | ~68.0 MiB | [CNB 下载 0.67 正常版](https://cnb.cool/xiaoxinger/releases/-/releases/download/v0.67/campus-schedule-0.67-android-release.apk) | [GitHub 下载 0.67 正常版](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/download/v0.67/campus-schedule-0.67-android-release.apk) |
| **测试版（debug）** | 问题排查，内置可复制、可清空的白名单内存诊断 | ~176.4 MiB | [CNB 下载 0.67 测试版](https://cnb.cool/xiaoxinger/releases/-/releases/download/v0.67/campus-schedule-0.67-android-debug.apk) | [GitHub 下载 0.67 测试版](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/download/v0.67/campus-schedule-0.67-android-debug.apk) |

[CNB 发布页](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.67) · [GitHub 发布页与 SHA-256 校验文件](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases/tag/v0.67) · [0.67 详细版本说明](docs/releases/0.67.md) · [0.68 候选说明（未公开发布）](docs/releases/0.68.md) · [完整变更记录](CHANGELOG.md)

> [!TIP]
> 两包均启用录播目录直取，包名（`cn.bucm.campus_schedule`）与兼容开发签名相同。手动安装可在同签名的两种构建间切换，应用内更新仅推荐同类型版本；早期 Java 原型使用不同包名。

### 应用内更新

1. **首次升级**。0.65 或 0.66 用户可直接在应用内检查更新。使用 0.64 或更早版本时，请从上方 CNB 或 GitHub 下载同类型的 0.67 APK，直接覆盖安装，无需卸载。普通开发包与 CI 预览包未启用正式更新。
2. **检查版本**。打开「应用设置 → 项目信息 → 检查更新」。应用在前台默认每 24 小时至多自动检查一次。关闭自动检查后仍可手动检查。「稍后提醒」仅本次运行有效，跳过版本后可在同页恢复提醒。
3. **下载更新**。发现新版后查看说明，点「下载更新」。切到后台会暂停，回到前台可从「项目信息」继续下载。也可选「前往浏览器下载」。
4. **确认安装**。校验通过后点「确认安装」。如 Android 要求授权，点「前往系统授权」，允许小杏er安装未知应用，返回后再次确认。取消系统安装后可以重试或清理安装包。
5. **核对结果**。重新打开应用，在「项目信息」核对版本。若提示校验失败，请重新检查或通过上方发布页核对版本和摘要，勿安装校验失败的文件。

---

## 技术架构

应用采用 **Flutter + Riverpod 分层主工程 + 共享 Java 解析核心 + 受控公开网页脚本 + Android 原生媒体与验签组件** 的混合架构：

```mermaid
flowchart LR
  UI["Flutter UI & Design Tokens<br/>(mobile/lib/ui, design, shaders)"]
  APP["Riverpod 状态 · 协调器 · 更新模块<br/>(application, domain, data)"]
  PLAT["受控桥接与公开网页脚本<br/>(mobile/lib/platform, assets/*.js)"]
  NATIVE["Android 宿主 · Media3 · Keystore · 验签<br/>(mobile/android, WebView)"]
  JAVA["7 个共享 Java 核心<br/>(src/cn/bucm/campusprobe)"]

  UI --> APP
  APP --> PLAT
  PLAT --> NATIVE
  NATIVE --> JAVA
```

| 核心模块 | 实现机制与架构职责 |
|---|---|
| **课表解析与离线找课** | 复用根目录 `src/` 下 7 个共享 Java 核心（基于 Apache POI HSSF 解析官方二进制 XLS、处理北京时间作息分段与周次），通过方法通道返回结构化结果；`ScheduleImportCoordinator` 管理 DOM 备用提取、轮询取消与学期起点，原子持久化并保留有效备份；`searchCourseOccurrences` 在本地完成当前学期检索。 |
| **录播直取与多画面播放** | 按服务可达性自动选择校园直连或官方 WebVPN（保留手动切换，不读取 Wi-Fi 名称）；`ClassroomImportCoordinator` 与 `ClassroomCourseController` 协调完整分页原子归档；点播时核验原学校课程 ID + 录播 ID 与当次权限，移交 Android 原生 Media3 `ClassroomPlayerGroup` 多路同步解码与单音频焦点管理。 |
| **受控课堂直播（0.66–0.67 升级）** | `ClassroomLiveController` 与隔离受限 HTTPS 直连会话隔离录播 WebVPN 路径，支持会话失效重登续查、四节点（`qxkt1`–`qxkt4`）逐跳校验、分离直播窗口与录播进度、复用课程中心并细分失败类型；原生侧支持单路重试、小窗自动升为主画面、双路校时与退避、2 秒持续缓冲音频移交及 Media3 事件驱动状态通知。 |
| **图书馆三级空间选座** | L1/L2 仅同源只读拉取 `/ic-web/seatMenu` 构建楼层与专绘示意图；进入 L3 后按需加载座位并按 `1.72:1` 校方画布比例映射（缺坐标自动回落可搜网格）；`LibrarySeatQueries` 将预约/取消确认绑定到当前会话与查询，中断后只读查单不自动重发写操作。 |
| **本科教务与原生校园认证** | `TeachingQueryView` 复用双线路顶栏胶囊、结果请求绑定与按视口构建；直连原生登录支持密码、短信、扫码与手机号，`CampusLoginCoordinator` 同时只允许一个登录流程。`CampusLoginRecovery` 限定前台补登范围。退出清理支持部分失败复核与重试。 |
| **Glisse 底栏与两轮性能优化** | `GlassNavigation` 与 `AppLiquidGlass` 管理单 Pass 静止外壳、闭式阻尼弹簧 `liftedLens` 与 `BackdropSuspensionScope` 转场暂停；第二轮优化采用 1/4 离屏背景贴图与 33 ms 共享脉冲、Worker Isolate 大档案处理、角标内存索引及首用前主线程 WebView 守卫。 |
| **CNB 双源更新与架构治理** | `UpdateManifestVerifier` 与客户端更新模块实现 P-256 离线签名校验、环境/构建隔离、HTTP 206 断点续传及安装前双重核验；AO-1–AO-7 拆解原生通道并建立 `flutter_sources.py` 资源一致性检验。 |

设计改动须先查[项目架构设计规范](docs/ARCHITECTURE_STANDARDS.md)与[架构与复用索引](docs/ARCHITECTURE.md)；专项协议见[校园登录指南](docs/CAMPUS_LOGIN.md)、[课堂协议与恢复](docs/CLASSROOM.md)、[播放器与来源](docs/PLAYER.md)、[图书馆协议与维护](docs/LIBRARY.md)和[界面与交互规范](DESIGN.md)。

---

## 安全与验证边界

> [!IMPORTANT]
> **认证与数据保护底线**
> - 认证全部由本人在 App 直连原生校园登录页或学校官方页面完成；仅当本人主动勾选并完成全套验证与服务票据回跳后，才通过 Android Keystore（`AES/GCM/NoPadding`）加密保存一组账密，并在「隐私与数据」提供独立清除入口；**不保存短信/图形验证码或二维码原图**，认证不经开发者服务器。
> - 始终保持正常 TLS 校验、逐跳域名与媒体路径白名单校验；**不读取 Wi-Fi 名称**或申请位置权限。
> - 课表、录播目录与本机续播元数据保存在本地；退出学校会话时清除已保存账密、录播上下文、续播进度与学校会话并保留离线课表，部分失败时明确提示并支持重试。
> - 诊断记录仅在 `debug` 包内存中保留脱敏阶段、类别、计数与耗时，不含学校地址、课程或凭据，不自动上传。

### 验证状态概览

| 维度 | 已有验证证据 | 仍待独立验证 |
|---|---|---|
| **课表、导入与找课** | 官方 XLS 与稳定 DOM 各 31 条整学期逐项对照（0 差异）、单周切换保护、WebVPN 回跳后手动继续导入、隔离 R8 XLS 实测、学期内离线找课 | 「无课表课程」独立列表待产品确认 |
| **校园认证与退出清理** | 历史真机样本覆盖密码、短信、本机加密保存、图书馆续查和 [0.66 教务自然失效恢复](docs/STATUS.md#2026-12-20-教务前台恢复-p3-24h-自然失效真机复测)。0.68 候选通过全量宿主回归及离线模拟器隔离方法通道测试（Keystore 跨业务占用/确认/撤销/清理、合成表单与隔离退出） | 本轮 0.68 候选暂缓真机登录、短信切换、关闭重开及自然失效恢复；另待补直连 CAS 扫码与手机号真机实测、录播自然失效重登、跨天自然观察、设备端模拟清理失败 |
| **本科教务查询** | 模拟器与真机完成校园网直连及学校 WebVPN 双线验收，全部学期课程成绩 47 条与校方逐字段核对 | 非空期末考试、真实多页课程成绩分页、有值体测单项及补测/免测样本 |
| **轻新课堂录播与直播** | 录播校园直连、WebVPN 回跳、真机听音与完整课时已通过；直播修复通过 16 项模拟器媒体测试，合入前有模拟器校方实播记录和用户真机测试反馈 | 0.67 发布包完整课时实播、断网恢复与自然下播；录播水印组合、门户直连回跳、自然失效恢复与跨天自然观察 |
| **图书馆座位预约** | 模拟器真实校园会话下通过原生提交、非空查单、原生取消、L1–L3 三级空间示意图、双视图与退出会话清理 | 物理真机提交、查单与取消 |
| **CNB 双源与应用内更新** | 0.67 公开双包分段回读、序号 4 清单验签与模拟器应用内升级通过；0.68 候选本地双包静态核验及离线模拟器同类型 0.67→0.68 覆盖升级通过（未上传附件或切换清单） | 0.68 候选本轮未做线上应用内下载升级；物理真机线上应用内完整升级、弱网与多运营商长链实测 |
| **两轮性能优化** | Android 17 真机 120 Hz 隔离 Release 合成对照：稳态背景 GPU 均频 827–1,004 → 192–196 MHz，冷启动总 PSS 223.54 → 171.39 MiB，固定底栏 400 条成绩滚动 Raster p95 8.80 → 7.32 ms | 60/90 Hz 同档切周与滚动复核、Phase 1C 动态背景视觉连续性目检、长时温升与首次打开真实学校页面 |
| **Glisse 液态玻璃底栏** | LG-1–LG-4 均获审核通过；`25102RKBEC`（Android 17 / 120 Hz Impeller Vulkan）配对合成实测视觉评分 94/100，`Pixel_8_API_36` 上 LG-4 合成视觉评分 95/100 | 更多机型与刷新率组合独立验证 |
| **界面与无障碍** | 柔光亚克力、B1 艺术标题、`28B-1` 图标、`0.41.1` 转场黑块修复及窄屏/2.0× 大字/高对比合成预览持续覆盖 | 更多真机 Vulkan 样本、完整 TalkBack 朗读、系统预测返回预览与取消 |

精确源码 SHA、CI 运行记录、双包摘要与各阶段详细对照数据见 [STATUS](docs/STATUS.md)、[0.68 候选验证](docs/STATUS.md#068-候选验证)、[0.68 候选说明](docs/releases/0.68.md)、[0.67 发布验证](docs/STATUS.md#067-发布验证)、[第二轮真机对照](docs/archive/STATUS_0.61_0.64.md#性能优化第二轮真机合并验收)、[0.67 发布说明](docs/releases/0.67.md) 与 [当前开发进度](docs/DEVELOPMENT_PLAN.md)。

---

## 开发与构建

Flutter SDK 固定为 `3.47.9`（引擎提交 `c197ca5199e9ee5661e865596c9c07294dfab51c`），Windows 命令行统一使用 PowerShell 7（`pwsh`）。根目录**不是 Gradle 工程**，Android 主工程位于 `mobile/android/`；根目录 7 个共享 Java 核心与 `AndroidManifest.xml`（唯一版本来源）仍参与构建，请勿删除。

```powershell
# 1. 校验锁定依赖并同步共享 Java 核心与公开网页资产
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
<summary><b>展开查看：工程结构、双包构建命令与分支说明</b></summary>

### 工程结构

```text
mobile/                      Flutter Android 主应用、着色器与合成测试
src/cn/bucm/campusprobe/     7 个共享 Java XLS / 作息 / 媒体核心
assets/                      受控公开网页脚本与第三方许可
scripts/                     依赖准备、分层检查、更新签名与双包构建核验工具
design/                      品牌图标（28B-1）与 50 个离线 IconMCP SVG 素材
docs/                        生效需求、进度、架构、验证证据、发布记录与界面预览
AndroidManifest.xml          应用唯一版本来源
```

### 双包构建与 CI 说明

- **发布候选检查**：运行 `python scripts/check.py --all` 并补齐 Android 宿主、R8 XLS 与 Media3 专项验证。
- **双包构建**（在 `mobile/` 目录顺序执行，避免插件注册表冲突；正式发布双包另按 [双包规范](docs/BUILD_VARIANTS.md) 传入 U5 更新公钥配置）：
  - 正常版：`flutter build apk --release --dart-define=CAMPUS_DIRECT_CATALOG=true --dart-define=CAMPUS_TEST_DIAGNOSTICS=false`
  - 测试版：`flutter build apk --debug --dart-define=CAMPUS_DIRECT_CATALOG=true --dart-define=CAMPUS_TEST_DIAGNOSTICS=true`
- Windows 建议将 pub 缓存与工程置于同盘，CI 按分支分层执行检查，详情见 [Flutter 开发说明](docs/FLUTTER.md) 与 [双包规范](docs/BUILD_VARIANTS.md)。

### 分支说明

- `main`：经审核的 Flutter Android 主线，已启用 `quality` 必过保护。
- [`codex/legacy-java-prototype`](https://github.com/zhihaorao8-web/bucm-campus-prototype/tree/codex/legacy-java-prototype)：早期 Java 测试原型，固定保留原主线 `611ec8e` 与历史发布附件。
- 日常功能与结构迭代在独立工作分支推进，阶段进展见 [当前开发进度](docs/DEVELOPMENT_PLAN.md)。

</details>

### 文档索引

| 类别 | 文档入口 |
|---|---|
| **需求与进度** | [分支交接](docs/HANDOFF.md) · [生效需求与授权](docs/PROJECT_BRIEF.md) · [开发进度与公开版本](docs/DEVELOPMENT_PLAN.md) · [验证证据](docs/STATUS.md) |
| **设计与架构** | [项目架构设计规范](docs/ARCHITECTURE_STANDARDS.md) · [架构与复用索引](docs/ARCHITECTURE.md) · [界面与交互规范](DESIGN.md) · [图标系统](docs/ICON_SYSTEM.md) · [品牌素材](design/branding/README.md) |
| **校园登录** | [现行流程、权限矩阵与排障](docs/CAMPUS_LOGIN.md) · [调研证据与方案取舍](docs/research/CAMPUS_LOGIN_RESEARCH.md) |
| **业务规则** | [课程时间](docs/COURSE_TIME_RULES.md) · [课堂协议与恢复](docs/CLASSROOM.md) · [播放器与来源](docs/PLAYER.md) · [图书馆座位协议与维护](docs/LIBRARY.md) |
| **开发与协作** | [开发入口](docs/DEVELOPMENT.md) · [Flutter 工程](mobile/README.md) · [维护说明](AGENTS.md) · [项目管理与文档分工](docs/PROJECT_MANAGEMENT.md#文档与证据分工) · [文档管理与沉淀规范](docs/DOCUMENTATION_STANDARDS.md) · [DeepSeek 派单](docs/PROJECT_MANAGEMENT.md#deepseek-派单与复核) · [Stitch Loop 巡检](docs/STITCH_LOOP.md) · [首批 18 项审查](docs/research/STITCH_LOOP_REVIEW.md) · [PR 模板](.github/PULL_REQUEST_TEMPLATE.md) |
| **构建与验证** | [Android 构建与专项验证](docs/FLUTTER.md) · [分层测试](docs/TESTING.md) · [测试版诊断](docs/TEST_DIAGNOSTICS.md) · [双包规范](docs/BUILD_VARIANTS.md) · [版本规范](docs/VERSIONING.md) · [应用更新协议](docs/APP_UPDATE.md) · [GitHub 与 CNB 发布流程](docs/APP_UPDATE.md#u5-正式镜像操作顺序) · [第三方许可](docs/THIRD_PARTY.md) |
| **调研与验收方法** | [教务查询调研](docs/research/TEACHING_QUERIES.md) · [会话跨天验证](docs/research/SESSION_LONGEVITY_TEST.md) · [播放器验收](docs/research/PLAYER_ACCEPTANCE.md) |
| **版本与历史资料** | [历史进度与证据归档](docs/archive/INDEX.md) · [更新日志](CHANGELOG.md) · [历版说明与复盘](docs/releases/) · [原始需求](docs/requirements/) · [架构优化历史任务单](docs/ARCHITECTURE_PLAN.md) · [A–F 优化台账](docs/MAINTENANCE_PLAN.md) · [早期 UI 验证](docs/research/UI_VALIDATION.md) |

---

<div align="center">
<sub>本项目为非官方研究与个人使用预发布，不代表学校开放了第三方 API 或正式单点登录接入。仓库与 CI 仅允许合成样本，真实课程、截图、HAR、学校会话、设备标识及签名密钥均不提交。</sub>
</div>
