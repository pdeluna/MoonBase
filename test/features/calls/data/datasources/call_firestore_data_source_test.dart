import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/call_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';

void main() {
  final createdAt = DateTime.utc(2026, 1, 2);

  Map<String, dynamic> data({
    Object? createdBy = 'u1',
    bool includeCreatedBy = true,
  }) =>
      <String, dynamic>{
        'status': 'live',
        if (includeCreatedBy) 'createdBy': createdBy,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  List<String?> capture(void Function() body) {
    final logs = <String?>[];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message);
    addTearDown(() => debugPrint = previous);
    body();
    return logs;
  }

  test('a readable doc is returned and nothing is printed', () {
    final logs = capture(() {
      final model = readCallDoc(id: 'call-1', baseId: 'b1', data: data());
      expect(model, isNotNull);
      expect(model!.status, CallStatus.live);
      expect(model.createdBy, 'u1');
    });
    expect(logs, isEmpty);
  });

  test('missing or empty createdBy emits no call and debugPrints the doc id',
      () {
    final logs = capture(() {
      expect(
        readCallDoc(
          id: 'call-missing',
          baseId: 'b1',
          data: data(includeCreatedBy: false),
        ),
        isNull,
      );
      expect(
        readCallDoc(id: 'call-empty', baseId: 'b1', data: data(createdBy: '')),
        isNull,
      );
      expect(
        readCallDoc(id: 'call-bad', baseId: 'b1', data: data(createdBy: 4)),
        isNull,
      );
    });

    expect(logs, hasLength(3));
    expect(logs[0], contains('call-missing'));
    expect(logs[1], contains('call-empty'));
    expect(logs[2], contains('call-bad'));
  });
}
