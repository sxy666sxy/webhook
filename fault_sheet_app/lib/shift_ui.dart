import 'package:flutter/material.dart';

import 'controller.dart';
import 'models.dart';
import 'shift.dart';

Future<void> showShiftSettingsDialog(
  BuildContext context,
  AppController controller,
) async {
  final regions = <String>{};
  final regionField = controller.schema.findByTitle('区域');
  if (regionField != null) {
    regions.addAll(regionField.options);
    final custom = controller.choiceFor(regionField);
    if (custom != null) regions.addAll(custom.options);
  }
  regions.addAll(controller.shiftConfig.assignments.keys);
  await showDialog<void>(
    context: context,
    builder: (_) => _ShiftSettingsDialog(
      controller: controller,
      regions: regions.toList()..sort(),
    ),
  );
}

class _ShiftSettingsDialog extends StatefulWidget {
  final AppController controller;
  final List<String> regions;

  const _ShiftSettingsDialog({
    required this.controller,
    required this.regions,
  });

  @override
  State<_ShiftSettingsDialog> createState() => _ShiftSettingsDialogState();
}

class _ShiftSettingsDialogState extends State<_ShiftSettingsDialog> {
  late ShiftChainConfig _draft;
  final TextEditingController _personController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _draft = widget.controller.shiftConfig.copy();
  }

  @override
  void dispose() {
    _personController.dispose();
    super.dispose();
  }

  String _timeLabel(int minutes) {
    final value = ((minutes % 1440) + 1440) % 1440;
    return '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';
  }

  Future<int?> _pickMinutes(int initial) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null) return null;
    return picked.hour * 60 + picked.minute;
  }

  void _addPerson() {
    final name = _personController.text.trim();
    if (name.isEmpty) return;
    setState(() {
      if (!_draft.personnel.contains(name)) _draft.personnel.add(name);
    });
    _personController.clear();
  }

  void _removePerson(String name) {
    setState(() {
      _draft.personnel.remove(name);
      for (final assignment in _draft.assignments.values) {
        assignment.day.remove(name);
        assignment.night.remove(name);
      }
    });
  }

  Future<List<String>?> _pickPersonnel(
    String title,
    List<String> current,
  ) async {
    final selected = {...current};
    return showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: double.maxFinite,
            child: _draft.personnel.isEmpty
                ? const Text('请先在维修人员名单中添加人员')
                : SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final name in _draft.personnel)
                          CheckboxListTile(
                            dense: true,
                            value: selected.contains(name),
                            title: Text(name),
                            onChanged: (checked) {
                              setLocalState(() {
                                if (checked == true) {
                                  selected.add(name);
                                } else {
                                  selected.remove(name);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(
                _draft.personnel.where(selected.contains).toList(),
              ),
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editAssignment(String region, bool day) async {
    final assignment = _draft.assignments[region];
    final current = day
        ? (assignment?.day ?? const <String>[])
        : (assignment?.night ?? const <String>[]);
    final picked = await _pickPersonnel(
      '$region · ${day ? '白班' : '晚班'}',
      current,
    );
    if (picked == null) return;
    setState(() {
      final target = _draft.assignments.putIfAbsent(
        region,
        () => RegionShiftAssignment(),
      );
      if (day) {
        target.day = picked;
      } else {
        target.night = picked;
      }
    });
  }

  Future<void> _editMechanicalAreas(String region) async {
    final assignment = _draft.assignments[region];
    final input = TextEditingController(
      text: (assignment?.mechanicalAreas ?? const <String>[]).join('、'),
    );
    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$region · 机运区域'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: input,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: '多个机运区域用顿号、逗号或换行分隔',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(input.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    input.dispose();
    if (source == null) return;
    final areas = source
        .split(RegExp(r'[、,，;；\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    setState(() {
      final target = _draft.assignments.putIfAbsent(
        region,
        () => RegionShiftAssignment(),
      );
      target.mechanicalAreas = areas;
    });
  }

  Future<void> _importJson() async {
    final input = TextEditingController();
    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导入信息连锁配置'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: input,
            minLines: 6,
            maxLines: 12,
            style: const TextStyle(fontSize: 12.5, height: 1.4),
            decoration: const InputDecoration(
              hintText: '{"personnel":["张三","李四"],"assignments":{...}}',
              hintMaxLines: 3,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(input.text),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    input.dispose();
    if (source == null || source.trim().isEmpty) return;
    try {
      final parsed = ShiftChainConfig.fromJsonString(source);
      setState(() => _draft = parsed);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('配置已载入，点“保存”生效')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败：$e')),
        );
      }
    }
  }

  Widget _personRow(String region, bool day) {
    final assignment = _draft.assignments[region];
    final people = day
        ? (assignment?.day ?? const <String>[])
        : (assignment?.night ?? const <String>[]);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 42,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              day ? '白班' : '晚班',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        Expanded(
          child: people.isEmpty
              ? const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    '未指定',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey),
                  ),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final name in people)
                      Chip(
                        label: Text(name, style: const TextStyle(fontSize: 12)),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
        ),
        TextButton(
          onPressed: () => _editAssignment(region, day),
          child: const Text('选择'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final regions = {...widget.regions, ..._draft.assignments.keys}.toList()
      ..sort();
    return AlertDialog(
      title: const Text('信息连锁设置'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '白班/晚班默认按故障时间自动判断（没有故障时间时按当前时间），也可以手动指定。解析时按设备名称/机运区域识别区域，并填充对应班次的维修人员。维修人员名单与“维修人员”字段共享。',
                style: TextStyle(fontSize: 12.5, height: 1.45),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final value = await _pickMinutes(_draft.dayStartMinutes);
                        if (value != null) {
                          setState(() => _draft.dayStartMinutes = value);
                        }
                      },
                      child: Text('白班开始 ${_timeLabel(_draft.dayStartMinutes)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final value =
                            await _pickMinutes(_draft.nightStartMinutes);
                        if (value != null) {
                          setState(() => _draft.nightStartMinutes = value);
                        }
                      },
                      child:
                          Text('晚班开始 ${_timeLabel(_draft.nightStartMinutes)}'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text('当前班次', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('自动'),
                    selected: _draft.manualShift == null,
                    onSelected: (_) => setState(() => _draft.manualShift = null),
                  ),
                  ChoiceChip(
                    label: const Text('白班'),
                    selected: _draft.manualShift == 'day',
                    onSelected: (_) => setState(() => _draft.manualShift = 'day'),
                  ),
                  ChoiceChip(
                    label: const Text('晚班'),
                    selected: _draft.manualShift == 'night',
                    onSelected: (_) =>
                        setState(() => _draft.manualShift = 'night'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _draft.rotateShifts()),
                    child: const Text('一键倒班'),
                  ),
                ],
              ),
              const Divider(height: 24),
              const Text('维修人员名单',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const Text(
                '与“维修人员”字段的选项共用同一份名单',
                style: TextStyle(fontSize: 11.5, color: Colors.grey),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final name in _draft.personnel)
                    InputChip(
                      label: Text(name),
                      onDeleted: () => _removePerson(name),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _personController,
                      decoration: const InputDecoration(
                        labelText: '添加维修人员',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _addPerson(),
                    ),
                  ),
                  IconButton(
                    tooltip: '添加人员',
                    onPressed: _addPerson,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              const Divider(height: 24),
              const Text('各区域对应人员',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              for (final region in regions)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(region,
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w700)),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '机运区域：${(_draft.assignments[region]?.mechanicalAreas ?? const <String>[]).isEmpty ? '未设置' : _draft.assignments[region]!.mechanicalAreas.join('、')}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _editMechanicalAreas(region),
                            child: const Text('编辑机运区域'),
                          ),
                        ],
                      ),
                      _personRow(region, true),
                      _personRow(region, false),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: _importJson,
                    icon: const Icon(Icons.file_upload_outlined, size: 18),
                    label: const Text('导入 JSON'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() {
                      _draft = ShiftChainConfig.empty();
                    }),
                    child: const Text('清空配置'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            widget.controller.setShiftConfig(_draft);
            Navigator.of(context).pop();
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

Future<void> showDeviceLibraryDialog(
  BuildContext context,
  AppController controller,
) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _DeviceLibraryDialog(controller: controller),
  );
}

class _DeviceLibraryDialog extends StatefulWidget {
  final AppController controller;

  const _DeviceLibraryDialog({required this.controller});

  @override
  State<_DeviceLibraryDialog> createState() => _DeviceLibraryDialogState();
}

class _DeviceLibraryDialogState extends State<_DeviceLibraryDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _fromController = TextEditingController();
  final TextEditingController _toController = TextEditingController();
  bool _newRuleRemove = false;

  @override
  void dispose() {
    _nameController.dispose();
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  void _addName() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    widget.controller.addDeviceName(name);
    _nameController.clear();
  }

  void _addRule() {
    final from = _fromController.text.trim();
    if (from.isEmpty) return;
    widget.controller.addDeviceRule(DeviceNameRule(
      from: from,
      to: _toController.text.trim(),
      remove: _newRuleRemove,
    ));
    _fromController.clear();
    _toController.clear();
    setState(() => _newRuleRemove = false);
  }

  Future<void> _editRule(int index, DeviceNameRule rule) async {
    final from = TextEditingController(text: rule.from);
    final to = TextEditingController(text: rule.to);
    var enabled = rule.enabled;
    var remove = rule.remove;
    final saved = await showDialog<DeviceNameRule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('编辑替换规则'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: from,
                decoration: const InputDecoration(labelText: '原文本'),
              ),
              TextField(
                controller: to,
                enabled: !remove,
                decoration: const InputDecoration(labelText: '替换为'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: enabled,
                title: const Text('启用规则'),
                onChanged: (value) =>
                    setLocalState(() => enabled = value ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: remove,
                title: const Text('删除匹配内容（不替换）'),
                onChanged: (value) =>
                    setLocalState(() => remove = value ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(DeviceNameRule(
                from: from.text,
                to: to.text,
                enabled: enabled,
                remove: remove,
              )),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    from.dispose();
    to.dispose();
    if (saved != null) widget.controller.updateDeviceRule(index, saved);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final library = widget.controller.deviceLibrary;
        return AlertDialog(
          title: const Text('设备名称储存库'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '每次成功写入的设备名称会自动加入储存库。解析时先执行已启用的替换规则，再匹配储存库中的标准名称。',
                    style: TextStyle(fontSize: 12.5, height: 1.45),
                  ),
                  const SizedBox(height: 12),
                  const Text('标准名称', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  if (library.names.isEmpty)
                    const Text('还没有设备名称',
                        style: TextStyle(fontSize: 12.5, color: Colors.grey))
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final name in library.names)
                          InputChip(
                            label: Text(name),
                            onDeleted: () {
                              widget.controller.removeDeviceName(name);
                            },
                          ),
                      ],
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: '添加设备名称',
                            isDense: true,
                          ),
                          onSubmitted: (_) => _addName(),
                        ),
                      ),
                      IconButton(
                        tooltip: '添加名称',
                        onPressed: _addName,
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  const Text('自定义替换规则',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  if (library.rules.isEmpty)
                    const Text('还没有替换规则',
                        style: TextStyle(fontSize: 12.5, color: Colors.grey)),
                  for (var i = 0; i < library.rules.length; i++)
                    Row(
                      children: [
                        Checkbox(
                          value: library.rules[i].enabled,
                          onChanged: (value) => widget.controller
                              .toggleDeviceRule(i, value ?? false),
                        ),
                        Expanded(
                          child: Text(
                            library.rules[i].remove
                                ? '${library.rules[i].from}  →  （删除）'
                                : '${library.rules[i].from}  →  ${library.rules[i].to}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        IconButton(
                          tooltip: '编辑',
                          onPressed: () => _editRule(i, library.rules[i]),
                          icon: const Icon(Icons.edit_outlined, size: 19),
                        ),
                        IconButton(
                          tooltip: '删除',
                          onPressed: () => widget.controller.removeDeviceRule(i),
                          icon: const Icon(Icons.delete_outline, size: 19),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _fromController,
                    decoration: const InputDecoration(
                      labelText: '原文本',
                      isDense: true,
                    ),
                  ),
                  TextField(
                    controller: _toController,
                    enabled: !_newRuleRemove,
                    decoration: const InputDecoration(
                      labelText: '替换为',
                      isDense: true,
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _newRuleRemove,
                    title: const Text('删除匹配内容（不替换）'),
                    onChanged: (value) =>
                        setState(() => _newRuleRemove = value ?? false),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _addRule,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('添加规则'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('完成'),
            ),
          ],
        );
      },
    );
  }
}
