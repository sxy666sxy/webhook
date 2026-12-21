import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'parser.dart';
import 'payload.dart';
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

  AppController({
    required SharedPreferences prefs,
    required String defaultSchemaJson,
    WebhookSender? sender,
  })  : _prefs = prefs,
        _defaultSchemaJson = defaultSchemaJson,
        _sender = sender ??
            (({required String webhookUrl, required Map<String, dynamic> values}) =>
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
  }

  bool get webhookConfigured =>
      webhookUrl.trim().isNotEmpty && validateWebhookUrl(webhookUrl) == null;

  String? fieldIdByTitle(String title) => schema.findByTitle(title)?.id;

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
    final outcome = parseFaultMessage(input, schema);
    final kept = <String, String>{};
    for (final entry in values.entries) {
      if (!autoFilled.contains(entry.key) && schema.findById(entry.key) != null) {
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
    if (field != null && (field.title == '开始时间' || field.title == '结束时间')) {
      _recalculateAutoDurations();
    }
    lastError = null;
    revision++;
    notifyListeners();
  }

  void _recalculateAutoDurations() {
    final startId = fieldIdByTitle('开始时间');
    final endId = fieldIdByTitle('结束时间');
    final startMs = startId == null ? null : int.tryParse(values[startId] ?? '');
    final endMs = endId == null ? null : int.tryParse(values[endId] ?? '');
    for (final title in const ['停机时间', '停线时间']) {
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
      payloadValues = buildRecordValues(schema, values);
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
