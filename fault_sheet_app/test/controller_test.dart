import 'dart:io';

import 'package:fault_sheet/choices.dart';
import 'package:fault_sheet/controller.dart';
import 'package:fault_sheet/models.dart';
import 'package:fault_sheet/shift.dart';
import 'package:fault_sheet/webhook.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _validUrl =
    'https://qyapi.weixin.qq.com/cgi-bin/wedoc/smartsheet/webhook?key=test-key-for-unit-test';

const String _sampleMessage = '故障日期：2026-12-20\n'
    '故障时间：19:11-19:14\n'
    '故障线体：清漆外喷站\n'
    '故障现象：188号撬在入口滑移154mm\n'
    '故障原因：待排查\n'
    '临时措施：人工向前撬154mm\n'
    '长久对策：检查链条入口盖板及侧面链条漆渣';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final schemaJson = File('assets/schema.json').readAsStringSync();

  test('解析 → 保存地址 → 提交成功，并记录历史与字段草稿', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    String? capturedUrl;
    Map<String, dynamic>? capturedValues;
    final controller = AppController(
      prefs: prefs,
      defaultSchemaJson: schemaJson,
      sender: (
          {required String webhookUrl,
          required Map<String, dynamic> values}) async {
        capturedUrl = webhookUrl;
        capturedValues = values;
        return const WebhookResponse(errcode: 0, errmsg: 'ok', raw: {});
      },
    );

    controller.setWebhookUrl(_validUrl);
    controller.parseMessage(_sampleMessage);
    expect(controller.showPreview, isTrue);
    expect(controller.values['fCUAWc'], '清漆外喷站');
    expect(controller.values['fBhEHU'], isNull);
    expect(controller.values['fQlpKs'], '3');
    expect(controller.values['fRKw80'], '3');
    expect(controller.notes, isNotEmpty);

    final result = await controller.submit();
    expect(result.success, isTrue);
    expect(result.entry, isNotNull);
    expect(capturedUrl, _validUrl);
    expect(capturedValues!['fBKjkW'], '1797696000000');
    expect(capturedValues!['fCUAWc'], '清漆外喷站');
    expect(capturedValues!.containsKey('fBhEHU'), isFalse);
    expect(capturedValues!['fQlpKs'], 3);
    expect(capturedValues!['fRKw80'], 3);
    expect(capturedValues!.containsKey('fGqkwR'), isFalse);
    expect(capturedValues!['fJPJje'], '1797765060000');
    expect(capturedValues!['fPWb1z'], '1797765240000');
    expect(controller.history, hasLength(1));
    expect(controller.history.first.success, isTrue);
    expect(controller.history.first.values['fTY0nG'], '188号撬在入口滑移154mm');
    expect(controller.isSubmitting, isFalse);

    final restored = AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    expect(restored.webhookUrl, _validUrl);
    expect(restored.history, hasLength(1));
    expect(restored.history.first.success, isTrue);
  });

  test('业务 errcode 非 0 时保留错误、记录失败历史，不误报成功', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller = AppController(
      prefs: prefs,
      defaultSchemaJson: schemaJson,
      sender: (
          {required String webhookUrl,
          required Map<String, dynamic> values}) async {
        return const WebhookResponse(
          errcode: 2023010,
          errmsg: 'invalid single select value',
          raw: {},
        );
      },
    );
    controller.setWebhookUrl(_validUrl);
    controller.parseMessage(_sampleMessage);
    final result = await controller.submit();
    expect(result.success, isFalse);
    expect(result.error, contains('智能表格预设的选项里'));
    expect(controller.lastError, contains('智能表格预设的选项里'));
    expect(controller.history, hasLength(1));
    expect(controller.history.first.success, isFalse);
    expect(controller.history.first.errcode, 2023010);
    expect(controller.isSubmitting, isFalse);
  });

  test('自定义选项保存并用于解析、选择、提交，重启后仍保留', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic>? capturedValues;
    final controller = AppController(
      prefs: prefs,
      defaultSchemaJson: schemaJson,
      sender: (
          {required String webhookUrl,
          required Map<String, dynamic> values}) async {
        capturedValues = values;
        return const WebhookResponse(errcode: 0, errmsg: 'ok', raw: {});
      },
    );
    controller.setWebhookUrl(_validUrl);
    controller.updateChoice(
      '状态',
      FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['待处理', '处理中', '已完成'],
      ),
    );
    final status = controller.schema.findById('fd4V9V')!;
    expect(
      controller.choiceFor(status)!.isMultiple,
      isFalse,
      reason: '智能表格的列是单选时，自定义配置自动降为单选',
    );
    controller.updateChoice(
      '维修人员',
      FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['zhangsan', '张三', '李四'],
      ),
    );
    controller.parseMessage(
      '故障线体：清漆外喷站\n状态：已完成\n维修人员：zhangsan、张三',
    );
    expect(controller.values['fd4V9V'], '已完成');
    expect(decodeChoiceList(controller.values['fcqMNx']!), ['zhangsan', '张三']);

    controller.toggleChoice('fd4V9V', '处理中');
    controller.toggleChoice('fcqMNx', '张三');
    controller.toggleChoice('fcqMNx', '李四');
    expect(controller.values['fd4V9V'], '处理中');
    expect(decodeChoiceList(controller.values['fcqMNx']!), ['zhangsan', '李四']);

    final result = await controller.submit();
    expect(result.success, isTrue);
    expect(capturedValues!['fd4V9V'], [
      {'text': '处理中'},
    ]);
    expect(capturedValues!['fcqMNx'], [
      {'text': 'zhangsan'},
      {'text': '李四'},
    ]);

    final restored = AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    expect(
      restored.choiceFor(restored.schema.findById('fd4V9V')!)!.options,
      ['待处理', '处理中', '已完成'],
    );
    expect(
      restored.choiceFor(restored.schema.findById('fcqMNx')!)!.isMultiple,
      isTrue,
    );
    restored.resetSchema();
    expect(
      restored.choiceFor(restored.schema.findById('fd4V9V')!)!.options,
      ['待处理', '处理中', '已完成'],
      reason: '恢复默认表结构不会丢失自定义选项',
    );
    expect(
      () => restored.updateChoice(
        '状态',
        FieldChoiceConfig(mode: ChoiceMode.single, options: const []),
      ),
      throwsArgumentError,
    );
  });

  test('网络异常转为可读错误并记录失败历史', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller = AppController(
      prefs: prefs,
      defaultSchemaJson: schemaJson,
      sender: (
          {required String webhookUrl,
          required Map<String, dynamic> values}) async {
        throw const WebhookException('无法连接企业微信，请检查网络后重试');
      },
    );
    controller.setWebhookUrl(_validUrl);
    controller.parseMessage(_sampleMessage);
    final result = await controller.submit();
    expect(result.success, isFalse);
    expect(result.error, contains('无法连接企业微信'));
    expect(controller.history, hasLength(1));
    expect(controller.history.first.success, isFalse);
    expect(controller.history.first.error, contains('无法连接企业微信'));
  });

  test('Webhook 地址不合法时不发请求、不记录历史', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var called = false;
    final controller = AppController(
      prefs: prefs,
      defaultSchemaJson: schemaJson,
      sender: (
          {required String webhookUrl,
          required Map<String, dynamic> values}) async {
        called = true;
        return const WebhookResponse(errcode: 0, errmsg: 'ok', raw: {});
      },
    );
    controller.setWebhookUrl('https://evil.example.com/hook?key=x');
    controller.parseMessage(_sampleMessage);
    expect(controller.webhookConfigured, isFalse);
    final result = await controller.submit();
    expect(result.success, isFalse);
    expect(result.error, contains('官方'));
    expect(called, isFalse);
    expect(controller.history, isEmpty);
  });

  test('手动改过的停机时间在调整起止时间后仍保留，自动值会重算', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller =
        AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    controller.parseMessage(_sampleMessage);
    expect(controller.autoFilled.contains('fQlpKs'), isTrue);
    expect(controller.autoFilled.contains('fRKw80'), isTrue);

    controller.setValue('fQlpKs', '7');
    expect(controller.autoFilled.contains('fQlpKs'), isFalse);

    final start = int.parse(controller.values['fJPJje']!);
    controller.setDateTimeField('fPWb1z', start + 10 * 60000);
    expect(controller.values['fQlpKs'], '7', reason: '手动值不被覆盖');
    expect(controller.values['fRKw80'], '10', reason: '自动值随结束时间重算');
  });

  test('只改日期时，起止时间整体平移相同天数', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller =
        AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    controller.parseMessage(_sampleMessage);
    final oldStart = controller.values['fJPJje']!;
    final oldEnd = controller.values['fPWb1z']!;

    controller.setDateField(
      'fBKjkW',
      beijingEpochMs(DateTime.utc(2026, 12, 21)),
    );

    expect(controller.values['fBKjkW'], '1797782400000');
    expect(
      controller.values['fJPJje'],
      (int.parse(oldStart) + 86400000).toString(),
    );
    expect(
      controller.values['fPWb1z'],
      (int.parse(oldEnd) + 86400000).toString(),
    );
    expect(controller.values['fQlpKs'], '3');
    expect(controller.values['fRKw80'], '3');
  });

  test('清除开始时间会同时清掉自动计算的停机/停线时间', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller =
        AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    controller.parseMessage(_sampleMessage);
    controller.clearField('fJPJje');
    expect(controller.values.containsKey('fJPJje'), isFalse);
    expect(controller.values.containsKey('fQlpKs'), isFalse);
    expect(controller.values.containsKey('fRKw80'), isFalse);
  });

  test('信息连锁人员名单与维修人员选项共用同一份名单', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller =
        AppController(prefs: prefs, defaultSchemaJson: schemaJson);

    controller.updateChoice(
      '维修人员',
      FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['张三', '李四'],
      ),
    );
    expect(controller.shiftConfig.personnel, ['张三', '李四']);

    final config = controller.shiftConfig.copy();
    config.personnel.add('王五');
    controller.setShiftConfig(config);
    expect(
      controller.choiceFor(controller.schema.findById('fcqMNx')!)!.options,
      ['张三', '李四', '王五'],
    );

    final restored =
        AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    expect(restored.shiftConfig.personnel, ['张三', '李四', '王五']);
    expect(
      restored.choiceFor(restored.schema.findById('fcqMNx')!)!.options,
      ['张三', '李四', '王五'],
    );
  });

  test('设置配置可以导出备份并恢复', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller =
        AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    controller.setWebhookUrl(_validUrl);
    controller.updateChoice(
      '区域',
      FieldChoiceConfig(
        mode: ChoiceMode.single,
        options: ['区域A', '区域B'],
      ),
    );
    controller.updateChoice(
      '维修人员',
      FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['张三'],
      ),
    );
    controller.addDeviceName('面漆线_机器人');
    controller.addDeviceRule(
      DeviceNameRule(from: '旧内容', to: '', remove: true),
    );
    controller.setShiftConfig(ShiftChainConfig(
      dayStartMinutes: 7 * 60,
      nightStartMinutes: 19 * 60,
      personnel: ['张三'],
      assignments: {
        '区域A': RegionShiftAssignment(
          day: ['张三'],
          mechanicalAreas: ['机运A'],
        ),
      },
    ));

    final backup = controller.backupJson();
    expect(backup, contains('fault_sheet_backup'));

    SharedPreferences.setMockInitialValues({});
    final prefs2 = await SharedPreferences.getInstance();
    final restored =
        AppController(prefs: prefs2, defaultSchemaJson: schemaJson);
    restored.restoreBackup(backup);

    expect(restored.webhookUrl, _validUrl);
    expect(
      restored.choiceFor(restored.schema.findById('fBhEHU')!)!.options,
      ['区域A', '区域B'],
    );
    expect(restored.shiftConfig.dayStartMinutes, 7 * 60);
    expect(restored.shiftConfig.personnel, ['张三']);
    expect(
      restored.shiftConfig.assignments['区域A']?.mechanicalAreas,
      ['机运A'],
    );
    expect(restored.deviceLibrary.names, contains('面漆线_机器人'));
    expect(restored.deviceLibrary.rules, hasLength(1));
    expect(restored.deviceLibrary.rules.first.remove, isTrue);
  });
}
