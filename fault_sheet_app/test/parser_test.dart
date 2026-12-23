import 'dart:convert';
import 'dart:io';

import 'package:fault_sheet/choices.dart';
import 'package:fault_sheet/models.dart';
import 'package:fault_sheet/parser.dart';
import 'package:fault_sheet/shift.dart';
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

    expect(outcome.values['fBKjkW'], '1797696000000',
        reason: '日期应为 2026-12-20 00:00 北京时间');
    expect(outcome.values['fCUAWc'], '清漆外喷站', reason: '故障线体的内容应写入设备名称');
    expect(outcome.values['fBhEHU'], isNull, reason: '故障线体不再写入区域');
    expect(outcome.values['fGqkwR'], isNull, reason: '设备类型不自动猜测');
    expect(outcome.values['fJPJje'], '1797765060000');
    expect(outcome.values['fPWb1z'], '1797765240000');
    expect(outcome.values['fQVeJE'], '3');
    expect(outcome.values['fQlpKs'], '3');
    expect(outcome.values['fRKw80'], '3');
    expect(outcome.values['fTY0nG'], '188号撬在入口滑移154mm');
    expect(outcome.values['fTZk6G'], '待排查');
    expect(outcome.values['fUXQiH'], '人工向前撬154mm');
    expect(outcome.values['fdjL4d'], '检查链条入口盖板及侧面链条漆渣');
    expect(outcome.values['faM2T1'], '无');
    expect(outcome.values.containsKey('fcqMNx'), isFalse);
    expect(outcome.values['fd4V9V'], '进行中');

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

    expect(outcome.values['fBKjkW'], '1797696000000');
    expect(outcome.values['fJPJje'], '1797765060000');
    expect(outcome.values['fPWb1z'], '1797765240000');
    expect(outcome.values['fQVeJE'], '3', reason: '修复时间按起止时间自动算');
    expect(outcome.values['fQlpKs'], '90', reason: '显式填写的停机时间应保留');
    expect(outcome.values['fRKw80'], '3', reason: '停线时间按起止时间自动算');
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

    expect(outcome.values['fBKjkW'], '1797696000000');
    expect(
      outcome.values['fJPJje'],
      beijingEpochMs(DateTime.utc(2026, 12, 20, 23, 50)).toString(),
    );
    expect(
      outcome.values['fPWb1z'],
      beijingEpochMs(DateTime.utc(2026, 12, 21, 0, 10)).toString(),
    );
    expect(outcome.values['fQlpKs'], '20');
    expect(outcome.notes.any((n) => n.contains('跨天')), isTrue);
  });

  test('今天下午、已过去的单时间不回溯到昨天', () {
    // 北京时间 2026-12-21 15:00
    final outcome = parseFaultMessage(
      '故障时间：10:05-10:20\n故障原因：待排查',
      schema,
      now: DateTime.utc(2026, 12, 21, 7, 0),
    );
    expect(outcome.values['fBKjkW'], '1797782400000');
    expect(
      outcome.values['fJPJje'],
      beijingEpochMs(DateTime.utc(2026, 12, 21, 10, 5)).toString(),
    );
  });

  test('故障线体写入设备名称，不作为区域；未知设备类型仍提示', () {
    final outcome = parseFaultMessage(
      '故障线体：不存在的线体\n设备类型：另一种未知设备\n故障原因：待排查',
      schema,
      now: now,
    );
    expect(outcome.values.containsKey('fBhEHU'), isFalse);
    expect(outcome.values['fCUAWc'], '不存在的线体');
    expect(outcome.values.containsKey('fGqkwR'), isFalse);
    expect(outcome.values['fTZk6G'], '待排查');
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
    (rawFields['faM2T1'] as Map<String, dynamic>)
      ..['type'] = 'multi_select'
      ..['enum'] = <String>[];
    (rawFields['fd4V9V'] as Map<String, dynamic>)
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

    expect(outcome.values['fBhEHU'], '新区域');
    expect(outcome.values['fGqkwR'], '新设备B');
    expect(decodeChoiceList(outcome.values['faM2T1']!), ['备用电机', '备用皮带']);
    expect(decodeChoiceList(outcome.values['fcqMNx']!), ['张三', 'lisi']);
    expect(decodeChoiceList(outcome.values['fd4V9V']!), ['待处理', '已完成']);
    expect(outcome.notes.any((n) => n.contains('不在') && n.contains('可选项')),
        isFalse);
  });

  test('维修人员为多选列时按表格选项解析，未配置选项时也能校验', () {
    final decoded = jsonDecode(
      File('assets/schema.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final rawFields = decoded['schema'] as Map<String, dynamic>;
    (rawFields['fcqMNx'] as Map<String, dynamic>)['enum'] = <String>['牛仔'];
    final memberSchema = SheetSchema.fromJsonString(jsonEncode(decoded));

    final outcome = parseFaultMessage(
      '设备名称：输送链\n维修人员：牛仔',
      memberSchema,
      now: now,
    );
    expect(decodeChoiceList(outcome.values['fcqMNx']!), ['牛仔']);

    final ignored = parseFaultMessage(
      '设备名称：输送链\n维修人员：刘总',
      memberSchema,
      now: now,
    );
    expect(ignored.values.containsKey('fcqMNx'), isFalse);
    expect(
      ignored.notes.any((n) => n.contains('刘总') && n.contains('维修人员')),
      isTrue,
    );
  });

  test('表头换行、min 后缀和长期措施标题能正确匹配', () {
    expect(schema.findByTitle('修复时间')?.id, 'fQVeJE');
    expect(schema.findByTitle('停机时间')?.id, 'fQlpKs');
    expect(schema.findByTitle('停线时间')?.id, 'fRKw80');
    expect(schema.findByTitle('长期措施')?.id, 'fdjL4d');
    expect(schema.findByTitle('计划完成日期')?.id, 'ffyK0U');
  });

  test('新增字段与修复时间参与解析，未配置选项的列会提示', () {
    final outcome = parseFaultMessage(
      '故障日期：2026-12-20\n'
      '开始时间：10:00\n'
      '结束时间：10:30\n'
      '修复时间：25\n'
      '设备名称：输送链\n'
      '设备编号：EQ-01\n'
      '责任人：刘瀚文\n'
      '计划完成日期：2026-01-15\n'
      '实际完成日期：2026-01-18\n'
      '延期原因：等备件\n'
      '对策确认日期：2026-01-20\n'
      '确认人：张三\n'
      '长期措施：更换轴承',
      schema,
      now: now,
    );

    expect(outcome.values['fQVeJE'], '25', reason: '显式修复时间应保留');
    expect(outcome.values['fQlpKs'], '30', reason: '停机时间自动计算');
    expect(outcome.values['fRKw80'], '30', reason: '停线时间自动计算');
    expect(outcome.values['fCUAWc'], '输送链');
    expect(outcome.values['foUDbb'], '刘瀚文');
    expect(outcome.values['ffyK0U'], '2026-01-15');
    expect(outcome.values['fkUH3H'], '2026-01-18');
    expect(outcome.values['fmzTvy'], '等备件');
    expect(outcome.values['fvnLDb'], '2026-01-20');
    expect(outcome.values['fdjL4d'], '更换轴承');
    expect(outcome.values.containsKey('fFwAmL'), isFalse);
    expect(outcome.values.containsKey('fwWfku'), isFalse);
    expect(
      outcome.notes.any((n) => n.contains('设备编号') && n.contains('EQ-01')),
      isTrue,
    );
    expect(
      outcome.notes.any((n) => n.contains('确认人') && n.contains('没有可选项')),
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

    expect(outcome.values.containsKey('fBhEHU'), isFalse);
    expect(outcome.values.containsKey('faM2T1'), isFalse);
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
    expect(outcome.values['fBKjkW'], '1797696000000');
    expect(
      outcome.values['fJPJje'],
      beijingEpochMs(DateTime.utc(2026, 12, 20, 8, 5)).toString(),
    );
    expect(outcome.values['fQlpKs'], '5');
    expect(outcome.values['fRKw80'], '30');
  });

  test('解析设备名称时把短横线替换为下划线', () {
    final outcome = parseFaultMessage(
      '故障线体：面漆线-机器人-01\n故障现象：测试',
      schema,
      now: now,
    );
    expect(outcome.values['fCUAWc'], '面漆线_机器人_01');
  });

  test('设备名称储存库和启用的替换规则自动优化解析结果', () {
    final library = DeviceNameLibrary(
      names: ['面漆线_机器人_01'],
      rules: [
        DeviceNameRule(from: '输送链', to: '面漆线'),
        DeviceNameRule(from: '不应生效', to: '错误', enabled: false),
      ],
    );
    final outcome = parseFaultMessage(
      '故障线体：输送链-机器人-01\n故障现象：测试',
      schema,
      now: now,
      deviceLibrary: library,
    );
    expect(outcome.values['fCUAWc'], '面漆线_机器人_01');
  });

  test('信息连锁按设备名称识别区域并填充当前班次人员', () {
    final config = ShiftChainConfig(
      personnel: ['张三', '李四'],
      assignments: {
        '面漆线': RegionShiftAssignment(day: ['张三'], night: ['李四']),
      },
    );
    final dayOutcome = parseFaultMessage(
      '故障线体：面漆线-机器人\n故障现象：测试',
      schema,
      now: now, // 北京时间 10:24，白班
      shiftConfig: config,
    );
    expect(dayOutcome.values['fCUAWc'], '面漆线_机器人');
    expect(dayOutcome.values['fBhEHU'], '面漆线');
    expect(decodeChoiceList(dayOutcome.values['fcqMNx']!), ['张三']);

    final nightOutcome = parseFaultMessage(
      '故障线体：面漆线-机器人\n故障现象：测试',
      schema,
      now: DateTime.utc(2026, 12, 21, 14, 0), // 北京时间 22:00，晚班
      shiftConfig: config,
    );
    expect(nightOutcome.values['fBhEHU'], '面漆线');
    expect(decodeChoiceList(nightOutcome.values['fcqMNx']!), ['李四']);
  });

  test('信息连锁支持机运区域配对，并按故障时间对应班次填充人员', () {
    final config = ShiftChainConfig(
      personnel: ['张三', '李四'],
      assignments: {
        '面漆线': RegionShiftAssignment(
          day: ['张三'],
          night: ['李四'],
          mechanicalAreas: ['机运线'],
        ),
      },
    );
    final outcome = parseFaultMessage(
      '故障时间：21:00-22:00\n'
      '故障线体：机运线-机器人\n'
      '故障现象：测试',
      schema,
      now: now, // 当前时间是白班，但故障开始时间是 21:00 晚班
      shiftConfig: config,
    );
    expect(outcome.values['fCUAWc'], '机运线_机器人');
    expect(outcome.values['fBhEHU'], '面漆线');
    expect(decodeChoiceList(outcome.values['fcqMNx']!), ['李四']);
  });
}
