import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choices.dart';
import 'controller.dart';
import 'display.dart';
import 'models.dart';
import 'shift_ui.dart';
import 'webhook.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final defaultSchemaJson = await rootBundle.loadString('assets/schema.json');
  final controller = AppController(
    prefs: prefs,
    defaultSchemaJson: defaultSchemaJson,
  );
  runApp(FaultSheetApp(controller: controller));
}

class AppColors {
  static const Color primary = Color(0xFF0E6B5C);
  static const Color primaryDeep = Color(0xFF0A4F45);
  static const Color accent = Color(0xFFF1A33B);
  static const Color background = Color(0xFFF3F6F5);
  static const Color ink = Color(0xFF1B2A28);
  static const Color muted = Color(0xFF667A76);
  static const Color border = Color(0xFFE0E9E7);
  static const Color success = Color(0xFF1D8A5B);
  static const Color error = Color(0xFFC44536);
  static const Color warning = Color(0xFF9A6700);
}

BoxDecoration cardDecoration({Color color = Colors.white, bool shadow = true}) {
  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: AppColors.border),
    boxShadow: shadow
        ? const [
            BoxShadow(
              color: Color(0x0C0E3B33),
              blurRadius: 18,
              offset: Offset(0, 7),
            ),
          ]
        : null,
  );
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: Brightness.light,
  ).copyWith(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    secondary: AppColors.accent,
    surface: Colors.white,
    onSurface: AppColors.ink,
    error: AppColors.error,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: AppColors.ink,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.error, width: 1.6),
      ),
      labelStyle: const TextStyle(color: AppColors.muted, fontSize: 13.5),
      floatingLabelStyle: const TextStyle(
        color: AppColors.primary,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: const TextStyle(
        color: Color(0xFF93A39F),
        fontSize: 13.5,
        height: 1.5,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: Color(0xFFB9D6D0)),
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Color(0xFFDDF1EC),
      elevation: 6,
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: const TextStyle(fontSize: 13.5, color: Colors.white),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primary,
    ),
  );
}

class FaultSheetApp extends StatelessWidget {
  final AppController controller;

  const FaultSheetApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '故障快录',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      themeMode: ThemeMode.light,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: HomeShell(controller: controller),
    );
  }
}

class HomeShell extends StatefulWidget {
  final AppController controller;

  const HomeShell({super.key, required this.controller});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final GlobalKey<_EntryPageState> _entryKey = GlobalKey<_EntryPageState>();

  void _go(int index) {
    FocusScope.of(context).unfocus();
    setState(() => _index = index);
  }

  Future<void> _confirmClearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('清空写入记录？'),
        content: const Text('只清除本机保存的记录列表，不会删除智能表格里的数据。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) widget.controller.clearHistory();
  }

  Widget _brand() {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primary, Color(0xFF17907B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [
              BoxShadow(
                color: Color(0x331E8E7C),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 25),
        ),
        const SizedBox(width: 10),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '故障快录',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            SizedBox(height: 1),
            Text(
              '涂装车间 · 智能表格',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final appBar = AppBar(
          toolbarHeight: 66,
          titleSpacing: _index == 0 ? 16 : 8,
          title: _index == 0
              ? _brand()
              : Text(
                  _index == 1 ? '写入记录' : '设置',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
          actions: [
            if (_index == 0)
              IconButton(
                tooltip: '设置',
                onPressed: () => _go(2),
                icon: const Icon(Icons.tune_rounded),
              )
            else if (_index == 1 && controller.history.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton.icon(
                  onPressed: _confirmClearHistory,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const Text('清空'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.muted,
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
          ],
        );

        return Scaffold(
          appBar: appBar,
          body: SafeArea(
            top: false,
            child: IndexedStack(
              index: _index,
              children: [
                EntryPage(
                  key: _entryKey,
                  controller: controller,
                  onOpenSettings: () => _go(2),
                ),
                HistoryPage(
                  controller: controller,
                  onReuse: (entry) {
                    _entryKey.currentState?.resetInputForHistory();
                    controller.applyHistory(entry);
                    _go(0);
                  },
                ),
                SettingsPage(controller: controller),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            height: 68,
            selectedIndex: _index,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: _go,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.dynamic_form_outlined),
                selectedIcon: Icon(Icons.dynamic_form_rounded),
                label: '录入',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_rounded),
                selectedIcon: Icon(Icons.history_rounded),
                label: '记录',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: '设置',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _Panel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: cardDecoration(),
      child: child,
    );
  }
}

class _IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const _IconBadge({
    required this.icon,
    required this.color,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: color, size: size * 0.56),
    );
  }
}

class EntryPage extends StatefulWidget {
  final AppController controller;
  final VoidCallback onOpenSettings;

  const EntryPage({
    super.key,
    required this.controller,
    required this.onOpenSettings,
  });

  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  final TextEditingController _message = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _message.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void resetInputForHistory() {
    _debounce?.cancel();
    _message.clear();
    if (mounted) setState(() {});
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }

  void _onChanged(String text) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      widget.controller.parseMessage(text);
    });
  }

  void _parseNow() {
    _debounce?.cancel();
    if (_message.text.trim().isEmpty) {
      _snack('请先粘贴或输入故障消息');
      return;
    }
    FocusScope.of(context).unfocus();
    widget.controller.parseMessage(_message.text);
  }

  Future<void> _pasteAndParse() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      _snack('剪贴板里没有文字');
      return;
    }
    _debounce?.cancel();
    _message.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    FocusScope.of(context).unfocus();
    widget.controller.parseMessage(text);
    setState(() {});
  }

