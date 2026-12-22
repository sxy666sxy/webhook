import 'choices.dart';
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
  if (field.isNumber && normalizeSheetTitle(field.title).contains('时间')) {
    return '$value 分钟';
  }
  if (field.isMultiSelect || isCustomChoiceTitle(field.title)) {
    final decoded = decodeChoiceList(value);
    if (decoded != null) return decoded.join('、');
  }
  return value;
}

String _valueByTitle(
    SheetSchema schema, Map<String, String> values, String title) {
  final field = schema.findByTitle(title);
  if (field == null) return '';
  return values[field.id] ?? '';
}

String _displayByTitle(
  SheetSchema schema,
  Map<String, String> values,
  String title,
) {
  final field = schema.findByTitle(title);
  if (field == null) return '';
  final raw = values[field.id] ?? '';
  if (raw.trim().isEmpty) return '';
  return displayFieldValue(field, raw);
}

/// 写入记录卡片的主标题，优先使用设备名称，旧数据没有设备名称时回退到区域。
String historyTitle(SheetSchema schema, Map<String, String> values) {
  final equipment = _displayByTitle(schema, values, '设备名称').trim();
  final legacyArea = _displayByTitle(schema, values, '区域').trim();
  final scene = equipment.isNotEmpty ? equipment : legacyArea;
  final phenomenon = _valueByTitle(schema, values, '故障现象描述').trim();
  final parts = [scene, phenomenon].where((e) => e.isNotEmpty).toList();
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
    '设备名称',
    '设备编号',
    '区域',
    '故障现象描述',
    '日期',
    '开始时间',
    '结束时间',
    '修复时间',
    '停机时间',
    '停线时间',
    '故障原因分析',
    '临时措施',
    '长期措施',
    '维修人员',
    '状态',
    '责任人',
    '计划完成日期',
    '实际完成日期',
    '延期原因',
    '对策确认日期',
    '确认人',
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
