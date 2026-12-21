import 'dart:convert';
import 'dart:io';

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
      'f5eg84': 'zhangsan, 张三',
      'fq0OTc': '检查链条入口盖板及侧面链条漆渣',
      'f8KZpZ': '  ',
    });

    expect(values['f04Gwj'], isA<String>());
    expect(values['f04Gwj'], '1797696000000');
    expect(values['fp2hJg'], [{'text': '清漆外喷站'}]);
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
      {'user_id': 'zhangsan'},
      '张三',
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
    expect(jsonDecode(utf8.decode(encodeRequestBody(schema, {'fUcuaX': '3'}))), {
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

  test('数字、日期格式无效会阻止写入', () {
    expect(
      () => buildRecordValues(schema, {'fUcuaX': '三分钟'}),
      throwsA(isA<PayloadException>().having((e) => e.message, 'message', contains('停机时间'))),
    );
    expect(
      () => buildRecordValues(schema, {'fz6U8o': '2026-12-20 19:11'}),
      throwsA(isA<PayloadException>().having((e) => e.message, 'message', contains('开始时间'))),
    );
  });

  test('没有内容或字段已不存在时阻止写入', () {
    expect(() => buildRecordValues(schema, {}), throwsA(isA<PayloadException>()));
    expect(
      () => buildRecordValues(schema, {'not_a_field': 'x'}),
      throwsA(isA<PayloadException>().having((e) => e.message, 'message', contains('重新解析'))),
    );
  });

  test('从导入的 schema 解析后仍能反序列化出相同字段', () {
    final restored = SheetSchema.fromJsonString(schema.toJsonString());
    expect(restored.fields.length, schema.fields.length);
    expect(restored.findByTitle('区域')?.options, ['清漆外喷站', '测试文本']);
    expect(restored.findById('f04Gwj')?.title, '日期');
  });
}
