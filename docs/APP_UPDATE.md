# Android 更新协议 U1

当前只提供离线生成、验签、来源与版本决策。U0 的公开测试文件是未签名下载样本，客户端必须拒绝。U1 不启用检测、下载、安装、发布或密钥注册。阶段与验收见[开发计划](DEVELOPMENT_PLAN.md#android-应用更新cnb)及[测试说明](TESTING.md)。

## 信任边界

- APK 仍以源码提交的根 Manifest 为版本来源。清单密钥独立于 Android APK 签名，证书摘要 `signerSha256` 指 APK 签名证书。发布人另行核定该摘要，不从清单自举信任。
- 客户端只调用 `verifyUpdateManifest`，用本地构建环境和 `keyId` 查已审核的 Base64 X.509 SPKI 公钥。U1 公钥表为空，任何真实输入均默认拒绝。测试与正式公钥不可共用。换钥先在仍可升级的客户端中预置新公钥，覆盖后再切换签名。不得接受远程下发的公钥、算法或校验开关。
- 仅已确认可升级的构建可接入。CI 临时构建、本地开发包和未配置环境均不开启自动更新。正式仓库为 `xiaoxinger/releases`（规划），测试为 `xiaoxinger/update-test`。使用环境与构建类型分别隔离签名正文、清单地址、提醒及已接受序号。不要将 debug 构建等同于测试环境。
- `UpdateSource` 生成 CNB HTTPS 固定地址，清单路径为 `/-/git/raw/main/android/latest.json` 或同目录 `debug.json`。下载仅从对应仓库的 `/-/releases/download/{tag}/{fileName}` 发起。正式 tag 为 `v{versionName}`，测试附加 `-test`。只允许准确的附件地址一次重定向至 `asset.cnb.cool/assets/t/` 下单个 27 字符标识。验证原始 Location，再解析。路径形状变化时拒绝并重新核对。GitHub 项目发布页仅用于本人主动打开外部浏览器。
- 后续 HTTP 接入必须关闭自动重定向，限制流式读取总量，沿用正常 TLS，独立于学校会话，不记录重定向地址或原始响应。平台异常与不可信清单都不得显示为已是最新。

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
