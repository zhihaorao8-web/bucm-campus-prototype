## 变更

说明具体问题及变更后的行为。

## 验证

- [ ] 按[长期项目管理流程](../docs/PROJECT_MANAGEMENT.md)核对范围、已有实现/复用入口、阶段与审核状态，并同步相应进度/证据文档
- [ ] 按[文档管理规范](../docs/DOCUMENTATION_STANDARDS.md)与[文档分工](../docs/PROJECT_MANAGEMENT.md#文档与证据分工)同步受影响的现行说明、索引与模板：新功能/新协议已补齐或更新对应 `docs/<MODULE>.md` 与 `ARCHITECTURE.md`，调研结论/放弃方案已落 `docs/research/`，关键踩坑与排障经验已沉淀到对应归口且无跨文档规则冲突；修改文档时已运行 `python scripts/check.py --module docs` 并保留历史证据
- [ ] 按[分层测试](../docs/TESTING.md)填写命令、选择范围与结果（可用check.py --changed --dry-run复核）
- [ ] Android/解析依赖/媒体/压缩规则变更已说明所需设备或构建验证；未测项明确列出
- [ ] 如涉及学校页面，说明是否真实验证；未验证时明确标注
- [ ] 无账号、真实课表、Cookie、令牌、截图或签名密钥

## 已知限制

只填写影响评审的限制，不将样本提取等同于全学期完整导出。
