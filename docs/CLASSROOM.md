# 课堂连接与目录适配

更新于 2026-12-21。本文说明录播连接、目录适配与[直播接入契约](#直播接入契约)。生效范围见[课堂规则](PROJECT_BRIEF.md#轻新课堂规则)，复用入口见[架构](ARCHITECTURE.md)，直播交付及待验项见[开发进度](DEVELOPMENT_PLAN.md#轻新课堂直播)。本文不授权新的学校访问。

## 连接与恢复

本节适用于录播。直播仅走 HTTPS 直连，认证由本人完成，不自动提交保存的账密。

1. 先用无凭据、固定HTTPS入口探测服务可达性；认证重定向也算路径可达，不因需要本人登录改走另一入口。自动结果与手动覆盖由ClassroomConnectionCoordinator的代次隔离。
2. 本人在可见官方WebView或直连原生校园登录页认证（仅在本人前台进入、有效会话不可用且已主动保存账密、直连密码表单就绪时允许单次提交一次）；加载过渡统一复用 `SchoolPageLoadingView`。认证等待不消耗读取次数；门户、平台初始化和目录读取分别有界，后台停止轮询并使旧请求失效。具体预算从ClassroomLimits读取。
3. 只有已识别的官方门户/精确cc入口可使用已验证的课程平台路径。cc重复导航或加载超时只作有限恢复；不携带过期的旧查询参数（经核验的 WebVPN 网关门户跳转允许保留校方下发的必要参数），不猜隧道，不将任意文字变成跳转目标。
   直连入口脚本只在官方 `/cc` 或 `/cc/` 页面加载完成或可交互、没有可用入口且无登录、验证、等待、弹窗或内嵌页提示时返回 `directNoEntry`。此标志不能证明认证通过。手选与自动直连共用同一入口。平台读取次数耗尽后，须再核对当前页面、前台、入口地址及是否已经恢复，才可切换一次到专用课程入口。
4. commit/history等事件可启动受限状态读取；目录已可读时结束文档加载期限。超时前仅作一次有界复核，结果仍受页面代次约束。
5. 上游CONNECTION_FAILED是服务故障，保留错误页/旧目录并停止自动读取；不视为密码错误。继续导入先识别当前阶段，门户不能调用课程内部路由。两路探测失败仍保留显式打开学校页面入口。

目录读取时，HTTP 401、明确的登录失效提示或识别到的官方 CAS 表单可触发认证。HTTP 403、服务异常或普通 HTML 页面分别按拒绝、服务错误或未知结果处理，不据此发起补登。

认证、目录可读、完整保存、实际播放是不同状态；工作页面缓存不证明会话仍有效。退出成功后清除页面、目录、本机进度及已保存的校园账密，保留离线课表和外观。清理不完整时按[退出与重试规则](PROJECT_BRIEF.md#认证与数据保护)处理。旧单课程关联已停用，固定旧文件只在目录清除时删除，不读取或迁移。

## 目录两条路径

默认编译开关CAMPUS_DIRECT_CATALOG=false；0.3 起双包构建均显式启用true，诊断开关独立。AppFeatures为唯一Dart开关入口，构建要求见[双包规范](BUILD_VARIANTS.md)。

| 路径 | 已实现职责 | 停止/回退边界 |
|---|---|---|
| 目录直取 | [recording-api.cjs](../assets/recording-api.cjs)在官方页面内使用学校客户端；[桥接](../assets/recording-api-bridge.js)只接受catalog、records、cancel | 仅unsupported可有限回DOM；认证、权限、结构变化、总数变化、请求失败或超时不绕路重试 |
| DOM兼容 | [classroom.js](../assets/classroom.js)读取已识别页面、按官方上下文导航和分页 | 不改变学校权限；未知结构失败，不把错误当空目录 |
| 跨路径协调 | ClassroomPageScripts 负责命令编码、容量与超时，ClassroomApiReader 核对直取结果，ClassroomImportCoordinator 决定来源分页与整组提交，ClassroomBulkImportQueue 负责批量游标与失败重试 | ClassroomCourseController 保留待播放请求及认证次数。页面负责 WebView、可见认证、队列展示和执行导航，详见[架构索引](ARCHITECTURE.md#开发前先复用的能力)。 |

课程名称仅整理空白与括号宽度，同学期完整名称相同的全部来源汇总，教师/班级仅展示。保存前逐来源取齐、检查页码/总数/缺条/重复；任一来源失败保留旧目录，重试只复用本轮完整来源。学校课程ID＋录播ID＋原分页共同确定播放来源，不按日期或单独录播ID覆盖。

## 受限请求契约

以下是当前适配的学校内部协议，不是公开稳定SDK。维护源在assets，prepare复制到Flutter；不要编辑生成副本。

| 请求 | 固定参数来源 |
|---|---|
| POST /cp/course/getCourseList | 当前官方学期xqCode及页面boy筛选原值（空字符串、1或2）；不切换角色 |
| POST /cp/courseInfo/ResourceList | courseCode取学校course_num，fz_id与xqCode取已校验来源；beginTime/endTime为空，page从1开始，pageSize=10 |

返回仅映射课程/录播业务字段：课程ID、名称、学期、教师/编号/班级，录播ID、标题、日期、地点、发布状态。不回传请求配置、认证头或原始异常；已发布不等于当次播放已获授权。

桥接检查精确HTTPS主机/路径、当前角色页签与学期；当前学校构建依赖webpack模块b775.a。能力缺失返回unsupported，不修改官方拦截器。认证头、可选加密及业务失效跳转仍由官方客户端处理，不能用普通fetch或导出Token替换。每轮目录任务共用递增requestId，旧分页/取消不能影响新任务；认证后旧任务不能复活。任务结束清理临时上下文，仅保留拒绝旧任务所需的数值代次。

播放详情API替换未实施：目录直取后仍按原来源恢复官方页面，重新核对发布权限、水印和实际媒体，再交[现有播放器](PLAYER.md)。不抓取通用请求头、不隐藏官方播放器补学校记录、不建立开发者凭据代理。

## 直播接入契约

课程中心会在课堂会话失效时请求同站点明文登录壳。仅将固定的主文档跳转识别为需要认证，始终取消原导航。权限查询失败后短暂等待明确跳转，超时仍保留权限核实失败，明确拒绝不触发登录。直播登录使用固定的 HTTPS CAS 课堂服务入口，不从跳转携带参数，不读取已保存账密。本人完成认证或校方已有统一认证会话可用时，按当前文档等待课堂首页出现「课程平台」，至多打开一次固定课程中心，目录就绪后交回原直播流程。教务登录成功不能单独证明课堂会话可用。

以下契约来自已登录的官方桌面课程中心和播放器，用于 HTTPS 直连直播。字段和值域按当前样本限定，未知响应应显示不可用或需要身份验证。真实样本状态见[直播调研记录](archive/STATUS_0.5_0.6.md#2026-11-30-轻新课堂直播调研)。

| 学校侧入口 | 已核对的输入及最小所需输出 |
|---|---|
| `POST /cp/courseInfo/getStudentLivePermission` | 使用当前学校会话。读取 `livePermission`。`openClassPermission` 对应「线上互动课」。虽然使用 POST，此处为查询。 |
| `POST /cp/teacher/calendar/getTimeTable` | 参数 `date`。从 `data[]` 读取 `id`、`courseCode`、`courseName`、`roomId`、`roomCode`、`beginTime`、`endTime`、`teacherName`、`flag` 和回放可用性。辅助探测中的 `/cp/courseSchedule/list` 返回空数组，同次课表已有可观看场次。 |
| `#/listenCourseLive` | 官方路由把 `courseCode` 填到 `courseId`，并携带 `roomId` 和课时行 `id`（路由参数 `timetableId`）。课表行内另有不同的 `courseId`。同一场次的三个身份字段均须对齐。 |
| `POST /cp/course/queryVideoInfo` | 官方页面用表单传入课程编号、教室（请求字段 `dormId`）、课时（`timetableId`）及当前页面所需固定字段。先按已授权的原场次复核再查询。使用 `data.result` 中经过身份校验的 `liveMap`，HLS 主流字段为 `vgaMainStream`、`teacherMainStream`、`stuMainStream`。 |

[ClassroomLiveReader](../mobile/lib/platform/classroom_live_reader.dart) 仅在受限的 `https://qhz.bucm.edu.cn/coursePlatform/` 课程中心顶层文档调用官方客户端。当前课程匹配到唯一可观看场次后，最多保留该文档 60 秒供同日下一次观看准备使用。超时后点击仍可重新加载。重新查询、准备完成或失败、切回录播、打开可见官方中心、退出课程、退出账号和退后台均释放文档。直播登录由本人完成，回跳后最多续接一次。

点击观看时重新请求权限及当天课时，核对原场次后再查询媒体和直播水印（`type=1`）。文档复用不缓存权限、媒体或水印结果。设备凭据、头部、令牌及原始异常留在会话边界内。课时行无法解析时，仅能排除名称可辨、标识不冲突且与目标不同名的行。同名异常、缺失名称或课时标识、重复标识均阻止准备。课程中心、权限核实、课时数据、场次变化、媒体和水印失败分别反馈，认证和明确拒绝单独处理。[模拟器实播](archive/STATUS_0.65_0.66.md#直播查询第二阶段)

「正在播放」须以首帧和实际播放进度为依据。清单停更先通过有界恢复处理，校方明确结束或播放器达到已确认的结束状态才提示下播。恢复或切换画面应对齐直播窗口，沿用单路音频与前台生命周期。固定总时长、本机续播和拖动进度仍用于录播。按官方水印设置处理，校方观看记录请求需另外授权。

直连直播仅接受 `qxkt1.bucm.edu.cn` 至 `qxkt4.bucm.edu.cn` 四个确切主机的 HTTPS 443。查询时核对 `/live/` 下的 `.m3u8` 清单，原生传输对清单、`.ts` 分片和每次重定向重新核对主机、端口与路径。四个节点均有合成用例，[实播证据](STATUS.md#直播媒体节点覆盖)按实际分配记录。WebVPN 录播只保留已验证的节点 2、3、4 映射，直播仍限直连。[现有录播边界](PLAYER.md) · [实施计划](DEVELOPMENT_PLAN.md#轻新课堂直播)

## 修改与排查

- 模块最小检查：`python scripts/check.py --module classroom --direct-catalog`；改存储再组合`--module storage`。纯脚本检查可使用相应Node文件，完整选择规则见[TESTING](TESTING.md)。
- 观察App中的[白名单诊断](TEST_DIAGNOSTICS.md)：selectedDirect只是选路，officialContextDirect才是请求文档类别，directReady只是完整取数，importSaved才是保存。不能据速度、离线列表或空日志推断路径。
- 学校改版先核对官方能力及结构，补合成样本；真实学校仅在新的用户授权会话手动验证。模拟器已完成 WebVPN 原任务回跳与短时开播验收，真机也已完成人工听音与完整课时确认；自然认证失效后的恢复、不同网络/媒体节点、水印组合及自然跨天会话仍有独立缺口。

## 研究来源与源码备份

2026-11-12研究提交cf66690记录官方公开前端及本人桌面会话；桌面12来源/13页/85条和单门9条对照归该次研究，不替代Android证据。后续真实结果统一见STATUS。

开发前基线e029530886974b6c5515c1b464e23d7a0079cff7的本机备份位于忽略的build/backups/recording-baseline-20261112T133859Z：history.bundle已verify，207个受控工作文件及差异有摘要清单。仅源码，无学校会话/密钥；恢复应在独立目录检验，不能覆盖当前工作区。

仅参考[UCAS-Sign-In](https://github.com/WXRIW/UCAS-Sign-In)的目录/缓存说明与[UCAS-Desktop](https://github.com/zhangzhendan-Berkeley/UCAS-Desktop)的模块分离思路，未复制代码或引入依赖；不视为本校协议证据，也不引入其账号保存/后台功能。端侧指南采用按目标认证、逐资源数据源、错误分类和释放原则，不采用凭据导出/持久化、全局认证头转发、默认隐藏嗅探或为此换栈。
