import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jabhouy/assistant/assistant.dart';

void main() {
  test('only addresses the sign-in may travel to are accepted', () {
    for (final ok in [
      'https://pc.example.ts.net',
      'http://pc.example.ts.net:8789',
      'http://100.101.102.103:8789',
      'http://localhost:8789',
      'http://127.0.0.1:8789',
    ]) {
      expect(AssistantServer.parseUrl(ok), isNotNull, reason: ok);
    }
    for (final bad in [
      '',
      'nonsense',
      'http://example.com',
      'http://192.168.1.5:8789',
      'http://100.200.1.1',
      'http://100.101.102.103.example.com',
      'https://user:pass@pc.example.ts.net',
      'ftp://localhost',
    ]) {
      expect(AssistantServer.parseUrl(bad), isNull, reason: bad);
    }
  });

  AssistantServer server(
    Future<http.Response> Function(http.Request) handler, {
    String? cookie = 's=1',
  }) => AssistantServer(
    url: Uri.parse('http://localhost:8789'),
    shopId: () => 'shop1',
    cookie: () => cookie,
    client: MockClient(handler),
  );

  Future<AssistantFailure?> failure(AssistantServer s) async {
    try {
      await s.ask('x');
      return null;
    } on AssistantServerException catch (e) {
      return e.failure;
    }
  }

  test('sends the shop in the path, the sign-in and the choice', () async {
    late http.Request sent;
    await server((r) async {
      sent = r;
      return http.Response('{"type":"not_offered"}', 200);
    }).ask('សួរ', customerId: 'c1');
    expect(sent.url.path, '/shops/shop1/assistant');
    expect(sent.headers['Cookie'], 's=1');
    expect(sent.followRedirects, isFalse);
    expect(jsonDecode(sent.body), {
      'v': 3,
      'text': 'សួរ',
      'history': <Object>[],
      'customerId': 'c1',
    });
  });

  test('a recording goes to its own address, with the sign-in', () async {
    late http.Request sent;
    final text = await server((r) async {
      sent = r;
      return http.Response.bytes(utf8.encode('{"text":" ដារា "}'), 200);
    }).transcribe(Uint8List.fromList([1, 2, 3]));
    expect(text, 'ដារា');
    expect(sent.url.path, '/shops/shop1/transcribe');
    expect(sent.headers['Cookie'], 's=1');
    expect(sent.headers['Content-Type'], 'audio/wav');
    expect(sent.bodyBytes, [1, 2, 3]);
  });

  test('failures are told apart', () async {
    Future<AssistantFailure?> on(int status, [String body = '{}']) =>
        failure(server((_) async => http.Response(body, status)));
    expect(await on(401), AssistantFailure.signedOut);
    expect(await on(429), AssistantFailure.tooMany);
    expect(await on(503), AssistantFailure.unreachable);
    expect(await on(302), AssistantFailure.failed);
    expect(await on(200, 'not json'), AssistantFailure.failed);
    expect(await on(200, '{"type":"price"}'), AssistantFailure.failed);
    expect(
      await failure(server((_) => throw http.ClientException('off'))),
      AssistantFailure.unreachable,
    );
    expect(
      await failure(server((_) async => http.Response('', 200), cookie: null)),
      AssistantFailure.signedOut,
    );
  });
}
