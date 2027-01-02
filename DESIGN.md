# 界面与交互开发规范

更新：2027-01-02。适用当前Flutter Android课表、本科教务查询、轻新课堂录播及直连直播、图书馆座位预约，保留0.3已验收的MIUIX结构、柔光亚克力和B1标题。本文是当前组件规范；需求见[PROJECT_BRIEF](docs/PROJECT_BRIEF.md)，公共计算见[ARCHITECTURE](docs/ARCHITECTURE.md)，验证证据见[STATUS](docs/STATUS.md)，独有模拟器采样见[UI验证](docs/research/UI_VALIDATION.md)。旧UI计划已精简，不覆盖本文。

## 开发顺序与参数来源

后续页面设计、画布出稿和视觉验收不再单列高对比度模式，也不提供应用内「色彩对比度」选项。浅色、深色均须满足下文的文字与边界可读性要求。已有系统辅助功能适配由公共策略处理。

新增/修改页面先确定已有组件和状态，再组合布局。页面不自行复制主题、材质降级、顶栏雾化、路由或分段指示器算法。需要新变体时先在公共组件加入具名参数，再在本文记录用途与验收；不要复制整套组件到另一页面。

| 层次 | 代码入口 | 使用规则 |
|---|---|---|
| 固定配色 | [app_palette.dart](mobile/lib/design/app_palette.dart) / [backdrop_styles.dart](mobile/lib/design/backdrop_styles.dart) | 默认强调色、浅深色fallback、课程/环境光色板与多背景主题四页子样式色板（`BackdropTheme` / `BackdropStyleSpec`）。主题和默认外观引用同一强调色值 |
| 基础/语义参数 | [app_tokens.dart](mobile/lib/design/app_tokens.dart) | AppSpace间距、AppLayout安全布局/触控、AppType字阶、AppRadius圆角、AppMotion时长/曲线 |
| 组件参数 | 同文件AppHeader、AppSurface、AppControl | 顶栏、不同密度材质、维护按钮按用途取值，不以相同数值推断相同用途 |
| 主题语义 | [app_theme.dart](mobile/lib/ui/common/app_theme.dart) | 正文、表面、主操作、异常优先使用Theme.colorScheme/textTheme；MIUIX经MiuixThemeBridge同步 |
| 系统/偏好策略 | [visual_policy.dart](mobile/lib/ui/common/visual_policy.dart) | AppVisualPolicy 统一系统辅助功能、减少动画、透明材质与底栏模糊条件；不在页面重抄组合判断 |

常用间距为 4/8/12/16/20/24/32dp。主内容按安全可用宽度调用 `AppLayout.pageHorizontalInset`，≤360dp 左右 16，其余 24，设置子页默认 16，底部默认 32 叠加安全区。项目信息 04 采用主内容水平边距，底部保留安全区。字阶正文16、辅助14、标题17/22、普通页标题34/30、今日焦点时间38；窄周表9/10与B1展开标题40有独立用途。系统字号继续生效，不为塞入文字关闭缩放。

## 三层令牌与组件语义

1. 基础层由 `AppPalette`、背景色板及 `AppSpace`、`AppRadius` 等尺度组成。固定色值只在 design 层定义，校方数据与用户动态色不硬编码。
2. 语义层由 `appTheme` 注册 [AppSemanticColors](mobile/lib/design/app_semantic_colors.dart)。`info/warning/success/danger` 提供深浅两套容器、前景、描边、弱化文字。页面用 `appToneOf` 配合 `AppVisualPolicy` 取色。带语义容器用 `container` 和 `foreground`，直接绘在页面或抽屉底色上的状态文字与图标用 `accent`。状态同时有文字与语义，正文和次要文字对底目标至少 4.5:1，有意义的边界至少 3:1。
3. 组件层使用 `AppControl`、`AppHeader`、`AppSheetHandle`、`AppSurface`、`AppLiquidGlass`。按钮和输入沿用 Material 与 MIUIX 共用主题，控件不自行推断认证、忙碌或请求状态。

### 组件选型 Do / Don't

| 场景 | Do | Don't |
|---|---|---|
| 按钮层级 | 每阶段至多一个可用的 `prominent` 主操作，`tonal` 给常规/恢复，`outlined` 给替代/取消，`destructive` 明示危险对象。宽度由 `expand` 单独决定 | 不让未来步骤的禁用按钮压在当前可用操作上，不把不可逆操作设为默认焦点 |
| 核对与提交 | 「核对预约」→「提交预约」，「预览课表」→「确认导入」。真实写操作前展示对象、范围和后果 | 预览/核对步骤禁用「确认」字样，不在查看或重试时隐式提交 |
| 当前图标语义 | 校园/直播登录复用 `AppIcons.globe`，退出用 `AppIcons.logOut`，图书馆用 `AppIcons.book`，考试用 `AppIcons.calendar`，成绩用 `AppIcons.grade`，体测用 `AppIcons.fitness`。操作保留可读名称 | 登录与退出不得共用离开箭头，不以图标或颜色单独表达状态 |
| 常驻数据 | `AppKeyValueRow` / `AppKeyValueGroup` 展示关键值，按组对齐，标签上限 40%，内宽不足 260 或 ≤320 且正文 16 放大到 ≥24 时自动上下排，长值换行 | 不用 0 代替缺失，不把数值 0 误标为「未提供」，不可用与缺失分开 |
| 提示与披露 | `AppInlineAlert` 仅就近呈现单行短词状态或不可逆风险，常规四边 12，单行紧凑态横 12 纵 8。合规边界、授权条件、使用范围与术语统一收进 `AppInfoDisclosure` 的 `(i)` 轻弹层，长文用 `QuietSheet`，破坏性操作单独确认 | 禁止在页面正文平铺多行解释性文字、操作旁白或流程复述；重要条件不得依赖悬停或短暂通知 |
| 结构化输入 | 日期用 Picker，少量互斥值用分段，学期与枚举用锚定菜单，线路用 `AppRouteSelector` 和 `showAppRouteMenu<T>` 任意项列表 | 不要求手填固定格式、枚举编码，不把空串学期当作取消 |
| 数据状态 | 等待显示当前阶段，考试安排、课程成绩和体测成绩手动查询使用流光骨架，完成后区分空结果、单字段缺失、可确认范围内的部分失败与不可用原因 | 不把请求失败、分页不全显示为无结果，不将查询骨架扩大到连接或认证阶段 |

### 间距、等距内缩与连续圆角

同一层只设置一次外边距。卡片、表单块和弹窗通常四边对称 16，宽松焦点块 20。相关元素间 4/8、行间 12、组间 16/24。紧凑间隔 8、控件内距 12、紧凑卡片 16、焦点内距 20、次要按钮内距 12。所有常规操作热区至少 48×48dp，周表密集网格按领域特例提供替代入口。底栏光学内距 `AppLiquidGlass.dockInnerInset` 保留 6，不影响弹簧、透镜和密集绘图几何。字阶、发丝线与绘图坐标不套用间距阶梯。

- 圆角阶梯 xs 8、sm 12、md 16、lg 20、card 24、focus/sheet 28、pill 999。按钮和输入 16。相邻同心轮廓用 `AppRadius.concentric(outer, inset, min: 8)`，结果为 max(8, outer − inset)。卡片 24 减 16 得 8、减 12 得 12，焦点卡 28 减 16 得 12，分段 20 减 4 得 16。40 减 8 得 32 是通用示例，底栏实际使用独立光学参数。
- [AppShape](mobile/lib/design/app_shape.dart) 共用原生 RoundedSuperellipseBorder 和 ClipRSuperellipse。QuietCard、普通 AcrylicSurface、AppActionButton、QuietSheet 和全局 BottomSheet 顶角、Dialog、AppInlineAlert 使用连续圆角。阴影、描边与必要裁剪保持同形，普通列表只装饰，不逐卡增加裁剪或模糊。
- OutlineInputBorder 保留浮动标签缺口。周格、座位、绘图微几何和所有液态玻璃表面及回退态保留普通 RRect。液态玻璃的距离函数、法线、高光和折射都依赖普通圆角，不能仅换外层裁剪。
- 新抽屉在 `showQuietSheet` 的 `headerBuilder` 使用 `AppSheetHeader`，关闭热区固定右上，正文独立滚动。默认唯一拖动条 36×4、半径 2，顶底各 8，标题区水平 16。已有拖动条的调用方迁移时移除旧绘制或指定 `showDragHandle: false`，不重复叠加。

### 文案分级与合规（零解释性文案原则）

页面**禁止堆砌辅助解释句、操作旁白、流程复述或原理说明段落**。常驻界面只保留核心标题、状态短词、关键数据键值与当前可执行操作；避免口语、营销表达和重复摘要。

