import 'dart:io';

import 'package:fault_sheet/choices.dart';
import 'package:fault_sheet/controller.dart';
import 'package:fault_sheet/models.dart';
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
    expect(controller.values['fjIJ4G'], '清漆外喷站');
    expect(controller.values['fp2hJg'], isNull);
    expect(controller.values['fUcuaX'], '3');
    expect(controller.values['fK7zEe'], '3');
    expect(controller.notes, isNotEmpty);

    final result = await controller.submit();
    expect(result.success, isTrue);
    expect(result.entry, isNotNull);
    expect(capturedUrl, _validUrl);
    expect(capturedValues!['f04Gwj'], '1797696000000');
    expect(capturedValues!['fjIJ4G'], '清漆外喷站');
    expect(capturedValues!.containsKey('fp2hJg'), isFalse);
    expect(capturedValues!['fUcuaX'], 3);
    expect(capturedValues!['fK7zEe'], 3);
    expect(capturedValues!.containsKey('faFm99'), isFalse);
    expect(capturedValues!['fz6U8o'], '1797765060000');
    expect(capturedValues!['fKafFg'], '1797765240000');
    expect(controller.history, hasLength(1));
    expect(controller.history.first.success, isTrue);
    expect(controller.history.first.values['fA8Sm6'], '188号撬在入口滑移154mm');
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
    final status = controller.schema.findById('f8KZpZ')!;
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
    expect(controller.values['f8KZpZ'], '已完成');
    expect(decodeChoiceList(controller.values['f5eg84']!), ['zhangsan', '张三']);

    controller.toggleChoice('f8KZpZ', '处理中');
    controller.toggleChoice('f5eg84', '张三');
    controller.toggleChoice('f5eg84', '李四');
    expect(controller.values['f8KZpZ'], '处理中');
    expect(decodeChoiceList(controller.values['f5eg84']!), ['zhangsan', '李四']);

    final result = await controller.submit();
    expect(result.success, isTrue);
    expect(capturedValues!['f8KZpZ'], [
      {'text': '处理中'},
    ]);
    expect(capturedValues!['f5eg84'], [
      {'text': 'zhangsan'},
      {'text': '李四'},
    ]);

    final restored = AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    expect(
      restored.choiceFor(restored.schema.findById('f8KZpZ')!)!.options,
      ['待处理', '处理中', '已完成'],
    );
    expect(
      restored.choiceFor(restored.schema.findById('f5eg84')!)!.isMultiple,
      isTrue,
    );
    restored.resetSchema();
    expect(
      restored.choiceFor(restored.schema.findById('f8KZpZ')!)!.options,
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
    expect(controller.autoFilled.contains('fUcuaX'), isTrue);
    expect(controller.autoFilled.contains('fK7zEe'), isTrue);

    controller.setValue('fUcuaX', '7');
    expect(controller.autoFilled.contains('fUcuaX'), isFalse);

    final start = int.parse(controller.values['fz6U8o']!);
    controller.setDateTimeField('fKafFg', start + 10 * 60000);
    expect(controller.values['fUcuaX'], '7', reason: '手动值不被覆盖');
    expect(controller.values['fK7zEe'], '10', reason: '自动值随结束时间重算');
  });

  test('只改日期时，起止时间整体平移相同天数', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller =
        AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    controller.parseMessage(_sampleMessage);
    final oldStart = controller.values['fz6U8o']!;
    final oldEnd = controller.values['fKafFg']!;

    controller.setDateField(
      'f04Gwj',
      beijingEpochMs(DateTime.utc(2026, 12, 21)),
    );

    expect(controller.values['f04Gwj'], '1797782400000');
    expect(
      controller.values['fz6U8o'],
      (int.parse(oldStart) + 86400000).toString(),
    );
    expect(
      controller.values['fKafFg'],
      (int.parse(oldEnd) + 86400000).toString(),
    );
    expect(controller.values['fUcuaX'], '3');
    expect(controller.values['fK7zEe'], '3');
  });

  test('清除开始时间会同时清掉自动计算的停机/停线时间', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller =
        AppController(prefs: prefs, defaultSchemaJson: schemaJson);
    controller.parseMessage(_sampleMessage);
    controller.clearField('fz6U8o');
    expect(controller.values.containsKey('fz6U8o'), isFalse);
    expect(controller.values.containsKey('fUcuaX'), isFalse);
    expect(controller.values.containsKey('fK7zEe'), isFalse);
  });
}
