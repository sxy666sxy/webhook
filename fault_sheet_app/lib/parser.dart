import 'choices.dart';
import 'models.dart';
import 'shift.dart';

/// 解析结果：可直接写入的字段值 + 给用户看的提醒。
class ParseOutcome {
  final Map<String, String> values;
  final List<String> notes;

  const ParseOutcome(this.values, this.notes);
}

/// 消息里可能出现的字段别名。key 是应用内部统一使用的字段名（与默认表结构列名一致）。
const Map<String, List<String>> _aliases = {
  '日期': ['故障日期', '发生日期', '日期'],
  '故障时间': ['故障发生时间', '故障时间段', '故障时段', '发生时间', '故障时间'],
  '开始时间': ['故障开始时间', '开始时间', '起始时间'],
  '结束时间': ['故障结束时间', '结束时间', '截止时间'],
  '修复时间': ['修复时长', '修复分钟', '修复时间'],
  '停机时间': ['停机时长', '停机分钟', '停机时间'],
  '停线时间': ['停线时长', '停线分钟', '停线时间'],
  '区域': ['故障区域', '所在区域', '生产线', '线体', '产线', '区域'],
  '设备类型': ['故障设备类型', '设备类别', '设备类型'],
  '设备名称': ['故障线体', '设备名称', '故障设备名称', '故障设备', '设备名', '设备'],
  '设备编号': ['设备编码', '设备编号'],
  '故障现象描述': [
    '故障现象描述',
    '异常现象描述',
    '故障情况描述',
    '故障描述',
    '故障现象',
    '异常现象',
    '异常描述',
    '问题描述',
    '故障情况',
    '故障内容',
  ],
  '故障原因分析': [
    '故障原因分析',
    '原因分析',
    '可能原因',
    '故障原因',
    '异常原因',
    '原因',
  ],
  '临时措施': [
    '临时处置措施',
    '临时处理措施',
    '临时应急处置',
    '临时对策',
    '临时措施',
    '临时处置',
    '临时处理',
    '应急处置',
    '临时方案',
  ],
  '长久对策': ['长期对策', '根本对策', '永久对策', '根本措施', '长期措施', '长久对策', '长久措施', '对策'],
  '备品备件更换情况': [
    '备品备件更换情况',
    '备件更换情况',
    '备品备件更换',
    '备品备件',
    '备件情况',
    '备件更换',
    '备品备件使用情况',
    '备件使用情况',
    '备品备件使用',
    '备件使用',
  ],
  '维修人员': ['维修负责人', '维修人员', '维修人', '维修工', '处理人', '维修员'],
  '状态': ['故障状态', '处理状态', '状态'],
  '计划完成日期': ['计划完成时间', '计划完成日期'],
  '实际完成日期': ['实际完成时间', '实际完成日期', '完成日期'],
  '延期原因': ['延期原因'],
  '责任人': ['责任人', '负责人'],
  '对策确认日期': ['对策确认日期', '确认日期'],
  '确认人': ['确认人'],
};

final Map<String, String> _aliasToCanonical = () {
  final map = <String, String>{};
  _aliases.forEach((canonical, list) {
    for (final alias in list) {
      map[alias] = canonical;
    }
  });
  return map;
}();

final List<String> _sortedAliases = _aliasToCanonical.keys.toList()
  ..sort((a, b) => b.length.compareTo(a.length));

final RegExp _labelPattern = RegExp(
  '(${_sortedAliases.map(RegExp.escape).join('|')})\\s*[:：]\\s*',
);

const Map<String, List<String>> _schemaTitleFallbacks = {
  '日期': ['故障日期', '发生日期'],
  '区域': ['线体'],
  '设备名称': ['故障设备名称', '故障线体'],
  '备品备件更换情况': ['备品备件使用情况', '备件更换情况'],
  '故障现象描述': ['故障现象', '故障描述'],
  '故障原因分析': ['故障原因', '原因分析'],
  '维修人员': ['维修人', '处理人'],
};

