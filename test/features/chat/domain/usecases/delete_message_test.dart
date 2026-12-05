import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/delete_message.dart';

class _MockChatRepo extends Mock implements ChatRepository {}

void main() {
  late _MockChatRepo repo;
  late DeleteMessage useCase;

  setUpAll(() {
    registerFallbackValue(const BaseId('_'));
    registerFallbackValue(const MessageId('_'));
  });

  setUp(() {
    repo = _MockChatRepo();
    useCase = DeleteMessage(repo);
  });

  test('forwards to the repo', () async {
    when(() => repo.deleteMessage(
          baseId: any(named: 'baseId'),
          messageId: any(named: 'messageId'),
        )).thenAnswer((_) async => const Right(null));

    final result = await useCase(const DeleteMessageParams(
      baseId: BaseId('b1'),
      messageId: MessageId('m1'),
    ));

    expect(result, isA<Right<Failure, void>>());
    verify(() => repo.deleteMessage(
          baseId: const BaseId('b1'),
          messageId: const MessageId('m1'),
        )).called(1);
  });

  test('surfaces a Left from the repo', () async {
    when(() => repo.deleteMessage(
          baseId: any(named: 'baseId'),
          messageId: any(named: 'messageId'),
        )).thenAnswer(
      (_) async => const Left(PermissionDeniedFailure()),
    );

    final result = await useCase(const DeleteMessageParams(
      baseId: BaseId('b1'),
      messageId: MessageId('m1'),
    ));

    expect(result, isA<Left<Failure, void>>());
    expect(
      result.match((f) => f, (_) => null),
      isA<PermissionDeniedFailure>(),
    );
  });
}
