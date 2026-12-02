# 小杏er Flutter Android

当前交付范围、构建准备、验证边界与迁移说明见[开发文档](../docs/FLUTTER.md)，界面规范见[DESIGN.md](../DESIGN.md)。

首次从仓库根目录运行`python scripts/dependencies.py`和`python scripts/prepare_flutter.py`，再在本目录运行`flutter pub get --enforce-lockfile`。日常检查优先使用根目录的模块命令，见[分层测试](../docs/TESTING.md)；构建按Flutter开发文档执行。

认证由本人在学校官方页面或 App 直连原生登录页完成；默认不保存密码，仅当本人主动勾选并完成校方全部验证后才在本机 Android Keystore 加密保存一组账密。合成示例不会写入本人课表。Android XLS解析使用独立的过渡适配层，其他平台待接入。完整学期准确性需要本人授权会话下独立核验。