  void _clearAll() {
    _debounce?.cancel();
    _message.clear();
    widget.controller.clearDraft();
    setState(() {});
  }

  Future<void> _submit() async {
    final controller = widget.controller;
    FocusScope.of(context).unfocus();
    if (!controller.webhookConfigured) {
      _snack('请先在设置中配置 Webhook 地址');
      widget.onOpenSettings();
      return;
    }
    final result = await controller.submit();
    if (!mounted) return;
    if (result.success && result.entry != null) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _SuccessDialog(
          schema: controller.schema,
          entry: result.entry!,
        ),
      );
      if (!mounted) return;
      _message.clear();
      controller.clearDraft();
      setState(() {});
    } else if (result.error != null) {
      _snack(result.error!);
    }
  }

  Future<void> _pickDate(SheetSchema unused, SheetField field) async {
    final controller = widget.controller;
    final currentMs = int.tryParse(controller.values[field.id] ?? '');
    DateTime initial;
    if (currentMs != null) {
      initial = beijingFromMs(currentMs);
    } else {
      final dateId = controller.fieldIdByTitle('日期');
      final dateMs =
          dateId == null ? null : int.tryParse(controller.values[dateId] ?? '');
      initial =
          dateMs != null ? beijingFromMs(dateMs) : beijingWall(DateTime.now());
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      helpText: '选择${field.title}',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (picked == null || !mounted) return;
    controller.setDateField(
      field.id,
      beijingEpochMs(DateTime.utc(picked.year, picked.month, picked.day)),
    );
  }

  Future<void> _pickDateTime(SheetField field) async {
    final controller = widget.controller;
    final currentMs = int.tryParse(controller.values[field.id] ?? '');
    DateTime initial;
    if (currentMs != null) {
      initial = beijingFromMs(currentMs);
    } else {
      final dateId = controller.fieldIdByTitle('日期');
      final dateMs =
          dateId == null ? null : int.tryParse(controller.values[dateId] ?? '');
      final base =
          dateMs != null ? beijingFromMs(dateMs) : beijingWall(DateTime.now());
      final clock = beijingWall(DateTime.now());
      initial = DateTime.utc(
        base.year,
        base.month,
        base.day,
        clock.hour,
        clock.minute,
      );
    }
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      helpText: '选择${field.title}日期',
      cancelText: '取消',
      confirmText: '下一步',
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
      helpText: '选择${field.title}时间',
      cancelText: '取消',
      confirmText: '确定',
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (pickedTime == null || !mounted) return;
    controller.setDateTimeField(
      field.id,
      beijingEpochMs(DateTime.utc(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      )),
    );
  }

  Widget _buildInputCard(AppController c) {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              _IconBadge(
                  icon: Icons.edit_note_rounded, color: AppColors.primary),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '粘贴故障消息',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '自动识别字段，确认后写入智能表格',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _message,
            minLines: 6,
            maxLines: 12,
            onChanged: _onChanged,
            style: const TextStyle(
              fontSize: 14,
              height: 1.55,
              color: AppColors.ink,
            ),
            decoration: const InputDecoration(
              hintText:
                  '例如：\n故障时间：19：11-19：14\n故障线体：清漆外喷站\n故障现象：188号撬在入口滑移154mm\n故障原因：待排查\n临时措施：人工向前撬154mm\n长久对策：检查链条入口盖板及侧面链条漆渣',
              hintMaxLines: 8,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _pasteAndParse,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.content_paste_go_rounded, size: 19),
                    label: const Text(
                      '粘贴并解析',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: _parseNow,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                    label: const Text('解析', style: TextStyle(fontSize: 14)),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: '清空消息和解析结果',
                onPressed:
                    _message.text.isEmpty && !c.showPreview ? null : _clearAll,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  c.showPreview
                      ? Icons.check_circle_rounded
                      : Icons.lightbulb_outline_rounded,
                  size: 15,
                  color: c.showPreview ? AppColors.success : AppColors.muted,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  c.showPreview
                      ? '已识别 ${c.values.length} 个字段，请在下方核对修改后再写入'
                      : '支持“字段：内容”格式；粘贴后自动解析，修改后可再次解析',
                  style: const TextStyle(
                    fontSize: 11.8,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.sync_alt_rounded,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  c.shiftConfig.hasData
                      ? '当前班次：${c.currentShiftLabel}（${c.shiftConfig.manualShiftLabel}）'
                      : '信息连锁：未配置白晚班人员',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => showShiftSettingsDialog(context, c),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('配置', style: TextStyle(fontSize: 12.5)),
              ),
              if (c.shiftConfig.hasData)
                TextButton(
                  onPressed: () {
                    c.rotateShifts();
                    _snack('已执行一键倒班：白班/晚班人员互换');
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('一键倒班', style: TextStyle(fontSize: 12.5)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNotesCard(List<String> notes) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF0DCB2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: Color(0xFFB26A00),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final note in notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '• $note',
                      style: const TextStyle(
                        fontSize: 12.2,
                        color: Color(0xFF7A4A00),
                        height: 1.45,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1EF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF2C9C2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              size: 18,
              color: AppColors.error,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF8B2E22),
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildFieldGroups(AppController c) {
    const groups = <String, List<String>>{
      '基本信息': ['区域', '设备类型', '设备名称', '设备编号'],
      '时间与时长': ['日期', '开始时间', '结束时间', '修复时间', '停机时间', '停线时间'],
      '故障与处置': ['故障现象描述', '故障原因分析', '临时措施', '长期措施'],
      '其他信息': ['备品备件更换情况', '备品备件使用情况', '维修人员', '状态'],
      '对策跟踪': ['责任人', '计划完成日期', '实际完成日期', '延期原因', '对策确认日期', '确认人'],
    };
    const icons = <String, IconData>{
      '基本信息': Icons.info_outline_rounded,
      '时间与时长': Icons.schedule_rounded,
      '故障与处置': Icons.build_circle_outlined,
      '其他信息': Icons.more_horiz_rounded,
      '对策跟踪': Icons.task_alt_rounded,
    };
    final listedIds = <String>{};
    final panels = <Widget>[];

    for (final entry in groups.entries) {
      final fields = <SheetField>[];
      for (final title in entry.value) {
        final field = c.schema.findByTitle(title);
        if (field != null && listedIds.add(field.id)) fields.add(field);
      }
      if (fields.isEmpty) continue;
      final collapsible = entry.key == '对策跟踪';
      final expanded = !collapsible || c.countermeasuresExpanded;
      panels.add(_Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icons[entry.key], size: 18, color: AppColors.primary),
                const SizedBox(width: 7),
                Text(
                  entry.key,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (collapsible) ...[
                  const Spacer(),
                  TextButton.icon(
                    onPressed: c.toggleCountermeasuresExpanded,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                    ),
                    label: Text(
                      expanded ? '收起' : '展开',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ],
            ),
            if (expanded)
              for (final field in fields)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _FieldEditor(
                  controller: c,
                  field: field,
                  onPickDate: field.isDateOnly
                      ? () => _pickDate(c.schema, field)
                      : () => _pickDateTime(field),
                ),
              ),
          ],
        ),
      ));
    }

    final rest = c.schema.fields
        .where((field) => !listedIds.contains(field.id))
        .toList();
    if (rest.isNotEmpty) {
      panels.add(_Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.more_horiz_rounded,
                  size: 19,
                  color: AppColors.primary,
                ),
                SizedBox(width: 7),
                Text(
                  '其他字段',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            for (final field in rest)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _FieldEditor(
                  controller: c,
                  field: field,
                  onPickDate: field.isDateOnly
                      ? () => _pickDate(c.schema, field)
                      : () => _pickDateTime(field),
                ),
              ),
          ],
        ),
      ));
    }

    final spaced = <Widget>[];
    for (final panel in panels) {
      spaced.add(const SizedBox(height: 12));
      spaced.add(panel);
    }
    return spaced;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        return SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!c.webhookConfigured)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _WebhookBanner(onTap: widget.onOpenSettings),
                ),
              _buildInputCard(c),
              if (!c.showPreview) ...[
                const SizedBox(height: 16),
                const _HowItWorks(),
              ],
              if (c.showPreview) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '核对并写入',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F3EB),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '已识别 ${c.values.length} 项',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (c.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildNotesCard(c.notes),
                ],
                ..._buildFieldGroups(c),
                if (c.lastError != null && c.lastError!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildErrorCard(c.lastError!),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: c.isSubmitting ? null : _submit,
                    icon: c.isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.cloud_upload_rounded, size: 21),
                    label: Text(
                      c.isSubmitting ? '正在写入…' : '确认写入智能表格',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (!c.webhookConfigured)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: TextButton(
                      onPressed: widget.onOpenSettings,
                      child: const Text('还没有配置 Webhook？去设置'),
                    ),
                  ),
                const SizedBox(height: 10),
                const Center(
                  child: Text(
                    '日期时间按北京时间写入，时长单位为分钟',
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

const Map<String, String> _fieldHints = {
  '设备名称': '例如：输送链 3 号电机',
  '设备编号': '输入或选择设备编号',
  '故障现象描述': '发生了什么异常、涉及什么设备',
  '故障原因分析': '初步原因分析，或填写“待排查”',
  '临时措施': '现场临时处理方式',
  '长久对策': '防止问题再次发生的措施',
  '长期措施': '维持、基准、改善、培训、展开、解析、备件等措施',
  '计划完成日期': '例如：2026-01-15',
  '实际完成日期': '例如：2026-01-18',
  '延期原因': '如未按期完成，填写延期原因',
  '责任人': '选择或输入责任人',
  '对策确认日期': '例如：2026-01-20',
  '确认人': '选择或输入确认人',
};

class _FieldEditor extends StatelessWidget {
  final AppController controller;
  final SheetField field;
  final VoidCallback onPickDate;

  const _FieldEditor({
    required this.controller,
    required this.field,
    required this.onPickDate,
  });

  Widget _clearButton() {
    return IconButton(
      tooltip: '清除${field.title}',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
      icon: const Icon(Icons.close_rounded, size: 18),
      onPressed: () => controller.clearField(field.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = controller.values[field.id] ?? '';
    final choice = controller.choiceFor(field);
    if (choice != null) {
      return _ChoiceFieldEditor(
        controller: controller,
        field: field,
        config: choice,
      );
    }

    if (field.isSingleSelect) {
      if (field.options.isEmpty) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F9F8),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE3EAE8)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.block_rounded,
                  size: 18,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      field.title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '表中尚未配置可选项，暂不写入',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }

      final selected = field.options.contains(value) ? value : '';
      return InputDecorator(
        decoration: InputDecoration(
          labelText: field.title,
          contentPadding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: selected,
            isExpanded: true,
            isDense: true,
            icon: const Icon(Icons.expand_more_rounded),
            style: const TextStyle(
              fontSize: 14.2,
              color: AppColors.ink,
              fontWeight: FontWeight.w500,
            ),
            items: [
              const DropdownMenuItem<String>(
                value: '',
                child: Text(
                  '未选择（留空）',
                  style: TextStyle(color: Color(0xFF8D9D99)),
                ),
              ),
              ...field.options.map(
                (option) => DropdownMenuItem<String>(
                  value: option,
                  child: Text(option, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (selectedValue) =>
                controller.setValue(field.id, selectedValue ?? ''),
          ),
        ),
      );
    }

    if (field.isDateTime) {
      final isEmpty = value.trim().isEmpty;
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPickDate,
        child: InputDecorator(
          isEmpty: isEmpty,
          decoration: InputDecoration(
            labelText: field.title,
            prefixIcon: Icon(
              field.isDateOnly
                  ? Icons.calendar_today_rounded
                  : Icons.access_time_rounded,
              size: 19,
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 42),
            suffixIcon: isEmpty
                ? const Icon(Icons.expand_more_rounded)
                : _clearButton(),
          ),
          child: Text(
            isEmpty
                ? '点击选择${field.isDateOnly ? '日期' : '日期和时间'}'
                : displayFieldValue(field, value),
            style: isEmpty
                ? const TextStyle(fontSize: 14, color: Color(0xFF93A39F))
                : const TextStyle(
                    fontSize: 14.2,
                    color: AppColors.ink,
                    fontWeight: FontWeight.w500,
                  ),
          ),
        ),
      );
    }

    if (field.isNumber) {
      return TextFormField(
        key: ValueKey('field-${field.id}-${controller.revision}'),
        initialValue: value,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
        ],
        onChanged: (newValue) => controller.setValue(field.id, newValue),
        style: const TextStyle(fontSize: 14.2),
        decoration: InputDecoration(
          labelText: field.title,
          prefixIcon: const Icon(Icons.timer_outlined, size: 19),
          prefixIconConstraints: const BoxConstraints(minWidth: 42),
          suffixText: '分钟',
          suffixStyle: const TextStyle(
            fontSize: 12.5,
            color: AppColors.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (field.isUser) {
      return TextFormField(
        key: ValueKey('field-${field.id}-${controller.revision}'),
        initialValue: value,
        onChanged: (newValue) => controller.setValue(field.id, newValue),
        style: const TextStyle(fontSize: 14.2),
        decoration: InputDecoration(
          labelText: field.title,
          hintText: '企业微信账号或姓名，多人用逗号分隔',
          prefixIcon: const Icon(Icons.engineering_outlined, size: 20),
          prefixIconConstraints: const BoxConstraints(minWidth: 42),
        ),
      );
    }

    final multiline = const {
      '故障现象描述',
      '故障原因分析',
      '临时措施',
      '长久对策',
      '长期措施',
      '延期原因',
    }.contains(normalizeSheetTitle(field.title));
    return TextFormField(
      key: ValueKey('field-${field.id}-${controller.revision}'),
      initialValue: value,
      minLines: multiline ? 2 : 1,
      maxLines: multiline ? 4 : 1,
      keyboardType: multiline ? TextInputType.multiline : TextInputType.text,
      textInputAction:
          multiline ? TextInputAction.newline : TextInputAction.done,
      onChanged: (newValue) => controller.setValue(field.id, newValue),
      style: const TextStyle(fontSize: 14.2, height: 1.45),
      decoration: InputDecoration(
        labelText: field.title,
        hintText: _fieldHints[normalizeSheetTitle(field.title)],
        alignLabelWithHint: multiline,
      ),
    );
  }
}

Future<void> _openChoiceEditor(
  BuildContext context,
  AppController controller,
  SheetField field,
) async {
  final initial = controller.choiceFor(field);
  if (initial == null) return;
  final result = await showDialog<FieldChoiceConfig>(
    context: context,
    builder: (_) => _ChoiceEditorDialog(field: field, initial: initial),
  );
  if (result == null || !context.mounted) return;
  controller.updateChoice(field.title, result);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('“${field.title}”的选项已保存'),
        duration: const Duration(seconds: 2),
      ),
    );
}

/// 可自定义选项字段的输入控件：单选下拉或（本地允许时）多选 Chip 组。
class _ChoiceFieldEditor extends StatelessWidget {
  final AppController controller;
  final SheetField field;
  final FieldChoiceConfig config;

  const _ChoiceFieldEditor({
    required this.controller,
    required this.field,
    required this.config,
  });

  @override
  Widget build(BuildContext context) {
    final raw = controller.values[field.id] ?? '';
    final selectedSingle = config.options.contains(raw) ? raw : '';
    final selectedMulti = config.isMultiple
        ? selectedChoiceOptions(raw, config.options)
        : const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      field.title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      config.mode.label,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () => _openChoiceEditor(context, controller, field),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text('编辑选项', style: TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (config.options.isEmpty)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _openChoiceEditor(context, controller, field),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F9F8),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE3EAE8)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.add_circle_outline_rounded,
                      size: 18, color: AppColors.primary),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '还没有可选项，点击这里添加或编辑',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (config.isMultiple)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAF9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              children: [
                for (final option in config.options)
                  FilterChip(
                    label: Text(option),
                    selected: selectedMulti.contains(option),
                    onSelected: (_) =>
                        controller.toggleChoice(field.id, option),
                    showCheckmark: true,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    selectedColor: AppColors.primary.withValues(alpha: 0.14),
                    checkmarkColor: AppColors.primary,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      color: selectedMulti.contains(option)
                          ? AppColors.primaryDeep
                          : AppColors.ink,
                      fontWeight: selectedMulti.contains(option)
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
              ],
            ),
          )
        else
          InputDecorator(
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.fromLTRB(12, 6, 8, 6),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selectedSingle,
                isExpanded: true,
                isDense: true,
                icon: const Icon(Icons.expand_more_rounded),
                style: const TextStyle(
                  fontSize: 14.2,
                  color: AppColors.ink,
                  fontWeight: FontWeight.w500,
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text(
                      '未选择（留空）',
                      style: TextStyle(color: Color(0xFF8D9D99)),
                    ),
                  ),
                  ...config.options.map(
                    (option) => DropdownMenuItem<String>(
                      value: option,
                      child: Text(option, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (selected) =>
                    controller.setValue(field.id, selected ?? ''),
              ),
            ),
          ),
      ],
    );
  }
}

