# 应用图标

`app-icon.png`于2026-11-27更新为「宣纸米暖底极简镂空双杏仁夹缝嫩芽」图标（矢量源稿：`design/app-icon-v28b-paper.svg`，自适应背景色 `#F7EEDF`；原蓝紫学士帽图标保留于历史提交）。仅用于当前Flutter Android应用；旧Java原型仅在历史分支保留。

运行`python scripts/prepare_icons.py`（需要Pillow）生成5档传统图标与108dp自适应图标画布。保留原图构图，不预裁成圆形；Android启动器负责圆形、圆角方形等遮罩，主体位于中央安全区域。

生成文件随源码保存，正常构建无需安装Pillow。修改图标不自动增加版本号。

`developer-avatar.png`为用户要求添加的GitHub公开头像，2026-11-10从`https://avatars.githubusercontent.com/u/245645265?v=4&s=256`获取；账号`zhihaorao8-web`的公开显示名为`Muzhi`。作为离线资源打包，运行时不额外请求头像服务。通过`prepare_flutter.py`同步至Flutter资产目录。

## 项目信息中的产品标志

四款工具的图标沿用各自官方图形和配色，由 `prepare_flutter.py` 同步并离线打包。DeepSeek 和 MiniMax 从 Pen 04 定稿中的官方矢量图形导出透明 PNG，MiniMax 仅使用图形部分。

- ChatGPT（180 × 180），商标归 OpenAI 所有。[ChatGPT 官网](https://chatgpt.com/) · [官方图像](https://chatgpt.com/cdn/assets/startup-v2/optimized/assets/favicon-180x180.9e0103ce69.png) · [OpenAI 品牌规范](https://openai.com/brand/)
- Gemini（512 × 512），商标归 Google 所有。[Gemini 官网](https://gemini.google.com/) · [官方图像](https://www.gstatic.com/lamda/images/gemini_sparkle_4g_512_lt_f94943af3be039176192d.png) · [Google 品牌资源](https://about.google/intl/us_en/brand-resource-center/)
- DeepSeek，`deepseek-icon.png`（181 × 133）。[官方文档图标](https://api-docs.deepseek.com/img/favicon.svg)
- MiniMax，`minimax-icon.png`（168 × 142）。[官方文档](https://platform.minimax.io/docs/guides/quickstart) · [官方图形和字标](https://mintcdn.com/minimax-cac98058/XYzsL2L2ynonu2Q_/logo/light.svg)
