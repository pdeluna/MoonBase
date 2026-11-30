import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/data/datasources/member_call_settings_data_source.dart';
import 'package:moonbase_skeleton/features/notifications/data/repositories/member_call_settings_repository_impl.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/member_call_settings.dart';

const BaseId _baseId = BaseId('base-1');
const UserId _bob = UserId('bob');

void main() {
  test('a missing doc and any non-true value are not muted', () async {
    final _MemorySource source = _MemorySource();
    final MemberCallSettingsRepositoryImpl repository =
        MemberCallSettingsRepositoryImpl(source: source);

    expect(
      await repository.watch(baseId: _baseId, userId: _bob).first,
      MemberCallSettings.notMuted,
    );

    source.next = <String, dynamic>{'callStartedMuted': false};
    expect(
      await repository.watch(baseId: _baseId, userId: _bob).first,
      MemberCallSettings.notMuted,
    );

    source.next = <String, dynamic>{'callStartedMuted': 'yes'};
    expect(
      await repository.watch(baseId: _baseId, userId: _bob).first,
      MemberCallSettings.notMuted,
    );

    source.next = <String, dynamic>{'callStartedMuted': true};
    expect(
      (await repository.watch(baseId: _baseId, userId: _bob).first)
          .callStartedMuted,
      isTrue,
    );
  });

  test('set writes the four-key settings doc for that base and user', () async {
    final _MemorySource source = _MemorySource();
    final MemberCallSettingsRepositoryImpl repository =
        MemberCallSettingsRepositoryImpl(source: source);

    final result = await repository.setCallStartedMuted(
      baseId: _baseId,
      userId: _bob,
      muted: true,
    );

    expect(result.isRight, isTrue);
    expect(source.lastBaseId, 'base-1');
    expect(source.lastUid, 'bob');
    expect(source.writes.single.keys.toSet(), <String>{
      'callStartedMuted',
      'updatedBy',
      'updatedAt',
      'schemaVersion',
    });
    expect(source.writes.single['callStartedMuted'], isTrue);
    expect(source.writes.single['updatedBy'], 'bob');
    expect(source.writes.single['updatedAt'], isA<FieldValue>());
    expect(source.writes.single['schemaVersion'], 1);
  });

  test('a failed read or write becomes a Failure', () async {
    final _MemorySource source = _MemorySource(watchError: Exception('boom'));
    final MemberCallSettingsRepositoryImpl repository =
        MemberCallSettingsRepositoryImpl(source: source);

    await expectLater(
      repository.watch(baseId: _baseId, userId: _bob),
      emitsError(isA<UnknownFailure>()),
    );

    source.setError = Exception('nope');
    final result = await repository.setCallStartedMuted(
      baseId: _baseId,
      userId: _bob,
      muted: false,
    );
    expect(result.isLeft, isTrue);
  });
}

class _MemorySource implements MemberCallSettingsDataSource {
  _MemorySource({this.watchError});

  Map<String, dynamic>? next;
  Object? watchError;
  Object? setError;
  String? lastBaseId;
  String? lastUid;
  final List<Map<String, Object?>> writes = <Map<String, Object?>>[];

  @override
  Stream<Map<String, dynamic>?> watch({
    required String baseId,
    required String uid,
  }) async* {
    final Object? error = watchError;
    if (error != null) throw error;
    yield next;
  }

  @override
  Future<void> set({
    required String baseId,
    required String uid,
    required Map<String, Object?> data,
  }) async {
    final Object? error = setError;
    if (error != null) throw error;
    lastBaseId = baseId;
    lastUid = uid;
    writes.add(data);
  }
}