- **边界收口方式**：必要的合规边界、授权条件、保存范围、撤回路径与补充规则不得平铺为页面多行段落，统一收进就近的 `(i)` `AppInfoDisclosure` 轻浮层（或操作前确认抽屉）；确需页面常驻提示时，仅保留 **1 行极简短词标签**（如「默认不保存 · 教务须单独授权」「不保存账号密码」「未自动重发」）。
- **风险与后果直陈**：不可逆操作或违约/重复提交风险（如签到违约、清空/取消确认、提交结果未确认）保留 1 行就近短词提示，不展开为长段解释。
- **须覆盖的合规内核（页面一行短词 + `(i)` 浮层/确认抽屉承接细则）**：
  - 保存密码默认关闭。仅本人主动勾选、完成全部验证并匹配本次服务回跳后，才在本机加密保存一组账密，手机号登录不保存；默认仅供本人前台查看录播或图书馆座位时按需使用。
  - 教务须另行授权，默认关闭。仅本人前台主动直连考试、成绩、体测时按需尝试一次，额外验证由本人完成；登录后只准备学期，仍须手动查询。课表、通用登录、WebVPN 不适用。
  - 图书馆提交前展示日期、时段、座位、实际签到要求和违约后果；结果不明先核对记录，不自动重发。
  - 续播进度仅保存在本机，不代表学校观看记录。直播仅限本人前台观看有权限的当日场次，需要认证时由本人手动完成。

### 320dp 自适应顶栏

`SettingsScaffold.compactHeader` 用于无尾部操作的居中小标题，最小高度 52，保留安全区和滚动阅读底色。其余页面的 `AppAdaptiveTopBar` 默认在正常可容纳时沿用 MIUIX。「更多」通过 `inlineTitle` 让系统大标题与设置按钮同行，放大文字或空间不足时自动分行。字号、行高或可用宽度不满足单行条件时，`AppHeaderLayout` 按系统 TextScaler、语言、文字方向、安全区和两端操作测量，展开题可换行，折叠题必要时独占操作下方一行。保留返回、线路和固定图钉热区，单一标题语义、原滚动行为和雾化策略，减动画时直接交接。B1 按实际字形尺寸和操作分区判断，能完整显示即保留，裁切或重叠时才回退同名系统标题。课堂 `QuietSliverAppBar` 在 flexibleSpace 中绘制标题以保留完整系统字号、返回与完成。合成验收见 `app_header_layout`、`adaptive_top_bar`、`artistic_title`、`app_common_components` 与 `app_semantic_colors`。

固定十六进制配色集中于design目录，UI读取语义颜色/色板；系统Monet、用户选择的颜色和算法扩展课程色可动态生成。绘图控制点、媒体视口比例、文字测量和密集周表几何留在对应实现；不得把这些不同用途的值机械合成全局常量。超时、存储路径、分页和账号状态属于D阶段业务配置，不放进视觉令牌。

## 组件选择与复用

下表代码分布于 `mobile/lib/ui/` 下的 8 个域子目录（`common/`、`shell/`、`schedule/`、`classroom/`、`library/`、`teaching/`、`auth/`、`settings/`），测试入口除显式标明 `integration_test/` 外均指 `mobile/test/`；测试命令见[TESTING](docs/TESTING.md)。

