# Android 更新协议、前台检测、下载与安装

U1 提供离线生成、验签与版本决策，U2 接入前台检测与浏览器发布页，U3 增加前台下载、续传与安装包校验，U4 接入本人确认的系统安装，U5 首次同步[正式镜像](https://cnb.cool/xiaoxinger/releases/-/releases/tag/v0.64)。公开的 0.64 早于该功能，仍须手动下载后续版本。默认构建未配置公钥，不发起请求。U0 的公开样本未签名，客户端必须拒绝。阶段与验收见[开发计划](DEVELOPMENT_PLAN.md#android-应用更新cnb)及[测试说明](TESTING.md)。

## 信任边界

- APK 仍以源码提交的根 Manifest 为版本来源。清单密钥独立于 Android APK 签名，证书摘要 `signerSha256` 指 APK 签名证书。发布人另行核定该摘要，不从清单自举信任。
- 客户端通过 `verifyUpdateManifest` 验证清单，用本地构建环境和 `keyId` 查已审核的 Base64 X.509 SPKI 公钥。默认公钥表为空，任何真实输入均默认拒绝。测试与正式公钥不可共用。换钥先在仍可升级的客户端中预置新公钥，覆盖后再切换签名。不得接受远程下发的公钥、算法或校验开关。
- 仅已确认可升级的构建可接入。CI 临时构建、本地开发包和未配置环境均不开启自动更新。正式仓库为 [xiaoxinger/releases](https://cnb.cool/xiaoxinger/releases)，测试为 `xiaoxinger/update-test`。使用环境与构建类型分别隔离签名正文、清单地址、提醒及已接受序号。不要将 debug 构建等同于测试环境。
- `UpdateSource` 生成 CNB HTTPS 固定地址，清单路径为 `/-/git/raw/main/android/latest.json` 或同目录 `debug.json`。下载仅从对应仓库的 `/-/releases/download/{tag}/{fileName}` 发起。正式 tag 为 `v{versionName}`，测试附加 `-test`。只允许准确的附件地址一次重定向至 `asset.cnb.cool/assets/t/` 下单个 27 字符标识。验证原始 Location，再解析。路径形状变化时拒绝并重新核对。GitHub 项目发布页仅用于本人主动打开外部浏览器。
- 检测使用独立 HttpClient，沿用正常 TLS，不复用学校会话。只接受固定清单地址的 HTTP 200，禁止重定向。总时限 12 秒，检查声明长度并限制解压后的流式读取总量，不记录原始响应。平台异常与不可信清单均不能显示为已是最新。

## U2 构建与运行

[0.65](releases/0.65.md) 通过[双包脚本](BUILD_VARIANTS.md#当前构建入口)的正式构建模式接入 U5 公钥。正式 Debug 与 Release 各自使用 production 的 debug.json 与 latest.json。开发和 CI 预览维持未配置状态。

通过 Flutter 的 `--dart-define-from-file` 提供独立核准的公开配置，仅用于已确认能升级的构建。普通开发与 CI 不传。配置文件不含私钥、密码或学校信息。

| 键 | 含义 |
|---|---|
| CAMPUS_UPDATE_ENV | 仅 `test` 或 `production`，分别使用独立仓库与密钥 |
| CAMPUS_UPDATE_SIGNER | 当前 APK 单一签名证书的 SHA-256，小写十六进制 |
| CAMPUS_UPDATE_KEY_ID | 与清单一致的签名密钥 ID |
| CAMPUS_UPDATE_SPKI | 对应 P-256 公钥的 Base64 X.509 SPKI |

未配置、profile、包名或签名不匹配、无效公钥均不联网。Android API 28 起读取当前 APK 签名者，旧系统用兼容接口。构建类型由 Flutter 编译模式决定。每次构建只配置一个活动公钥。实际轮换前需扩展多公钥表，确保旧缓存仍能验签。

- 自动检查默认开启。冷启首帧后及回到前台时，距上次尝试满 24 小时才检查。发请求前记录时间，失败不循环重试。时钟回拨时允许重新计时。进入后台或关闭自动检查时取消对应请求，丢弃迟到的界面结果。
- 在应用私有目录按环境、构建类型隔离 `updates-v1-{environment}-{build}.json`。串行原子保存开关、最近尝试、跳过版本和原始签名信封，上限 96 KiB。重启重新验签并核对当前设备身份，失败保留文件、阻止覆盖和联网，允许手动重试读取。学校退出和课表清理不操作这些文件。
- 「应用设置 → 项目信息」提供手动检查，不受开关、间隔或跳过限制。已发现且未跳过时直接查看详情。跳过抑制同版与更低版本，遇到更高版本解除。稍后只影响本次会话。仅对更高且兼容的版本提供 CNB 发布页。用户主动打开浏览器时 Android 再次核对固定 CNB 发布页或 GitHub 项目发布列表，拒绝附加查询、任意路径和非 HTTPS 地址。

## U3 前台下载

只有已验签、安装身份匹配、版本码更高且兼容的清单可通过应用入口下载。用户主动开始后，关闭抽屉不影响前台任务。退出前台会中断传输，回到前台需要本人继续。校验也可取消。下载、暂停、失败待处理和已就绪期间不替换目标，不发起新检查。可取消或清理后重新检查。下载和校验不启动后台服务，不自动请求安装授权。

- 请求从固定的 CNB 附件地址开始，最多一次受信重定向。续传重新从原地址申请，不持久化临时地址。每跳使用独立客户端，禁用自动重定向和自动解压，连接和响应头限时 12 秒，数据空闲限时 30 秒。
- 依据本地文件长度发起 Range 请求。206 必须精确匹配起点、终点和清单总长。若改为 200 则截断旧文件再写。拒绝编码内容、异常范围、声明长度不符和超长数据。断流保留已写入的片段，重试以实际长度为准。
- 缓存位于应用私有缓存目录 `app-updates-v1/{environment}-{build}/`，系统可以回收。文件名使用受信清单中的 SHA-256。写入 `.part.apk`，串行等待前次操作释放文件，暂停、取消与销毁会使旧回调失效。校验通过后才改名为 `.apk`。重启时先重验清单，仅恢复同一目标的进度，完整文件点继续会直接重新校验。
- Android 后台线程从固定缓存路径流式核对大小与 SHA-256，再核对包名、版本名和版本码、最低 SDK、调试标记、单一 APK 签名证书与当前安装签名。校验失败清理文件。就绪只表示本次校验通过，U4 安装前重新核对。

## U4 系统安装

1. 仅已校验的目标可点击「确认安装」。每次点击先重新读取当前身份、验证内存中已接受的签名清单，要求签名正文一致、构建类型及证书匹配、版本码严格递增且系统兼容。切入后台使未完成的确认失效。
2. Android 只读取从清单摘要推导的私有缓存最终文件，复核大小、摘要和包身份，再与已安装版本和调试标记比较。复验失败清理文件并要求重新下载。没有文件路径、安装器包名或任意 URI 参数。
3. 声明 `REQUEST_INSTALL_PACKAGES`。应用无授权时先说明用途，用户主动进入本应用的「安装未知应用」设置。回到应用再次查询授权状态。拒绝可重试或使用浏览器，授权成功仍需本人再次确认安装。
4. 仅向系统安装器临时授予单个文件的读取权。`UpdateFileProvider` 不导出，限定更新缓存子目录。使用带 `EXTRA_RETURN_RESULT` 的 `ACTION_INSTALL_PACKAGE`，Android 10 起此接口已弃用，系统无可用处理器时保留浏览器入口。安装未完成时保留文件，可再试或清理。系统替换进程后以新启动时的安装身份为准，重新验证已存清单后清理已覆盖目标的缓存，保留偏好和防重放记录。

## v1 线格式

使用 UTF-8 紧凑 JSON，无 BOM、末尾换行、重复键或扩展字段。整个文件上限 65536 字节。标准 Base64 保留填充。外层四个字段为整数 `schemaVersion=1`、`keyId`、`payload` 和 `signature`。签名使用 P-256、SHA256withECDSA、ASN.1 DER，对 Base64 解码后的正文原始字节验签，禁止先解码再重排 JSON。正文仅在验签通过后解析。

| 正文字段 | 约束 |
|---|---|
| schemaVersion、keyId | 与外层一致。ID 为 1–40 位小写字母、数字或连字符 |
| environment、buildType、packageName | test 或 production，debug 或 release，固定包名 `cn.bucm.campus_schedule` |
| sequence、versionCode、versionName | 前两者为正整数，上限 2147483647。名称为两段或三段数字，每段至多 9 位 |
| minSdk、publishedAt、sourceSha | 最低 SDK 为 26–1000，UTC 整秒时间如 `2026-01-01T00:00:00Z`，40 位小写十六进制源码提交 |
| changelog | features、improvements、fixes 三个纯文本数组。每组最多 32 条，每条非空、无 ASCII 控制字符，最多 512 个 UTF-16 码元 |
| apk | fileName 固定为 `campus-schedule-{versionName}-android-{buildType}.apk`，size 为字节数（1 至 1 GiB），sha256 与 signerSha256 各 64 位小写十六进制。无 URL |

`evaluateUpdate` 输入已验签正文、当前安装身份、设备 SDK 和同一来源最高已接受清单。包名、构建类型、环境或 APK 证书不符拒绝。较小序号或同序号不同正文按重放拒绝，同正文重复检测允许。只有 versionCode 严格更高且 SDK 兼容时才返回可更新。序号独立于版本码，允许更高序号停止推荐旧目标，不允许降级安装。U2 负责按来源串行持久化已接受的签名清单、恢复时重新验证，并拦截迟到结果。U1 的比较函数不写设备。首次检查或本地状态被清除时无法单靠序号发现历史重放。

## 发布人离线生成

先按[双包规范](BUILD_VARIANTS.md)取得可信本地 release 核验报告，保留精确源码提交、成功 CI 与原始 APK。生成器只在 Windows 可信发布机使用，复核报告与源码版本，调用 Android Build Tools 的 aapt2 和 apksigner 重新检查实际 APK 的最低 SDK、身份、签名、字节数与摘要。它不重新查询 CI。参数示例中的变量由发布人准备。

```powershell
python scripts/generate_update_manifest.py --metadata $report --apk $apk --build-tools $buildTools --notes $notes --environment test --build release --sequence $sequence --signer-sha256 $trustedApkSigner --key-id $keyId --keystore $externalP12 --output $newFile
```

- notes 为仅含上述三个数组的 UTF-8 JSON。默认使用生成时的 UTC 时间，可用 `--published-at` 显式传入。每次变更正文均须递增相应通道的 sequence。
- 使用仓库外独立 PKCS12 文件，别名与 keyId 一致，密钥和库密码相同。仅在可信交互终端输入密码。JDK 签名后自验，工具只输出供独立核对的公钥和新建清单，拒绝覆盖。不得提交密钥或将密码放入参数、日志或测试。
- 生成仅写本地新文件。正式同步须另行授权，远端安装包回读通过后方可切换清单，随后匿名回读并验签。U1 不提供自动发布入口。

### U5 正式镜像操作顺序

1. 按[版本规范](VERSIONING.md)核对 GitHub 已发布标签、源码提交、对应 CI 和原始双包报告，复跑双包核验。将原始文件大小和 SHA-256 与 GitHub 附件逐项比较。只镜像获授权的公开 APK，保持文件名不变。CNB 标签指向下载仓库快照，正文 `sourceSha` 始终指向 GitHub 原始源码。
2. 在 CNB 创建对应的预发布并上传两包。若同名附件存在，先比对，摘要不符立即停止，不覆盖历史文件。两条通道分别检查已上线的签名清单和已留存序号。首次从 1 起，后续每次变更均须递增，旧清单读不到时不可盲目重置。
3. 使用原报告和已核定的正式密钥生成双份清单，在本机独立目录准备 `android/latest.json`、`android/debug.json` 和仅含 U2 四个公开参数的 `public.json`。核对 SPKI 指纹、APK 签名证书、最低 SDK、原发布时间、版本说明与通道。不能从远端清单获取信任根。
4. 按[验收命令](TESTING.md#u5-正式镜像)运行 `assets`。两包均通过后才向发布仓库 main 提交上述两个 android 文件，保持 UTF-8 原始字节，不带末尾换行。仅提交清单，不上传构建配置或密钥。运行 `feeds` 核实生效，按网络复核。若只成功切换一条通道，单独核实各自的序号和摘要后补齐，禁止回退序号。出现错误目标时以更高序号签发纠正清单，不移动旧标签。

### U5 Windows 当前用户签名

Windows 发布机可用 `--windows-spki $approvedSpki` 替代 `--keystore $externalP12`。生成器仍先复核原始 APK 和发布报告。使用 PowerShell 7.6 或更高版本，通过标准输入传入公开正文。签名脚本检查环境、密钥 ID、包名和公钥，输出 DER 签名。此方式不需要提供口令。

- 仅首次建钥且经授权才运行 `pwsh -NoProfile -File scripts/update_key.ps1 -Action create -Channel production -KeyId $keyId`。同名文件拒绝覆盖。后续用 `-Action public` 读取公开 SPKI，与已核定指纹比对后提供给生成器和发布构建。
- 私钥只在签名进程中解密，持久文件为 `%LOCALAPPDATA%/Xiaoxinger/UpdateKeys/<环境>/<密钥ID>.dpapi`，使用 Windows 当前用户保护。不得放入仓库、CI、云盘或发布附件。同一用户下运行的进程有能力调用该密钥。仅复制密文不能保证换机恢复，迁移用户配置或重装前须安排受控备份和恢复验证，或提前发布支持新公钥的版本。
