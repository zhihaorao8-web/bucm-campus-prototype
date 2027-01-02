# Android 更新协议、前台检测、下载与安装

从 [0.65](releases/0.65.md) 起，正式发布的双包支持 CNB 应用内更新。用户操作见[应用内更新](../README.md#应用内更新)，维护者见[发布与清单切换](#u5-正式镜像操作顺序)、[异常处理](#异常处理)和[验收命令](TESTING.md#u5-正式镜像)。阶段记录见[开发计划](archive/DEVELOPMENT_PLAN_HISTORY.md#android-应用更新cnb)。U0 未签名样本必须拒绝。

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

## U5 正式镜像操作顺序

**先发布原包，再发布指向它的清单。** GitHub 保存源码标签和核验文件，CNB 提供国内下载和应用检查入口。客户端只读 CNB 下载仓库 `main` 上的两份签名清单。上传 APK 后，应用仍会读取旧清单，直到发布人切换对应文件。

| 对象 | 发布位置 | 核对要点 |
|---|---|---|
| GitHub 原始发布 | [bucm-campus-prototype](https://github.com/zhihaorao8-web/bucm-campus-prototype/releases) 的 `v{versionName}` | 指向审核过的 40 位源码 SHA。上传两份 APK、`SHA256SUMS.txt`、`build-metadata.json` |
| CNB 镜像 | [xiaoxinger/releases](https://cnb.cool/xiaoxinger/releases/-/releases) 的同名标签 | 指向下载仓库自己的提交。只上传两个同名、同字节的 APK，清单 `sourceSha` 始终填 GitHub 源码 SHA |
| 正常版 | [android/latest.json](https://cnb.cool/xiaoxinger/releases/-/git/raw/main/android/latest.json) | `production / release` → `campus-schedule-{versionName}-android-release.apk` |
| 调试版 | [android/debug.json](https://cnb.cool/xiaoxinger/releases/-/git/raw/main/android/debug.json) | `production / debug` → `campus-schedule-{versionName}-android-debug.apk` |

### 1. 冻结源码与核验原包

1. 按[发布前检查](VERSIONING.md#发布前检查)递增根 Manifest 版本码，同步 Flutter 版本与更新说明。在干净的候选提交上等 `quality` 和 `dual-preview` 都成功。同一版本的 Release 和 Debug 共用版本码、源码和兼容 APK 证书。
2. 按[双包规范](BUILD_VARIANTS.md#可复用的双包与只读核验)使用 `-Kind release -ExpectedSourceSha $source -SignerSha256 $signer -CiRunId $runId` 顺序构建。只用脚本核验通过的四份原件。普通开发包和 CI 预览包没有正式配置。核对同类型旧版覆盖升级、设置保留及诊断入口差异。
3. 将四份文件保存在独立目录 `$folder`。复用归档时，对照核准的源码、CI、[公钥指纹和证书](archive/STATUS_0.65_0.66.md#应用更新-u5)，用 [verify_apks.py](../scripts/verify_apks.py) 复跑 `--kind release` 核验，结果写到新路径并与原报告比对。此时可停在候选审核，发布须有对应版本和目标仓库的授权。

### 2. 先发布 GitHub，再同步 CNB

1. 查两边同名标签、草稿和附件。GitHub 新建预发布草稿，目标精确到候选 SHA，填入版本说明、最低系统、安装指引和摘要。上传四份文件，逐项比对文件名、字节数、上传状态与 SHA-256。公开后重新核对标签最终指向和四份附件。保留 GitHub 的原始 UTC 发布时间 `published_at`。可用 `gh api "repos/zhihaorao8-web/bucm-campus-prototype/releases/tags/$tag" --jq .published_at` 读取，`$tag` 含 `v` 前缀。
2. 进入 CNB 下载仓库的 Release 列表，选择「创建 Release」，在该仓库的 `main` 上创建同名新标签，勾选「设置为预发布」。写明两种 APK 用途并链接 GitHub 原发布页。进入该版本「附件 → 上传本地」，上传 GitHub 已核验的两个原件。等上传完成，刷新后确认两个文件都能看到。不要重新打包、改名或上传源码仓库的签名材料。
3. 已有标签和附件不移动、不覆盖。中断后先检查公开状态、目标提交与现有文件。完全一致则复用，只补缺失项。任何摘要或标签冲突均停止切换，查明原因后按新版本处理。

### 3. 签发两条正式清单

在可信 Windows 发布机的仓库根目录用 PowerShell 7.6+。准备 Python、JDK 17+ 和 Android Build Tools。沿用[当前用户保护的正式密钥](#u5-windows-当前用户签名)，由签名脚本在本机使用私钥。构建和验签只需公开配置。[PKCS12 示例](#发布人离线生成)用于独立测试。

- 首发前确认该通道从未上线，序号从 1 开始。后续先用上一版留存的双包和清单运行 [feeds 核验](TESTING.md#u5-正式镜像)。分别核对已验签的线上序号和本地已签发记录。每条通道选大于两者的下一序号，读不到旧清单或历史不一致时先排查。序号与版本码独立。历史序号分别为 0.64=1、0.65=2、0.66=3、0.67=4、0.68=5、0.7=6，后续不得照抄。
- 为本次签发准备新目录 `$bundle`，与原包目录分开。放入 `notes.json`，使用[正文格式](#v1-线格式)中的三个纯文本数组。例如 `{"features":["支持应用内更新"],"improvements":[],"fixes":[]}`。两包共用更新说明、发布时间、源码和版本。不要把正文预先编码成 Base64。

运行前设置下表变量。生成器会复验实际 APK 并提取最低 SDK，拒绝覆盖输出文件。

| PowerShell 变量 | 取值 |
|---|---|
| `$folder`、`$bundle` | 原始四份附件所在目录、本次清单目录。均使用本机路径，排除在 Git 之外 |
| `$buildTools` | 含 `aapt2.exe` 与 `apksigner.bat` 的 Android Build Tools 目录 |
| `$source`、`$signer` | GitHub 标签对应的完整源码 SHA、独立核准的 APK 证书 SHA-256 小写值 |
| `$publishedAt` | GitHub 发布时间，UTC 整秒字符串，如 `2026-12-12T17:42:05Z` |
| `$releaseSequence`、`$debugSequence` | 按各自历史核定的新序号，分别用于正常版和调试版 |

```powershell
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$report = Join-Path $folder 'build-metadata.json'
$meta = Get-Content -LiteralPath $report -Raw | ConvertFrom-Json
$config = Get-Content -LiteralPath 'config/update-production.json' -Raw | ConvertFrom-Json
if ($meta.sourceSha -cne $source -or $config.CAMPUS_UPDATE_ENV -cne 'production' -or
    $config.CAMPUS_UPDATE_SIGNER -cne $signer) { throw '源码、环境或证书与核准值不符' }
$keyId = $config.CAMPUS_UPDATE_KEY_ID
$spki = pwsh -NoProfile -File scripts/update_key.ps1 -Action public -Channel production -KeyId $keyId
if ($LASTEXITCODE -ne 0 -or $spki -cne $config.CAMPUS_UPDATE_SPKI) { throw '正式公钥不符' }

$android = Join-Path $bundle 'android'
if ((Test-Path -LiteralPath $android) -or (Test-Path -LiteralPath (Join-Path $bundle 'public.json'))) {
    throw '请使用仅含 notes.json 的新目录'
}
New-Item -ItemType Directory -Path $android | Out-Null
Copy-Item -LiteralPath 'config/update-production.json' -Destination (Join-Path $bundle 'public.json')
$common = @('--metadata', $report, '--build-tools', $buildTools, '--notes', (Join-Path $bundle 'notes.json'),
            '--environment', 'production', '--key-id', $keyId, '--windows-spki', $spki,
            '--signer-sha256', $signer, '--published-at', $publishedAt)
foreach ($channel in @(
    @{ mode = 'release'; file = 'latest.json'; seq = $releaseSequence }
    @{ mode = 'debug';   file = 'debug.json';  seq = $debugSequence }
)) {
    $mode = $channel.mode
    $apk = Join-Path $folder $meta.artifacts.$mode.file
    $out = Join-Path $android $channel.file
    python scripts/generate_update_manifest.py @common --apk $apk --build $mode --sequence $channel.seq --output $out
    if ($LASTEXITCODE -ne 0) { throw "停止发布，$mode 清单生成失败" }
}
```

### 4. 验证附件后切换更新源

1. 设置 `$minSdk` 为双包实测值，按[镜像验收命令](TESTING.md#u5-正式镜像)先执行 `assets`。它验签本地清单，对照原包和报告，并匿名分两段完整下载每份 CNB 附件。两包均须通过范围、字节数和合并摘要检查。失败时保留线上原清单。
2. 切换前再次确认 CNB `main` 的两份清单未被其他发布更新。只提交 `android/latest.json` 和 `android/debug.json`。使用 CNB 网页时，在代码页打开对应文件，选择编辑、全选替换，检查文件名和原始内容后提交到下载仓库 `main`。保留 UTF-8 单行原始字节，无 BOM、无末尾换行。不要提交 `public.json`、`notes.json`、密钥或临时下载地址。
3. 两个文件都提交后运行 `feeds`，验证匿名 HTTPS 回读与本地文件逐字节一致，再验签和核对正文。需要验证另一网络时切换后执行 `online`。分别记录实际测试的网络类别与结果。
4. 用正式发布的正常版和调试版分别按[应用内更新步骤](../README.md#应用内更新)手动检查。同版应显示「当前已是最新版本」。有支持应用内更新的旧版时，还要验证发现新版、下载、暂停续传、校验、授权后再次确认、覆盖安装和数据保留。没有实测的环节单独列出。
5. 留存四份原始附件、签名清单、公开参数、说明、序号与验收结果。正式公开后在发布分支一次更新下载入口、`README` 公开徽标、`docs/showcase/*.svg`、变更记录、版本说明和[验证记录](STATUS.md)（候选期不提前改公开徽标与展示图；历史 0.65 样本见[归档](archive/STATUS_0.65_0.66.md#065-发布验证)）。最后按独立授权通过单个 PR 合回 `main`，核对合并提交 CI，不移动发布标签。

### 异常处理

| 现象 | 处理 |
|---|---|
| 上传中断、匿名下载失败或范围不符 | 从原始附件地址重新核验。检查文件名、公开可见性、重定向与分段响应。保留原有推荐版本，不放宽 TLS 或来源限制 |
| 只有一条通道切换成功 | 暂停其他发布，分别比对远端文件、已签名原件和序号。已正确的通道保持不变，另一条仍是已知旧版时补交缺失原件，再跑 `feeds`。发现意外正文时先查明来源 |
| 同序号不同正文、误发版本或需要停止推荐 | 不能回退序号、替换已发布 APK 或让客户端降级。用更高序号签发纠正清单。安装包有错时另发递增版本码的新包 |
| 设备显示「更新清单校验未通过」 | 先查清单原始字节、签名、环境、通道、签名证书及历史序号，再比较版本码。候选包高于线上目标时也会拒绝。[0.65 实例](archive/STATUS_0.65_0.66.md#065-发布验证)在切换前拒绝 0.64 旧目标，切换后手动检查恢复正常 |

### U5 Windows 当前用户签名

Windows 发布机可用 `--windows-spki $approvedSpki` 替代 `--keystore $externalP12`。生成器仍先复核原始 APK 和发布报告。使用 PowerShell 7.6 或更高版本，通过标准输入传入公开正文。签名脚本检查环境、密钥 ID、包名和公钥，输出 DER 签名。此方式不需要提供口令。

- 仅首次建钥且经授权才运行 `pwsh -NoProfile -File scripts/update_key.ps1 -Action create -Channel production -KeyId $keyId`。同名文件拒绝覆盖。后续用 `-Action public` 读取公开 SPKI，与已核定指纹比对后提供给生成器和发布构建。
- 私钥只在签名进程中解密，持久文件为 `%LOCALAPPDATA%/Xiaoxinger/UpdateKeys/<环境>/<密钥ID>.dpapi`，使用 Windows 当前用户保护。不得放入仓库、CI、云盘或发布附件。同一用户下运行的进程有能力调用该密钥。仅复制密文不能保证换机恢复，迁移用户配置或重装前须安排受控备份和恢复验证，或提前发布支持新公钥的版本。
