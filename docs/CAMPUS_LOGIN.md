# 校园登录与会话管理技术指南

适用基线为校园登录 V2 集成代码 `70e7d53`。功能与授权以[生效需求](PROJECT_BRIEF.md)为准。查设计理由看[调研与技术决策](research/CAMPUS_LOGIN_RESEARCH.md)，查实测范围看[验证记录](STATUS.md#s3-集成检查与日常验收)。

## 从业务入口判断允许做什么

用户说“已经登录”，可能指学校统一认证（CAS）仍有效、某个业务仍可访问，或本机保存过账密。三者分别检查。先用目标业务取新数据，需要认证时优先让官方会话完成跳转。只有明确出现认证挑战，才根据下表决定是否允许用本机账密。网络错误、禁止访问、空结果和页面尚未加载完成都不能触发读密。

| 入口 | 调用已保存账密的条件 | 认证后允许继续的操作 |
|---|---|---|
| 更多 → 登录校园账号 | 不读取。本人可在密码登录时主动选择保存 | 返回原入口。通用登录以教务为目标，不代表所有业务就绪 |
| 课表导入、刷新 | 不读取 | 保留手动操作，登录回跳后本人再点刷新 |
| 考试、成绩、体测 | 本人开启教务独立授权后主动前台直连，且用途与授权均有效。预建固定页不触发 | 只准备学期，等待本人提交查询 |
| 录播直连 | 本人前台查看，现有会话无法复用且满足下述恢复条件 | 恢复原目录或重新核验原课时播放权 |
| 图书馆目录、座位 | 本人前台读取，先复用 CAS，只有明确需要认证才检查补登资格 | 继续原读。预约或取消中断只核对记录，绝不重发写操作 |
| 直播 | 不读取。走课堂专用 HTTPS 直连，需本人认证 | 重新核对当日同场权限，不借用录播补登结果 |
| WebVPN、设置 | 不读取密码。设置可查保存及授权状态 | WebVPN 按官方页面流程。设置只管理授权和清理 |

教务开关默认关闭，绑定当前保存记录。重新保存、替换或清除账密、退出学校会话后均需重新授权。仅撤销教务授权不影响录播与图书馆。新增业务不得因使用同一 CAS 目标自动继承权限。

## 一次登录如何完成

1. **协调请求。** [CampusLoginCoordinator.run](../mobile/lib/application/campus_login_recovery.dart) 在打开路由前占用唯一登录位置。仅同目标、同恢复模式的录播或图书馆请求可共享结果。其他并发调用等当前流程结束后得到 false，不排队再弹一次。会话代次变化时旧结果失效。
2. **核对页面。** [导航策略](../mobile/lib/platform/campus_login_navigation.dart) 限制来源、服务目标和回跳。[登录页](../mobile/lib/ui/auth/campus_login_page.dart) 按当前文档、路由及前台状态处理[表单](../mobile/lib/ui/auth/campus_login_forms.dart)。不放宽域名或 TLS 检查，不向任意 WebView 注入凭据。
3. **选择认证方式。** 密码默认不保存。仅本人主动勾选、完成全部验证（含所需短信）且匹配本次服务票据回跳后，才可加密保存一组账密。手机号不保存账密。扫码仅本人点击保存时导出到相册，刷新替换，切页、取消或成功清除。验证码仅当次使用。
4. **区分回跳与业务成功。** 票据回跳是本次认证的证据。还要等目标服务就绪，并由原业务核验可用数据或权限。自动补登的确认要等登录页成功返回，取消、过期或退场失败不能恢复下一次资格。
5. **回到前台。** 切出去看短信后，重新核对文档、路由及会话代次。登录页等待返回和图书馆取消本次复用是不同处理。不得据旧页面回调重新提交或更新新任务。

## 已保存与可补登的区别

[CampusNativeLogin](../mobile/lib/platform/campus_native_login.dart) 将保存、清理和恢复操作排队。设置页的 `hasSaved` 只说明存在保存记录。前台恢复走 `hasSavedForRecovery` 或教务的 `teachingConsentForRecovery`，资格检查不把密码交给业务页面。

| 状态或事件 | 实现约束 | 下次操作 |
|---|---|---|
| 未保存、记录无效或用途未授权 | 不提交 | 保留本人登录入口 |
| READY | 仅表明可尝试。读取和提交前分别重建 `CampusRecoveryCheck`，核对前台、当前文档、官方密码表单、目标和授权 | 同一组账密在各获准业务间共享一次机会 |
| 取用 | [凭据存储](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/CampusCredentialStore.java) 的 `takeForRecovery` 先将记录原子写为 PAUSED，再交付本次取用结果 | 其他业务及进程重启后不能重复取用 |
| 确知尚未调用提交脚本 | 仅在当前许可仍有效且满足未提交退回条件时释放 | 切后台或取消本身不足以证明未提交 |
| 已提交、被拒绝、验证未完成或回执未知 | 保持暂停，不因超时或仍显示已保存而重试 | 由本人继续验证或手动处理 |
| 已验证且成功退场 | `_confirmRecoveryBeforeExit` 在队列内核对当前尝试、凭据版本与会话代次，确认成功返回后才允许原生确认 | 匹配的占用确认成功后回到 READY，次数不累积。本人重新授权保存有效账密也可重建资格 |

[CredentialRecovery](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/CredentialRecovery.java) 处理封装和占用匹配，[CredentialChannel](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/CredentialChannel.java) 处理原生调用及授权。Android Keystore 保护密钥。保存时切后台要区分尚未写入、已校验写入与结果未知，不能只看界面是否关闭。

## 业务恢复与退出

- **图书馆。** [LibrarySeatReader](../mobile/lib/platform/library_seat_reader.dart) 检查座位菜单。`false` 表示仍在初始化，`ready` 才继续原读，`authentication` 才进入认证判断。已有 CAS 时，即使从未保存密码，也不应要求多点登录。离页、转后台后丢弃本次迟到结果。[LibrarySeatQueries](../mobile/lib/application/library_seat_queries.dart) 保留待核对的原查询，新的普通读取不能替代查单。
- **教务。** 从[查询控制器](../mobile/lib/application/teaching_query_controller.dart)及[用途和授权快照](../mobile/lib/platform/campus_native_login.dart)核对主动连接、线路、用途和授权版本。打开页面、取得学期和提交查询分开判断。
- **课堂。** [入口选择](../mobile/lib/platform/classroom_access.dart)与[课程页](../mobile/lib/ui/classroom/classroom_course_page.dart)负责连接和恢复。目录中断保留原数据，不合并未完成分页。入口可达、新目录、播放授权及实际播放分别核验。具体协议见[课堂](CLASSROOM.md)和[播放器](PLAYER.md)。
- **更多页账号卡。** 仅展示本次应用运行期间 `CampusLoginCoordinator` 确认成功且未被完整退出作废的登录结果。重启后默认未登录，不读保存状态、不探测学校会话、不推断业务权限或实时有效性。取消或过期回跳不建立登录状态。
- **退出。** 「更多 → 退出登录」和「隐私与数据 → 退出学校会话」共用[确认与清理结果核对](../mobile/lib/ui/common/school_logout.dart)，保留离线课表。退出开始时账号卡复位，清理未完成时提示从设置重试。 [SchoolSessionController.clearSession](../mobile/lib/application/school_session_controller.dart) 合并并发退出，先作废会话代次，清诊断和课堂短时缓存，再协调图书馆、进度及原生清理。`clearWithSession` 涉及凭据、播放状态与网页数据。[SchoolChannel](../mobile/android/app/src/main/java/cn/bucm/campus_schedule/SchoolChannel.java) 在删除 Cookie 回调中刷盘后调用 WebStorage 清理。异常按失败处理，不能把调用超时当作原生已停止。单独清账密或清课表不等于退出学校会话，也不能据本机清理推断校方全局注销。

## 故障定位与最小回归

| 用户现象 | 优先核对 | 回归入口 |
|---|---|---|
| 返回时学校页面闪现 | 检查[网页层](../mobile/lib/ui/common/school_webview_layer.dart)在退场中是否仍停绘。登录页保留退出时的等待状态，直播认证经过课堂 `/cc/` 时保持遮挡，仍须确认课程目录就绪。区分主动打开官方页面和加载回调误撤遮挡 | [登录中间帧](../mobile/test/campus_login_native_test.dart)、[表单保活](../mobile/test/campus_login_forms_test.dart) |
| 已登录仍要点击、图书馆一直加载 | 先确认菜单状态，是否在复用前错误检查了密码，是否把网络失败归为登录 | [复用](../mobile/test/library_seat_reuse_test.dart)、[查询](../mobile/test/library_seat_queries_test.dart) |
| 显示已保存仍需人工登录或再次短信 | 区分 PAUSED、教务未授权、学校要求二次验证和同一流程重复提交 | [登录契约](../mobile/test/campus_login_contract_test.dart)、[教务恢复](../mobile/test/teaching_recovery_test.dart) |
| 切后台或重开后状态异常 | 区分保存结果、会话代次和真实业务是否可读。勿先清缓存破坏样本 | [保存队列](../mobile/test/campus_login_save_queue_test.dart)、[原生登录](../mobile/test/campus_login_native_test.dart) |
| 已回跳但无法播放 | 检查原目录、来源、课时及权限重验，不以缓存命中判定恢复 | [课堂恢复](../mobile/test/classroom_recovery_page_test.dart) |
| 退出后仍显示登录 | 区分本地展示、清理失败和再次进入时学校重新认证，逐项核对清理结果 | [会话控制器](../mobile/lib/application/school_session_controller.dart)及[测试说明](TESTING.md) |

按[分层测试](TESTING.md)选相关用例或 `auth-recovery` 场景。跨模块先看 `python scripts/check.py --changed --dry-run`。宿主使用合成数据，Keystore、WebView 重启、学校认证和真实短信切换需另获授权验证。禁止在日志、截图、测试或 Git 留下凭据、二维码、验证码、Cookie、令牌或真实课程。达到本项验收即停，不为历史研究假设增加测试矩阵。
