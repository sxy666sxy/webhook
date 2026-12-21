import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fault_sheet/webhook.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Webhook 地址校验只接受企业微信官方智能表格地址', () {
    expect(
      validateWebhookUrl(
        'https://qyapi.weixin.qq.com/cgi-bin/wedoc/smartsheet/webhook?key=abc123',
      ),
      isNull,
    );
    expect(validateWebhookUrl(''), contains('请填写'));
    expect(
        validateWebhookUrl(
            'http://qyapi.weixin.qq.com/cgi-bin/wedoc/smartsheet/webhook?key=x'),
        contains('https'));
    expect(
        validateWebhookUrl(
            'https://evil.example.com/cgi-bin/wedoc/smartsheet/webhook?key=x'),
        contains('官方'));
    expect(
        validateWebhookUrl(
            'https://qyapi.weixin.qq.com/cgi-bin/wedoc/smartsheet/webhook'),
        contains('key'));
    expect(validateWebhookUrl('https://qyapi.weixin.qq.com/other?key=x'),
        contains('路径'));
  });

  test('errcode 翻译为中文并保留 errmsg', () {
    expect(friendlyWebhookError(40014, 'invalid webhook key'),
        contains('Webhook key 无效'));
    expect(friendlyWebhookError(2023010, 'invalid option'),
        contains('智能表格预设的选项里'));
    expect(friendlyWebhookError(2023001, 'field not found'),
        contains('字段 ID 不存在'));
    expect(friendlyWebhookError(45033, 'rate limit'), contains('频率限制'));
    expect(
        friendlyWebhookError(123456, 'something'), contains('errcode 123456'));
  });

  test('sendRecord 发送 UTF-8 JSON 请求体并解析 errcode', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    String? method;
    String? contentType;
    String? body;
    server.listen((request) async {
      method = request.method;
      contentType = request.headers.contentType?.mimeType;
      body = await utf8.decoder.bind(request).join();
      request.response.headers.contentType = ContentType.json;
      request.response.write(
          '{"errcode":0,"errmsg":"ok","add_records":[{"record_id":"r1"}]}');
      await request.response.close();
    });
    try {
      final result = await sendRecord(
        webhookUrl:
            'http://127.0.0.1:${server.port}/cgi-bin/wedoc/smartsheet/webhook?key=test',
        values: {
          'fp2hJg': [
            {'text': '清漆外喷站'},
          ],
          'fUcuaX': 3,
          'fA8Sm6': '188号撬在入口滑移154mm',
        },
      );
      expect(method, 'POST');
      expect(contentType, 'application/json');
      expect(jsonDecode(body!), {
        'add_records': [
          {
            'values': {
              'fp2hJg': [
                {'text': '清漆外喷站'},
              ],
              'fUcuaX': 3,
              'fA8Sm6': '188号撬在入口滑移154mm',
            },
          },
        ],
      });
      expect(result.errcode, 0);
      expect(result.raw['add_records'], isA<List>());
    } finally {
      await server.close(force: true);
    }
  });

  test('sendRecord 把业务 errcode 原样返回给调用方', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response
          .write('{"errcode":2023010,"errmsg":"invalid single select value"}');
      await request.response.close();
    });
    try {
      final result = await sendRecord(
        webhookUrl: 'http://127.0.0.1:${server.port}/webhook',
        values: {'fp2hJg': 'x'},
      );
      expect(result.errcode, 2023010);
      expect(result.errmsg, contains('invalid single select'));
      expect(friendlyWebhookError(result.errcode, result.errmsg),
          contains('智能表格预设的选项里'));
    } finally {
      await server.close(force: true);
    }
  });

  test('非 JSON 响应抛出可读异常', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await request.drain<void>();
      request.response.statusCode = 502;
      request.response.write('<html>Bad Gateway</html>');
      await request.response.close();
    });
    try {
      await expectLater(
        sendRecord(
          webhookUrl: 'http://127.0.0.1:${server.port}/webhook',
          values: {'fUcuaX': 1},
        ),
        throwsA(isA<WebhookException>()
            .having((e) => e.message, 'message', contains('无法识别的内容'))),
      );
    } finally {
      await server.close(force: true);
    }
  });

  test('连接超时给出可读提示', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final gate = Completer<void>();
    server.listen((request) async {
      await gate.future;
      try {
        request.response.write('{"errcode":0}');
        await request.response.close();
      } catch (_) {
        // 客户端可能已超时断开。
      }
    });
    try {
      await expectLater(
        sendRecord(
          webhookUrl: 'http://127.0.0.1:${server.port}/webhook',
          values: {'fUcuaX': 1},
          timeout: const Duration(milliseconds: 150),
        ),
        throwsA(isA<WebhookException>()
            .having((e) => e.message, 'message', contains('超时'))),
      );
    } finally {
      gate.complete();
      await server.close(force: true);
    }
  });
}
