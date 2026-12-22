import 'dart:convert';

/// 北京时间相对 UTC 的固定偏移（中国不实行夏令时）。
const int beijingOffsetMs = 8 * 60 * 60 * 1000;

/// 把绝对时刻转成北京时间的“墙上时间”。
///
/// 返回的 [DateTime] 带 UTC 标记，但年月日时分就是北京当地钟面值，
/// 这样后续日期运算不会受手机所在时区影响。
DateTime beijingWall(DateTime instant) {
  final shifted =
      instant.toUtc().add(const Duration(milliseconds: beijingOffsetMs));
  return DateTime.utc(
    shifted.year,
    shifted.month,
    shifted.day,
    shifted.hour,
    shifted.minute,
    shifted.second,
    shifted.millisecond,
  );
}

/// 北京时间的“墙上时间” → 真实 Unix 毫秒时间戳。
int beijingEpochMs(DateTime wall) =>
    wall.millisecondsSinceEpoch - beijingOffsetMs;

/// 真实 Unix 毫秒时间戳 → 北京时间的“墙上时间”。
DateTime beijingFromMs(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms + beijingOffsetMs, isUtc: true);

String twoDigits(int value) => value.toString().padLeft(2, '0');

String formatDateMs(int ms) {
  final d = beijingFromMs(ms);
  return '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';
}

String formatDateTimeMs(int ms) {
  final d = beijingFromMs(ms);
  return '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)} '
      '${twoDigits(d.hour)}:${twoDigits(d.minute)}';
}

String formatTimeMs(int ms) {
  final d = beijingFromMs(ms);
  return '${twoDigits(d.hour)}:${twoDigits(d.minute)}';
}

/// 去掉字段标题中的空白和括号说明，便于兼容“停机时间\n（min）”这类表头。
String normalizeSheetTitle(String title) {
  var text = title.replaceAll(RegExp(r'[\s\u3000]+'), '');
  text = text.replaceAll(RegExp(r'[（(][^（）()]*[）)]'), '');
  return text;
}

/// 不同智能表格中含义相同、写法不同的字段标题。
const Map<String, List<String>> sheetTitleFallbacks = {
  '长久对策': ['长期措施', '长期对策', '永久对策', '根本对策', '根本措施'],
  '长期措施': ['长久对策', '长期对策', '永久对策', '根本对策', '根本措施'],
  '备品备件更换情况': ['备品备件使用情况', '备件更换情况', '备件使用情况'],
  '故障现象描述': ['故障现象', '故障描述'],
  '故障原因分析': ['故障原因', '原因分析'],
  '设备名称': ['故障设备名称', '故障线体'],
  '维修人员': ['维修人', '处理人'],
  '区域': ['线体'],
};

/// 企业微信智能表格字段定义。
class SheetField {
  final String id;
  final String title;
  final String type;
  final List<String> options;

  const SheetField({
    required this.id,
    required this.title,
    required this.type,
    this.options = const [],
  });

  bool get isDateTime => type == 'date_time';
  bool get isNumber => type == 'number';
  bool get isSingleSelect => type == 'single_select';
  bool get isMultiSelect =>
      type == 'multi_select' || type == 'multiple_select';
  bool get isUser => type == 'user';
  bool get isText =>
      !isDateTime && !isNumber && !isSingleSelect && !isMultiSelect && !isUser;

  /// “日期”字段只写日期（0 点）；其它 date_time 字段按分钟写入。
  bool get isDateOnly =>
      isDateTime && title.contains('日期') && !title.contains('时间');

  String get typeLabel {
    switch (type) {
      case 'date_time':
        return '日期时间';
      case 'number':
        return '数字';
      case 'single_select':
        return '单选';
      case 'multi_select':
      case 'multiple_select':
        return '多选';
      case 'user':
        return '成员';
      case 'text':
      default:
        return '文本';
    }
  }
}

/// 智能表格字段结构。JSON 形如 `{"schema": {"f04Gwj": {"title": "日期", "type": "date_time"}}}`。
class SheetSchema {
  final List<SheetField> fields;

  const SheetSchema(this.fields);

  factory SheetSchema.fromJsonString(String source) {
    dynamic decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('JSON 解析失败：请确认粘贴的是完整的表结构 JSON');
    }
    if (decoded is Map && decoded['schema'] is Map) {
      decoded = decoded['schema'];
    }
    if (decoded is! Map) {
      throw const FormatException('表结构格式不正确：需要 {"schema": {字段ID: {...}}}');
    }

    final fields = <SheetField>[];
    decoded.forEach((key, value) {
      final id = key.toString().trim();
      if (id.isEmpty || value is! Map) return;
      final map = Map<String, dynamic>.from(value);
      final title = (map['title'] ?? map['name'] ?? '').toString().trim();
      if (title.isEmpty) return;
      final type = (map['type'] ?? 'text').toString().trim();
      final rawOptions = map['enum'] ?? map['options'];
      final options = rawOptions is List
          ? rawOptions
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList()
          : <String>[];
      fields
          .add(SheetField(id: id, title: title, type: type, options: options));
    });
    if (fields.isEmpty) {
      throw const FormatException('表结构里没有可用的字段定义');
    }
    return SheetSchema(fields);
  }

  String toJsonString() {
    final map = <String, dynamic>{};
    for (final f in fields) {
      map[f.id] = {
        'title': f.title,
        'type': f.type,
        if (f.type == 'single_select' || f.type == 'multi_select' ||
            f.type == 'multiple_select')
          'enum': f.options,
      };
    }
    return const JsonEncoder.withIndent('  ').convert({'schema': map});
  }

  SheetField? findById(String id) {
    for (final f in fields) {
      if (f.id == id) return f;
    }
    return null;
  }

  SheetField? findByTitle(String title) {
    final target = normalizeSheetTitle(title);
    for (final f in fields) {
      if (normalizeSheetTitle(f.title) == target) return f;
    }
    for (final alternate in sheetTitleFallbacks[target] ?? const <String>[]) {
      final alternateTarget = normalizeSheetTitle(alternate);
      for (final f in fields) {
        if (normalizeSheetTitle(f.title) == alternateTarget) return f;
      }
    }
    return null;
  }
}

/// 一次写入尝试的记录（成功或失败都会记录，保存在手机本地）。
class HistoryEntry {
  final String id;
  final int timestampMs;
  final bool success;
  final int? errcode;
  final String? error;
  final Map<String, String> values;

  const HistoryEntry({
    required this.id,
    required this.timestampMs,
    required this.success,
    this.errcode,
    this.error,
    required this.values,
  });

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    final rawValues = json['values'];
    final values = <String, String>{};
    if (rawValues is Map) {
      rawValues.forEach((key, value) {
        if (value != null) values[key.toString()] = value.toString();
      });
    }
    return HistoryEntry(
      id: (json['id'] ?? '').toString(),
      timestampMs: (json['timestamp_ms'] as num?)?.toInt() ?? 0,
      success: json['success'] == true,
      errcode: (json['errcode'] as num?)?.toInt(),
      error: json['error']?.toString(),
      values: values,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp_ms': timestampMs,
        'success': success,
        if (errcode != null) 'errcode': errcode,
        if (error != null) 'error': error,
        'values': values,
      };
}
