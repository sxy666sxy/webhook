import 'dart:convert';

import 'models.dart';

enum ShiftKind { day, night }

String shiftLabel(ShiftKind kind) => kind == ShiftKind.day ? '白班' : '晚班';

/// 某个区域在白班/晚班对应的维修人员。
class RegionShiftAssignment {
  List<String> day;
  List<String> night;
  List<String> mechanicalAreas;

  RegionShiftAssignment({
    List<String>? day,
    List<String>? night,
    List<String>? mechanicalAreas,
  })  : day = [...?day],
        night = [...?night],
        mechanicalAreas = [...?mechanicalAreas];

  RegionShiftAssignment copy() => RegionShiftAssignment(
        day: day,
        night: night,
        mechanicalAreas: mechanicalAreas,
      );

  Map<String, dynamic> toJson() => {
        'day': day,
        'night': night,
        'mechanical_areas': mechanicalAreas,
      };

  factory RegionShiftAssignment.fromJson(Map<String, dynamic> json) {
    List<String> read(dynamic raw) => raw is List
        ? raw
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];
    return RegionShiftAssignment(
      day: read(json['day']),
      night: read(json['night']),
      mechanicalAreas: read(json['mechanical_areas']),
    );
  }
}

/// 信息连锁配置：班次时间、维修人员名单、各区域白晚班人员。
class ShiftChainConfig {
  int dayStartMinutes;
  int nightStartMinutes;
  List<String> personnel;
  Map<String, RegionShiftAssignment> assignments;

  /// null 表示按时间自动判断；'day' / 'night' 表示手动指定当前班次。
  String? manualShift;

  ShiftChainConfig({
    this.dayStartMinutes = 8 * 60,
    this.nightStartMinutes = 20 * 60,
    List<String>? personnel,
    Map<String, RegionShiftAssignment>? assignments,
    this.manualShift,
  })  : personnel = [...?personnel],
        assignments = {
          for (final entry in (assignments ?? const {}).entries)
            entry.key: entry.value.copy(),
        };

  factory ShiftChainConfig.empty() => ShiftChainConfig();

  bool get hasData =>
      personnel.isNotEmpty ||
      assignments.isNotEmpty ||
      manualShift != null ||
      dayStartMinutes != 8 * 60 ||
      nightStartMinutes != 20 * 60;

  ShiftChainConfig copy() => ShiftChainConfig(
        dayStartMinutes: dayStartMinutes,
        nightStartMinutes: nightStartMinutes,
        personnel: personnel,
        assignments: assignments,
        manualShift: manualShift,
      );

  static String _timeText(int minutes) {
    final value = ((minutes % 1440) + 1440) % 1440;
    return '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';
  }

  String get dayStartLabel => _timeText(dayStartMinutes);
  String get nightStartLabel => _timeText(nightStartMinutes);

  String _scheduledShiftKey(DateTime nowBeijing) {
    final minute = nowBeijing.hour * 60 + nowBeijing.minute;
    final dayStart = ((dayStartMinutes % 1440) + 1440) % 1440;
    final nightStart = ((nightStartMinutes % 1440) + 1440) % 1440;
    if (dayStart <= nightStart) {
      return minute >= dayStart && minute < nightStart ? 'day' : 'night';
    }
    return minute >= dayStart || minute < nightStart ? 'day' : 'night';
  }

  ShiftKind effectiveShift(DateTime nowBeijing) {
    if (manualShift == 'day') return ShiftKind.day;
    if (manualShift == 'night') return ShiftKind.night;
    return _scheduledShiftKey(nowBeijing) == 'day'
        ? ShiftKind.day
        : ShiftKind.night;
  }

  String get manualShiftLabel {
    if (manualShift == 'day') return '手动：白班';
    if (manualShift == 'night') return '手动：晚班';
    return '自动判断';
  }

  List<String> personnelForRegion(String region, ShiftKind shift) {
    final target = normalizeSheetTitle(region);
    RegionShiftAssignment? match = assignments[region];
    if (match == null) {
      for (final entry in assignments.entries) {
        if (normalizeSheetTitle(entry.key) == target) {
          match = entry.value;
          break;
        }
      }
    }
    final selected = match;
    if (selected == null) return const [];
    return [...(shift == ShiftKind.day ? selected.day : selected.night)];
  }

  /// 根据故障线体内容匹配区域：先匹配用户配置的“机运区域”，再匹配区域名称。
  String? inferRegion(
    String deviceName, {
    Iterable<String> extraRegionNames = const [],
  }) {
    if (deviceName.trim().isEmpty) return null;
    final candidates = <MapEntry<String, String>>[];
    final regionNames = <String>{
      ...assignments.keys,
      ...extraRegionNames,
    };
    for (final region in regionNames) {
      if (region.trim().isEmpty) continue;
      candidates.add(MapEntry(region, region));
      final assignment = assignments[region];
      if (assignment != null) {
        for (final area in assignment.mechanicalAreas) {
          if (area.trim().isNotEmpty) candidates.add(MapEntry(area, region));
        }
      }
    }
    candidates.sort((a, b) => b.key.length.compareTo(a.key.length));
    final normalizedDevice = normalizeSheetTitle(deviceName);
    for (final candidate in candidates) {
      if (deviceName.contains(candidate.key) ||
          normalizedDevice.contains(normalizeSheetTitle(candidate.key))) {
        return candidate.value;
      }
    }
    return null;
  }

