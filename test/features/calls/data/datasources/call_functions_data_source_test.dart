import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/call_functions_data_source.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';

void main() {
  const token = 'super-secret-token';

  Map<String, dynamic> payload({
    Object? callId = 'c1',
    Object? url = 'wss://livekit.example',
    Object? tokenValue = token,
    bool includeCallId = true,
    bool includeUrl = true,
    bool includeToken = true,
  }) {
    return <String, dynamic>{
      if (includeCallId) 'callId': callId,
      if (includeUrl) 'url': url,
      if (includeToken) 'token': tokenValue,
      'extra': 'ignored',
    };
  }

  test('parses callId, url, and token', () {
    expect(
      parseJoinCallResponse(payload()),
      const CallTicket(
        callId: 'c1',
        url: 'wss://livekit.example',
        token: token,
      ),
    );
  });

  test('a platform-channel Map<Object?, Object?> parses', () {
    // Android's method codec delivers Map<Object?, Object?>, which is not
    // a Map<String, dynamic>.
    final data = <Object?, Object?>{
      'callId': 'c1',
      'url': 'wss://livekit.example',
      'token': token,
    };

    expect(data, isNot(isA<Map<String, dynamic>>()));
    expect(
      parseJoinCallResponse(data),
      const CallTicket(
        callId: 'c1',
        url: 'wss://livekit.example',
        token: token,
      ),
    );
  });

  test('missing, non-string, or empty fields are a FormatException', () {
    final bad = <Object?>[
      null,
      'nope',
      payload(includeCallId: false),
      payload(includeUrl: false),
      payload(includeToken: false),
      payload(callId: 7),
      payload(url: true),
      payload(tokenValue: 1),
      payload(callId: ''),
      payload(url: ''),
      payload(tokenValue: ''),
    ];

    for (final data in bad) {
      expect(
        () => parseJoinCallResponse(data),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'joinCall response needs non-empty callId, url, and token',
          ),
        ),
      );
    }
  });

  test('a malformed response message does not include the token', () {
    expect(
      () => parseJoinCallResponse(payload(callId: '')),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message.contains(token),
          'leaks token',
          isFalse,
        ),
      ),
    );
  });
}
