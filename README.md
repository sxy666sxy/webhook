# 故障快录 · 企业微信智能表格 Webhook

将车间故障消息解析为结构化字段，经**企业微信智能表格 Webhook**写入表格的 Flutter Android 应用。

- [应用说明与使用文档](fault_sheet_app/README.md)
- [Android 自动构建工作流](.github/workflows/fault_sheet_app.yml)

## 获取 APK

推送到 `main` 后，[GitHub Actions](https://github.com/sxy666sxy/webhook/actions/workflows/fault_sheet_app.yml) 会自动执行 Flutter 分析、测试、Release APK 构建，并把安装包上传为 Actions Artifact，同时发布到 [Releases](https://github.com/sxy666sxy/webhook/releases/tag/fault-sheet-v1.4.0)。也可以在 Actions 页面手动运行 `workflow_dispatch`。

应用首次打开后，在「设置」里粘贴企业微信智能表格的 Webhook 地址即可开始使用。Webhook key、个人数据和提交历史只保存在手机本机，不进入本仓库或 CI。

**v1.4.0 更新**：新增信息连锁（白晚班时间、人员名单、区域人员映射、按设备名称与当前班次自动填充区域/维修人员、一键倒班），新增设备名称储存库与可启用替换规则；设备名称自动将 `-` 转为 `_`；默认备品备件「无」、状态「进行中」；「对策跟踪」支持展开/收起并记忆状态。

**v1.3.0 更新**：适配最新表结构（23 个字段）——区域、设备类型选项更新；新增设备编号、修复时间、长期措施、计划完成日期、实际完成日期、延期原因、责任人、对策确认日期、确认人；自动兼容表头换行和「（min）」后缀；自动计算同时覆盖修复、停机、停线时间。

**v1.2.0 更新**：适配最新表结构——「区域」新增面漆线、前处理线，「设备类型」新增喷涂机器人、机运设备；「维修人员」改为 `multiple_select` 多选列（默认选项「牛仔」）；「备品备件更换情况」默认选项「无」，「状态」默认选项「进行中」；多选列同时兼容 `multi_select` 与 `multiple_select` 两种类型名。

**v1.1.0 更新**：`故障线体` 解析结果改为写入「设备名称」；「区域、设备类型、备品备件更换/使用情况、维修人员、状态」支持编辑自定义选项，并在录入页使用单选或多选快速纠正。
