import 'package:fault_sheet/choices.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('自定义选项配置会去空白、去重并按列类型纠正选择方式', () {
    final config = FieldChoiceConfig(
      mode: ChoiceMode.multiple,
      options: [' 待处理 ', '', '已完成', '待处理'],
    );
    expect(config.options, ['待处理', '已完成']);
    expect(config.isMultiple, isTrue);
    expect(config.toJson(), {
      'mode': 'multiple',
      'options': ['待处理', '已完成'],
    });

    final fromJson = FieldChoiceConfig.tryFromJson({
      'mode': 'multiple',
      'options': ['甲', '乙'],
    });
    expect(fromJson, isNotNull);
    expect(fromJson!.options, ['甲', '乙']);
    expect(fromJson.isMultiple, isTrue);
    expect(
      FieldChoiceConfig.tryFromJson({'mode': 'multiple', 'options': 'bad'}),
      isNull,
    );

    expect(config.normalizedForType('single_select').isMultiple, isFalse);
    expect(config.normalizedForType('multi_select').isMultiple, isTrue);
    expect(config.normalizedForType('multiple_select').isMultiple, isTrue);
    expect(config.normalizedForType('user').isMultiple, isTrue);
    expect(defaultChoiceMode('text'), ChoiceMode.single);
    expect(defaultChoiceMode('user'), ChoiceMode.multiple);
    expect(supportsCustomChoiceType('number'), isFalse);
    expect(supportsCustomChoiceType('multi_select'), isTrue);
    expect(supportsCustomChoiceType('multiple_select'), isTrue);
  });

  test('单选/多选选项可精确匹配，也能拆分常见分隔符', () {
    const options = ['清漆外喷站', '电泳站', '张三', '李四'];
    expect(matchChoiceOption(options, ' 电泳站 '), '电泳站');
    expect(matchChoiceOption(options, '电泳 站'), '电泳站');
    expect(matchChoiceOption(options, '不存在'), isNull);

    expect(matchChoiceValues(options, '电泳站', multiple: true), ['电泳站']);
    expect(
      matchChoiceValues(options, '电泳站、清漆外喷站', multiple: true),
      ['电泳站', '清漆外喷站'],
    );
    expect(
      matchChoiceValues(options, '张三, 李四;张三', multiple: true),
      ['张三', '李四'],
    );
    expect(
      matchChoiceValues(options, '张三、不存在', multiple: true),
      isNull,
      reason: '只要有一个值非法就整体不写入',
    );
    expect(
      matchChoiceValues(options, '张三、李四', multiple: false),
      isNull,
    );
    expect(parseChoiceTokens(' 张三，李四；王五 / 赵六\n钱七 '), [
      '张三',
      '李四',
      '王五',
      '赵六',
      '钱七',
    ]);
  });

  test('草稿使用 JSON 数组保存多选值，并能容错显示旧数据', () {
    final encoded = encodeChoiceList(['待处理', '已完成']);
    expect(decodeChoiceList(encoded), ['待处理', '已完成']);
    expect(displayChoiceText(encoded), '待处理、已完成');
    expect(decodeChoiceList('待处理'), isNull);
    expect(decodeChoiceList('["待处理", 1]'), isNull);
    expect(decodeChoiceList('[broken'), isNull);
    expect(displayChoiceText('普通文本'), '普通文本');
    expect(
      selectedChoiceOptions('待处理、已完成', ['待处理', '已完成']),
      ['待处理', '已完成'],
    );
    expect(selectedChoiceOptions('待处理', const []), isEmpty);
  });
}
