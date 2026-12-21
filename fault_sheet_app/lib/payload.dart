import 'dart:convert';

import 'models.dart';

/// 写入前校验不通过时抛出，message 会直接展示给用户。
class PayloadException implements Exception {
  final String message;

  const PayloadException(this.message);

  @override
  String toString() => message;
}

String _compact(String value) => value.replaceAll(RegExp(r'\s+'), '');

dynamic _encodeValue(SheetField field, String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;

  switch (field.type) {
    case 'date_time':
      final ms = int.tryParse(value);
      if (ms == null || ms <= 0) {
        throw PayloadException('“${field.title}”的日期时间无效，请重新选择');
      }
      return ms.toString();

    case 'number':
      final number = num.tryParse(value);
      if (number == null || !number.isFinite || number < 0) {
        throw PayloadException('“${field.title}”需要填写不小于 0 的数字（分钟）');
      }
      return number == number.roundToDouble() ? number.round() : number;

    case 'single_select':
      if (field.options.isEmpty) {
        throw PayloadException('“${field.title}”在表格中还没有可选项，不能写入');
      }
      for (final option in field.options) {
        if (option == value) return [
          {'text': option},
        ];
      }
      for (final option in field.options) {
        if (_compact(option) == _compact(value)) {
          return [
            {'text': option},
          ];
        }
      }
      throw PayloadException('“${field.title}”的值“$value”不在表格预留的选项中，请重新选择');

    case 'user':
      final tokens = value
          .split(RegExp(r'[,，;；\n]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (tokens.isEmpty) return null;
      // 看起来像 userid 的写成 {"user_id": ...}；中文姓名按企业微信支持的字符串形式写入。
      return tokens.map<dynamic>((token) {
        if (RegExp(r'^[A-Za-z0-9_.@\-]+$').hasMatch(token)) {
          return {'user_id': token};
        }
        return token;
      }).toList();

    case 'text':
    default:
      return value;
  }
}

/// 把界面里可编辑的字符串值，转换为 Webhook 要求的 `values` 对象。
///
/// 无值的字段不会发送；发送的字段使用真实字段 ID。值的格式：
/// - 文本：字符串
/// - 数字：number
/// - 单选：[{"text": "选项"}]
/// - 日期时间：毫秒时间戳字符串（北京时间）
/// - 成员：[{"user_id": "账号"}] 或 ["姓名"]
Map<String, dynamic> buildRecordValues(SheetSchema schema, Map<String, String> values) {
  final record = <String, dynamic>{};
  for (final entry in values.entries) {
    if (entry.value.trim().isEmpty) continue;
    final field = schema.findById(entry.key);
    if (field == null) {
      throw const PayloadException('字段定义已更新，草稿里有已不存在的字段，请重新解析消息');
    }
    final encoded = _encodeValue(field, entry.value);
    if (encoded != null) record[field.id] = encoded;
  }
  if (record.isEmpty) {
    throw const PayloadException('没有可写入的内容：请先解析消息，或至少填写一个字段');
  }
  return record;
}

/// 拼出 Webhook 的完整请求体。
Map<String, dynamic> buildRequestBody(SheetSchema schema, Map<String, String> values) {
  return {
    'add_records': [
      {'values': buildRecordValues(schema, values)},
    ],
  };
}

/// UTF-8 JSON 字节（用于调试或测试）。
List<int> encodeRequestBody(SheetSchema schema, Map<String, String> values) {
  return utf8.encode(jsonEncode(buildRequestBody(schema, values)));
}
