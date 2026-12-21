# 故障快录

涂装车间故障信息快速录入的 Flutter Android 应用：把群里/系统里的故障描述粘贴进来，自动解析为字段并预览，确认后通过**企业微信智能表格 Webhook**写入一行记录。

## 功能

- **自然语言解析**：识别 `故障时间 / 故障线体 / 故障现象 / 故障原因 / 临时措施 / 长久对策` 等字段，兼容多种日期、时间、时长写法。
- **自动计算**：填写起止时间后自动算出停机分钟数、停线分钟数；手动改过的值不会被覆盖。
- **先预览后提交**：枚举字段按表格可选项校验，不在选项中的值不写入并高亮提示；避免把线体、原因等写入错误列。
- **手机复核**：日期、开始/结束时间、单选、数字、人员、文本均可按类型修改。
- **写入历史与回载**：记录每次提交的成功/失败（含企业微信错误码），历史记录可载入修改后再次写入。
- **本机保存**：Webhook 地址、表结构、历史记录只保存在手机本地（`SharedPreferences`），不上传第三方。

## 使用

1. 在企业微信智能表格中打开要写入的表，添加自动化「通过 Webhook 向表格添加记录」，复制 Webhook 地址。
2. 首次打开 App，在「设置」中粘贴 Webhook 地址并保存。地址需为 `https://qyapi.weixin.qq.com/cgi-bin/wedoc/smartsheet/webhook?key=...`。
3. 在「录入」页粘贴故障消息，点「解析」。核对预览中的每个字段；日期时间以**北京时间**显示。
4. 点「写入智能表格」。成功后弹窗会列出写入字段与记录在表中的行号；失败时显示翻译后的中文原因和企业微信原始错误码。

### 默认表结构

默认按 `assets/schema.json` 中已验证可写入的 15 个字段工作：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| 日期 | 日期 | 写入毫秒时间戳 |
| 区域 | 单选 | 故障线体；默认值来自表格选项（如「清漆外喷站」） |
| 设备类型 | 单选 | **不自动猜测**，需在预览中手动选择 |
| 开始时间 / 结束时间 | 日期时间 | 写入毫秒时间戳 |
| 停机时间 / 停线时间 | 数字 | 自动按分钟计算，可手动改 |
| 故障现象描述 / 故障原因分析 / 临时措施 / 长久对策 | 文本 | 来自解析或手动修改 |
| 维修人员 | 成员 | ASCII 账号按 `user_id` 写入；中文姓名保留为文本 |
| 备品备件更换情况 | 单选 | 可手动填写或解析（当前表格未配置选项） |
| 状态 | 单选 | 可手动填写或解析（当前表格未配置选项） |

如果表格列被改动，可在「设置 → 表结构 → 导入 JSON」中导入新的字段定义（格式见 `assets/schema.json`：`name` + `fields` 数组，每个字段含 `id`、`title`、`type`、`property`）。字段 ID 必须与智能表格中的字段 ID 一致；导入或恢复默认后草稿会被清空。

### 解析约定

- 支持格式：`字段名：内容`（全角/半角冒号、`-` 或 `—` 分隔均可）。
- 故障日期未写时：按「今天」推断；若推断出的开始时间晚于当前时间，自动回退到「昨天」并提示。
- 结束时间早于开始时间，自动视为跨到次日并提示。
- 停机/停线时间显式填写时优先（支持 `5`、`1小时30分钟`、`半小时`、`约 2 小时` 等），否则按起止时间自动算分钟数。
- 不属于表格预留可选项的值会被忽略并提示，不会发送到企业微信。
- 说明：解析结果需在预览中核对；人员、设备类型、状态等默认不自动猜测。

## 构建

### 自动构建（推荐）

仓库内已包含 [`.github/workflows/fault_sheet_app.yml`](../.github/workflows/fault_sheet_app.yml)：推送到 `main` 且改动 `fault_sheet_app/**` 时，自动用 Flutter 3.50.3 生成 Android 工程、跑分析和测试、构建 `app-release.apk`，并发布到 GitHub Release（标签 `fault-sheet-v1.0.0`，资产 `fault-sheet-v1.0.0.apk`），同时上传 Actions Artifact。也支持在 Actions 页面手动触发。

### 本地构建

需要 Flutter 3.50.x（Dart 3.14）与 Android SDK/JDK 17：

```powershell
cd fault_sheet_app
# 在临时目录生成 Android 工程，只复制 android 目录，避免覆盖已有源码/README
flutter create --platforms=android --org com.xingkong --project-name fault_sheet_app ..\.tools\fault_sheet_android
Copy-Item -Recurse -Force ..\.tools\fault_sheet_android\android .
python tool/patch_android.py      # 写入中文应用名、INTERNET 权限、应用图标
flutter pub get
flutter test
flutter build apk --release
# 产物：build/app/outputs/flutter-apk/app-release.apk
```

应用图标源文件在 `tool/icons/`，可用 `python tool/make_icons.py` 重新生成（需要 Pillow）。发布工作流构建的 APK 使用 Flutter 模板的默认 debug 签名，适合直接安装/侧载；如需长期稳定升级签名，可在 Gradle 中配置自己的 release keystore。

## 开发

```text
lib/
  main.dart        界面：录入 / 记录 / 设置
  controller.dart  状态、草稿、历史、提交流程
  parser.dart      故障消息解析
  payload.dart     按企业微信字段类型编码
  webhook.dart     Webhook 地址校验、HTTP 调用与错误翻译
  models.dart      字段/表结构/历史模型
  display.dart     预览与历史展示文本
test/
  parser_test.dart / payload_test.dart / webhook_test.dart / controller_test.dart
assets/
  schema.json      默认表结构（包含真实字段 ID 与单选选项）
  app_icon.png
```

安全提醒：Webhook 地址中的 `key` 等同于写入凭据。请勿提交到 Git、截图外传或放在公共文档中；泄露后在企业微信中重新生成 Webhook。仓库和 CI 不保存任何 Webhook 地址或个人 token。
