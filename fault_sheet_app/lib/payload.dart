import 'dart:convert';

import 'choices.dart';
import 'models.dart';

/// 写入前校验不通过时抛出，message 会直接展示给用户。
class PayloadException implements Exception {
  final String message;

  const PayloadException(this.message);

  @override
  String toString() => message;
}

dynamic _encodeValue(
  SheetField field,
  String raw, {
  FieldChoiceConfig? custom,
}) {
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
    case 'multi_select':
    case 'multiple_select':
      final availableOptions = custom?.options ?? field.options;
      if (availableOptions.isEmpty) {
        throw PayloadException(
          custom != null
              ? '“${field.title}”还没有自定义选项，请先在字段旁编辑选项并添加至少一个选项'
              : '“${field.title}”在表格中还没有可选项，不能写入',
        );
      }
      final decoded = decodeChoiceList(value);
      final candidates = decoded ?? [value];
      if (candidates.isEmpty) return null;
      if (field.isSingleSelect && candidates.length > 1) {
        throw PayloadException(
            '“${field.title}”在智能表格中是单选列，只能选择一个选项；如需多选，请先把表格中的该列改为多选并重新导入表结构');
      }
      final matched = <String>[];
      for (final candidate in candidates) {
        final option = matchChoiceOption(availableOptions, candidate);
        if (option == null) {
          throw PayloadException(
            custom != null
                ? '“${field.title}”的值“$candidate”不在自定义选项中，请重新选择'
                : '“${field.title}”的值“$candidate”不在表格预留的选项中，请重新选择',
          );
        }
        if (!matched.contains(option)) matched.add(option);
      }
      return matched.map((option) => {'text': option}).toList();

    case 'user':
      var tokens = decodeChoiceList(value) ?? parseChoiceTokens(value);
      if (tokens.isEmpty) return null;
      if (custom != null) {
        if (!custom.isMultiple && tokens.length > 1) {
          throw PayloadException('“${field.title}”当前设置为单选，只能选择一位，请重新选择');
        }
        if (custom.options.isNotEmpty) {
          final matched = <String>[];
          for (final token in tokens) {
            final option = matchChoiceOption(custom.options, token);
            if (option == null) {
              throw PayloadException(
                  '“${field.title}”的值“$token”不在自定义选项中，请重新选择');
            }
            if (!matched.contains(option)) matched.add(option);
          }
          tokens = matched;
        }
      }
      // 看起来像 userid 的写成 {"user_id": ...}；中文姓名按企业微信支持的字符串形式写入。
      return tokens.map<dynamic>((token) {
        if (RegExp(r'^[A-Za-z0-9_.@\-]+$').hasMatch(token)) {
          return {'user_id': token};
        }
        return token;
      }).toList();

    case 'text':
    default:
      final decoded = decodeChoiceList(value);
      if (decoded != null) {
        if (custom != null && !custom.isMultiple) {
          if (decoded.length > 1) {
            throw PayloadException('“${field.title}”当前设置为单选，只能选择一项，请重新选择');
          }
        }
        if (custom != null && custom.options.isNotEmpty) {
          final matched = <String>[];
          for (final token in decoded) {
            final option = matchChoiceOption(custom.options, token);
            if (option == null) {
              throw PayloadException(
                  '“${field.title}”的值“$token”不在自定义选项中，请重新选择');
            }
            if (!matched.contains(option)) matched.add(option);
          }
          return matched.join('、');
        }
        return decoded.join('、');
      }
      return value;
  }
}

/// 把界面里可编辑的字符串值，转换为 Webhook 要求的 `values` 对象。
///
/// 无值的字段不会发送；发送的字段使用真实字段 ID。值的格式：
/// - 文本：字符串
/// - 数字：number
/// - 单选/多选：[{"text": "选项"}, ...]
/// - 日期时间：毫秒时间戳字符串（北京时间）
/// - 成员：[{"user_id": "账号"}] 或 ["姓名"]
///
/// [choices] 是 App 内的自定义选项配置（按字段标题索引）。配置后优先使用本地
/// 选项校验；多选值在草稿里保存为 JSON 数组字符串，这里转换成企业微信要求的
/// `[{"text": ...}]` 格式。单选列仍只允许一个值。
Map<String, dynamic> buildRecordValues(
  SheetSchema schema,
  Map<String, String> values, {
  Map<String, FieldChoiceConfig> choices = const {},
}) {
  final record = <String, dynamic>{};
  for (final entry in values.entries) {
    if (entry.value.trim().isEmpty) continue;
    final field = schema.findById(entry.key);
    if (field == null) {
      throw const PayloadException('字段定义已更新，草稿里有已不存在的字段，请重新解析消息');
    }
    final custom = choices[field.title]?.normalizedForType(field.type);
    final encoded = _encodeValue(field, entry.value, custom: custom);
    if (encoded != null) record[field.id] = encoded;
  }
  if (record.isEmpty) {
    throw const PayloadException('没有可写入的内容：请先解析消息，或至少填写一个字段');
  }
  return record;
}

/// 拼出 Webhook 的完整请求体。
Map<String, dynamic> buildRequestBody(
  SheetSchema schema,
  Map<String, String> values, {
  Map<String, FieldChoiceConfig> choices = const {},
}) {
  return {
    'add_records': [
      {'values': buildRecordValues(schema, values, choices: choices)},
    ],
  };
}

/// UTF-8 JSON 字节（用于调试或测试）。
List<int> encodeRequestBody(
  SheetSchema schema,
  Map<String, String> values, {
  Map<String, FieldChoiceConfig> choices = const {},
}) {
  return utf8
      .encode(jsonEncode(buildRequestBody(schema, values, choices: choices)));
}
