# 图书馆座位预约协议与维护指南

更新：2026-12-30。本文整理图书馆三级空间选座的受限网页脚本契约、无头 WebView 生命周期、写后查单边界与最小回归路径。生效范围见[图书馆规则](PROJECT_BRIEF.md#图书馆座位预约规则)，认证复用与补登资格见[校园登录指南](CAMPUS_LOGIN.md)，三级空间与高对比度界面规范见[界面规范](../DESIGN.md)。本文不授权新增图书馆其他业务。

## 模块入口与职责

| 层次 | 维护入口 | 职责边界 |
|---|---|---|
| 业务配置 | [LibrarySeatPolicy](../mobile/lib/config/network_policy.dart) | 固定来源 `https://kjyy.bucm.edu.cn`、宿主页 `/config/config.js`、读写脚本资产名、分页大小 `10`、状态过滤 `8582`、超时（请求 12s / 复用 6s / 空闲回收 2m）与容量上限（2048 行 / 4 MiB） |
| 领域计算 | [library_seats.dart](../mobile/lib/domain/library_seats.dart)、[library_floor_layout.dart](../mobile/lib/domain/library_floor_layout.dart)、[library_seat_projection.dart](../mobile/lib/domain/library_seat_projection.dart) | 纯 Dart 处理北京时间时段归一化、空闲区间裁剪、楼层与 2F/3F–5F 分区映射、状态筛选计数及焦点/历史预约分层 |
| 协调状态 | [LibrarySeatQueries](../mobile/lib/application/library_seat_queries.dart) | `confirmationFor` 绑定目标座位/时段/预约记录、查询代次与学校会话；`recoverableRead` 标识普通读恢复；`pendingVerification` 保留写中断后的只读查单范围与页码 |
| 平台与脚本 | [library_seat_reader.dart](../mobile/lib/platform/library_seat_reader.dart)、[library_seat_navigation.dart](../mobile/lib/platform/library_seat_navigation.dart)、[library-seat-read.js](../assets/library-seat-read.js)、[library-seat-write.js](../assets/library-seat-write.js) | 无头受限 WebView 读写、CAS 会话复用、受限官方网页导航校验；脚本维护源在根 `assets/`，由 `prepare_flutter.py` 同步 |
| 界面与回退 | [library_seat_query_page.dart](../mobile/lib/ui/library/library_seat_query_page.dart)（独立与嵌入页）、[library_seat_map.dart](../mobile/lib/ui/library/library_seat_map.dart)、[library_floor_overview.dart](../mobile/lib/ui/library/library_floor_overview.dart) 等及 [library_seat_page.dart](../mobile/lib/ui/library/library_seat_page.dart) | L1 楼层目录 → L2 平面示意图 → L3 等比 `1.72:1` 选座图/网格双视图、防连点确认抽屉、「我的预约」焦点票卡及显式「打开学校预约网页」回退 |

## 受限请求契约

读写脚本均要求顶层文档精确匹配 `https://kjyy.bucm.edu.cn/config/config.js`（`window === window.top`），使用同源 `credentials: 'same-origin'`、`cache: 'no-store'`、`redirect: 'manual'`，响应流式限幅 4 MiB。HTTP 401/403、不透明重定向或 JSON `code === 300` 归类为 `login`，不将原始账号、令牌或异常正文传出脚本。

### 只读查询（`assets/library-seat-read.js`）

| 动作 | 校方接口与固定参数 | 返回字段与校验边界 |
|---|---|---|
| `areas` | `GET /ic-web/seatMenu` | 过滤 `property === 1` 的非选座节点，递归提取 `{id, name, floor}`；L1/L2 仅调用此接口，不提前拉取座位 |
| `seats` | `GET /ic-web/reserve?roomIds=<area>&resvDates=<YYYYMMDD>&sysKind=8` | 保留 `(devProp & 2) !== 0` 或 `onlyView === true` 的座位并按 `devSn` 排序；映射 `openTimes`（≤32）、未取消 `resvInfo`（`(resvStatus & 128) === 0`，≤96）、`resvRule` 数值约束及 `0..100` 归一化坐标（供 L3 `1.72:1` 平面图映射，缺坐标自动回落网格） |
| `bookings` | `GET /ic-web/reserve/resvInfo?beginDate=&endDate=&page=&pageNum=10&needStatus=8582&orderKey=gmt_create&orderModel=desc` | 仅保留 `classKind === 8` 的座位预约，校验 `count` 与页容量，返回 `{id, room, seat, begin, end, status}` |

### 单次写入（`assets/library-seat-write.js`）

| 动作 | 前置校验与写入步骤 | 回退与不确定边界 |
|---|---|---|
| `reserve` | 1. `GET /ic-web/sysConfig/public` 核对校方配置；2. `GET /ic-web/auth/userInfo` 取得 `accNo` 与可选 `token`；3. 最多发出一次 `POST /ic-web/reserve`（`sysKind: 8`、`memberKind: 1`） | 命中验证码（`resvCode` 为 `1`/`2`）、须知（`needToKnow` 含 `8`）、主题（`resvthememust & 8`）或备注（`classKindMemoRequired & 8`）直接返回 `web_required`，不发起写入，引导官方页。`posted = true` 后的网络/解析异常统一返回 `uncertain`，返回消息经 `sanitize` 剥离 `accNo`/`token`/`logonName`/`trueName`/`pid` |
| `cancel` | 1. `GET /ic-web/auth/userInfo` 确认当前 `logonName`；2. 按原 `(begin, end, page)` 拉取 `/ic-web/reserve/resvInfo` 唯一匹配 `resvId`、归属人、状态位掩码、未开始时刻、起止分钟与座号并提取当次 `uuid`；3. 最多发出一次 `POST /ic-web/reserve/delete`（`{uuid}`） | 不匹配或状态不可取消返回 `not_eligible`；缺失合法 `uuid` 返回 `web_required(cancellation)`。`posted = true` 后异常返回 `uncertain` |

## 会话复用、生命周期与写后查单

1. **先复用 CAS，再判断补登。** 前台目录或座位读取遇认证挑战时，[LibrarySeatReader.tryReuseCampusSession](../mobile/lib/platform/library_seat_reader.dart) 先在无界面受限 WebView 探测是否可复用有效 CAS 会话并在 `/ic-web/seatMenu` 就绪后直接恢复原读，无需保存密码。仅当复用明确返回认证挑战时才按[登录指南](CAMPUS_LOGIN.md#从业务入口判断允许做什么)检查补登资格；超时、网络错误、禁止访问或未知结果交由 `LibrarySessionReuseFailureCard` 手动重试或打开官方页。
2. **绝不自动重发写操作。** 预约或取消确认使用后立即失效。写入中断、认证过期或返回 `uncertain` 时，只允许按 `pendingVerification` 执行只读查单（预约查请求所在周第 1 页，取消查原日期范围与原页码），登录返回后仍保持只读刷新，不重放 `POST`。
3. **无头 WebView 回收与示例隔离。** `LibrarySeatReader` 在最后一个在途请求结束后启动 2 分钟空闲计时，退后台、低内存压力或学校会话代次变更时安全释放实例并拒绝迟到回调，下次前台请求按需重建。合成示例模式下无论独立入口还是固定底栏入口均保持零学校请求。

## 故障定位与最小回归

| 现象 | 优先核对 | 回归入口 |
|---|---|---|
| 已登录仍提示认证或一直加载 | 检查 `tryReuseCampusSession` 是否区分初始化、认证挑战与网络错误，确认未在复用前误检密码状态 | [library_seat_reuse_test.dart](../mobile/test/library_seat_reuse_test.dart)、[library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart) |
| 预约提示需转学校网页 | 检查 `/ic-web/sysConfig/public` 的 `resvCode`/`needToKnow`/`resvthememust`/`classKindMemoRequired` 返回值是否触发 `web_required` | [library-seat-write-test.cjs](../tests/library-seat-write-test.cjs) |
| 预约/取消中断后状态不明 | 核对 `LibrarySeatQueries.pendingVerification` 查单范围与总写入次数（最多 1 次），确认未由普通读覆盖查单 | [library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart)、[library-seat-write-test.cjs](../tests/library-seat-write-test.cjs) |
| 高对比度平面图状态难辨或坐标异常 | 核对 `AppVisualPolicy` 对比度接入、`LibrarySeatFloorMap` 五态形状与图例，以及 `library-seat-read.js` 坐标过滤回落 | [library-seat-read-test.cjs](../tests/library-seat-read-test.cjs)、[library_seat_queries_test.dart](../mobile/test/library_seat_queries_test.dart)、[liquid_glass_library_test.dart](../mobile/integration_test/liquid_glass_library_test.dart) |
| 无头 WebView 退后台未释放 | 核对生命周期监听与空闲计时器重置逻辑 | [library_webview_lifecycle_test.dart](../mobile/integration_test/library_webview_lifecycle_test.dart)（运行命令见[FLUTTER](FLUTTER.md#图书馆无头-webview-设备检查)） |

- **最小主机回归**：`node tests/library-seat-read-test.cjs`、`node tests/library-seat-write-test.cjs` 与 `python scripts/check.py --module adapter`（改界面再组合 `--module ui`）。修改 `assets/library-seat-*.js` 后须先运行 `python scripts/prepare_flutter.py`。
