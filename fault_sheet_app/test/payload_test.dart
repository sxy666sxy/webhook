import 'dart:convert';
import 'dart:io';

import 'package:fault_sheet/choices.dart';
import 'package:fault_sheet/models.dart';
import 'package:fault_sheet/payload.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late SheetSchema schema;

  setUpAll(() {
    schema = SheetSchema.fromJsonString(
      File('assets/schema.json').readAsStringSync(),
    );
  });

  test('字段值转换为企业微信 Webhook 要求的类型', () {
    final values = buildRecordValues(schema, {
      'f04Gwj': '1797696000000',
      'fp2hJg': '清漆外喷站',
      'faFm99': '',
      'fz6U8o': '1797765060000',
      'fKafFg': '1797765240000',
      'fUcuaX': '3',
      'fK7zEe': '3.5',
      'fA8Sm6': '188号撬在入口滑移154mm',
      'fU0IPS': '待排查',
      'fKWCvw': '人工向前撬154mm',
      'f5eg84': '牛仔',
      'fq0OTc': '检查链条入口盖板及侧面链条漆渣',
      'f8KZpZ': '  ',
    });

    expect(values['f04Gwj'], isA<String>());
    expect(values['f04Gwj'], '1797696000000');
    expect(values['fp2hJg'], [
      {'text': '清漆外喷站'}
    ]);
    expect(values.containsKey('faFm99'), isFalse, reason: '空字段不发送');
    expect(values['fz6U8o'], '1797765060000');
    expect(values['fKafFg'], '1797765240000');
    expect(values['fUcuaX'], 3);
    expect(values['fUcuaX'], isA<int>());
    expect(values['fK7zEe'], 3.5);
    expect(values['fA8Sm6'], '188号撬在入口滑移154mm');
    expect(values['fU0IPS'], '待排查');
    expect(values['fKWCvw'], '人工向前撬154mm');
    expect(values['f5eg84'], [
      {'text': '牛仔'},
    ]);
    expect(values['fq0OTc'], '检查链条入口盖板及侧面链条漆渣');
    expect(values.containsKey('f8KZpZ'), isFalse);
  });

  test('完整请求体形如 add_records[0].values', () {
    final body = buildRequestBody(schema, {
      'fp2hJg': '清漆外喷站',
      'fUcuaX': '3',
    });
    expect(body.keys, ['add_records']);
    final records = body['add_records'] as List;
    expect(records, hasLength(1));
    expect((records.first as Map)['values'], {
      'fp2hJg': [
        {'text': '清漆外喷站'},
      ],
      'fUcuaX': 3,
    });
    expect(
        jsonDecode(utf8.decode(encodeRequestBody(schema, {'fUcuaX': '3'}))), {
      'add_records': [
        {
          'values': {'fUcuaX': 3},
        },
      ],
    });
  });

  test('单选值不在可选项中会阻止写入并说明字段', () {
    expect(
      () => buildRecordValues(schema, {'fp2hJg': '未知线体'}),
      throwsA(isA<PayloadException>().having(
        (e) => e.message,
        'message',
        allOf(contains('区域'), contains('不在表格预留的选项中')),
      )),
    );
  });

  test('自定义选项可覆盖空的表格选项，多选转为 text 数组并校验取值', () {
    const customSchema = SheetSchema([
      SheetField(id: 'status', title: '状态', type: 'single_select'),
      SheetField(id: 'spares', title: '备品备件更换情况', type: 'multi_select'),
    ]);
    final choices = <String, FieldChoiceConfig>{
      '状态': FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['待处理', '处理中', '已完成'],
      ),
      '备品备件更换情况': FieldChoiceConfig(
        mode: ChoiceMode.multiple,
        options: ['备用电机', '备用皮带'],
      ),
    };

    final values = buildRecordValues(
      customSchema,
      {
        'status': '处理中',
        'spares': encodeChoiceList(['备用电机', '备用皮带']),
      },
      choices: choices,
    );
    expect(values['status'], [
      {'text': '处理中'},
    ]);
    expect(values['spares'], [
      {'text': '备用电机'},
      {'text': '备用皮带'},
    ]);
    expect(
      () => buildRecordValues(
        customSchema,
        {
          'spares': encodeChoiceList(['备用电机', '未知备件'])
        },
        choices: choices,
      ),
      throwsA(
        isA<PayloadException>().having(
          (e) => e.message,
          'message',
          allOf(contains('备品备件更换情况'), contains('未知备件'), contains('不在自定义选项中')),
        ),
      ),
    );
    expect(
      () => buildRecordValues(
        customSchema,
        {
          'status': encodeChoiceList(['待处理', '已完成'])
        },
        choices: choices,
      ),
      throwsA(
        isA<PayloadException>().having(
          (e) => e.message,
          'message',
          allOf(contains('状态'), contains('智能表格中是单选列')),
        ),
      ),
    );
    expect(
      () => buildRecordValues(
        customSchema,
        {'status': '处理中'},
        choices: {
          '状态': FieldChoiceConfig(mode: ChoiceMode.single, options: const []),
        },
      ),
      throwsA(
        isA<PayloadException>().having(
          (e) => e.message,
          'message',
          allOf(contains('状态'), contains('还没有自定义选项')),
        ),
      ),
    );
  });

  test('自定义维修人员选项可以是多个账号或中文姓名', () {
    const userSchema = SheetSchema([
      SheetField(id: 'owners', title: '维修人员', type: 'user'),
    ]);
    final values = buildRecordValues(
      userSchema,
      {'owners': 'zhangsan、张三'},
      choices: {
        '维修人员': FieldChoiceConfig(
          mode: ChoiceMode.multiple,
          options: ['zhangsan', '张三'],
        ),
      },
    );
    expect(values['owners'], [
      {'user_id': 'zhangsan'},
      '张三',
    ]);
    expect(
      () => buildRecordValues(
        userSchema,
        {'owners': '张三、李四'},
        choices: {
          '维修人员': FieldChoiceConfig(
            mode: ChoiceMode.multiple,
            options: ['zhangsan', '张三'],
          ),
        },
      ),
      throwsA(
        isA<PayloadException>().having(
          (e) => e.message,
          'message',
          allOf(contains('维修人员'), contains('李四'), contains('不在自定义选项中')),
        ),
      ),
    );
  });

  test('数字、日期格式无效会阻止写入', () {
    expect(
      () => buildRecordValues(schema, {'fUcuaX': '三分钟'}),
      throwsA(isA<PayloadException>()
          .having((e) => e.message, 'message', contains('停机时间'))),
    );
    expect(
      () => buildRecordValues(schema, {'fz6U8o': '2026-12-20 19:11'}),
      throwsA(isA<PayloadException>()
          .having((e) => e.message, 'message', contains('开始时间'))),
    );
  });

  test('没有内容或字段已不存在时阻止写入', () {
    expect(
        () => buildRecordValues(schema, {}), throwsA(isA<PayloadException>()));
    expect(
      () => buildRecordValues(schema, {'not_a_field': 'x'}),
      throwsA(isA<PayloadException>()
          .having((e) => e.message, 'message', contains('重新解析'))),
    );
  });

  test('从导入的 schema 解析后仍能反序列化出相同字段', () {
    final restored = SheetSchema.fromJsonString(schema.toJsonString());
    expect(restored.fields.length, schema.fields.length);
    expect(restored.findByTitle('区域')?.options,
        ['清漆外喷站', '测试文本', '面漆线', '前处理线']);
    expect(restored.findById('f04Gwj')?.title, '日期');
  });

  test('多选列的选项可以随 schema 导出并再次导入', () {
    const multi = SheetSchema([
      SheetField(
        id: 'spares',
        title: '备品备件更换情况',
        type: 'multi_select',
        options: ['备用电机', '备用皮带'],
      ),
    ]);
    final restored = SheetSchema.fromJsonString(multi.toJsonString());
    expect(restored.findById('spares')?.isMultiSelect, isTrue);
    expect(restored.findById('spares')?.options, ['备用电机', '备用皮带']);
    expect(restored.findById('spares')?.typeLabel, '多选');
  });

  test('multiple_select 列类型按多选编码并支持导出导入', () {
    const multiple = SheetSchema([
      SheetField(
        id: 'owners',
        title: '维修人员',
        type: 'multiple_select',
        options: ['牛仔'],
      ),
    ]);
    final values = buildRecordValues(multiple, {'owners': '牛仔'});
    expect(values['owners'], [
      {'text': '牛仔'},
    ]);
    final restored = SheetSchema.fromJsonString(multiple.toJsonString());
    expect(restored.findById('owners')?.isMultiSelect, isTrue);
    expect(restored.findById('owners')?.typeLabel, '多选');
    expect(restored.findById('owners')?.options, ['牛仔']);
  });
}
