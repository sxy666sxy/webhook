import 'package:fault_sheet/shift.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('按白晚班时间判断当前班次，并支持手动指定', () {
    final config = ShiftChainConfig(
      dayStartMinutes: 8 * 60,
      nightStartMinutes: 20 * 60,
    );
    expect(
      config.effectiveShift(DateTime.utc(2026, 12, 21, 10, 0)),
      ShiftKind.day,
    );
    expect(
      config.effectiveShift(DateTime.utc(2026, 12, 21, 22, 0)),
      ShiftKind.night,
    );
    expect(
      config.effectiveShift(DateTime.utc(2026, 12, 21, 0, 0)),
      ShiftKind.night,
    );
    config.manualShift = 'day';
    expect(
      config.effectiveShift(DateTime.utc(2026, 12, 21, 22, 0)),
      ShiftKind.day,
    );
  });

  test('一键倒班会互换各区域白班/晚班人员', () {
    final config = ShiftChainConfig(
      personnel: ['张三', '李四'],
      assignments: {
        '面漆线': RegionShiftAssignment(day: ['张三'], night: ['李四']),
      },
    );
    expect(config.personnelForRegion('面漆线', ShiftKind.day), ['张三']);
    config.rotateShifts();
    expect(config.personnelForRegion('面漆线', ShiftKind.day), ['李四']);
    expect(config.personnelForRegion('面漆线', ShiftKind.night), ['张三']);
  });

  test('配置可以序列化后恢复', () {
    final config = ShiftChainConfig(
      dayStartMinutes: 7 * 60 + 30,
      nightStartMinutes: 19 * 60 + 30,
      personnel: ['张三'],
      assignments: {
        '面漆线': RegionShiftAssignment(day: ['张三'], night: []),
      },
      manualShift: 'night',
    );
    final restored =
        ShiftChainConfig.fromJsonString(config.toJsonString());
    expect(restored.dayStartMinutes, 7 * 60 + 30);
    expect(restored.nightStartMinutes, 19 * 60 + 30);
    expect(restored.personnel, ['张三']);
    expect(restored.manualShift, 'night');
    expect(
      restored.personnelForRegion('面漆线', ShiftKind.day),
      ['张三'],
    );
  });

  test('设备名称储存库应用替换规则并匹配标准名称', () {
    final library = DeviceNameLibrary(
      names: ['面漆线_机器人_01'],
      rules: [
        DeviceNameRule(from: '喷涂2线', to: '面漆线'),
        DeviceNameRule(from: '停用规则', to: '错误', enabled: false),
      ],
    );
    expect(library.optimize('喷涂2线-机器人-01'), '面漆线_机器人_01');
    expect(library.optimize('停用规则'), '停用规则');
    expect(library.optimize(' 新设备-01 '), '新设备_01');

    library.addName('新设备-01');
    expect(library.names.first, '新设备_01');
  });

  test('设备名称储存库可以序列化后恢复', () {
    final library = DeviceNameLibrary(
      names: ['面漆线_机器人_01'],
      rules: [DeviceNameRule(from: 'old', to: 'new', enabled: false)],
    );
    final restored = DeviceNameLibrary.fromJsonString(library.toJsonString());
    expect(restored.names, ['面漆线_机器人_01']);
    expect(restored.rules, hasLength(1));
    expect(restored.rules.first.from, 'old');
    expect(restored.rules.first.to, 'new');
    expect(restored.rules.first.enabled, isFalse);
  });
}
