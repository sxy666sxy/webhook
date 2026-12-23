import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choices.dart';
import 'models.dart';
import 'parser.dart';
import 'payload.dart';
import 'shift.dart';
import 'webhook.dart';

class SubmitResult {
  final bool success;
  final String? error;
  final HistoryEntry? entry;

  const SubmitResult({required this.success, this.error, this.entry});
}

/// 应用的唯一状态来源：设置、当前草稿、解析结果、写入记录。
class AppController extends ChangeNotifier {
  static const String _schemaKey = 'fault_sheet.schema.v1';
  static const String _webhookKey = 'fault_sheet.webhook.v1';
  static const String _historyKey = 'fault_sheet.history.v1';
  static const String _choicesKey = 'fault_sheet.choices.v1';
  static const String _shiftKey = 'fault_sheet.shift.v1';
  static const String _deviceLibraryKey = 'fault_sheet.device_library.v1';
  static const String _countermeasuresKey =
      'fault_sheet.countermeasures_expanded.v1';
  static const int maxHistory = 100;

  final SharedPreferences _prefs;
  final String _defaultSchemaJson;
  final WebhookSender _sender;
  int _historySequence = 0;

  late SheetSchema schema;
  String webhookUrl = '';
  List<HistoryEntry> history = [];
  Map<String, String> values = {};
  List<String> notes = [];
  Set<String> autoFilled = {};
  String? lastError;
  bool isSubmitting = false;
  bool showPreview = false;
  int revision = 0;
  Map<String, FieldChoiceConfig> _customChoices = {};
  ShiftChainConfig shiftConfig = ShiftChainConfig.empty();
  DeviceNameLibrary deviceLibrary = DeviceNameLibrary.empty();
  bool countermeasuresExpanded = false;

