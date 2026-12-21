import 'models.dart';

/// 把内部存储值显示成人类可读的文本。
String displayFieldValue(SheetField field, String raw) {
  final value = raw.trim();
  if (field.isDateTime) {
    final ms = int.tryParse(value);
    if (ms != null) {
      return field.isDateOnly ? formatDateMs(ms) : formatDateTimeMs(ms);
    }
  }
  if (field.isNumber && (field.title == '停机时间' || field.title == '停线时间')) {
    return '$value 分钟';
  }
  return value;
}

String _valueByTitle(SheetSchema schema, Map<String, String> values, String title) {
  final field = schema.findByTitle(title);
  if (field == null) return '';
  return values[field.id] ?? '';
}

/// 写入记录卡片的主标题，如“清漆外喷站 · 188号撬在入口滑移154mm”。
String historyTitle(SheetSchema schema, Map<String, String> values) {
  final area = _valueByTitle(schema, values, '区域').trim();
  final phenomenon = _valueByTitle(schema, values, '故障现象描述').trim();
  final parts = [area, phenomenon].where((e) => e.isNotEmpty).toList();
  if (parts.isNotEmpty) return parts.join(' · ');
  for (final field in schema.fields) {
    final value = (values[field.id] ?? '').trim();
    if (value.isNotEmpty && field.type == 'text') {
      return value.length > 36 ? '${value.substring(0, 36)}…' : value;
    }
  }
  return '故障记录';
}

/// 写入记录卡片的副标题：日期、起止时间、停机分钟。
String historySubtitle(SheetSchema schema, Map<String, String> values) {
  final parts = <String>[];
  final dateRaw = _valueByTitle(schema, values, '日期');
  final dateMs = int.tryParse(dateRaw);
  if (dateMs != null) parts.add(formatDateMs(dateMs));
  final startMs = int.tryParse(_valueByTitle(schema, values, '开始时间'));
  final endMs = int.tryParse(_valueByTitle(schema, values, '结束时间'));
  if (startMs != null && endMs != null) {
    parts.add('${formatTimeMs(startMs)}–${formatTimeMs(endMs)}');
  } else if (startMs != null) {
    parts.add('开始 ${formatTimeMs(startMs)}');
  } else if (endMs != null) {
    parts.add('结束 ${formatTimeMs(endMs)}');
  }
  final downtime = _valueByTitle(schema, values, '停机时间').trim();
  if (downtime.isNotEmpty) parts.add('停机 $downtime 分钟');
  return parts.join(' · ');
}

/// 写入成功弹窗里展示的关键字段摘要。
List<MapEntry<String, String>> summaryEntries(
  SheetSchema schema,
  Map<String, String> values,
) {
  const order = [
    '区域',
    '故障现象描述',
    '日期',
    '开始时间',
    '结束时间',
    '停机时间',
    '停线时间',
    '故障原因分析',
    '临时措施',
    '长久对策',
    '维修人员',
    '状态',
  ];
  final entries = <MapEntry<String, String>>[];
  for (final title in order) {
    final field = schema.findByTitle(title);
    if (field == null) continue;
    final raw = values[field.id] ?? '';
    if (raw.trim().isEmpty) continue;
    entries.add(MapEntry(title, displayFieldValue(field, raw)));
    if (entries.length >= 7) break;
  }
  if (entries.isEmpty) {
    for (final field in schema.fields) {
      final raw = values[field.id] ?? '';
      if (raw.trim().isEmpty) continue;
      entries.add(MapEntry(field.title, displayFieldValue(field, raw)));
      if (entries.length >= 7) break;
    }
  }
  return entries;
}