String _normalize(String input) {
  var text = input
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\u3000', ' ')
      .replaceAll('：', ':');
  const fullWidthDigits = '０１２３４５６７８９';
  for (var i = 0; i < fullWidthDigits.length; i++) {
    text = text.replaceAll(fullWidthDigits[i], '$i');
  }
  return text;
}

String _cleanValue(String raw) {
  return raw
      .replaceAll(RegExp(r'^[\s\-–—•·*]+'), '')
      .replaceAll(RegExp(r'[\s;；。]+$'), '')
      .trim();
}

bool _isBoundaryBefore(String text, int index) {
  if (index <= 0) return true;
  final previous = text.substring(index - 1, index);
  return !RegExp(r'[A-Za-z0-9\u4e00-\u9fff]').hasMatch(previous);
}

SheetField? _fieldFor(SheetSchema schema, String canonicalTitle) {
  final direct = schema.findByTitle(canonicalTitle);
  if (direct != null) return direct;
  for (final alternate
      in _schemaTitleFallbacks[canonicalTitle] ?? const <String>[]) {
    final field = schema.findByTitle(alternate);
    if (field != null) return field;
  }
  return null;
}

String? _fieldIdFor(SheetSchema schema, String canonicalTitle) =>
    _fieldFor(schema, canonicalTitle)?.id;

class _DateHit {
  final DateTime date;
  final int start;
  final int end;

  const _DateHit(this.date, this.start, this.end);
}

class _TimeHit {
  final int hour;
  final int minute;
  final int start;
  final int end;

  const _TimeHit(this.hour, this.minute, this.start, this.end);
}

class _ParsedRange {
  final DateTime? date;
  final _TimeHit? start;
  final _TimeHit? end;

  const _ParsedRange({this.date, this.start, this.end});
}

