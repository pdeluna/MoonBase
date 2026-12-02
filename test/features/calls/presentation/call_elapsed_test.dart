import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_elapsed.dart';

void main() {
  group('formatCallElapsed', () {
    test('formats zero, minutes, under an hour, an hour, and negatives', () {
      expect(formatCallElapsed(Duration.zero), '0:00');
      expect(formatCallElapsed(const Duration(seconds: 65)), '1:05');
      expect(formatCallElapsed(const Duration(seconds: 3599)), '59:59');
      expect(formatCallElapsed(const Duration(seconds: 3600)), '1:00:00');
      expect(formatCallElapsed(const Duration(seconds: -3)), '0:00');
    });
  });

  testWidgets('CallElapsedText advances after one second', (tester) async {
    var now = DateTime.utc(2026, 1, 1, 12);
    final since = now;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CallElapsedText(since: since, now: () => now),
        ),
      ),
    );
    expect(find.text('0:00'), findsOneWidget);

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:01'), findsOneWidget);
  });
}
