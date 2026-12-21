import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 企业微信接口返回的 JSON。
class WebhookResponse {
  final int errcode;
  final String errmsg;
  final Map<String, dynamic> raw;

  const WebhookResponse({
    required this.errcode,
    required this.errmsg,
    required this.raw,
  });
}

/// 网络、HTTP 协议或响应格式异常。message 已转成用户能看懂的说明。
class WebhookException implements Exception {
  final String message;

  const WebhookException(this.message);

  @override
  String toString() => message;
}

typedef WebhookSender = Future<WebhookResponse> Function({
  required String webhookUrl,
  required Map<String, dynamic> values,
});

/// 对用户填写的 Webhook 地址做严格校验，避免误把 key 发到别的主机。
String? validateWebhookUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '请填写企业微信智能表格的 Webhook 地址';
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasScheme) return 'Webhook 地址格式不正确';
  if (uri.scheme != 'https') return 'Webhook 地址必须以 https:// 开头';
  if (uri.host != 'qyapi.weixin.qq.com') {
    return '请使用企业微信官方 Webhook 地址（qyapi.weixin.qq.com）';
  }
  if (uri.path != '/cgi-bin/wedoc/smartsheet/webhook') {
    return '地址路径不正确，请复制智能表格“接收外部数据”的 Webhook 地址';
  }
  final key = (uri.queryParameters['key'] ?? '').trim();
  if (key.isEmpty) return 'Webhook 地址缺少 key 参数';
  return null;
}

/// 把企业微信 errcode 翻译成中文，并保留接口原始 errmsg 方便排查。
String friendlyWebhookError(int errcode, String errmsg) {
  final raw = errmsg.trim();
  final suffix = raw.isEmpty || raw.toLowerCase() == 'ok' ? '' : '（$raw）';
  switch (errcode) {
    case 0:
      return '写入成功';
    case 40014:
      return 'Webhook key 无效或已失效，请在表格里重新获取并更新设置';
    case 40001:
      return '访问凭证无效，请重新复制 Webhook 地址';
    case 42001:
      return '访问凭证已过期，请重新复制 Webhook 地址';
    case 45009:
    case 45033:
      return '写入太频繁，已超过企业微信接口频率限制，请稍后重试$suffix';
    case 40003:
      return '维修人员账号无效，请检查企业微信成员账号或姓名$suffix';
    case 2023001:
      return '字段 ID 不存在（表结构可能已变化），请刷新表结构后重试$suffix';
    case 2023010:
      return '某个单选或多选字段的值不在智能表格预设的选项里，请先在智能表格对应列配置该选项（必要时重新导入表结构），再在 App 里选择正确值$suffix';
    case 2023012:
      return '要更新的记录不存在$suffix';
    case -100035:
      return '企业微信接口超时，请稍后重试$suffix';
    default:
      if (raw.isNotEmpty) {
        return '企业微信接口返回错误（errcode $errcode）：$raw';
      }
      return '企业微信接口返回错误（errcode $errcode）';
  }
}

/// 通过 Webhook 向智能表格新增一条记录。
///
/// 返回的 [WebhookResponse.errcode] 为 0 表示企业微信已受理；非 0 由调用方决定如何提示。
/// 网络错误、超时、非 JSON 响应等抛出 [WebhookException]。
Future<WebhookResponse> sendRecord({
  required String webhookUrl,
  required Map<String, dynamic> values,
  Duration timeout = const Duration(seconds: 20),
  HttpClient Function()? clientFactory,
}) async {
  final client = clientFactory?.call() ?? HttpClient();
  client.connectionTimeout = timeout;
  try {
    final uri = Uri.tryParse(webhookUrl);
    if (uri == null || !uri.hasScheme) {
      throw const WebhookException('Webhook 地址格式不正确');
    }
    final request = await client.postUrl(uri).timeout(timeout);
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.add(utf8.encode(jsonEncode({
      'add_records': [
        {'values': values},
      ],
    })));
    final response = await request.close().timeout(timeout);
    final body = await response.transform(utf8.decoder).join().timeout(timeout);

    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw WebhookException(
          '企业微信返回了无法识别的内容（HTTP ${response.statusCode}），请检查 Webhook 地址');
    }
    if (decoded is! Map) {
      throw WebhookException(
          '企业微信返回了无法识别的内容（HTTP ${response.statusCode}），请检查 Webhook 地址');
    }
    final map = Map<String, dynamic>.from(decoded);
    final rawCode = map['errcode'];
    final errcode =
        rawCode is num ? rawCode.toInt() : (int.tryParse('$rawCode') ?? 0);
    final errmsg = (map['errmsg'] ?? '').toString();

    if (rawCode == null &&
        (response.statusCode < 200 || response.statusCode >= 300)) {
      throw WebhookException('企业微信接口请求失败（HTTP ${response.statusCode}），请稍后重试');
    }
    if (errcode == 0 &&
        (response.statusCode < 200 || response.statusCode >= 300)) {
      throw WebhookException('企业微信接口请求失败（HTTP ${response.statusCode}），请稍后重试');
    }
    return WebhookResponse(errcode: errcode, errmsg: errmsg, raw: map);
  } on WebhookException {
    rethrow;
  } on TimeoutException {
    throw const WebhookException('连接企业微信超时，请检查网络后重试');
  } on HandshakeException {
    throw const WebhookException('与企业微信建立安全连接失败，请检查手机网络或代理设置');
  } on TlsException {
    throw const WebhookException('与企业微信建立安全连接失败，请检查手机网络或代理设置');
  } on SocketException {
    throw const WebhookException('无法连接企业微信，请检查网络后重试');
  } on HttpException {
    throw const WebhookException('网络请求失败，请检查网络后重试');
  } on FormatException {
    throw const WebhookException('Webhook 地址格式不正确');
  } finally {
    client.close(force: true);
  }
}
