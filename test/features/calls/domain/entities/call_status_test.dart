import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';

void main() {
  test('live and ended parse to themselves', () {
    expect(CallStatus.parse('live'), CallStatus.live);
    expect(CallStatus.parse('ended'), CallStatus.ended);
  });

  test('an unrecognised value, including unknown, maps to unknown', () {
    expect(CallStatus.parse('ringing'), CallStatus.unknown);
    expect(CallStatus.parse('unknown'), CallStatus.unknown);
    expect(CallStatus.parse(''), CallStatus.unknown);
    expect(CallStatus.parse(null), CallStatus.unknown);
    expect(CallStatus.parse(1), CallStatus.unknown);
  });
}
