import 'dart:convert';
import 'dart:io';

import 'package:fault_sheet/choices.dart';
import 'package:fault_sheet/models.dart';
import 'package:fault_sheet/parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late SheetSchema schema;

  setUpAll(() {
    schema = SheetSchema.fromJsonString(
      File('assets/schema.json').readAsStringSync(),
    );
  });

  // 北京时间 2026-12-21 10:24 对应的绝对时刻。
  final now = DateTime.utc(2026, 12, 21, 2, 24);

  test('解析用户真实消息并自动计算停机/停线分钟', () {
    const message = '涂装车间故障信息：\n'
        '故障时间：19：11-19：14\n'
        '故障线体：清漆外喷站\n'
        '故障现象：188号撬在入口滑移154mm\n'
        '故障原因：待排查\n'
        '临时措施：人工向前撬154mm\n'
        '长久对策：检查链条入口盖板及侧面链条漆渣';

    final outcome = parseFaultMessage(message, schema, now: now);

    expect(outcome.values['f04Gwj'], '1797696000000',
        reason: '日期应为 2026-12-20 00:00 北京时间');
    expect(outcome.values['fjIJ4G'], '清漆外喷站', reason: '故障线体的内容应写入设备名称');
    expect(outcome.values['fp2hJg'], isNull, reason: '故障线体不再写入区域');
    expect(outcome.values['faFm99'], isNull, reason: '设备类型不自动猜测');
    expect(outcome.values['fz6U8o'], '1797765060000');
    expect(outcome.values['fKafFg'], '1797765240000');
    expect(outcome.values['fUcuaX'], '3');
    expect(outcome.values['fK7zEe'], '3');
    expect(outcome.values['fA8Sm6'], '188号撬在入口滑移154mm');
    expect(outcome.values['fU0IPS'], '待排查');
    expect(outcome.values['fKWCvw'], '人工向前撬154mm');
    expect(outcome.values['fq0OTc'], '检查链条入口盖板及侧面链条漆渣');
    expect(outcome.values.containsKey('fHMspF'), isFalse);
    expect(outcome.values.containsKey('f5eg84'), isFalse);
    expect(outcome.values.containsKey('f8KZpZ'), isFalse);

    expect(
        outcome.notes.any((n) => n.contains('昨天') || n.contains('2026-12-20')),
        isTrue);
    expect(
        outcome.notes.any((n) => n.contains('停机时间未填写') && n.contains('3 分钟')),
        isTrue);
    expect(
        outcome.notes.any((n) => n.contains('停线时间未填写') && n.contains('3 分钟')),
        isTrue);
    expect(outcome.notes.any((n) => n.contains('不在') && n.contains('可选项')),
        isFalse);
  });

  test('显式日期、中文时间与手动时长优先于自动计算', () {
    const message = '故障日期：2026年12月20日\n'
        '开始时间：19点11分\n'
        '结束时间：19时14分\n'
        '故障原因：待排查\n'
        '停机时间：1小时30分钟';
    final outcome = parseFaultMessage(message, schema, now: now);

    expect(outcome.values['f04Gwj'], '1797696000000');
    expect(outcome.values['fz6U8o'], '1797765060000');
    expect(outcome.values['fKafFg'], '1797765240000');
    expect(outcome.values['fUcuaX'], '90', reason: '显式填写的停机时间应保留');
    expect(outcome.values['fK7zEe'], '3', reason: '停线时间按起止时间自动算');
    expect(outcome.notes.any((n) => n.contains('停机时间未填写')), isFalse);
    expect(outcome.notes.any((n) => n.contains('停线时间未填写')), isTrue);
    expect(outcome.notes.any((n) => n.contains('未识别到故障日期')), isFalse);
    expect(outcome.notes.any((n) => n.contains('未识别到开始时间')), isFalse);
    expect(outcome.notes.any((n) => n.contains('未识别到结束时间')), isFalse);
  });

  test('跨零点自动把结束时间落到次日，停机分钟仍正确', () {
    // 北京时间 2026-12-21 10:00
    final outcome = parseFaultMessage(
      '故障时间：23:50-00:10\n故障现象：夜间跨天测试',
      schema,
      now: DateTime.utc(2026, 12, 21, 2, 0),
    );

    expect(outcome.values['f04Gwj'], '1797696000000');
    expect(
      outcome.values['fz6U8o'],
      beijingEpochMs(DateTime.utc(2026, 12, 20, 23, 50)).toString(),
    );
    expect(
      outcome.values['fKafFg'],
      beijingEpochMs(DateTime.utc(2026, 12, 21, 0, 10)).toString(),
    );
    expect(outcome.values['fUcuaX'], '20');
    expect(outcome.notes.any((n) => n.contains('跨天')), isTrue);
  });

  test('今天下午、已过去的单时间不回溯到昨天', () {
    // 北京时间 2026-12-21 15:00
    final outcome = parseFaultMessage(
      '故障时间：10:05-10:20\n故障原因：待排查',
      schema,
      now: DateTime.utc(2026, 12, 21, 7, 0),
    );
    expect(outcome.values['f04Gwj'], '1797782400000');
    expect(
      outcome.values['fz6U8o'],
      beijingEpochMs(DateTime.utc(2026, 12, 21, 10, 5)).toString(),
    );
  });

  test('故障线体写入设备名称，不作为区域；未知设备类型仍提示', () {
    final outcome = parseFaultMessage(
      '故障线体：不存在的线体\n设备类型：另一种未知设备\n故障原因：待排查',
      schema,
      now: now,
    );
    expect(outcome.values.containsKey('fp2hJg'), isFalse);
    expect(outcome.values['fjIJ4G'], '不存在的线体');
    expect(outcome.values.containsKey('faFm99'), isFalse);
    expect(outcome.values['fU0IPS'], '待排查');
    expect(outcome.notes.any((n) => n.contains('不存在的线体')), isFalse);
    expect(
        outcome.notes.any((n) => n.contains('另一种未知设备') && n.contains('设备类型')),
        isTrue);
  });

  test('自定义单选/多选和维修人员选项参与解析，支持跨行多选', () {
    final decoded = jsonDecode(
      File('assets/schema.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final rawFields = decoded['schema'] as Map<String, dynamic>;
    (rawFields['fHMspF'] as Map<String, dynamic>)
      ..['type'] = 'multi_select'
      ..['enum'] = <String>[];
    (rawFields['f8KZpZ'] as Map<String, dynamic>)
      ..['type'] = 'multi_select'
      ..['enum'] = <String>[];
    final multiSchema = SheetSchema.fromJsonString(jsonEncode(decoded));
    final choices = <String, FieldChoiceConfig>{
      '区域': FieldChoiceConfig(mode: ChoiceMode.single, options: ['新区域']),
      '设备类型': FieldChoiceConfig(mode: ChoiceMode.single, options: ['新设备B']),
      '备品备件更换情况': FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['备用电机', '备用皮带'],
      ),
      '维修人员': FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['张三', 'lisi'],
      ),
      '状态': FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['待处理', '已完成'],
      ),
    };

    final outcome = parseFaultMessage(
      '区域：新区域\n设备类型：新设备B\n备品备件更换情况：备用电机、备用皮带\n'
      '维修人员：张三, lisi\n状态：待处理、已完成',
      multiSchema,
      now: now,
      choices: choices,
    );

    expect(outcome.values['fp2hJg'], '新区域');
    expect(outcome.values['faFm99'], '新设备B');
    expect(decodeChoiceList(outcome.values['fHMspF']!), ['备用电机', '备用皮带']);
    expect(decodeChoiceList(outcome.values['f5eg84']!), ['张三', 'lisi']);
    expect(decodeChoiceList(outcome.values['f8KZpZ']!), ['待处理', '已完成']);
    expect(outcome.notes.any((n) => n.contains('不在') && n.contains('可选项')),
        isFalse);
  });

  test('维修人员为多选列时按表格选项解析，未配置选项时也能校验', () {
    final outcome = parseFaultMessage(
      '设备名称：输送链\n维修人员：牛仔',
      schema,
      now: now,
    );
    expect(decodeChoiceList(outcome.values['f5eg84']!), ['牛仔']);

    final ignored = parseFaultMessage(
      '设备名称：输送链\n维修人员：刘总',
      schema,
      now: now,
    );
    expect(ignored.values.containsKey('f5eg84'), isFalse);
    expect(
      ignored.notes.any((n) => n.contains('刘总') && n.contains('维修人员')),
      isTrue,
    );
  });

  test('自定义选项中不存在的值被忽略并提示', () {
    final choices = <String, FieldChoiceConfig>{
      '区域': FieldChoiceConfig(mode: ChoiceMode.single, options: ['新区域']),
      '备品备件更换情况': FieldChoiceConfig(
        mode: ChoiceMode.single,
        options: ['备用电机'],
      ),
    };
    final outcome = parseFaultMessage(
      '区域：旧区域\n备品备件更换情况：备用电机、备用皮带',
      schema,
      now: now,
      choices: choices,
    );

    expect(outcome.values.containsKey('fp2hJg'), isFalse);
    expect(outcome.values.containsKey('fHMspF'), isFalse);
    expect(
      outcome.notes.any((n) => n.contains('旧区域') && n.contains('区域')),
      isTrue,
    );
    expect(
      outcome.notes.any(
        (n) => n.contains('备用电机、备用皮带') && n.contains('备品备件更换情况'),
      ),
      isTrue,
    );
  });

  test('没有“字段：内容”格式时给出明确提示而不乱写', () {
    final outcome = parseFaultMessage('188号撬在入口滑移154mm', schema, now: now);
    expect(outcome.values, isEmpty);
    expect(outcome.notes, hasLength(1));
    expect(outcome.notes.first, contains('没有识别到故障字段'));
  });

  test('空消息返回空结果', () {
    final outcome = parseFaultMessage('   ', schema, now: now);
    expect(outcome.values, isEmpty);
    expect(outcome.notes, isEmpty);
  });

  test('短横线日期和分钟简写', () {
    final outcome = parseFaultMessage(
      '故障时间：12-20 8:05-8:15\n故障现象：短日期测试\n停机时间：5\n停线时间：半小时',
      schema,
      now: now,
    );
    expect(outcome.values['f04Gwj'], '1797696000000');
    expect(
      outcome.values['fz6U8o'],
      beijingEpochMs(DateTime.utc(2026, 12, 20, 8, 5)).toString(),
    );
    expect(outcome.values['fUcuaX'], '5');
    expect(outcome.values['fK7zEe'], '30');
  });
}