  /// 白班和晚班人员整体互换。
  void rotateShifts() {
    for (final assignment in assignments.values) {
      final day = assignment.day;
      assignment.day = assignment.night;
      assignment.night = day;
    }
  }

  Map<String, dynamic> toJson() => {
        'day_start_minutes': dayStartMinutes,
        'night_start_minutes': nightStartMinutes,
        'personnel': personnel,
        'assignments': {
          for (final entry in assignments.entries)
            entry.key: entry.value.toJson(),
        },
        if (manualShift != null) 'manual_shift': manualShift,
      };

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory ShiftChainConfig.fromJson(Map<String, dynamic> json) {
    List<String> readList(dynamic raw) => raw is List
        ? raw
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];
    final rawAssignments = json['assignments'];
    final assignments = <String, RegionShiftAssignment>{};
    if (rawAssignments is Map) {
      rawAssignments.forEach((key, value) {
        final region = key.toString().trim();
        if (region.isNotEmpty && value is Map) {
          assignments[region] =
              RegionShiftAssignment.fromJson(Map<String, dynamic>.from(value));
        }
      });
    }
    final manual = json['manual_shift']?.toString();
    return ShiftChainConfig(
      dayStartMinutes: (json['day_start_minutes'] as num?)?.toInt() ?? 8 * 60,
      nightStartMinutes:
          (json['night_start_minutes'] as num?)?.toInt() ?? 20 * 60,
      personnel: readList(json['personnel']),
      assignments: assignments,
      manualShift: manual == 'day' || manual == 'night' ? manual : null,
    );
  }

  factory ShiftChainConfig.fromJsonString(String source) =>
      ShiftChainConfig.fromJson(
        Map<String, dynamic>.from(jsonDecode(source) as Map),
      );
}

/// 设备名称替换规则。
class DeviceNameRule {
  String from;
  String to;
  bool enabled;
  bool remove;

  DeviceNameRule({
    required this.from,
    required this.to,
    this.enabled = true,
    this.remove = false,
  });

  DeviceNameRule copy() => DeviceNameRule(
        from: from,
        to: to,
        enabled: enabled,
        remove: remove,
      );

  Map<String, dynamic> toJson() => {
        'from': from,
        'to': to,
        'enabled': enabled,
        'remove': remove,
      };

  factory DeviceNameRule.fromJson(Map<String, dynamic> json) => DeviceNameRule(
        from: (json['from'] ?? '').toString(),
        to: (json['to'] ?? '').toString(),
        enabled: json['enabled'] != false,
        remove: json['remove'] == true,
      );
}

/// 设备名称储存库：标准名称 + 可启用的自定义替换规则。
class DeviceNameLibrary {
  List<String> names;
  List<DeviceNameRule> rules;

  DeviceNameLibrary({
    List<String>? names,
    List<DeviceNameRule>? rules,
  })  : names = [...?names],
        rules = [...?rules];

  factory DeviceNameLibrary.empty() => DeviceNameLibrary();

  DeviceNameLibrary copy() => DeviceNameLibrary(
        names: names,
        rules: rules.map((e) => e.copy()).toList(),
      );

  static String cleanName(String raw) =>
      raw.trim().replaceAll('-', '_').replaceAll('－', '_');

  static String _key(String value) => value
      .replaceAll(RegExp(r'[\s\u3000]+'), '')
      .replaceAll('-', '_')
      .replaceAll('－', '_')
      .toLowerCase();

  /// 解析设备名称时应用：先跑已启用的替换规则，再匹配储存库里的标准名称。
  String optimize(String raw) {
    var value = cleanName(raw);
    for (final rule in rules) {
      if (!rule.enabled || rule.from.isEmpty) continue;
      if (rule.remove) {
        value = value.replaceAll(rule.from, '');
      } else {
        value = value.replaceAll(rule.from, rule.to);
      }
    }
    final key = _key(value);
    for (final name in names) {
      if (_key(name) == key) return name;
    }
    return value;
  }

  void addName(String raw) {
    final value = cleanName(raw);
    if (value.isEmpty) return;
    if (!names.contains(value)) names.insert(0, value);
  }

  Map<String, dynamic> toJson() => {
        'names': names,
        'rules': rules.map((e) => e.toJson()).toList(),
      };

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory DeviceNameLibrary.fromJson(Map<String, dynamic> json) {
    List<String> readNames(dynamic raw) => raw is List
        ? raw
            .map((e) => cleanName(e.toString()))
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];
    final rawRules = json['rules'];
    final rules = <DeviceNameRule>[];
    if (rawRules is List) {
      for (final item in rawRules) {
        if (item is Map) {
          rules.add(DeviceNameRule.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return DeviceNameLibrary(names: readNames(json['names']), rules: rules);
  }

  factory DeviceNameLibrary.fromJsonString(String source) =>
      DeviceNameLibrary.fromJson(
        Map<String, dynamic>.from(jsonDecode(source) as Map),
      );
}