DateTime? _validDate(int year, int month, int day) {
  if (year < 2000 ||
      year > 2100 ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31) {
    return null;
  }
  final date = DateTime.utc(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

DateTime? _yearlessDate(int month, int day, DateTime nowB) {
  var date = _validDate(nowB.year, month, day);
  if (date == null) {
    // 可能只有闰年的 2 月 29 日有效。
    for (var back = 1; back <= 4; back++) {
      date = _validDate(nowB.year - back, month, day);
      if (date != null) break;
    }
    if (date == null) return null;
  }
  final today = DateTime.utc(nowB.year, nowB.month, nowB.day);
  if (date.isAfter(today)) {
    final previous = _validDate(date.year - 1, month, day);
    if (previous != null) date = previous;
  }
  return date;
}

_DateHit? _findDate(String text, DateTime nowB) {
  // 1) 2026-12-20 / 2026年12月20日 / 2026.12.20 / 2026/12/20
  final fullPattern =
      RegExp(r'(\d{4})\s*[年\-/.]\s*(\d{1,2})\s*[月\-/.]\s*(\d{1,2})\s*[日号]?');
  for (final m in fullPattern.allMatches(text)) {
    final date = _validDate(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
    if (date != null) return _DateHit(date, m.start, m.end);
  }

  // 2) 12月20日 / 12月20号
  final monthDayPattern = RegExp(r'(?<!\d)(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]?');
  for (final m in monthDayPattern.allMatches(text)) {
    final date =
        _yearlessDate(int.parse(m.group(1)!), int.parse(m.group(2)!), nowB);
    if (date != null) return _DateHit(date, m.start, m.end);
  }

  // 3) 今天 / 昨天 / 前天
  var relativeDays = -1;
  if (text.contains('前天')) {
    relativeDays = 2;
  } else if (text.contains('昨天') ||
      text.contains('昨日') ||
      text.contains('昨晚')) {
    relativeDays = 1;
  } else if (text.contains('今天') ||
      text.contains('今日') ||
      text.contains('今晚')) {
    relativeDays = 0;
  }
  if (relativeDays >= 0) {
    final today = DateTime.utc(nowB.year, nowB.month, nowB.day);
    return _DateHit(today.subtract(Duration(days: relativeDays)), 0, 0);
  }

  // 4) 12-20 / 12/20（排除 19:11-19:14 这类时间范围）
  final shortPattern = RegExp(r'(^|[^\d:])(\d{1,2})[/-](\d{1,2})(?=$|[^\d:])');
  for (final m in shortPattern.allMatches(text)) {
    final date =
        _yearlessDate(int.parse(m.group(2)!), int.parse(m.group(3)!), nowB);
    if (date != null) {
      final start = m.start + m.group(1)!.length;
      return _DateHit(date, start, m.end);
    }
  }
  return null;
}

List<_TimeHit> _findTimes(String text) {
  final hits = <_TimeHit>[];
  final usedRanges = <List<int>>[];

  // 19:11 / 19：11 / 19:11:30（秒忽略）
  final colonPattern =
      RegExp(r'(?<!\d)(\d{1,2})\s*[:：]\s*(\d{1,2})(?:\s*[:：]\s*\d{1,2})?');
  for (final m in colonPattern.allMatches(text)) {
    final hour = int.parse(m.group(1)!);
    final minute = int.parse(m.group(2)!);
    if (hour <= 23 && minute <= 59) {
      hits.add(_TimeHit(hour, minute, m.start, m.end));
      usedRanges.add([m.start, m.end]);
    }
  }

  // 19点11分 / 19时11分 / 19点
  final cjkPattern = RegExp(r'(?<!\d)(\d{1,2})\s*[点时時]\s*(?:(\d{1,2})\s*分?)?');
  for (final m in cjkPattern.allMatches(text)) {
    final overlaps = usedRanges.any((r) => m.start < r[1] && m.end > r[0]);
    if (overlaps) continue;
    final hour = int.parse(m.group(1)!);
    final minute = m.group(2) == null ? 0 : int.parse(m.group(2)!);
    if (hour <= 23 && minute <= 59) {
      hits.add(_TimeHit(hour, minute, m.start, m.end));
      usedRanges.add([m.start, m.end]);
    }
  }

  hits.sort((a, b) => a.start.compareTo(b.start));
  return hits;
}

_ParsedRange _parseRangeValue(String raw, DateTime nowB) {
  final date = _findDate(raw, nowB);
  final times = _findTimes(raw);
  return _ParsedRange(
    date: date?.date,
    start: times.isNotEmpty ? times.first : null,
    end: times.length > 1 ? times[1] : null,
  );
}

String _formatNumber(num value) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

/// 把“3 / 3分钟 / 1小时30分钟 / 半小时”转成分钟数；无法识别返回 null。
num? _parseMinutes(String raw) {
  var text = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
  if (text.isEmpty) return null;
  text = text
      .replaceAll('大约', '')
      .replaceAll('大概', '')
      .replaceAll('约', '')
      .replaceAll('半小时', '30分钟');
  final direct = num.tryParse(text);
  if (direct != null) return direct < 0 ? null : direct;

  final unitPattern = RegExp(
    r'(\d+(?:\.\d+)?)(个小时|小时|hrs|hr|h|分钟|mins|min|分|秒钟|秒|s|时)',
  );
  var total = 0.0;
  var found = false;
  for (final m in unitPattern.allMatches(text)) {
    final value = double.parse(m.group(1)!);
    final unit = m.group(2)!;
    found = true;
    if (unit == '个小时' ||
        unit == '小时' ||
        unit == 'hrs' ||
        unit == 'hr' ||
        unit == 'h' ||
        unit == '时') {
      total += value * 60;
    } else if (unit == '秒钟' || unit == '秒' || unit == 's') {
      total += value / 60;
    } else {
      total += value;
    }
  }
  if (!found || total < 0) return null;
  final rounded = (total * 100).round() / 100;
  return rounded == rounded.roundToDouble() ? rounded.round() : rounded;
}

/// 解析一条故障消息。所有日期时间按北京时间处理；[now] 是绝对时刻，默认当前时间。
///
/// [choices] 是用户在 App 内配置的自定义选项（字段标题 → 配置）。未配置的字段
/// 继续使用表结构里的 `enum`；配置了自定义选项的字段优先使用本地选项。
ParseOutcome parseFaultMessage(
  String input,
  SheetSchema schema, {
  DateTime? now,
  Map<String, FieldChoiceConfig> choices = const {},
  ShiftChainConfig? shiftConfig,
  DeviceNameLibrary? deviceLibrary,
}) {
  final text = _normalize(input);
  final nowB = beijingWall(now ?? DateTime.now());
  final raw = <String, String>{};
  final notes = <String>[];

  if (text.trim().isEmpty) {
    return const ParseOutcome({}, []);
  }

  final matches = <RegExpMatch>[];
  for (final m in _labelPattern.allMatches(text)) {
    if (_isBoundaryBefore(text, m.start)) matches.add(m);
  }
  for (var i = 0; i < matches.length; i++) {
    final m = matches[i];
    final canonical = _aliasToCanonical[m.group(1)!];
    if (canonical == null) continue;
    final end = i + 1 < matches.length ? matches[i + 1].start : text.length;
    final value = _cleanValue(text.substring(m.end, end));
    if (value.isEmpty) {
      raw.remove(canonical);
    } else {
      raw[canonical] = value;
    }
  }

  if (raw.isEmpty) {
    return const ParseOutcome({}, [
      '没有识别到故障字段。请使用“故障时间：19:11-19:14”这样的“字段：内容”格式。',
    ]);
  }

  final values = <String, String>{};
  final dateFieldId = _fieldIdFor(schema, '日期');
  final startFieldId = _fieldIdFor(schema, '开始时间');
  final endFieldId = _fieldIdFor(schema, '结束时间');

  final range =
      raw['故障时间'] != null ? _parseRangeValue(raw['故障时间']!, nowB) : null;
  final startParsed =
      raw['开始时间'] != null ? _parseRangeValue(raw['开始时间']!, nowB) : null;
  final endParsed =
      raw['结束时间'] != null ? _parseRangeValue(raw['结束时间']!, nowB) : null;
  final explicitDate =
      raw['日期'] != null ? _findDate(raw['日期']!, nowB)?.date : null;

  final startTime = startParsed?.start ?? range?.start;
  final endTime = endParsed?.start ?? range?.end;
  DateTime? baseDate =
      explicitDate ?? range?.date ?? startParsed?.date ?? endParsed?.date;
  var inferredDate = false;

  if (baseDate == null) {
    baseDate = DateTime.utc(nowB.year, nowB.month, nowB.day);
    inferredDate = true;
  }

  DateTime? startWall;
  if (startTime != null) {
    final startDate = explicitDate ?? startParsed?.date ?? baseDate;
    startWall = DateTime.utc(
      startDate.year,
      startDate.month,
      startDate.day,
      startTime.hour,
      startTime.minute,
    );
  }
  DateTime? endWall;
  if (endTime != null) {
    final endDate = explicitDate ?? endParsed?.date ?? baseDate;
    endWall = DateTime.utc(
      endDate.year,
      endDate.month,
      endDate.day,
      endTime.hour,
      endTime.minute,
    );
  }

  var rolledBack = false;
  if (inferredDate) {
    final candidate = startWall ?? endWall;
    if (candidate != null && candidate.isAfter(nowB)) {
      baseDate = baseDate.subtract(const Duration(days: 1));
      rolledBack = true;
      if (startTime != null) {
        startWall = DateTime.utc(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          startTime.hour,
          startTime.minute,
        );
      }
      if (endTime != null) {
        endWall = DateTime.utc(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          endTime.hour,
          endTime.minute,
        );
      }
    }
  }

  if (startWall != null && endWall != null && endWall.isBefore(startWall)) {
    endWall = endWall.add(const Duration(days: 1));
    notes.add('结束时间早于开始时间，已按跨天处理，请核对');
  }

  final dateWall = startWall ?? endWall ?? baseDate;
  if (dateFieldId != null) {
    values[dateFieldId] = beijingEpochMs(
      DateTime.utc(dateWall.year, dateWall.month, dateWall.day),
    ).toString();
  }
  if (startWall != null && startFieldId != null) {
    values[startFieldId] = beijingEpochMs(startWall).toString();
  }
  if (endWall != null && endFieldId != null) {
    values[endFieldId] = beijingEpochMs(endWall).toString();
  }

  if (startTime != null &&
      endTime != null &&
      startWall != null &&
      endWall != null) {
    for (final title in const ['修复时间', '停机时间', '停线时间']) {
      if (raw.containsKey(title)) continue;
      final fieldId = _fieldIdFor(schema, title);
      if (fieldId == null) continue;
      final auto = endWall.difference(startWall).inMinutes;
      values[fieldId] = auto.toString();
      notes.add('$title未填写，已按起止时间自动计算为 $auto 分钟（可修改）');
    }
  }

  for (final title in const ['修复时间', '停机时间', '停线时间']) {
    final rawValue = raw[title];
    if (rawValue == null) continue;
    final fieldId = _fieldIdFor(schema, title);
    if (fieldId == null) continue;
    final minutes = _parseMinutes(rawValue);
    if (minutes != null) {
      values[fieldId] = _formatNumber(minutes);
    } else {
      notes.add('“$title”的值“$rawValue”无法识别为分钟数，请手动填写');
    }
  }

  for (final title in const [
    '设备名称',
    '故障现象描述',
    '故障原因分析',
    '临时措施',
    '长久对策',
    '计划完成日期',
    '实际完成日期',
    '延期原因',
    '对策确认日期',
  ]) {
    final rawValue = raw[title];
    if (rawValue == null) continue;
    final fieldId = _fieldIdFor(schema, title);
    if (fieldId != null) values[fieldId] = rawValue;
  }

  // 设备名称：统一把半角/全角短横线改成下划线，再应用储存库和替换规则。
  final deviceNameField = _fieldFor(schema, '设备名称');
  if (deviceNameField != null && raw['设备名称'] != null) {
    var deviceName = raw['设备名称']!
        .trim()
        .replaceAll('-', '_')
        .replaceAll('－', '_');
    if (deviceLibrary != null) {
      deviceName = deviceLibrary.optimize(deviceName);
    }
    values[deviceNameField.id] = deviceName;
  }

  for (final title in const [
    '区域',
    '设备类型',
    '备品备件更换情况',
    '状态',
    '设备编号',
    '责任人',
    '确认人',
  ]) {
    final rawValue = raw[title];
    if (rawValue == null) continue;
    final field = _fieldFor(schema, title);
    if (field == null) continue;
    final custom = choices[field.title]?.normalizedForType(field.type);
    final availableOptions = custom?.options ?? field.options;
    final multiple = custom?.isMultiple ?? field.isMultiSelect;
    if (availableOptions.isEmpty) {
      notes.add('“${field.title}”还没有可选项，已跳过“$rawValue”，请手动选择或留空');
      continue;
    }
    final matched =
        matchChoiceValues(availableOptions, rawValue, multiple: multiple);
    if (matched == null) {
      notes.add('“$rawValue”不在“${field.title}”的可选项中，已忽略，请手动选择');
    } else {
      values[field.id] = multiple ? encodeChoiceList(matched) : matched.first;
    }
  }

  if (raw['维修人员'] != null) {
    final field = _fieldFor(schema, '维修人员');
    if (field != null) {
      final rawValue = raw['维修人员']!;
      final custom = choices[field.title]?.normalizedForType(field.type);
      if (!field.isUser) {
        // 表格已把“维修人员”改成多选/单选列时，按列选项校验并编码。
        final availableOptions = custom?.options ?? field.options;
        final multiple = custom?.isMultiple ?? field.isMultiSelect;
        if (availableOptions.isEmpty) {
          notes.add('“${field.title}”还没有可选项，已跳过“$rawValue”，请手动选择或留空');
        } else {
          final matched = matchChoiceValues(
            availableOptions,
            rawValue,
            multiple: multiple,
          );
          if (matched == null) {
            notes.add('“$rawValue”不在“${field.title}”的可选项中，已忽略，请手动选择');
          } else {
            values[field.id] =
                multiple ? encodeChoiceList(matched) : matched.first;
          }
        }
      } else if (custom == null) {
        // 未配置自定义选项时保持原有行为：接受 userid 或姓名原文，由企业微信校验。
        values[field.id] = rawValue;
      } else if (custom.options.isEmpty) {
        notes.add('“${field.title}”还没有自定义选项，已保留原文，请手动选择');
        values[field.id] = rawValue;
      } else {
        final matched = matchChoiceValues(
          custom.options,
          rawValue,
          multiple: custom.isMultiple,
        );
        if (matched == null) {
          notes.add('“$rawValue”不在“${field.title}”的可选项中，已忽略，请手动选择');
        } else {
          values[field.id] =
              custom.isMultiple ? encodeChoiceList(matched) : matched.first;
        }
      }
    }
  }

  // 默认选中“备品备件更换情况=无”和“状态=进行中”。
  for (final entry in const {
    '备品备件更换情况': '无',
    '状态': '进行中',
  }.entries) {
    if (raw.containsKey(entry.key)) continue;
    final field = _fieldFor(schema, entry.key);
    if (field == null) continue;
    final custom = choices[field.title]?.normalizedForType(field.type);
    final availableOptions = custom?.options ?? field.options;
    if (availableOptions.isEmpty) continue;
    final matched = matchChoiceOption(availableOptions, entry.value);
    if (matched != null) values[field.id] = matched;
  }

  // 信息连锁：根据设备名称/区域和当前班次自动填充区域与维修人员。
  if (shiftConfig != null && shiftConfig.hasData) {
    final regionField = _fieldFor(schema, '区域');
    final customRegion =
        regionField == null ? null : choices[regionField.title]?.normalizedForType(regionField.type);
    final regionOptions =
        customRegion?.options ?? regionField?.options ?? const <String>[];
    final deviceName =
        deviceNameField == null ? '' : (values[deviceNameField.id] ?? '');
    String? region = regionField == null ? null : values[regionField.id];

    if ((region == null || region.trim().isEmpty) && deviceName.isNotEmpty) {
      final candidates = <String>{
        ...shiftConfig.assignments.keys,
        ...regionOptions,
      }.toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      final normalizedDevice = normalizeSheetTitle(deviceName);
      for (final candidate in candidates) {
        if (candidate.isEmpty) continue;
        if (deviceName.contains(candidate) ||
            normalizedDevice.contains(normalizeSheetTitle(candidate))) {
          region = candidate;
          break;
        }
      }
      if (region != null && regionField != null) {
        final matched = matchChoiceOption(regionOptions, region);
        if (matched != null) {
          values[regionField.id] = matched;
          region = matched;
          notes.add('已按设备名称自动填充区域：$matched');
        }
      }
    }

    final shift = shiftConfig.effectiveShift(nowB);
    if (region != null && region.trim().isNotEmpty) {
      final people = shiftConfig.personnelForRegion(region, shift);
      final maintenanceField = _fieldFor(schema, '维修人员');
      if (people.isNotEmpty &&
          maintenanceField != null &&
          (values[maintenanceField.id] ?? '').trim().isEmpty) {
        values[maintenanceField.id] = encodeChoiceList(people);
        notes.add(
          '已按${shiftLabel(shift)}和区域“$region”自动填充维修人员：${people.join('、')}',
        );
      }
    }
  }

  if (inferredDate) {
    final label = formatDateMs(beijingEpochMs(
        DateTime.utc(dateWall.year, dateWall.month, dateWall.day)));
    notes.add(
      '未识别到故障日期，已默认 $label（按最近已发生的${rolledBack ? '昨天' : '今天'}），请核对',
    );
  }
  if (startTime == null) notes.add('未识别到开始时间，可手动选择');
  if (endTime == null) notes.add('未识别到结束时间，可手动选择');

  return ParseOutcome(values, notes);
}