  AppController({
    required SharedPreferences prefs,
    required String defaultSchemaJson,
    WebhookSender? sender,
  })  : _prefs = prefs,
        _defaultSchemaJson = defaultSchemaJson,
        _sender = sender ??
            ((
                    {required String webhookUrl,
                    required Map<String, dynamic> values}) =>
                sendRecord(webhookUrl: webhookUrl, values: values)) {
    final storedSchema = _prefs.getString(_schemaKey);
    try {
      schema = storedSchema == null
          ? SheetSchema.fromJsonString(_defaultSchemaJson)
          : SheetSchema.fromJsonString(storedSchema);
    } on FormatException {
      schema = SheetSchema.fromJsonString(_defaultSchemaJson);
    }
    webhookUrl = _prefs.getString(_webhookKey) ?? '';
    final storedHistory = _prefs.getString(_historyKey);
    if (storedHistory != null && storedHistory.isNotEmpty) {
      try {
        final decoded = jsonDecode(storedHistory);
        if (decoded is List) {
          history = decoded
              .whereType<Map>()
              .map((e) => HistoryEntry.fromJson(Map<String, dynamic>.from(e)))
              .where((e) => e.id.isNotEmpty)
              .take(maxHistory)
              .toList();
        }
      } on FormatException {
        history = [];
      }
    }
    final storedChoices = _prefs.getString(_choicesKey);
    if (storedChoices != null && storedChoices.isNotEmpty) {
      try {
        final decoded = jsonDecode(storedChoices);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            final title = key.toString();
            final config = FieldChoiceConfig.tryFromJson(value);
            if (config != null && isCustomChoiceTitle(title)) {
              _customChoices[title] = config;
            }
          });
        }
      } on FormatException {
        _customChoices = {};
      }
    }
    final storedShift = _prefs.getString(_shiftKey);
    if (storedShift != null && storedShift.isNotEmpty) {
      try {
        shiftConfig = ShiftChainConfig.fromJsonString(storedShift);
      } on FormatException {
        shiftConfig = ShiftChainConfig.empty();
      }
    }
    final storedLibrary = _prefs.getString(_deviceLibraryKey);
    if (storedLibrary != null && storedLibrary.isNotEmpty) {
      try {
        deviceLibrary = DeviceNameLibrary.fromJsonString(storedLibrary);
      } on FormatException {
        deviceLibrary = DeviceNameLibrary.empty();
      }
    }
    _syncPersonnelOnLoad();
    countermeasuresExpanded = _prefs.getBool(_countermeasuresKey) ?? false;
  }

  /// 信息连锁的人员名单与“维修人员”字段的选项共用同一份名单。
  void _syncPersonnelOnLoad() {
    final fieldChoices = _customChoices['维修人员'];
    if (fieldChoices != null && fieldChoices.options.isNotEmpty) {
      shiftConfig.personnel = [...fieldChoices.options];
    } else if (shiftConfig.personnel.isNotEmpty) {
      _customChoices['维修人员'] = FieldChoiceConfig(
        mode: fieldChoices?.mode ?? ChoiceMode.multiple,
        options: shiftConfig.personnel,
      );
    }
    if (shiftConfig.personnel.isNotEmpty) {
      _prefs.setString(_shiftKey, shiftConfig.toJsonString());
      _persistChoices();
    }
  }

  bool get webhookConfigured =>
      webhookUrl.trim().isNotEmpty && validateWebhookUrl(webhookUrl) == null;

  String? fieldIdByTitle(String title) => schema.findByTitle(title)?.id;

  ShiftKind get currentShift =>
      shiftConfig.effectiveShift(beijingWall(DateTime.now()));

  String get currentShiftLabel => shiftLabel(currentShift);

  void setShiftConfig(ShiftChainConfig config) {
    shiftConfig = config.copy();
    _prefs.setString(_shiftKey, shiftConfig.toJsonString());
    final existing = _customChoices['维修人员'];
    if (shiftConfig.personnel.isEmpty) {
      _customChoices.remove('维修人员');
    } else {
      _customChoices['维修人员'] = FieldChoiceConfig(
        mode: existing?.mode ?? ChoiceMode.multiple,
        options: shiftConfig.personnel,
      );
    }
    _persistChoices();
    notifyListeners();
  }

  void importShiftConfig(String source) {
    final parsed = ShiftChainConfig.fromJsonString(source);
    setShiftConfig(parsed);
  }

  void rotateShifts() {
    shiftConfig.rotateShifts();
    _prefs.setString(_shiftKey, shiftConfig.toJsonString());
    notifyListeners();
  }

  void setManualShift(String? shift) {
    shiftConfig.manualShift =
        (shift == 'day' || shift == 'night') ? shift : null;
    _prefs.setString(_shiftKey, shiftConfig.toJsonString());
    notifyListeners();
  }

  void toggleCountermeasuresExpanded() {
    countermeasuresExpanded = !countermeasuresExpanded;
    _prefs.setBool(_countermeasuresKey, countermeasuresExpanded);
    notifyListeners();
  }

  void _persistDeviceLibrary() {
    _prefs.setString(_deviceLibraryKey, deviceLibrary.toJsonString());
  }

  void addDeviceName(String name) {
    deviceLibrary.addName(name);
    _persistDeviceLibrary();
    notifyListeners();
  }

  void removeDeviceName(String name) {
    deviceLibrary.names.remove(name);
    _persistDeviceLibrary();
    notifyListeners();
  }

  void addDeviceRule(DeviceNameRule rule) {
    if (rule.from.trim().isEmpty) return;
    deviceLibrary.rules.add(DeviceNameRule(
      from: rule.from.trim(),
      to: rule.to.trim(),
      enabled: rule.enabled,
      remove: rule.remove,
    ));
    _persistDeviceLibrary();
    notifyListeners();
  }

  void updateDeviceRule(int index, DeviceNameRule rule) {
    if (index < 0 || index >= deviceLibrary.rules.length) return;
    deviceLibrary.rules[index] = DeviceNameRule(
      from: rule.from.trim(),
      to: rule.to.trim(),
      enabled: rule.enabled,
      remove: rule.remove,
    );
    _persistDeviceLibrary();
    notifyListeners();
  }

  void removeDeviceRule(int index) {
    if (index < 0 || index >= deviceLibrary.rules.length) return;
    deviceLibrary.rules.removeAt(index);
    _persistDeviceLibrary();
    notifyListeners();
  }

  void toggleDeviceRule(int index, bool enabled) {
    if (index < 0 || index >= deviceLibrary.rules.length) return;
    deviceLibrary.rules[index].enabled = enabled;
    _persistDeviceLibrary();
    notifyListeners();
  }

  void importDeviceLibrary(String source) {
    deviceLibrary = DeviceNameLibrary.fromJsonString(source);
    _persistDeviceLibrary();
    notifyListeners();
  }

  /// 导出设置配置备份（不含写入历史）。
  String backupJson() {
    final data = {
      'type': 'fault_sheet_backup',
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'webhook_url': webhookUrl,
      'schema': jsonDecode(schema.toJsonString()),
      'choices': {
        for (final entry in _customChoices.entries)
          entry.key: entry.value.toJson(),
      },
      'shift': shiftConfig.toJson(),
      'device_library': deviceLibrary.toJson(),
      'countermeasures_expanded': countermeasuresExpanded,
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// 恢复设置配置备份；解析失败时抛出 FormatException，不改动当前配置。
  void restoreBackup(String source) {
    dynamic decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('备份数据不是有效的 JSON');
    }
    if (decoded is! Map) {
      throw const FormatException('备份数据格式不正确');
    }
    final map = Map<String, dynamic>.from(decoded);
    if (map['type'] != 'fault_sheet_backup') {
      throw const FormatException('这不是故障快录的备份数据');
    }

    final newSchema = map['schema'] == null
        ? schema
        : SheetSchema.fromJsonString(jsonEncode(map['schema']));
    final newUrl = (map['webhook_url'] ?? '').toString().trim();
    if (newUrl.isNotEmpty) {
      final error = validateWebhookUrl(newUrl);
      if (error != null) {
        throw FormatException('备份里的 Webhook 地址无效：$error');
      }
    }
    final newChoices = <String, FieldChoiceConfig>{};
    final rawChoices = map['choices'];
    if (rawChoices is Map) {
      rawChoices.forEach((key, value) {
        final title = key.toString();
        final config = FieldChoiceConfig.tryFromJson(value);
        if (config != null && isCustomChoiceTitle(title)) {
          newChoices[title] = config;
        }
      });
    }
    final newShift = map['shift'] is Map
        ? ShiftChainConfig.fromJson(
            Map<String, dynamic>.from(map['shift'] as Map),
          )
        : ShiftChainConfig.empty();
    final newLibrary = map['device_library'] is Map
        ? DeviceNameLibrary.fromJson(
            Map<String, dynamic>.from(map['device_library'] as Map),
          )
        : DeviceNameLibrary.empty();

    schema = newSchema;
    webhookUrl = newUrl;
    _customChoices = newChoices;
    shiftConfig = newShift;
    deviceLibrary = newLibrary;
    countermeasuresExpanded = map['countermeasures_expanded'] == true;
    _syncPersonnelOnLoad();

    _prefs.setString(_schemaKey, schema.toJsonString());
    _prefs.setString(_webhookKey, webhookUrl);
    _prefs.setString(_shiftKey, shiftConfig.toJsonString());
    _prefs.setString(_deviceLibraryKey, deviceLibrary.toJsonString());
    _prefs.setBool(_countermeasuresKey, countermeasuresExpanded);
    _persistChoices();
    values.clear();
    autoFilled.clear();
    notes.clear();
    lastError = null;
    showPreview = false;
    revision++;
    notifyListeners();
  }

  /// 当前字段的选择配置：有本地自定义配置时优先，否则根据表结构动态生成。
  /// 仅对五个可自定义的字段返回非空；其它字段仍走原来的输入控件。
  FieldChoiceConfig? choiceFor(SheetField field) {
    if (!isCustomChoiceTitle(field.title) ||
        !supportsCustomChoiceType(field.type)) {
      return null;
    }
    final configured = _customChoices[field.title];
    if (configured != null) return configured.normalizedForType(field.type);
    return FieldChoiceConfig(
      mode: defaultChoiceMode(field.type),
      options: field.options,
    );
  }

  /// 只包含用户显式保存过的自定义配置，供解析与写入校验使用。
  Map<String, FieldChoiceConfig> get configuredChoices {
    final result = <String, FieldChoiceConfig>{};
    for (final field in schema.fields) {
      final configured = _customChoices[field.title];
      if (configured == null ||
          !isCustomChoiceTitle(field.title) ||
          !supportsCustomChoiceType(field.type)) {
        continue;
      }
      result[field.title] = configured.normalizedForType(field.type);
    }
    return result;
  }

  void _persistChoices() {
    _prefs.setString(
      _choicesKey,
      jsonEncode({
        for (final entry in _customChoices.entries)
          entry.key: entry.value.toJson(),
      }),
    );
  }

  /// 保存某个字段的自定义选项，并立即规范化当前草稿里的旧值。
  void updateChoice(String title, FieldChoiceConfig config) {
    SheetField? target;
    for (final field in schema.fields) {
      if (field.title == title) {
        target = field;
        break;
      }
    }
    if (target == null ||
        !isCustomChoiceTitle(title) ||
        !supportsCustomChoiceType(target.type)) {
      throw ArgumentError('字段“$title”不支持自定义选项');
    }
    final normalized = FieldChoiceConfig(
      mode: config.mode,
      options: config.options,
    ).normalizedForType(target.type);
    if (normalized.options.isEmpty) {
      throw ArgumentError('自定义选项至少需要保留一个');
    }
    _customChoices[title] = normalized;
    if (title == '维修人员') {
      shiftConfig.personnel = [...normalized.options];
      _prefs.setString(_shiftKey, shiftConfig.toJsonString());
    }
    _persistChoices();
    final raw = values[target.id];
    if (raw != null) _reconcileChoiceValue(target, normalized, raw);
    lastError = null;
    revision++;
    notifyListeners();
  }

  void _reconcileChoiceValue(
    SheetField field,
    FieldChoiceConfig config,
    String raw,
  ) {
    if (raw.trim().isEmpty) return;
    if (config.isMultiple) {
      final candidates = decodeChoiceList(raw) ?? parseChoiceTokens(raw);
      final matched = <String>[];
      for (final candidate in candidates) {
        final option = matchChoiceOption(config.options, candidate);
        if (option != null && !matched.contains(option)) matched.add(option);
      }
      if (matched.isEmpty) {
        values.remove(field.id);
        autoFilled.remove(field.id);
      } else {
        values[field.id] = encodeChoiceList(matched);
      }
      return;
    }
    final decoded = decodeChoiceList(raw);
    final candidate =
        decoded == null ? raw.trim() : (decoded.isEmpty ? '' : decoded.first);
    final matched = matchChoiceOption(config.options, candidate);
    if (matched == null) {
      values.remove(field.id);
      autoFilled.remove(field.id);
    } else {
      values[field.id] = matched;
    }
  }

  /// 切换一个多选 Chip，或在单选下拉中选中一个选项。
  void toggleChoice(String fieldId, String option) {
    final field = schema.findById(fieldId);
    if (field == null) return;
    final config = choiceFor(field);
    if (config == null) return;
    final matchedOption = matchChoiceOption(config.options, option);
    if (matchedOption == null) return;
    if (!config.isMultiple) {
      setValue(fieldId, matchedOption);
      return;
    }
    final selected =
        selectedChoiceOptions(values[fieldId] ?? '', config.options);
    if (selected.contains(matchedOption)) {
      selected.remove(matchedOption);
    } else {
      selected.add(matchedOption);
    }
    if (selected.isEmpty) {
      values.remove(fieldId);
    } else {
      values[fieldId] = encodeChoiceList(selected);
    }
    autoFilled.remove(fieldId);
    lastError = null;
    notifyListeners();
  }

  void setWebhookUrl(String url) {
    webhookUrl = url.trim();
    _prefs.setString(_webhookKey, webhookUrl);
    notifyListeners();
  }

  void importSchema(String source) {
    final parsed = SheetSchema.fromJsonString(source);
    schema = parsed;
    _prefs.setString(_schemaKey, parsed.toJsonString());
    values.clear();
    autoFilled.clear();
    notes.clear();
    lastError = null;
    showPreview = false;
    revision++;
    notifyListeners();
  }

  void resetSchema() {
    schema = SheetSchema.fromJsonString(_defaultSchemaJson);
    _prefs.remove(_schemaKey);
    values.clear();
    autoFilled.clear();
    notes.clear();
    lastError = null;
    showPreview = false;
    revision++;
    notifyListeners();
  }

  void parseMessage(String input) {
    if (input.trim().isEmpty) {
      clearDraft();
      return;
    }
    final outcome =
        parseFaultMessage(
      input,
      schema,
      choices: configuredChoices,
      shiftConfig: shiftConfig,
      deviceLibrary: deviceLibrary,
    );
    final kept = <String, String>{};
    for (final entry in values.entries) {
      if (!autoFilled.contains(entry.key) &&
          schema.findById(entry.key) != null) {
        kept[entry.key] = entry.value;
      }
    }
    values = {...kept, ...outcome.values};
    autoFilled = {...outcome.values.keys};
    notes = [...outcome.notes];
    lastError = null;
    showPreview = true;
    revision++;
    notifyListeners();
  }

  void clearDraft({bool hidePreview = true}) {
    values.clear();
    notes.clear();
    autoFilled.clear();
    lastError = null;
    if (hidePreview) showPreview = false;
    revision++;
    notifyListeners();
  }

  void setValue(String id, String value) {
    if (value.isEmpty) {
      values.remove(id);
    } else {
      values[id] = value;
    }
    autoFilled.remove(id);
    lastError = null;
    notifyListeners();
  }

  void setDateField(String id, int ms) {
    final oldMs = int.tryParse(values[id] ?? '');
    values[id] = ms.toString();
    autoFilled.remove(id);
    if (oldMs != null) {
      final oldWall = beijingFromMs(oldMs);
      final newWall = beijingFromMs(ms);
      final deltaDays = DateTime.utc(newWall.year, newWall.month, newWall.day)
          .difference(DateTime.utc(oldWall.year, oldWall.month, oldWall.day))
          .inDays;
      if (deltaDays != 0) {
        for (final title in const ['开始时间', '结束时间']) {
          final fieldId = fieldIdByTitle(title);
          if (fieldId == null) continue;
          final value = int.tryParse(values[fieldId] ?? '');
          if (value != null) {
            values[fieldId] = (value + deltaDays * 86400000).toString();
          }
        }
      }
    }
    _recalculateAutoDurations();
    lastError = null;
    notifyListeners();
  }

  void setDateTimeField(String id, int ms) {
    values[id] = ms.toString();
    autoFilled.remove(id);
    _recalculateAutoDurations();
    lastError = null;
    notifyListeners();
  }

  void clearField(String id) {
    final field = schema.findById(id);
    values.remove(id);
    autoFilled.remove(id);
    if (field != null &&
        (normalizeSheetTitle(field.title) == '开始时间' ||
            normalizeSheetTitle(field.title) == '结束时间')) {
      _recalculateAutoDurations();
    }
    lastError = null;
    revision++;
    notifyListeners();
  }

  void _recalculateAutoDurations() {
    final startId = fieldIdByTitle('开始时间');
    final endId = fieldIdByTitle('结束时间');
    final startMs =
        startId == null ? null : int.tryParse(values[startId] ?? '');
    final endMs = endId == null ? null : int.tryParse(values[endId] ?? '');
    for (final title in const ['修复时间', '停机时间', '停线时间']) {
      final id = fieldIdByTitle(title);
      if (id == null) continue;
      final isAuto = autoFilled.contains(id);
      if (!isAuto && values.containsKey(id) && values[id]!.trim().isNotEmpty) {
        continue; // 保留用户手动填写的值
      }
      if (startMs != null && endMs != null && endMs > startMs) {
        final minutes = ((endMs - startMs) / 60000).round();
        values[id] = minutes.toString();
        autoFilled.add(id);
      } else if (isAuto) {
        values.remove(id);
      }
    }
  }

  void applyHistory(HistoryEntry entry) {
    values = {
      for (final e in entry.values.entries)
        if (schema.findById(e.key) != null) e.key: e.value,
    };
    autoFilled = {};
    notes = ['已从写入记录载入，可修改后再次写入'];
    lastError = null;
    showPreview = true;
    revision++;
    notifyListeners();
  }

  void clearHistory() {
    history = [];
    _prefs.setString(_historyKey, '[]');
    notifyListeners();
  }

  void _addHistory(HistoryEntry entry) {
    history.insert(0, entry);
    if (history.length > maxHistory) history = history.sublist(0, maxHistory);
    _prefs.setString(
      _historyKey,
      jsonEncode(history.map((e) => e.toJson()).toList()),
    );
  }

  String _nextHistoryId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_historySequence++}';

  Future<SubmitResult> submit() async {
    if (isSubmitting) {
      return const SubmitResult(success: false, error: '正在写入，请稍候');
    }
    final urlError = validateWebhookUrl(webhookUrl);
    if (urlError != null) {
      lastError = urlError;
      notifyListeners();
      return SubmitResult(success: false, error: urlError);
    }
    Map<String, dynamic> payloadValues;
    try {
      payloadValues = buildRecordValues(
        schema,
        values,
        choices: configuredChoices,
      );
    } on PayloadException catch (e) {
      lastError = e.message;
      notifyListeners();
      return SubmitResult(success: false, error: e.message);
    }

    final snapshot = Map<String, String>.from(values);
    final attemptedAt = DateTime.now();
    isSubmitting = true;
    lastError = null;
    notifyListeners();

    try {
      final response = await _sender(
        webhookUrl: webhookUrl,
        values: payloadValues,
      );
      if (response.errcode == 0) {
        final deviceNameField = schema.findByTitle('设备名称');
        final deviceName = deviceNameField == null
            ? ''
            : (snapshot[deviceNameField.id] ?? '').trim();
        if (deviceName.isNotEmpty) {
          deviceLibrary.addName(deviceName);
          _persistDeviceLibrary();
        }
        final entry = HistoryEntry(
          id: _nextHistoryId(),
          timestampMs: attemptedAt.millisecondsSinceEpoch,
          success: true,
          values: snapshot,
        );
        _addHistory(entry);
        return SubmitResult(success: true, entry: entry);
      }
      final message = friendlyWebhookError(response.errcode, response.errmsg);
      lastError = message;
      final entry = HistoryEntry(
        id: _nextHistoryId(),
        timestampMs: attemptedAt.millisecondsSinceEpoch,
        success: false,
        errcode: response.errcode,
        error: message,
        values: snapshot,
      );
      _addHistory(entry);
      return SubmitResult(success: false, error: message, entry: entry);
    } on WebhookException catch (e) {
      lastError = e.message;
      _addHistory(HistoryEntry(
        id: _nextHistoryId(),
        timestampMs: attemptedAt.millisecondsSinceEpoch,
        success: false,
        error: e.message,
        values: snapshot,
      ));
      return SubmitResult(success: false, error: e.message);
    } catch (_) {
      const message = '写入失败，请稍后重试';
      lastError = message;
      _addHistory(HistoryEntry(
        id: _nextHistoryId(),
        timestampMs: attemptedAt.millisecondsSinceEpoch,
        success: false,
        error: message,
        values: snapshot,
      ));
      return const SubmitResult(success: false, error: message);
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }
}