| 场景 | 必须复用的入口 | 交互/布局要求 | 代表验收 |
|---|---|---|---|
| 主页面/背景 | AppShell、QuietBackdrop、GlassNavigation | 默认三席（今日/课表/更多，`AppIcons.grid`，无空位占位）与自选固定第 3 席后的四席（`图书馆` `AppIcons.book`、`考试` `AppIcons.calendar`、`成绩` `AppIcons.book`、`体测` `AppIcons.clock`，插在「课表」与「更多」之间，「更多」锚定最右）共用 `PageView` 后方的 `QuietBackdrop` 和连续时钟。`AppDestination` 保留稳定页面身份（`today`/`schedule`/`library`/`exam`/`grade`/`fitness`/`more`），四款可固定目标共用色场 `2` 并由 `BackdropStyleSpec.forSlotPosition` 与 `QuietBackdrop.pageTabs` 映射至稳定色场 `0/1/2/3`，增删或同长度替换底栏项时保持其余各页滚动状态与背景连续性。动态背景在这些页面和使用同一组件的可见全屏子页按相同基准速度持续播放，页面保留各自的色场与强度。底栏点击或横滑触发 `AppMotion.ambientBoost`（400ms），背景从当前相位短暂加速至最高 1.9 倍并回落。底栏点击以 `AppMotion.ambientChange`（560ms）柔和适配目标色场，横滑按页面位置更新，打断底栏切换时经 `AppMotion.ambientHandoff`（180ms）平滑接管。减少动画下即时切换。提供「柔和弥散（默认）/ 流光丝绸雾 / 极光柔幕 / 晨昏地平线」及八款预设。浅色提供紫藤薄雾、青屿水彩、蜜桃水彩、蓝天云雾；深色提供月弧微光、深海涡流、翡翠极光、黑灰轨迹。浅深色选择独立保存，旧偏好在适用亮度回读，课表使用较淡的色场。各页有独立滚动和折叠状态，非当前页与途经页隔离触控/焦点/语义/ticker；`今日` 与 `更多` 顶栏提供直达 `应用设置`（`AppIcons.sliders`）并原路返回来源页，存在可用且未跳过更新时经 `appUpdateProvider.select((s) => s.hasBadge)` 渲染语义角标并纳入顶栏动作缓存键，`课表` 顶栏提供找课与课表同步，录播导入入口位于「更多 → 课表与录播」；B1用于今日/课表/图书馆展开标题，嵌入式考试/成绩/体测折叠/展开与更多/设置均用系统字体；嵌入式图书馆切入后惰性加载，嵌入式考试/成绩/体测在预建、恢复、固定、横滑经过及选中切入时均不自动联网/查询/认证，保持待手动连接就绪态，从「更多」仍可打开四个原独立页 | navigation_motion、atmosphere、ui、app_update_ui |
| 设置与底栏固定 | SettingsScaffold、settingsGroup、AppArrowPreference、MiuixSwitchPreference、AppSettingsPage、DockPinButton、AppearancePage | 顶栏遮挡登记到滚动视口，保留返回和大字换行。图书馆、考试、成绩和体测页（独立与嵌入）右上角共用 `DockPinButton`，未固定倾斜显示图钉，已固定显示直立图钉及选中容器；同一时间只固定一个功能，已固定时点击移除。写入期间禁用，失败保留原选择并提示重试。图钉旋转采用 `FluidSpringValue`（`snappySpring`，`0.55↔0 rad`），按压伴随 `0.88→1.0` 脉冲微缩、容器与图标色平滑插值及 `AppHaptics.selection()`；减少动画下即时切换，静止零 `Ticker`。「更多」首卡为校园登录；应用设置保留外观、隐私与数据及项目信息（摘要反映应用更新状态，有可用更新时附语义角标），并按来源返回。`AppearancePage` 的配色组仅保留壁纸取色、强调色和色彩风格。「背景」使用单行开关和 `AppIcons.wallpaper`，控制整页背景并联动顶部 `ThemePhonePreview`。关闭时停止背景绘制和动画，停用「背景主题」与「宣纸微纹理」。重新开启时恢复对应明暗模式的主题与原来的纹理偏好。预览同步反映当前 3/4 席底栏及对应入口图标。`PrivacyDataPage` 在「学校会话」分组提供中性 `退出学校会话`（保留离线课表，部分失败时按[退出状态约定](#状态与操作约定)提示并重新确认）、独立 `清除已保存的校园账号密码`（无已保存账密时禁用，不退出会话、不删课表）及默认关闭的 `教务查询单独授权`（`MiuixSwitchPreference`，带合并 `Semantics` 与 `AppIcons.sliders`，未保存、读取不明、确认弹窗打开或写入期间禁用，不干扰原有清除控件；开启须经可滚动确认弹窗说明仅限本人前台主动连接直连考试安排、课程成绩和体测查询、每次至多提交一次、验证由本人完成、登录后仅准备可选学期且不覆盖课表/通用登录/WebVPN，取消不写入；关闭可单独撤销且保留已保存账密；失败按回读同步当前状态或提示无法确认，监听 `CampusNativeLogin.changes` 在清除、换号或退出后及时刷新），并用 `AppArrowPreference(destructive: true)` 区分「本地数据 → 清空本地课表」危险删除 | settings、teaching_consent_settings、teaching_recovery、appearance、app_update_ui |
| 应用更新（U2 / U3 / U4） | `AppShell`、`AppSettingsPage`、`ProjectInfoPage`、`showAppUpdateSheet`、`AppUpdateBadgeIcon`、`QuietSheet`、`AppActionButton`、`showAppNotice`、`tabularTime` | 覆盖 U2 前台检查、U3 应用内下载/断点续传/校验/清理及 U4 Android 系统安装升级（无 U5 发布）。`AppShell` 在冷启首帧稳定后及 `resumed` 自动检查，退后台或进入示例时调用 `background()`，示例模式禁自动，自动异常静默；弹窗前复核挂载、前台、当前路由、仅 `today`/`schedule`/`more`、非忙/横滑/重映射/动画/打开设置/示例/课表加载或错误及 `hasBadge`/`autoEnabled`/非下载中，任一不满足仅留角标不补弹；通过 `select` 隔离字节进度避免主壳高频重建，详情抽屉已关闭且校验完成时仅在主壳前台空闲安全位置显示 `showAppNotice` 轻提示。`AppSettingsPage` 经 `select` 摘要展示检查、下载及安装授权/就绪状态。`ProjectInfoPage` 检查行展示下载与安装状态并支持一键重开抽屉，保留自动开关、条件恢复（下载活跃时隐藏）、未配置时打开 GitHub 发布页与调试差异提醒。`QuietSheet` 展示版本、北京时间、大小、CNB 来源、纯文本日志及使用 `tabularTime` 的状态卡（`_AppUpdateSheet` 用 `TweenAnimationBuilder` 对确定进度做 180ms 平滑插值，进度条保留 `ExcludeSemantics` 且无 `liveRegion`，减少动画时确定进度直达目标、不定进度静态满格，320dp 大字使用简明短标题避免孤字，就绪状态前景用 `onSurface` 并保留状态图标与边框区分）：`idle` 主操作「下载更新（`unawaited` 不锁按钮）」、保留 `update-sheet-download` 浏览器兜底与稍后/跳过/恢复；非 `idle` 隐藏跳过，下载中可暂停/取消，暂停可继续/取消，校验中可取消，失败按网络可续/校验重下/存储错误分类提供重试、取消与浏览器兜底；`ready` 仅由本人点击「确认安装 / 继续安装 / 重试安装（`installUpdate`）」发起复验与安装，`needsPermission`/`denied` 说明用途与可取消并由本人点击「前往系统授权（`openInstallSettings`）」，`authorized` 禁止自动拉起、须再次本人点击「确认安装」，`checking`/`authorizing`/`installing` 禁用冲突操作并保持随时可关，`cancelled` 保留本地文件允许继续，`unavailable` 允许重试，复验失败回落 `DownloadPhase.invalid`；全部非忙 `ready` 态保留清理、关闭与浏览器兜底，关闭不隐式授权或安装，并防旧目标与重复点击 | app_update_ui、settings |
| 课程阅读顶栏 | QuietSliverAppBar | 与主/设置顶栏共享AppHeader计算，不覆盖可见内容或系统栏前景 | atmosphere、settings |
| 焦点大卡 | AcrylicSurface、FocusCourseCard、WavyProgressIndicator | 仅局部裁剪模糊；优先显示此刻/下一节、开始/结束及授课分段波浪进度条（前景可见时轻柔流动，减少动画/不可见/后台保持静态，保留清晰轨道与语义）。「正在上课」的 8dp 绿点外圈复用 `SteadyRepaintClock`，每 2.2s 呼吸一次，不改变行高。仅在前台可见、非减少动画且非高对比度时运行 | today_focus、quiet_design |
| 普通/课程卡 | QuietCard、CourseSurface、CourseRow | 普通列表与dense周表分别选材质，不逐格加BackdropFilter。`CourseSurface` 默认只绘制圆角装饰，需要裁切子内容时显式传入 `clip: true`。`QuietCard` 保留内容内边距及 `onSurface` 文字、图标前景色。完整信息有详情入口 | quiet_design、week_grid、week_stack、course_interaction |
| 课程按压/跳转 | CoursePressable、CourseCardLink、CourseDetailsRoute | 接触反馈；移动/取消释放；同一入口防重复打开；每个可见实例独立Hero身份 | course_interaction |
| 课程信息/冲突抽屉 | showQuietSheet、QuietSheet | 长内容滚动，安全区/关闭/系统返回可用；优先显示仅本次生效，不写回学校课表 | settings、week_stack |
| 维护/连接恢复 | AppActionButton、ClassroomConnectionCard、showAppNotice | 主操作默认 tonal、次操作 outline，支持 `prominent`（Filled primary 主查询）、`expand` 铺满容器与 `destructive`（outlined 语义红危险/移除按钮），统一圆角/内边距/48dp最小高度；Wrap允许换行；`showAppNotice` 统一悬浮提示并避让悬浮底栏，成功态带语义图标 | classroom_ui_polish、classroom_connection、settings |
| 校园账号登录 | `CampusLoginPage`、`CampusLoginContent`、`CampusPasswordForm`、`CampusSmsForm`、`CampusQrForm`、`CampusMobileForm`、官方 WebView | 顶部显示发起原因和学校来源。原生表单在不透明覆盖层内淡入 180ms，减少动画时即时切换。退场时立即卸载旧字段和图像，隔离触控、焦点与语义，隐藏的 WebView 全程不参与动画。直连 CAS 账号密码流程由 `CampusLoginContent` 保持 WebView 存活并隔离覆盖层焦点/语义/触控；`CampusPasswordForm` 默认不勾选「保存账号密码」（勾选项内仅保留一行短词「默认不保存 · 教务须单独授权」，完整保存范围、教务单独授权及撤销边界收进右侧 `(i)` `AppInfoDisclosure`）、支持显隐切换、错误保留账号清空密码与控件诊断脱敏；遇短信二次验证时隐藏方式标签切至 `CampusSmsForm`（6 位数字、仅在官方返回时展示脱敏手机号与发送提示、`onRequestCode` 可空、取消退出）；`CampusQrForm` 在深浅色下均采用纯白二维码承载区、覆盖载入/就绪/过期刷新/保存中/保存失败/客户端未安装或唤起失败回退提示，仅用户点击「保存二维码」时导出至系统相册并拉起企业微信/微信、保持原认证 WebView 存活且切换/取消/完成时清除二维码；`CampusMobileForm` 采用脱敏控制器、纯白图形验证码承载区与轻点/按钮刷新、本人主动发起发送且遵循校方倒计时与状态（不保存账密，遇多账号选择时退回官方页）；提供「打开学校官方页面」兜底及等待态。前台直连录播、图书馆或已单独授权的直连教务查询尝试保存凭据时沿用等待态，错密后显示原生密码表单和错误提示，遇短信继续复用本次验证页。WebVPN 沿用官方扫码；同域 HTTP 跳转由 `upgradeSameHostHttps` 改写；目标服务可用后自动关闭并由 `showAppNotice` 提示成功（已登录但保存失败时另作提示） | `campus_login_forms`、`campus_login_native`、`settings` 合成测试覆盖 320 窄屏、深浅色、2.0x 大字、错误/过期/取消/退后台及官方回退；Android 设备/真实学校另验 |
| 图书馆认证后查单 | 图书馆查询页、`showAppNotice`、“我的预约” | 普通查询沿用当时页面。预约中断后认证成功，打开请求日期所在周的“我的预约”；取消中断后刷新原预约列表。用户关闭登录时保留中断提示，恢复过程只读。 | `library_seat_queries` 核对查询范围及预约和取消请求次数 |
| 录播认证后恢复 | `CampusLoginPage`、`ClassroomConnectionCard`、录播时间线 | 用户点播遇到认证时保留原课时并说明登录后继续观看。直连按轻新课堂目录就绪返回，WebVPN 沿用校方扫码。返回后重新读取原来源和课时。取消或权限失效时回到课程并显示原因。 | `classroom_name_merge`、`classroom_preparation` 与 `auth-recovery` |
| 图书馆官方认证与回退入口（已实现） | 「更多 → 图书馆座位预约」独立页或已固定到底栏第 3 席的嵌入式「图书馆」一级页、`LibrarySeatReader.tryReuseCampusSession`、`CampusLoginTarget.library`、`LibrarySeatPage` | 需要认证时点击「登录校园账号」先无弹窗静默复用 CAS 会话并立即拉取座位状态；仍需本人认证时打开自动关闭型 `CampusLoginPage`（`CampusLoginTarget.library` 在 `/ic-web/seatMenu` 就绪后立即返回），成功后通过 `showAppNotice` 明确提醒并只读刷新（0 次自动写重试）。顶栏及异常卡继续保留显式「打开学校预约网页」进入 `LibrarySeatPage` 回退；示例模式下无论独立入口或嵌入式一级页均保持零学校请求 | 合成测试覆盖静默复用、官方页自动关闭、取消及中断零重发；Android 真机与模拟器核对 |
| 图书馆原生预约界面 | 内嵌一级页（已固定时）沿用 `MiuixTopAppBar` 与 B1 艺术标题（`MacintoshHelloHeaderOverlay`，折叠后回退系统字体）及 `AppShell` 惰性加载；从「更多」亦可进入独立 `LibrarySeatQueryPage`；三级渐进空间选座组件（`ui/library/library_floor_overview.dart` 桶导出：`LibraryFloorListView`、`LibraryFloorListSkeleton`、`LibraryFloorMiniPreview`、`LibraryFloorSchematicView`、`LibrarySpatialBreadcrumbBar`、`LibrarySpatialLocatorPill`、`LibrarySpatialLevelTransition`、`LibrarySeatViewModeTransition`）；第三级选座双视图（`LibrarySeatFloorMap`、`LibrarySeatGridRow`、`LibrarySeatPalette`、`LibrarySeatLoadingSkeleton`、`AppSectionSwitch`）、三分组紧凑筛选卡与可点状态图例、选区/时段/确认与取消 `QuietSheet`（`showLibraryAreaSheet`、`showLibraryTimeSlotSheet`、`showLibraryConfirmReservationSheet`、`showLibraryConfirmCancelSheet`）、悬浮选中胶囊与“我的预约”焦点票卡（`AcrylicSurface`、`LibraryBookingFocusTicket`、`LibraryBookingHistoryRow`、`LibraryBookingsControlsCard`） | L1（楼层）仅先拉取 `/ic-web/seatMenu` 分层展示可用楼层与方位缩略图；L2（楼层平面示意图）按二层独立绘出与 3–5 层同东北方位的 `北区`（`libraryNorthZoneRect`）及周边未标明非选座轮廓，3–5 层绘出 `西A`/`西B`/连续 L 形 `西C`（双触控区 `library-zone-westC-east` 与 `library-zone-westC-south`）/`北区`/`南区` 与 `中庭`、`↑ 北` 及北侧未标明非选座轮廓；L3（区域具体座位）进入后按需拉取座位清单并采用等比映射（`schoolCanvasAspect = 1.72` 与 `computeLibraryFloorMapLayout` 保真呈现长条及混合圆桌布局、无挤压方席与统一居中缩放显号、切区复位 `1.0x`），无坐标回落可搜分段网格；顶栏 `LibrarySpatialBreadcrumbBar` 三段与分隔符统一垂直居中对齐；控制区按“空间定位与视图 / 预约日期与时段（统一 `AppRadius.small` 与 `38dp` 高度）/ 席位统计与`仅看空闲`筛选”三组以细分隔线清晰分区；`LibrarySpatialLocatorPill`、`BreadcrumbBar` 与 `PopScope` 支持逐级返回（L3→L2→L1）；`QuietSheet` 承担规则提示与防连点确认，合成示例模式下不发起学校请求 | 按[验证证据](docs/archive/STATUS_0.1_0.4.md#2026-11-20-图书馆座位预约真实验收)与[架构索引](docs/ARCHITECTURE.md)分别验收查询、提交、取消及空间视图 |
| 考试安排查询 | 「更多 → 校园服务与教务查询」中的「考试安排」卡片或固定到底栏第 3 席「考试」的嵌入式一级页、`TeachingExamPage`、统一共享 `TeachingQueryView`（`embedded`/`active`/`scrollController`/`contentInsets`/`TeachingQueryTabController`、`TeachingQueryRouteMenuAction`、`SettingsScaffold`、`QuietCard`、`SchoolPageLoadingView`、`AppActionButton`、`showAppNotice`、`TeachingQueryOfficialPage` / `TeachingExamOfficialPage`、`TeachingTermSelector`、`showTeachingAnchoredMenu`、`showTeachingTermPopover`、`TeachingQueryNoticeCard`、`openCampusLogin`） | 三页统一布局：默认「校园网直连」与「学校 WebVPN」置于顶栏可达的锚定气泡菜单（忙碌时禁用，筛选卡收起后仍可直接切换；嵌入态经 `TeachingQueryRouteMenuAction` 与主壳顶栏同步）；学期选择采用锚定控件、屏幕内自动避让与可滚动紧凑气泡菜单（保留选中态、键盘方向键/Escape/系统返回/焦点恢复与语义）；两类共享锚定气泡在浅色与深色下均不绘制外框描边，仅以主题表面底色、圆角与阴影区分层级，并保留标题分隔线、触发器边框及内部选项选中与键盘焦点边界；首次点击主操作「查询考试安排」前将学期控件与突出主查询按钮在可用视口中部呈现，首次查询后缩为页顶紧凑卡（卡内仅留学期选择与查询按钮，切换学期/线路清旧结果且保持紧凑，离页重置；减少动画下即时切换）；次要「打开学校页面」在正常页以低权重文字按钮置于筛选卡外，读取失败或部分失败时移至错误提示旁。嵌入态显式关闭 `autoConnect` 并按需创建 `session`：预建、偏好恢复、固定、横滑经过与切入选中均保持 0 自动连接/查询/认证，须本人点击「连接教务系统」准备学期后再手动点击「查询考试安排」；切换线路仅由本人操作触发并清空旧结果；离页、替换或移除立即销毁 `session` 并使结果、认证返回与在途异步失效，重入恢复初始闲置态；独立页继续保留 `autoConnect`、学期准备与官方回退；仅在本人前台主动直连且「隐私与数据」已开启教务查询单独授权、复用会话失败需登录时触发单次恢复（登录后仅准备学期、不自动查询；WebVPN 与未授权时保持 `recoverSavedCredentials: false`）。消费 `TeachingExam.category` 与 `sourceStatuses`：每卡标明「提前考试」或「期末考试」并按返回序展示原文时间；某类失败而另一类有结果时保持 `results` 并在列表上方提示具体失败来源与校方页入口；两类均空显示「没有考试安排」（不用未发布）；无记录且存在失败来源时明确失败来源，不提示整体无考试；认证回跳仅 `connect`（0 次自动查询），官方页限定 `allowsNavigation`，合成示例零请求 | `teaching_exam_page`、`pinned_dock_preference`、`integration_test/pinned_dock_teaching` 合成验收独立与嵌入双入口、零自动联网/查询/认证、离页/替换/移除失效、居中到紧凑置顶、无外框锚定气泡、线路改名与切换、双类型标志与部分失败容错、认证回跳、官方页隔离及 320dp/1.5x/2.0x/浅深色/减少动画；Android 模拟器与真实学校另验 |
| 课程成绩查询 | 「更多」的「课程成绩」卡片或固定到底栏第 3 席「成绩」的嵌入式一级页、`TeachingGradePage`，复用统一 `TeachingQueryView`（含 `embedded`/`active`/`scrollController`/`contentInsets`/`TeachingQueryTabController`、`TeachingQueryRouteMenuAction`）、`SettingsScaffold`、`QuietCard`、`SchoolPageLoadingView`、`AppActionButton`、`showAppNotice`、`openCampusLogin`（未授权与 WebVPN 保持 `recoverSavedCredentials: false`，已单独授权且本人前台直连时单次恢复后仅准备学期）及共享 `TeachingQueryOfficialPage` / `TeachingTermSelector` / `showTeachingAnchoredMenu` / `showTeachingTermPopover` / `TeachingQueryNoticeCard` | 默认「校园网直连」并经顶栏锚定菜单切换「学校 WebVPN」（嵌入态复用顶栏 `TeachingQueryRouteMenuAction`）；独立页进入、切线、登录回跳与官方页返回仅 `connect` 准备学期（0 次自动查询）；嵌入态关闭 `autoConnect`、按需创建 `session`，切入/经过/恢复/重入均 0 自动连接/查询/认证，须本人点击「连接教务系统」后手动查询，离页/替换/移除立即销毁 `session` 并丢弃迟到结果与认证返回；复用首查前中部主卡→首查后页顶两控件紧凑卡布局，紧凑气泡菜单保留空字符串 `''` 对应「全部学期」且与未准备 `null` 区分；切学期/线路、取消或退出登录立即隐藏旧结果；独立与嵌入页在原滚动容器按视口构建成绩卡片，课程顺序作为无障碍索引，查询控件、结果标题与页脚不计入成绩索引；卡片保留 `score`、`originalScore`、`credit`、`gradePoint`、`examNature`、`mark`（成绩标识）与可选 `retakeTerm` 原文（区分真实 `'0'` 与空值「未填写」，不自动换算或推算 GPA）；遇到无法可靠判断完整分页或页面结构变化时进入 `unsupported` 并引导错误区旁「打开学校页面」，不展示部分样本 | `teaching_grade_page`、`pinned_dock_preference`、`integration_test/pinned_dock_teaching` 合成验收独立与嵌入双入口、零自动联网/查询/认证、离页/替换/移除失效、居中到紧凑置顶、锚定气泡、`''` 全部学期查询、零分/缺失/学校标识/补重学期、未认证与切线清结果、官方页隔离及 320dp/1.5x/2.0x/浅深色/减少动画；Android 模拟器与真实学校另验 |
| 体测成绩查询 | 「更多」的「体测成绩」卡片或固定到底栏第 3 席「体测」的嵌入式一级页、`TeachingFitnessPage`，复用统一 `TeachingQueryView`（含 `embedded`/`active`/`scrollController`/`contentInsets`/`TeachingQueryTabController`、`TeachingQueryRouteMenuAction`）、`TeachingQueryOfficialPage`、`TeachingTermSelector`、`showTeachingAnchoredMenu`、`showTeachingTermPopover`、`TeachingQueryNoticeCard`、`SettingsScaffold`、`QuietCard`、`SchoolPageLoadingView`、`AppActionButton`、`showAppNotice`、`openCampusLogin`（未授权与 WebVPN 保持 `recoverSavedCredentials: false`，已单独授权且本人前台直连时单次恢复后仅准备学期）及既有 `AppIcons.clock` | 默认「校园网直连」、备顶栏菜单切换「学校 WebVPN」（嵌入态复用顶栏 `TeachingQueryRouteMenuAction`）；独立页进入、切线、登录回跳与官方页返回仅 `connect` 准备可选校方学期（无空字符串「全部学期」，无独立体测计划筛选，0 次自动查询）；嵌入态关闭 `autoConnect`、按需创建 `session`，切入/经过/恢复/重入均 0 自动连接/查询/认证，须本人点击「连接教务系统」后手动查询，离页/替换/移除立即销毁 `session` 并丢弃迟到结果与认证返回；复用首查前中部主卡→首查后页顶两控件紧凑卡布局与紧凑气泡学期选择；取消、离页、切学期/线路或学校会话变化立即隐藏旧结果并拒绝迟到响应；保留同学期多条计划记录，每卡展示计划原文、学期、总分与等级（区分真实 `'0'` 与空值「未填写」，不补造单位或及格判定）；`items` 仅展示有值的官方项目标签与原值及原文所含单位（保留 `'0'`、`'缺测'`、`'免测'`），无单项时展示简短提示；区分确切空结果（「未查询到体测成绩」，不显示未发布）、连接失败与结构不支持（拒绝展示部分样本并突出错误区「打开学校页面」）；合成示例零学校请求 | `teaching_fitness_page`、`pinned_dock_preference`、`integration_test/pinned_dock_teaching` 合成验收独立与嵌入双入口、零自动联网/查询/认证、离页/替换/移除失效、入口往返、居中到紧凑置顶、锚定气泡、切线/切学期/会话变更与迟到响应拒绝、登录后 0 次自动查询、零分/空值/同学期多计划、单项为空与有值原单位、空/失败/不支持/官方页隔离及 320dp/1.5x/2.0x/浅深色/减少动画；Android 模拟器与真实学校另验 |
| 周/日、录播/直播、选座/我的预约 | ScheduleModeSwitch、[AppSectionSwitch](mobile/lib/ui/common/app_section_switch.dart)、AppSegmentIndicator | 共用滑动指示器；父组件保留自身标签、语义、焦点和尺寸，不复写动画坐标算法 | schedule_motion、classroom_ui_polish、library_seat_queries |
| 星期切换 | WeekdayTabs | 按文字和系统字号测量，七天可达，至少48高；窄屏横滚，禁止固定宽截断汉字。选中胶囊与刻度经 `FluidSpringValue`（`fluidSpring`）弹簧滑动，支持连续点击速度继承与 RTL，文字/有课圆点颜色平滑过渡 | weekday_tabs |
| 图标/设置展开 | AppIcon、AppExpansionTile、AppArrowPreference | 离线SVG、语义标签、焦点/禁用反馈；使用统一尾箭头与返回图标，AppArrowPreference.insideMargin 可对齐组内图标和文字，缺省沿用 MIUIX 内距。`AppExpansionTile` 的箭头由 `FluidSpringValue` 搭配 `snappySpring` 旋转，内容沿 `AppMotion.fluidCurve` 展开或收起（220ms），减少动画时即时切换 | app_icons、appearance、app_common_components |
| 播放入口/手势 | ClassroomPlayerRoute、ClassroomSeekSurface、ClassroomSmallWindow | 权限和媒体准备先完成再扩张；主画面拖动只预览、松手单次跳转，小窗有独立手势；`ClassroomSmallWindow` 单指拖放松手经 120ms 速度投射与临界阻尼 `AppMotion.smoothSpring` 吸附安全边角，可随时打断，减少动画即时落位且静止零 `Ticker` | classroom_player_route、classroom_slider_preview、classroom_small_window |

AppActionButton的busy/权限决定仍由调用方传onPressed。等待时禁用重试/刷新/重新匹配，保留显式“打开学校页面”恢复入口，不用一个全局busy开关封死所有操作。其他MIUIX按钮/开关沿用库的键盘、焦点和禁用语义；不要为了统一外观重写已验证的手势系统。

「直播」页签仅在查询今日场次时显示「今日直播」和两行信息占位，与可观看状态共用场次卡布局。流光只覆盖占位线，减少动画或停用动画时静止。查询状态只向读屏播报一次，保留权限说明、「打开官方课程中心」和「取消」。不显示上次场次或「进入直播」。认证、播放前的权限复核与画面准备沿用原界面。

单课录播在尚无课程目录、归档或录播记录且正在读取时展示 `ClassroomRecordingSkeleton`。课程回放按日期分组留位，本次课回放保留已知日期。两处均保留「打开学校页面」，只向读屏播报一次加载状态。占位不响应点击，流光只覆盖占位形状，减少动画时静止。连接、认证、同名汇总和已有内容刷新沿用原界面。

图书馆「选座」与「我的预约」共用校园网提示，说明座位查询的网络条件。提示随页面内容显示，换行时保留全文。

图书馆查询页在楼层、区域座位或预约记录尚无数据且正在读取时展示 `LibraryQuerySkeleton`。楼层保留导航与「选择楼层」标题，座位统计和预约页码通过 `LibrarySkeletonSummary` 留位。占位不表示实际座位、数量或状态。共用 `AppSkeletonScope`，只有形状流光，减少动画时静止。每个加载区域播报一次，内部占位不可操作。显示骨架时隐藏顶部进度条，不另加读取文案。保留已有数据的刷新、认证与写操作仍使用进度条。

「选座」与「我的预约」切换时主体淡入 180ms，保留滚动位置与列表语义。「今天 / 明天」复用 `AppSegmentIndicator` 弹簧滑块，文字同步变色，不叠加模糊。选座触发轻触觉，换座时保持胶囊外壳与操作按钮稳定，仅座号和时段摘要交叉淡入 160ms。地图工具栏缩放与复位使用 `Matrix4Tween` 沿 `AppMotion.fluidCurve` 插值 220ms，手势开始立即打断，切区复位。减少动画时即时切换。

**座位平面图**的辅助标记遵循 `AppVisualPolicy`。显示标记时，用形状区分可见、未选中的座位。空闲用空框，半空闲用底部横条，使用中用实心圆点，不开放用叉号，仅查看用双框。小格隐藏座号时仍保留标记，放大后给座号留出空间。选中填充、键盘焦点描边、筛选隐藏的虚线占位各自独立。

地图下方的图例复用座位标记和 `LibrarySeatPalette.statusLabel`，随宽度和字号换行，仅作说明。筛选仍使用上方的统计控件。普通模式、文字列表、点击区域和读屏状态名称保持原有规则。

考试安排、课程成绩和体测成绩的独立页和底栏页仅在手动查询时展示骨架。三页共用 `TeachingQuerySectionHeader`。骨架移除后，新结果或空态、错误等状态卡淡入 180ms。减少动画时直接布局，不挂载 `AnimatedAlign`、`AnimatedPadding` 或 `AnimatedSize`。加载时只显示靠左的学期与查询标题，由下方骨架表示等待。查询完成后右侧显示结果条数，同排时文字基线对齐，两段至少间隔 `AppSpace.sm`。宽度不足时条数独占下一行并靠右，加载时预留相应行高。RTL 布局按阅读方向镜像。保留至少 48dp 的「取消查询」「打开学校页面」。窄屏大字下可显示「取消」「学校页面」，保留完整读屏标签。课程成绩占位与成绩卡共用 `GradeRecordCardShell` 和换行断点，不预填分数、条数或补重学期。考试占位与结果共用卡片布局，为课程、类别、时间和考场留位，不推断考试类型和可选字段。体测占位与结果共用计划标题、学期、总分、等级和单项区布局，窄屏或大字时同步切换为纵向排列，不预填项目和数值。通过 `ui/common/app_skeleton.dart` 复用占位行与遮罩，由 `AppSkeletonScope` 统一驱动 `AppMotion.shimmer`，仅占位形状流光。减少动画或停用 `TickerMode` 时静态显示。标题区域播报一次查询状态，占位不计入结果索引。

学校网页加载统一复用 `SchoolPageLoadingView`，用于校园登录、教务导入、录播连接及图书馆网页入口。系统减少动画时显示静态图案，窄屏和大字下保留状态文案和可操作按钮。

原生表单或加载页覆盖网页时，用 [SchoolWebViewLayer](mobile/lib/ui/common/school_webview_layer.dart) 保留原 WebView 和布局，停止绘制并隔离触控、焦点与语义。录播多标签沿用原有 `Offstage`。点击「打开学校页面」可查看同一网页。退出动画期间不得因遮罩淡出、加载完成或迟到的认证结果露出隐藏网页。验收需检查返回动画中间帧、完成后释放，以及当前页正常打开和网页内返回，见[公共能力索引](docs/ARCHITECTURE.md#开发前先复用的能力)。

## 材质、动效与降级

内容卡片采用 Pen 02。默认浅色基底 `#FFFFFF`、深色 `#252F38`，表内填充为左上到右下的不透明度。列表与周表复用背景本身的弥散效果，逐卡模糊固定为 0。背景开关只控制装饰背景，关闭玻璃或模糊时由 `AppVisualPolicy` 切到实色。导航、分段、日期条和抽屉保留各自的光学参数。

默认浅色今日焦点时间与波浪进度用 `#3482FF`，日期胶囊和时间轴起始时间用 `#2262CF`。深色两者均为 `#5B9DFF`，正文 `#ECEEF2`。自定义配色与 Monet 保留主题的容器和前景配对。已结束课程只弱化标题、时间和色条，保留勾选节点，不降低整卡不透明度。

| 角色 | 当前参数（由代码集中定义） | 降级 |
|---|---|---|
| 顶栏 | 模糊20，滚动前80逻辑像素阅读底.04→.80，负向回弹与超范围钳制 | 关闭玻璃/模糊时不透明 |
| L1 焦点 | `AcrylicSurface.liquidGlass` 用于今日焦点、更多账号、图书馆当前预约和选座胶囊。圆角 28（选座胶囊 24），局部模糊 10，边缘深 8、折射 1.5。浅色 .46→.26、深色 .30→.16。白边 0.8dp，浅/深 .80/.15。阴影向下 6、模糊 18，浅色 `#697CAC` 8%、深色黑 16% | 同上，实色时去阴影。前景决定高度，文字在滤镜之后绘制。减少动画保留静态材质。选座胶囊字号超过 1.3 倍时上下排列，座位、时段完整换行并用 `onSurface` |
| L2 列表 | `QuietCard`、普通 `CourseSurface`，默认圆角 24。浅色 .64→.60、深色 .54→.50。白边 0.7dp，浅/深 .60/.10 | 关闭玻璃或模糊时实色。无阴影、不逐卡裁切或加滤镜，保留课程专色及当前课程描边 |
| L3 密集 | 周表外板用 `CourseSurface(dense: true, continuous: true)`，圆角 24。浅色 .80→.76、深色 .74→.70。白边 0.5dp，浅/深 .40/.08。内部彩色格圆角 10，浅/深中心 .90/.84，边缘 ±.02 | 同上。外板和格子都不用背景滤镜 |
| 抽屉 | 顶部28、局部模糊12；浅/深.90/.92，遮罩按主题；`showQuietSheet` 采用 `AppMotion.sheetEnter`/`sheetExit`（320/240ms）与 `AppMotion.fluidCurve` 舒展进出 | 同上；不增加全屏背景模糊；减少动画与传统焦点模式即时出现 |
| 悬浮底栏 | 最大宽 400 dp、侧距 24 dp、底部安全留白 20 dp、基准高 70 dp。大字号按 `(scale(13) - 13) * 1.25` 增高至多 28 dp，320 dp 宽、2.0x 字号下维持 ≥48 dp 触控区与底部留白。图标和标签常显，按 `GlassNavigation.itemsFor` 动态呈现 3 席「今日／课表／更多」或 4 席「今日／课表／自选入口（图书馆、考试、成绩或体测）／更多」。静止态使用单 Pass `LiquidGlassSurface` 外壳，圆角 40、模糊 11、边缘深 14、折射 5、色散 0.12，饱和度浅 1.95 / 深 1.7，增益浅 1.0 / 深 1.1，染色浅色白 0.58 / 深色灰 0.35，采用 `alongTopBottom` 上下边缘高光及 0.5 逻辑像素描边。静止选中胶囊圆角 32，浅色黑 0.115 / 深色白 0.16，内部零 `BackdropFilter`。深色活跃页签图标与文字以 28% 权重向白色混合，改善蓝色或暗色背景上的可读性。按压、轻点或横向拖动时，单个 `Ticker` 按公共 `FluidSpring` 闭式阻尼弹簧解推进，在标签行上方挂载与底栏外壳同级的零模糊光学透镜 `liftedLens`。快速轻点有效页签后按目标与当前席位距离（`AppLiquidGlass.dockProfileForDistance(span)`）切换四档流态玻璃动效；按下悬浮底栏本体时同步经同一 `Ticker` 触发弱于普通按钮的克制微缩反馈（`AppLiquidGlass.dockPressScale = 0.992`，抬指或进入横向拖动即经 `snappySpring` 回弹至 `1.0`）：同席轻触（0 格）原地轻盈微抬（`lift 0.72` / 停留 90ms）；相邻切页（1 格，如今日↔课表）满抬顺滑滑移（停留 140ms、微幅速度拉伸、翻页 260ms）；跨一格飞跃（2 格，如 3 席今日↔更多或 4 席今日↔图书馆）采用更舒展弹簧、停留 205ms、更饱满胶囊宽度与速度耦合液滴拉长及 +18% 折射/高光增强（翻页 320ms）；满栏横跨（3 格，4 席今日↔更多）进一步延展停留至 255ms、拉长上限与 +26% 折射增强（翻页 360ms），随透镜滑行同步推动底栏径向流光，落定后由对应柔融弹簧平稳回落为静止选中胶囊，中途操作可随时打断并继承速度。满抬时宽高分别增 24 / 16 dp，放大 1.06 倍、边缘深 7、折射 12、色散 0.16，采用双带边缘高光、随指径向光泽与 `PathFillType.evenOdd` 外部投影裁剪。全程零嵌套 `BackdropFilter`。满抬时浅色边框和贴合微阴影的黑色透明度均为 0.045，浅色外投影为 0.16，深色白色边框与黑色外投影分别为 0.22 和 0.34。公共光学参数、边框与阴影从 `AppLiquidGlass` 读取。抬升玻璃模式使用 `_DockGlassTabTarget`，按压时无蒙层，并保留点击光标、键盘焦点框和 `Enter`、`Space`、`NumpadEnter` 激活。拖动跨席与点击切换协同触发 `AppHaptics` 轻触觉；`ValueNotifier<int?>` 在指针目标跨席时更新图标和文字高亮及 `w600` 字重，120 Hz 弹簧逐帧推进时复用现有页签行。`Semantics.selected` 跟随已提交的选项。竖向移出时立即取消绽放并干脆回落，恢复已提交页签的高亮。 | 非悬浮或关闭模糊时使用不透明材质；仅关闭玻璃高光时保留普通模糊（24）。不透明、普通模糊与减少动画模式保留 `MiuixPressable(feedbackType: MiuixPressFeedbackType.none)`。减少动画时以 `TickerMode` 静音标签反馈，并仅显示普通选中胶囊。 |
| 导航/分段/浮层 | 一级260ms；周日/录播页签220ms；换周/日内容180ms进入/120ms退出；`AppMotion` 集中提供 `smoothSpring`、`fluidSpring`、`snappySpring`、`interactiveSpring` 四档语义弹簧及 `AppHaptics`、`FluidSpring`、`FluidSpringValue`、`AppPressableScale` 公共原语（[app_motion_primitives.dart](mobile/lib/ui/common/app_motion_primitives.dart)）。`AppSegmentIndicator` 在周/日、录播/直播及图书馆分段由 `fluidSpring` 驱动透镜滑行（支持连续点击速度继承），内模糊3、边缘深8、折射2.5，圆角沿用父控件（与 `AppSectionSwitch` 外层模糊同层并列，不嵌套 `BackdropFilter`）；`showAppAnchoredMenu` 与 `showAppAnchoredInfo` 统一按触发锚点坐标做 `0.90→1.0` 轻漂浮绽放（`popoverEnter` 240ms / `popoverExit` 160ms）；`AppActionButton` 与 `CoursePressable` 使用 `snappySpring` 被动微缩回弹 | 减少动画即时切换并保留静态材质，旧内容不能继续响应操作，且不启动空闲 `Ticker`；关闭玻璃/模糊使用原不透明指示器，装饰边框不挤占48dp触控区；`ScheduleModeTransition` 渐变过程中暂停内部模糊，落定即恢复 |
| 液态玻璃公共底座 | `LiquidGlassSurface` 与 `mobile/shaders/liquid_glass.frag` 使用 22 个浮点槽位（含 `u_originPx`、`u_dpr`）和 `u_input` 采样器。默认圆角 28、模糊 10、边缘深 14、折射 5 逻辑像素，支持色散、饱和度、增益、染色、光学放大（`zoom`）及 `diagonal`、`alongTopBottom`、`liftedLens` 三种边缘高光，参数集中于 `AppLiquidGlass`。`BackdropFilter.filterConfig` 在绘制期按控件相对渲染目标的原点与像素比解析并缓存引擎滤镜。离屏 `RepaintBoundary.toImage` 可经 `LiquidGlassCaptureScope` 对齐，滚动容器按 `ScrollPosition` 标记重绘。滤镜限有界局部背景，前景在滤镜之后绘制，`ImageFilter.blur` 使用 `TileMode.clamp`。路由切换、Hero 飞行与局部透明渐变期间经 `BackdropTransitionBuilder`、`BackdropSuspensionScope`、`BackdropSuspensionAnimation` 暂停背景模糊及着色器采样，保留浅透底色与边框，维持零嵌套 `BackdropFilter` 及单次 `ClipRRect` 裁剪。 | 复用玻璃和模糊策略。Impeller 不支持、加载中或加载失败时回落普通模糊，减少动画保留静态材质，路由或透明过渡落定后恢复光学采样。专项验证覆盖 `liquid_glass_test`、`liquid_glass_controls_test`、`liquid_glass_focus_test`、`liquid_glass_library_test`、`course_interaction_test` 与 `navigation_motion_test`。 |
| 课程/播放路由 | 280ms进入/220ms返回；共享既有导航缓出曲线；`CourseCardHero.flightShuttleBuilder`、`QuietSliverAppBar`、`QuietSheet` 与主/设置 `MiuixTopAppBar` 在路由转场与 Hero 飞行期间暂停 `BackdropFilter` | 减少动画即时，键盘播放不做按钮扩张；保持原生返回；转场期间保留半透明底色与前景不闪白，落定后恢复模糊 |
| 图书馆空间转场 | L1↔L2 楼层景深进退（`AppMotion.routeEnter` 280ms / `AppMotion.routeExit` 220ms，`AppMotion.navigationCurve`）；L2↔L3 以选区 `libraryZoneAnchor` 为缩放枢轴推进/退回（280ms/220ms，退回 L2 时脉冲高亮刚浏览区域并在 L1 标记`刚才查看`）；L3 平面图↔网格共享轴平滑切换（`AppMotion.segment` 220ms，`AppMotion.segmentCurve`）；仅使用 GPU `Transform` + `Opacity` 并隔离旧视图交互、焦点与语义 | 减少动画下全部层级与视图切换即时完成；无坐标轮廓与过渡中旧视图均不可点击或聚焦 |
| 今日柔光/标题 | 可见页面采用相同的 10 秒环境光时基（跨周期单调时钟）。切页加速沿用当前相位，收尾恢复 1.0 倍。月弧微光与手机缩略预览静态。今日/课表/图书馆自研 B1 标题采用 1350ms 描边。单 Pass `FragmentProgram` 背景内置程序化微粒替代 `_PaperPainter` | 前台+可见才持续运行；减少动画保留静态，关闭背景时停止环境光绘制；Shader 加载中或异常回落多色渐变与普通纸纹 |

减少动画与透明材质是不同偏好：减少动画不自动移除静态材质。抽屉在传统焦点模式下即时出现。系统字号/80%–120%整体缩放继续生效；后台/不可见页面不能靠动画维持活动。玻璃是Flutter视觉实现，不宣称系统原生折射。

## 状态与操作约定

| 状态 | 显示/可用操作 |
|---|---|
| 正常/选中 | 同一操作同一名称；选中由指示器、文字和语义共同表达，不单靠颜色 |
| 按下/拖动取消 | 普通卡缩放.98、dense .99；滚动/取消后不激活课程，不叠两次缩放 |
| 禁用/忙碌 | 无激活动作；保留原因/阶段与必要恢复入口；重复点击不重复打开路由或提交 |
| 首次空白 | 明确引导官方导入；合成示例可选且显式标记，不写本人数据 |
| 离线/缓存 | 目录/课表可读，展示实际成功更新时间；缓存存在不表示当前会话有效 |
| 未匹配/暂无/未发布 | 分别说明，不能统称网络错误；无本日回放不播放相邻日期 |
| 需要认证 | 展示直连原生表单或官方可见页面，由本人完成；仅主动勾选且完成全部验证后本机加密保存账密，短信验证码离开即清，不用动画遮盖认证 |
| 网络/权限/结构错误 | 分类提示，停止无界重试，失败保留旧数据；未知状态不宣称成功 |
| 清空/退出/恢复 | 退出学校会话、清除已保存的校园账号密码、清空课表、恢复备份独立确认；教务查询单独授权默认关闭，开启须独立确认授权范围（取消不写入），关闭可单独撤销且保留已保存账密，清除账密、换号或退出会话后及时刷新并需重新授权。退出时保留离线课表，等待清理结果并复核账密状态。未全部完成时用 `showAppNotice` 提示部分数据可能已清除，在原退出入口说明未完成或无法确认的事项，点击后重新确认。无法核实账密状态时仍可单独清除。 |

## 页面与领域特例

- 课表导入复用 `AppRouteSelector`。窄屏或大字时独占一行并开启 `preferLabel`，根据字高增高胶囊。第 1 周起点由本人选择周一，登录返回后须再次点击导入。
- 周表日期是日课表入口。同名不同教师的搜索结果用 `CourseRow.showTeacher` 区分。详情仅在传入日期与课次匹配时展示当日分段和地点。
- 考试时间和考场缺失时明确标出缺值并提供学校页面核对入口。成绩加载与结果共用标题，体测单项复用 `AppKeyValueGroup`，保留学校原始单位。
- 座位层从面包屑切换区域。平面图与紧凑网格使用 `AppIcons.map` 和 `AppIcons.grid` 切换，保留提示和选中语义。切换按钮与地图工具热区至少 48dp。时段抽屉保留所选起止时间与总时长，选时段或座位均不提交预约。
- 有录播目录时用 `ClassroomConnectionCard.compactDirectory` 收起常规状态，保留更新时间和维护操作，异常仍显示恢复入口。播放器统一使用「全屏」，手势收进播放帮助，保留本机记录与直播前台限制。
- 外观按课表显示、主题与背景、底栏与手势分组。隐私确认分列清除和保留范围。构建信息与测试诊断原始脱敏记录按需展开，后者仅测试构建可用。

- 今日采用方案 B。常规宽度下，B1 与同步、设置同排，下面依次为日期／星期／教学周、引文、亚克力焦点卡和今日安排。多学期时点教学周胶囊选择学期，沿用 `showAppAnchoredMenu`，触控区至少 48dp。可用宽度不超过 360dp 且正文放大，或正文达到 24dp 时，焦点卡优先于日期和引文。顶栏放不下时回退到原有分行布局。
- `TodayQuoteBanner` 以竖线和无底引文呈现。主动换句触发 `AppHaptics.selection()`，新句从下方 0.08 倍自身高度淡入，`ClipRect` 配合 `AnimatedSize` 平滑调整高度。减少动画时直接替换。保留离线 24 条、在线一言默认关闭和失败回退。焦点卡显示此刻或下一节、教室与分段进度，进度下方的结束时间与剩余时间可换行。`CourseRow.timeline` 仅供今日时间线使用，圆点与对应课程卡垂直居中，连线仅贯穿首尾圆点，单门课不画连线。状态由节点形状和读屏标签表达，冲突与录播标记保留。真实空档至少 10 分钟才显示休息，重叠课程中不造休息。
- 今日、课表和图书馆展开标题用 B1（切页可见时播放 1350ms 描边），折叠标题、「更多」、「应用设置」及嵌入式「考试/成绩/体测」用系统字体。
- 课表沿用 Pen 01。常规宽度下，艺术标题、找课与刷新同排。课表顶栏及周、日视图均不显示学期选择，多学期从「今日」切换。周次在上，日期范围在下且保持单行。按双位周次、最长日期和「本周」预留宽度，空间不足时「本周」与周/日切换同排下移。切换周次不改变导航高度。周次与日期随翻周方向镜像轻位移淡入；「本周」按钮经 `FluidSpringValue` 平滑展开/收起，隐藏态隔离交互、焦点与语义。
- 周表共用一张 L3 底板，日期圆标、今日列底色与课程卡片居中对齐，正在上课的卡片加描边。课程色沿用公共色板，「极简色条」保留细色条。卡内优先显示课名和冲突数，再按空间显示地点、教师。默认工作日五列同屏，可选周末七列，日视图和今日始终能读周末数据。保留五个教学时段与压缩休息条，矮屏或大字可纵向展开。密集格宽度可能小于 48dp，保留完整语义和日视图大尺寸替代入口，不横滚。
- 日课表沿用 01 配套日稿。磨砂日期条 `WeekdayTabs` 显示周一到周日，选中日期用主题色胶囊，有课日显示圆点。常规字号在可用宽度 360dp 及以上七天同屏，窄屏或大字放不下时可横滑。日期标题右侧按课程 ID 统计当日门数，同一门课的多个时段分别显示。
- `CourseRow.daily` 在日课表中展示起止时间、课名、地点和教师，保留色条或柔和全底偏好。上课中显示描边与状态，冲突时同时标注重叠，录播可用时显示图标。卡片最小高度 100dp，文本可换行，大字下时间移至课名上方。
- 学期内找课从课表顶栏进入，显示当前学期。清除按钮以 0.85→1.0 缩放淡入，退场时隔离触控与语义。结果按日期列出，复用 `CourseRow` 默认样式、冲突标记和详情入口。大字下时间列按文字宽度扩展，课程名可换行，结果可在键盘上方滚动。
- 冲突：按真实时间端点分片层叠，+N展开全部课程；相邻错色是展示分配，不代表课程身份，不写学校数据。详情保留教师、地点、周次/节次、授课分段与来源原文。
- 课堂：同学期完整名称匹配全部同名录播来源，教师只作标签。日期展示排序不改来源/原分页身份；统一导入任务区分未匹配、失败、取消与认证等待。默认录播；切到直播页签后按查询、认证、课时、权限和准备状态显示对应操作，切回录播终止在途操作，示例课程不访问学校。直播失败卡复用重新查询和官方课程中心入口。未能核实权限与学校明确拒绝分开提示，无法读取课时不得显示为空课表。直播就绪后退后台，回前台显示“查询直播”，由本人手动重查。`ClassroomNativeView` 录播↔直播采用 14dp 镜像共享轴过渡（200ms 进 / 140ms 出），旧层隔离交互、焦点、语义与 Ticker 并挂 `BackdropSuspensionScope` 暂停模糊；骨架以 180ms 交叉淡入。
- 播放：默认PPT主画面、教师小窗，按实际来源切换；关闭/恢复小窗独立。横屏控件闲置隐藏，右侧画面抽屉≤半屏；暂停/缓冲/错误/无障碍时保持必要操作。预览取消、后台、时长变化时不提交旧拖动值。小窗避让水印/控件，空间不足时暂不绘制，保留原生画面生命周期。全屏控制层以 8dp 微位移配合 220ms 显隐、180ms 淡出，仍守 3s 闲置截止。
- 横屏非全屏时为播放操作预留高度。直播全屏在底部透明控件后绘制渐变遮罩，错误状态和提示取覆盖层主题的错误色。小窗边框绘制在视频上方，标签与关闭按钮垂直居中。验收包含从浅色页面进入深色全屏后的错误态及窄屏大字下的重试入口。
- 直播可用画面变化时，按最新播放状态更新主画面和横屏抽屉。仅剩一路时禁用小窗选择，收起小窗手势说明。竖屏菜单已打开时忽略失效选项，保留暂停、回到实时、全屏与水印。
- 续播：先核对当次权限，再由本人选择继续或从头；仅本机元数据，不代表学校观看记录。具体阈值/保存生命周期由已有业务模块负责，UI不重写。
- 更多、设置与品牌：「更多」采用方案 03。顶部 `MoreAccountCard` 使用 L1，未登录时显示地球图标和「登录校园账号」，本次确认登录后显示本地占位头像和「退出登录」。中部「校园服务与教务查询」按图书馆座位预约、考试安排、课程成绩、体测成绩排列为两列磨砂卡片，保留直连要求、固定状态与说明浮层。下部「课表与录播」用 `ScheduleSyncCard` 展示学期和更新时间，并排放置课表与录播操作。服务区和操作区宽度不足时各自改为单列。应用设置由「今日」或「更多」顶栏打开。图书馆、考试、成绩及体测页右上角可固定或移除底栏入口，从「更多」进入的独立页保留当前页面；从底栏取消固定后返回「更多」。独立图书馆页顶栏表面与滚动色调保持透明。应用显示名称统一为「小杏er」（Android 启动器标签在 `mobile/android/app/src/main/AndroidManifest.xml` 声明；Flutter 侧通过 `mobile/lib/config/runtime_config.dart` 的 `AppIdentity.displayName` 共享于 `MaterialApp.title`、`AppPlatformInfo` 默认名称、`ProjectInfoPage` 标题回退及 `ThemePhonePreview` 预览）。启动图标使用 `design/branding/app-icon.png`。
- 教务查询在顶栏提供访问线路入口，与固定图钉间隔 `AppSpace.sm`。独立页与嵌入页共用 32dp 高的胶囊、至少 48dp 的触控区、近透明底色和淡描边。气泡以胶囊为锚点。
- 项目信息采用 Pen 04。居中紧凑顶栏下展示 92dp 应用图标、应用名称和平台返回的版本与构建号。检查更新、自动检查、可折叠构建信息同属一张 L2 卡片。保留详情、下载与安装、重试、恢复已跳过版本、异常时打开 GitHub 发布页、调试包提示和条件测试工具。
- 开发者与项目仓库使用独立的整卡链接，开发者展示离线头像和账号，仓库显示名称及平台。ChatGPT、Gemini、DeepSeek 和 MiniMax 用[离线官方标志](design/branding/README.md#项目信息中的产品标志)和名称展示，不设点击操作。常规双列、窄屏或大字放不下时单列。均使用轻量 L2 卡片，不逐卡加滤镜。

## 图标资源与开发使用

52个功能图标已统一为IconMCP离线outline SVG（24px、1.75描边、radius 2）；按主题/实际尺寸绘制，操作保留触控区与语义。新增图标可用已配置MCP的search_icons/get_icon检索并本地打包，不在运行时依赖MCP或下载图标。来源、摘要与许可见[ICON_SYSTEM](docs/ICON_SYSTEM.md)和[THIRD_PARTY](docs/THIRD_PARTY.md)；启动品牌图与学校网页图标不随功能图标替换。

## Stitch 辅助设计与原型边界

以下原型规则适用于 Stitch Design 的设计 MCP 与 `stitch-skills`。在 Flutter Android 主线中，Antigravity 可用它们做合成数据视觉比稿，实际实现仍复用 Flutter 组件并完成界面验收。

[Stitch Loop](docs/STITCH_LOOP.md) 负责持续巡检。涉及外观、交互或无障碍的建议交由 Antigravity 结合 Flutter 和 Android 复核，Codex 负责技术审核。Loop 的建议与原型均不能直接作为界面验收结果。下表的 `stitch-loop` 是网站生成技能。

| 维度 | 规范要求 |
|---|---|
| 适用场景 | 新增独立页面/模块或较大视觉改版前，可用 `stitch::generate-design`、`enhance-prompt`、`stitch::manage-design-system` 生成多套视觉变体比稿；可用 `stitch::upload-to-stitch` 上传**合成数据**渲染的模拟器截图做局部排版探索；如后续制作独立于主 App 的 Web 下载/宣传展示页或演示视频，可使用 `site-md`、`stitch-loop`、`stitch::react-components`、`shadcn-ui`、`remotion`。 |
| 不适用范围 | 主线 `mobile/lib/ui/` 不使用 `stitch-build`（React / React Native / shadcn-ui / react-vite-dashboard）生成或直译业务页面代码；不对 Flutter/Dart 源码使用 `code-to-design`、`extract-static-html`、`extract-design-md`。校园认证回跳、协议解析、状态机、无障碍、正式签名与原生播放器工程项不由 Stitch 处理。 |
| 文档隔离 | 根目录 `DESIGN.md` 是本项目唯一生效的 Flutter 界面与交互规范，**严禁**用 `design-md` 或 `taste-design` 覆盖或改写。给 Stitch 使用的语义视觉文档须隔离存放在已忽略的本地 `.stitch/DESIGN.md`，由 [app_palette.dart](mobile/lib/design/app_palette.dart)、[app_tokens.dart](mobile/lib/design/app_tokens.dart) 与本文提炼，保持克制的 MIUIX 与柔光亚克力气质，不引入 `taste-design` 中与本规范冲突的非对称排版、强制微动效或禁用系统字体规则。 |
| 落地与复用 | Stitch 产出仅作视觉参考，Flutter 落地仍须严格复用本文登记的公共组件（`AppShell`、`QuietCard`、`AcrylicSurface`、`QuietSheet`、`AppActionButton` 等）、`mobile/lib/design` 令牌、`AppVisualPolicy` 降级与离线 IconMCP 图标，并按「完成与复核」完成浅/深色、`320dp`、`1.5x/2.0x` 大字与降级验收。 |
| 隐私与样本 | 上传至 Stitch 或写入提示词上下文的截图、HTML 与样本**仅允许使用合成示例数据**，严禁包含真实课表、学校会话、学号姓名、认证页面、Cookie/令牌或设备标识。 |

## 完成与复核

1. 检索组件/令牌后再实施；涉及新交互先写状态、取消/恢复和返回行为，影响范围或认证策略有歧义时一次确认一个问题。
2. 运行受影响的模块或明确测试文件；公共主题/布局改动覆盖消费者。控件新增行为在既有测试中补边界，单纯参数搬迁不写数值镜像测试。
3. UI改动核对浅/深色、320窄屏、1.5/2倍字号、减少动画、关闭背景、关闭玻璃与模糊；状态变化不得遮住关键动作。动效与组件交互预览统一登记并在 `mobile/lib/ui/previews/` 通过 Flutter 3.47 原生 `flutter widget-preview` 实时验证（规范与启动命令见[组件与动效实时预览](docs/FLUTTER.md#组件与动效实时预览flutter-widget-preview)），并按需运行合成预览或真机/模拟器目检，不能只确认Text节点存在。
4. 静态/合成/模拟器/真实学校与物理手机性能分别记录。检查、更新证据、分项提交推送后再做下一项；阶段末停审。完整课时、7天会话、物理手机性能/读屏仍是独立待验，不能由本规范或截图代替。