class _ChoiceEditorDialog extends StatefulWidget {
  final SheetField field;
  final FieldChoiceConfig initial;

  const _ChoiceEditorDialog({required this.field, required this.initial});

  @override
  State<_ChoiceEditorDialog> createState() => _ChoiceEditorDialogState();
}

class _ChoiceEditorDialogState extends State<_ChoiceEditorDialog> {
  late ChoiceMode _mode;
  late List<TextEditingController> _controllers;
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _mode = widget.initial.mode;
    _controllers = _buildControllers(widget.initial.options);
  }

  List<TextEditingController> _buildControllers(List<String> options) {
    final values = options.isEmpty ? const [''] : options;
    return values.map((e) => TextEditingController(text: e)).toList();
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _restoreSchemaOptions() {
    final old = _controllers;
    setState(() {
      _controllers = _buildControllers(widget.field.options);
      _mode = defaultChoiceMode(widget.field.type);
    });
    for (final controller in old) {
      controller.dispose();
    }
  }

  void _addOption() {
    setState(() => _controllers.add(TextEditingController()));
  }

  void _removeOption(int index) {
    final removed = _controllers.removeAt(index);
    setState(() {});
    removed.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final options = <String>[];
    final seen = <String>{};
    for (final controller in _controllers) {
      final value = controller.text.trim();
      if (value.isNotEmpty && seen.add(value)) options.add(value);
    }
    Navigator.of(context).pop(FieldChoiceConfig(mode: _mode, options: options));
  }

  @override
  Widget build(BuildContext context) {
    final canMultiple = canUseMultipleChoice(widget.field.type);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
      contentPadding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '编辑选项 · ${widget.field.title}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            '表格列类型：${widget.field.typeLabel}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.field.type == 'single_select')
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7E6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    '智能表格中这一列是单选，只能选择一个值。需要多选时，请先在智能表格里把该列改为多选，再导入表结构。',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.warning,
                      height: 1.45,
                    ),
                  ),
                ),
              if (widget.field.type == 'single_select')
                const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '选择方式',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                  SegmentedButton<ChoiceMode>(
                    segments: [
                      const ButtonSegment<ChoiceMode>(
                        value: ChoiceMode.single,
                        label: Text('单选'),
                        icon:
                            Icon(Icons.radio_button_checked_rounded, size: 16),
                      ),
                      ButtonSegment<ChoiceMode>(
                        value: ChoiceMode.multiple,
                        label: const Text('多选'),
                        icon: const Icon(Icons.checklist_rounded, size: 16),
                        enabled: canMultiple,
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (selection) {
                      setState(() => _mode = selection.first);
                    },
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
              if (!canMultiple)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    '当前列类型只允许单选。',
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ),
              const SizedBox(height: 12),
              const Text(
                '选项文字',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    for (var i = 0; i < _controllers.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextFormField(
                                key: ObjectKey(_controllers[i]),
                                controller: _controllers[i],
                                textInputAction: TextInputAction.done,
                                style: const TextStyle(fontSize: 14),
                                decoration: InputDecoration(
                                  hintText: '输入第 ${i + 1} 个选项',
                                  isDense: true,
                                ),
                                validator: (value) {
                                  final text = value?.trim() ?? '';
                                  if (text.isEmpty) return '请输入选项文字';
                                  var count = 0;
                                  for (final controller in _controllers) {
                                    if (controller.text.trim() == text) count++;
                                  }
                                  if (count > 1) return '选项不能重复';
                                  return null;
                                },
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 4, top: 4),
                              child: IconButton(
                                tooltip: '删除这个选项',
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 20),
                                onPressed: _controllers.length == 1
                                    ? null
                                    : () => _removeOption(i),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: TextButton.icon(
                          onPressed: _addOption,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('添加选项'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                '自定义选项只保存在本机，用来纠正自动填写，不会修改企业微信表格。Webhook 只接受表格对应列中已经配置的选项；如写入时提示不在预设选项里，请先在智能表格中配置该选项，再重新导入表结构。',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      actions: [
        TextButton(
          onPressed: _restoreSchemaOptions,
          child: const Text('用表格选项'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存选项')),
      ],
    );
  }
}

class _ChoiceSummaryTile extends StatelessWidget {
  final AppController controller;
  final SheetField field;

  const _ChoiceSummaryTile({required this.controller, required this.field});

  @override
  Widget build(BuildContext context) {
    final config = controller.choiceFor(field);
    if (config == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        field.title,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        config.mode.label,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  config.options.isEmpty
                      ? '还没有选项，点击“编辑”添加'
                      : config.options.join(' / '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: config.options.isEmpty
                        ? AppColors.warning
                        : AppColors.muted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => _openChoiceEditor(context, controller, field),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('编辑', style: TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}

class _WebhookBanner extends StatelessWidget {
  final VoidCallback onTap;

  const _WebhookBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF4DD),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.link_off_rounded,
                color: Color(0xFF9A6700),
                size: 22,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '还没有配置 Webhook',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF6D4A05),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '配置后才能写入智能表格，点击去设置',
                      style: TextStyle(
                        fontSize: 11.8,
                        color: Color(0xFF8A6A30),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF9A6700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  Widget _step(int number, String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(top: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFE6F3EF),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 12.2,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              _IconBadge(
                  icon: Icons.grid_view_rounded, color: AppColors.primary),
              SizedBox(width: 10),
              Text(
                '三步写入',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          _step(1, '粘贴消息', '支持“故障时间、故障线体、故障现象、故障原因”等常见字段名'),
          _step(2, '核对结果', '时间会自动换算成北京时间戳，停机时长按起止时间自动计算'),
          _step(3, '确认写入', 'Webhook 地址只保存在本机，不会写进安装包或源码'),
        ],
      ),
    );
  }
}

class _SuccessDialog extends StatelessWidget {
  final SheetSchema schema;
  final HistoryEntry entry;

  const _SuccessDialog({required this.schema, required this.entry});

  @override
  Widget build(BuildContext context) {
    final summary = summaryEntries(schema, entry.values);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      title: const Row(
        children: [
          _IconBadge(
            icon: Icons.check_rounded,
            color: AppColors.success,
            size: 42,
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              '写入成功',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '已向智能表格新增 1 条记录。',
              style: TextStyle(fontSize: 13.5, color: AppColors.muted),
            ),
            if (summary.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F8F7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final item in summary)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 80,
                              child: Text(
                                item.key,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                item.value,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              '本应用无法读回表格内容，写入结果以企业微信返回 errcode 0 为准。',
              style: TextStyle(
                fontSize: 11.8,
                color: AppColors.muted,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('继续录入'),
          ),
        ),
      ],
    );
  }
}

class HistoryPage extends StatelessWidget {
  final AppController controller;
  final ValueChanged<HistoryEntry> onReuse;

  const HistoryPage({
    super.key,
    required this.controller,
    required this.onReuse,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final history = controller.history;
        if (history.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _IconBadge(
                    icon: Icons.history_rounded,
                    color: AppColors.primary,
                    size: 56,
                  ),
                  SizedBox(height: 16),
                  Text(
                    '还没有写入记录',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 6),
                  Text(
                    '成功或失败的写入尝试都会保存在本机，\n可以一键载入后再修改写入。',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
          itemCount: history.length + 1,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '最近 ${history.length} 次写入尝试（保存在本机）',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                  ),
                ),
              );
            }
            final entry = history[index - 1];
            return _HistoryCard(
              entry: entry,
              schema: controller.schema,
              onReuse: () => onReuse(entry),
            );
          },
        );
      },
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final HistoryEntry entry;
  final SheetSchema schema;
  final VoidCallback onReuse;

  const _HistoryCard({
    required this.entry,
    required this.schema,
    required this.onReuse,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = entry.success ? AppColors.success : AppColors.error;
    final title = historyTitle(schema, entry.values);
    final subtitle = historySubtitle(schema, entry.values);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 6),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.11),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  entry.success
                      ? Icons.check_rounded
                      : Icons.error_outline_rounded,
                  size: 19,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  entry.success ? '成功' : '失败',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if (subtitle.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                subtitle,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            ),
          if (!entry.success && entry.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                entry.error!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.2,
                  color: AppColors.error,
                  height: 1.4,
                ),
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.schedule_rounded,
                  size: 14, color: AppColors.muted),
              const SizedBox(width: 4),
              Text(
                formatDateTimeMs(entry.timestampMs),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onReuse,
                icon: const Icon(Icons.replay_rounded, size: 16),
                label: const Text('载入再写入'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: AppColors.primary,
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  final AppController controller;

  const SettingsPage({super.key, required this.controller});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _urlController;
  bool _obscure = true;
  String? _urlError;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.controller.webhookUrl);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }

  void _applyUrl() {
    final text = _urlController.text.trim();
    final error = validateWebhookUrl(text);
    if (error != null) {
      setState(() => _urlError = error);
      return;
    }
    setState(() => _urlError = null);
    widget.controller.setWebhookUrl(text);
    _snack('Webhook 地址已保存');
  }

  void _clearUrl() {
    _urlController.clear();
    setState(() => _urlError = null);
    widget.controller.setWebhookUrl('');
    _snack('已清除 Webhook 地址');
  }

  Future<void> _showImportDialog() async {
    final textController = TextEditingController();
    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('导入表结构'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '粘贴从智能表格“接收外部数据”复制到的 JSON，包含字段 ID、列名、类型和可选项。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.muted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                minLines: 7,
                maxLines: 12,
                style: const TextStyle(fontSize: 12.5, height: 1.4),
                decoration: const InputDecoration(
                  hintText:
                      '{\n  "schema": {\n    "f04Gwj": {\n      "title": "日期",\n      "type": "date_time"\n    }\n  }\n}',
                  hintMaxLines: 10,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(textController.text),
            child: const Text('导入并覆盖'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (!mounted || source == null) return;
    if (source.trim().isEmpty) {
      _snack('请先粘贴表结构 JSON');
      return;
    }
    try {
      widget.controller.importSchema(source);
      _snack('表结构已更新，当前草稿已清空');
    } on FormatException catch (e) {
      final message = e.message.toString();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('导入失败'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _confirmResetSchema() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('恢复默认表结构？'),
        content: const Text('会清空当前草稿，并恢复为内置的默认表结构。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('恢复默认'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      widget.controller.resetSchema();
      _snack('已恢复默认表结构');
    }
  }

  Future<void> _exportBackup() async {
    final backup = widget.controller.backupJson();
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('导出配置备份'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              backup,
              style: const TextStyle(fontSize: 11.5, height: 1.4),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('copy'),
            child: const Text('复制到剪贴板'),
          ),
        ],
      ),
    );
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: backup));
      _snack('备份已复制到剪贴板');
    }
  }

  Future<void> _restoreBackup() async {
    String initial = '';
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      initial = data?.text ?? '';
    } catch (_) {
      initial = '';
    }
    if (!mounted) return;
    final textController = TextEditingController(text: initial);
    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('恢复配置备份'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '粘贴之前导出的备份 JSON。恢复会覆盖当前 Webhook、表结构、自定义选项、信息连锁和设备名称储存库，写入历史不会改变。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.muted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                minLines: 7,
                maxLines: 12,
                style: const TextStyle(fontSize: 12.5, height: 1.4),
                decoration: const InputDecoration(
                  hintText: '{"type":"fault_sheet_backup", ...}',
                  hintMaxLines: 3,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(textController.text),
            child: const Text('恢复并覆盖'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (!mounted || source == null) return;
    if (source.trim().isEmpty) {
      _snack('请先粘贴备份数据');
      return;
    }
    try {
      widget.controller.restoreBackup(source);
      _snack('配置已恢复');
    } catch (e) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('恢复失败'),
          content: Text(e.toString()),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
    }
  }

  Widget _statusChip(bool configured) {
    final color = configured ? AppColors.success : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        configured ? '已配置' : '未配置',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
          children: [
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const _IconBadge(
                        icon: Icons.link_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Webhook 地址',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      _statusChip(controller.webhookConfigured),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '在企业微信智能表格中打开“接收外部数据”，复制 Webhook 地址粘贴到这里。地址相当于写入凭证，请勿分享给他人。',
                    style: TextStyle(
                      fontSize: 12.3,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _urlController,
                    obscureText: _obscure,
                    maxLines: _obscure ? 1 : 3,
                    minLines: 1,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(fontSize: 13, height: 1.45),
                    decoration: InputDecoration(
                      labelText: 'Webhook 地址',
                      hintText:
                          'https://qyapi.weixin.qq.com/cgi-bin/wedoc/smartsheet/webhook?key=...',
                      errorText: _urlError,
                      errorMaxLines: 3,
                      suffixIcon: IconButton(
                        tooltip: _obscure ? '显示地址' : '隐藏地址',
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: SizedBox(
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: _applyUrl,
                            icon: const Icon(Icons.save_outlined, size: 19),
                            label: const Text(
                              '保存地址',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: _clearUrl,
                            child: const Text(
                              '清除',
                              style: TextStyle(fontSize: 14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '仅支持企业微信官方域名 qyapi.weixin.qq.com，地址只保存在本机。',
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const _IconBadge(
                        icon: Icons.backup_outlined,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '备份与恢复',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '备份包含 Webhook 地址、表结构、自定义选项、信息连锁和设备名称储存库，不包含写入历史。备份可能包含 Webhook 密钥，请妥善保管。',
                    style: TextStyle(
                      fontSize: 12.3,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: _exportBackup,
                            icon: const Icon(Icons.content_copy_rounded,
                                size: 18),
                            label: const Text(
                              '导出备份',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: _restoreBackup,
                            icon: const Icon(Icons.settings_backup_restore_rounded,
                                size: 18),
                            label: const Text(
                              '恢复备份',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const _IconBadge(
                        icon: Icons.sync_alt_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '信息连锁（白晚班与人员）',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      _statusChip(controller.shiftConfig.hasData),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '配置白班/晚班时间、维修人员名单、各区域对应人员与机运区域。解析消息时会根据设备名称/机运区域识别区域，并按故障时间对应的班次自动填充维修人员；维修人员名单与“维修人员”字段共享。',
                    style: TextStyle(
                      fontSize: 12.3,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '当前班次：${controller.currentShiftLabel}（${controller.shiftConfig.manualShiftLabel}）',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                showShiftSettingsDialog(context, controller),
                            icon: const Icon(Icons.edit_calendar_outlined,
                                size: 18),
                            label: const Text(
                              '编辑人员与区域',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: controller.rotateShifts,
                            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                            label: const Text(
                              '一键倒班',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const _IconBadge(
                        icon: Icons.storage_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '设备名称储存库',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${controller.deviceLibrary.names.length} 个名称 · ${controller.deviceLibrary.rules.length} 条规则',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '成功写入的设备名称会自动加入储存库。可编辑并启用自定义规则，支持替换内容或直接删除某些内容，下次解析时自动优化设备名称。',
                    style: TextStyle(
                      fontSize: 12.3,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          showDeviceLibraryDialog(context, controller),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text(
                        '管理储存库与替换规则',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const _IconBadge(
                        icon: Icons.table_chart_outlined,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '表结构（${controller.schema.fields.length} 个字段）',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '字段 ID、列名、类型和可选项来自智能表格。表格列有变化时，重新导入“接收外部数据”拿到的 schema。',
                    style: TextStyle(
                      fontSize: 12.3,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: _showImportDialog,
                            icon: const Icon(Icons.file_upload_outlined,
                                size: 18),
                            label: const Text(
                              '导入表结构',
                              style: TextStyle(fontSize: 13.5),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: _confirmResetSchema,
                            icon:
                                const Icon(Icons.restart_alt_rounded, size: 18),
                            label: const Text(
                              '恢复默认',
                              style: TextStyle(fontSize: 13.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                      childrenPadding: const EdgeInsets.only(bottom: 4),
                      title: const Text(
                        '查看字段定义',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      iconColor: AppColors.primary,
                      collapsedIconColor: AppColors.primary,
                      children: [
                        for (final field in controller.schema.fields)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        field.title,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF0F4F3),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        field.typeLabel,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.muted,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${field.id}${field.isSingleSelect || field.isMultiSelect ? ' · 表格选项：${field.options.isEmpty ? '未配置' : field.options.join(' / ')}' : ''}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const _IconBadge(
                        icon: Icons.tune_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '自定义选项',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '区域、设备类型、备品备件、维修人员、状态、设备编号、责任人和确认人可在这里维护单选或多选的选项。选项只保存在本机，用来纠正自动填写；Webhook 仍只接受表格对应列里已经配置的选项。',
                    style: TextStyle(
                      fontSize: 12.3,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                  for (final field in controller.schema.fields.where(
                    (field) => controller.choiceFor(field) != null,
                  ))
                    _ChoiceSummaryTile(controller: controller, field: field),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _IconBadge(
                        icon: Icons.shield_outlined,
                        color: AppColors.primary,
                      ),
                      SizedBox(width: 10),
                      Text(
                        '写入说明',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12),
                  Text(
                    '· 通过企业微信智能表格官方 Webhook 新增记录。本应用无法读回、修改或删除表格内容，成功与否以企业微信返回 errcode=0 为准。\n'
                    '· 日期和时间按北京时间写入毫秒时间戳；修复时间、停机时间、停线时间单位为分钟。\n'
                    '· Webhook、自定义表结构、自定义选项、信息连锁、设备名称储存库与写入记录只保存在这台手机本地，不会进入安装包源码。\n'
                    '· 只填写需要提交的字段，空字段不会发送，不会覆盖已有记录。',
                    style: TextStyle(
                      fontSize: 12.3,
                      color: AppColors.muted,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Center(
              child: Text(
                '故障快录 · 1.4.0',
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          ],
        );
      },
    );
  }
}
