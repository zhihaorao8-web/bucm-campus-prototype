# 应用内IconMCP图标

2026-11-13用户要求通过新接入IconMCP全面替换应用内功能图标。保留既有品牌启动图标和开发者头像，学校官方网页不属于应用自绘图标范围。用户指定服务为素材来源，不以另一图标库冒充。

## 来源与离线资产

- 2026-11-13素材获取通过已配置的公开HTTPS MCP入口`https://iconmcp.com/mcp`完成初始化、只读search_icons/list_sets/get_icon；没有读取配置凭据或执行写操作。后续开发优先使用当前已配置的IconMCP工具，不把当时的工具加载状态当成环境限制。
- 49个已检索确认的SVG（2026-11-13 首批 43 个 + 2026-11-20 阶段 7A 新增 `book`、`map`、`grid`、`search`、`clock`、`globe` 6 个，原有 43 个文件与摘要不变），统一outline、24px、1.75px描边、radius 2，原始viewBox为16单位。源名、分类、下载参数、业务别名与SHA256见[清单](../design/icons/iconmcp/manifest.json)，SVG随源码保留，本机构建复制到Flutter assets，应用运行不请求服务。
- SVG通过仓库属性固定LF行尾，避免Windows检出自动转换导致原始素材SHA256变化；检查和构建仍严格核对摘要。
- [官方许可证](https://iconmcp.com/licence)为MIT，Copyright (c) 2026 UI8；原文从该页公开前端资源核对并保留。页面说明少数手形参考Phosphor/Tabler/Lucide，手势图标连同这些上游MIT/ISC许可证一并随包保存，并注册到Flutter许可列表。
- `python scripts/iconmcp_assets.py --fetch`为显式开发时更新，会校验全部响应后写文件；正常`python scripts/iconmcp_assets.py`、检查和prepare仅校验本地摘要/SVG独立性，不联网。新源名及许可变更须重新审查，不自动更新现有包。

## Flutter接入

`AppIcons`（`mobile/lib/ui/common/app_icons.dart`）与生成清单（`mobile/lib/ui/common/app_icons.g.dart`）为受控业务目录，`AppIcon`显示本地SVG，继承IconTheme的尺寸、颜色、禁用透明度与阴影，方向图标按RTL翻转，保留语义。使用官方维护的`flutter_svg 2.4.0`，锁文件仅新增它与10项所需依赖，原锁定依赖版本不变；不加入运行时图标搜索、下载或账户能力。

## 页面替换与检查

资产/适配基础641ef6b及跨平台摘要保护089d126已同步。应用自行声明的功能图标已全部改用AppIcon，覆盖 3/4 席悬浮底栏（「今日／课表／[可选固定项]／更多」及顶栏「应用设置」）、课表录播标记、图书馆座位预约、本科教务查询、原生校园登录、外观与信息页、导入浏览器及播放控制；共享业务目录替代散落的Material IconData。

- AppTheme接管默认返回/关闭图标；官方页面访问菜单显式提供IconMCP更多按钮，菜单文字中的三角符号也换成SVG箭头。
- 设置行使用MiuixBasicComponent保留原点击/禁用/排版，仅替换内置尾箭头；课程/来源展开保留ExpansionTile行为，尾箭头改用可旋转SVG。没有修改第三方包缓存。
- AppIcon沿用原尺寸与IconTheme色彩，播放器白色控件/阴影、无障碍标签及至少48的原触控区域保留；录播徽标仍遵守窄课表格不强行绘图的原规则。标准选择控件本身绘制的勾选/开关、系统原生和学校网页不作为替换的应用图标素材。

当前目录共维护 49 个离线 SVG，由 `python scripts/iconmcp_assets.py`（纳入 `scripts/check.py` 默认与 `ui`/`tooling` 检查）及 `mobile/test/app_icons_test.dart` 持续校验摘要与全量解码。

**2026-11-13 首批 43 图标上线历史记录**：完整默认Flutter回归178项通过、8项条件跳过，静态分析无问题。3项图标检查逐个解码绘制全部43个SVG并核对主题/语义/RTL；14项可选预览/全屏/滑动检查通过，主页面、外观、项目信息、深色/大字/小屏课表和播放器合成预览已人工检查，页面预览同时审计无旧Icon字体控件。源码审计没有旧Icons/IconData/显式Icon构造，完整离线Java/JS及素材摘要检查通过。

界面替换caf4b6a已推送，干净源码的d20c1dc5 debug测试APK已构建并核对全部43个SVG、许可、摘要及签名；本人实际安装摘要一致，按当时底栏、设置/外观和播放器检查反馈“图标正常”。本轮取得该手机常用页面的实际辨识反馈，不扩展为所有页面/字号/网络组合；详细构建及后续阶段 7A 新增 6 图标验证见[STATUS](STATUS.md)。未修改学校取数、播放协议、认证、品牌图或应用版本。
