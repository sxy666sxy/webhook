# 故障快录 · 企业微信智能表格 Webhook

将车间故障消息解析为结构化字段，经**企业微信智能表格 Webhook**写入表格的 Flutter Android 应用。

- [应用说明与使用文档](fault_sheet_app/README.md)
- [Android 自动构建工作流](.github/workflows/fault_sheet_app.yml)

## 获取 APK

推送到 `main` 后，[GitHub Actions](https://github.com/sxy666sxy/webhook/actions/workflows/fault_sheet_app.yml) 会自动执行 Flutter 分析、测试、Release APK 构建，并把安装包上传为 Actions Artifact，同时发布到 [Releases](https://github.com/sxy666sxy/webhook/releases/tag/fault-sheet-v1.0.0)。也可以在 Actions 页面手动运行 `workflow_dispatch`。

应用首次打开后，在「设置」里粘贴企业微信智能表格的 Webhook 地址即可开始使用。Webhook key、个人数据和提交历史只保存在手机本机，不进入本仓库或 CI。
