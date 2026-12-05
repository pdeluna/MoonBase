import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/validators.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/edit_message.dart';

class _MockChatRepo extends Mock implements ChatRepository {}

void main() {
  late _MockChatRepo repo;
  late EditMessage useCase;

  setUpAll(() {
    registerFallbackValue(const BaseId('_'));
    registerFallbackValue(const MessageId('_'));
  });

  setUp(() {
    repo = _MockChatRepo();
    useCase = EditMessage(repo);
    when(() => repo.editMessage(
          baseId: any(named: 'baseId'),
          messageId: any(named: 'messageId'),
          text: any(named: 'text'),
        )).thenAnswer((_) async => const Right(null));
  });

  test('forwards trimmed text to the repo', () async {
    final result = await useCase(const EditMessageParams(
      baseId: BaseId('b1'),
      messageId: MessageId('m1'),
      text: '  hello  ',
      hasMedia: false,
    ));

    expect(result, isA<Right<Failure, void>>());
    verify(() => repo.editMessage(
          baseId: const BaseId('b1'),
          messageId: const MessageId('m1'),
          text: 'hello',
        )).called(1);
  });

  test('rejects text over the cap', () async {
    final result = await useCase(EditMessageParams(
      baseId: const BaseId('b1'),
      messageId: const MessageId('m1'),
      text: 'x' * (kMessageMaxLen + 1),
      hasMedia: false,
    ));

    expect(result, isA<Left<Failure, void>>());
    verifyNever(() => repo.editMessage(
          baseId: any(named: 'baseId'),
          messageId: any(named: 'messageId'),
          text: any(named: 'text'),
        ));
  });

  test('rejects empty text without media', () async {
    final result = await useCase(const EditMessageParams(
      baseId: BaseId('b1'),
      messageId: MessageId('m1'),
      text: '   ',
      hasMedia: false,
    ));

    expect(result, isA<Left<Failure, void>>());
    verifyNever(() => repo.editMessage(
          baseId: any(named: 'baseId'),
          messageId: any(named: 'messageId'),
          text: any(named: 'text'),
        ));
  });

  test('allows empty text when the message has media', () async {
    final result = await useCase(const EditMessageParams(
      baseId: BaseId('b1'),
      messageId: MessageId('m1'),
      text: '',
      hasMedia: true,
    ));

    expect(result, isA<Right<Failure, void>>());
    verify(() => repo.editMessage(
          baseId: const BaseId('b1'),
          messageId: const MessageId('m1'),
          text: '',
        )).called(1);
  });
}
