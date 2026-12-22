import 'dart:convert';

/// 用户在 App 内为某个字段配置的选择方式。
enum ChoiceMode { single, multiple }

extension ChoiceModeLabel on ChoiceMode {
  String get label => this == ChoiceMode.single ? '单选' : '多选';
}

/// 允许配置自定义选项的字段标题。
///
/// “备品备件更换情况”是默认表结构里的列名，“备品备件使用情况”是部分表格使用的
/// 同义列名，两者都作为可配置字段列出。
const List<String> customChoiceFieldTitles = [
  '区域',
  '设备类型',
  '备品备件更换情况',
  '备品备件使用情况',
  '维修人员',
  '状态',
  '设备编号',
  '责任人',
  '确认人',
];

bool isCustomChoiceTitle(String title) =>
    customChoiceFieldTitles.contains(title);

/// 这些表字段类型可以改成本地可选项选择器。
bool supportsCustomChoiceType(String type) =>
    type == 'single_select' ||
    type == 'multi_select' ||
    type == 'multiple_select' ||
    type == 'user' ||
    type == 'text';

ChoiceMode defaultChoiceMode(String type) =>
    (type == 'multi_select' ||
            type == 'multiple_select' ||
            type == 'user')
        ? ChoiceMode.multiple
        : ChoiceMode.single;

/// 企业微信表格限制：single_select 列不能写入多个值，因此不提供多选模式；
/// 多选列、成员列和文本列可以按需要限制为单选。
bool canUseMultipleChoice(String type) =>
    type == 'multi_select' ||
    type == 'multiple_select' ||
    type == 'user' ||
    type == 'text';

String _compactChoice(String value) => value.replaceAll(RegExp(r'\s+'), '');

/// 用表格/自定义的选项文字匹配一个值：先精确匹配，再忽略空白匹配。
String? matchChoiceOption(Iterable<String> options, String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  for (final option in options) {
    if (option == value) return option;
  }
  final compactValue = _compactChoice(value);
  for (final option in options) {
    if (_compactChoice(option) == compactValue) return option;
  }
  return null;
}

/// 把“A、B”“A,B”等文本拆成选择项。
List<String> parseChoiceTokens(String raw) => raw
    .split(RegExp(r'[、,，;；/\n]+'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toList();

/// 按单选/多选模式，把一条原始文字匹配成表格中真实存在的选项文字。
/// 只要有一个词匹配不到就返回 null，由调用方提醒用户手动选择。
List<String>? matchChoiceValues(
  Iterable<String> options,
  String raw, {
  required bool multiple,
}) {
  final optionList = options.toList();
  final value = raw.trim();
  if (value.isEmpty || optionList.isEmpty) return null;
  if (!multiple) {
    final one = matchChoiceOption(optionList, value);
    return one == null ? null : [one];
  }
  final whole = matchChoiceOption(optionList, value);
  if (whole != null) return [whole];
  final tokens = parseChoiceTokens(value);
  if (tokens.isEmpty) return null;
  final matched = <String>[];
  for (final token in tokens) {
    final one = matchChoiceOption(optionList, token);
    if (one == null) return null;
    if (!matched.contains(one)) matched.add(one);
  }
  return matched;
}

/// 多选草稿在本地存为 JSON 字符串数组，例如 `["A","B"]`。
String encodeChoiceList(Iterable<String> values) =>
    jsonEncode(values.toList(growable: false));

/// 解析本地保存的多选 JSON 数组；不是字符串数组时返回 null。
List<String>? decodeChoiceList(String raw) {
  final value = raw.trim();
  if (value.length < 2 || !value.startsWith('[') || !value.endsWith(']')) {
    return null;
  }
  try {
    final decoded = jsonDecode(value);
    if (decoded is List && decoded.every((e) => e is String)) {
      return decoded.cast<String>();
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// 适用于展示、历史标题等场景：把本地多选 JSON 变成“A、B”。
String displayChoiceText(String raw) => decodeChoiceList(raw)?.join('、') ?? raw;

/// 已有草稿值中，能对应到当前选项的文字列表（用于渲染多选 Chip 和切换）。
List<String> selectedChoiceOptions(String raw, Iterable<String> options) {
  final optionList = options.toList();
  final decoded = decodeChoiceList(raw);
  if (decoded != null) {
    final valid = <String>[];
    for (final value in decoded) {
      final one = matchChoiceOption(optionList, value);
      if (one != null && !valid.contains(one)) valid.add(one);
    }
    return valid;
  }
  return matchChoiceValues(optionList, raw, multiple: true) ?? <String>[];
}

/// 某个字段的本地选择配置：模式 + 选项列表。
class FieldChoiceConfig {
  final ChoiceMode mode;
  final List<String> options;

  factory FieldChoiceConfig({
    required ChoiceMode mode,
    required Iterable<String> options,
  }) {
    final seen = <String>{};
    final cleaned = <String>[];
    for (final raw in options) {
      final value = raw.trim();
      if (value.isNotEmpty && seen.add(value)) cleaned.add(value);
    }
    return FieldChoiceConfig._(mode: mode, options: List.unmodifiable(cleaned));
  }

  const FieldChoiceConfig._({required this.mode, required this.options});

  bool get isMultiple => mode == ChoiceMode.multiple;

  /// 按企业微信列类型纠正不允许的模式（例如单选列被存成多选时降级为单选）。
  FieldChoiceConfig normalizedForType(String type) {
    final nextMode = mode == ChoiceMode.multiple && !canUseMultipleChoice(type)
        ? ChoiceMode.single
        : mode;
    if (nextMode == mode) return this;
    return FieldChoiceConfig(mode: nextMode, options: options);
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'options': options,
      };

  static FieldChoiceConfig? tryFromJson(dynamic raw) {
    if (raw is! Map) return null;
    final mode = raw['mode'] == ChoiceMode.multiple.name
        ? ChoiceMode.multiple
        : ChoiceMode.single;
    final rawOptions = raw['options'];
    if (rawOptions is! List) return null;
    return FieldChoiceConfig(
      mode: mode,
      options: rawOptions.whereType<String>(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FieldChoiceConfig &&
      other.mode == mode &&
      other.options.length == options.length &&
      _sameList(other.options, options);

  @override
  int get hashCode => Object.hash(mode, Object.hashAll(options));

  static bool _sameList(List<String> a, List<String> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
