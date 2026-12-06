import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/usecases/leave_base.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';
import '../../../../test_utils/mocks_bases.dart';

class _MockLocationRepository extends Mock implements LocationRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue('u1'.uid);
    registerFallbackValue('b1'.bid);
  });

  late MockBaseRepository bases;
  late _MockLocationRepository locations;
  late LeaveBase leave;
  final params = LeaveBaseParams(baseId: 'b1'.bid, userId: 'u1'.uid);

  setUp(() {
    bases = MockBaseRepository();
    locations = _MockLocationRepository();
    leave = LeaveBase(bases, locations);
  });

  test('deletes your shared location, then leaves', () async {
    when(() => locations.stopSharing(
          baseId: any(named: 'baseId'),
          uid: any(named: 'uid'),
        )).thenAnswer((_) async => const Right(null));
    when(() => bases.leaveBase(
          baseId: any(named: 'baseId'),
          userId: any(named: 'userId'),
        )).thenAnswer((_) async => const Right(null));

    final result = await leave(params);

    expect(result.isRight, isTrue);
    verifyInOrder([
      () => locations.stopSharing(baseId: 'b1'.bid, uid: 'u1'.uid),
      () => bases.leaveBase(baseId: 'b1'.bid, userId: 'u1'.uid),
    ]);
  });

  test('stays in the base when the location delete only queued', () async {
    when(() => locations.stopSharing(
          baseId: any(named: 'baseId'),
          uid: any(named: 'uid'),
        )).thenAnswer((_) async => const Left(NetworkTimeoutFailure()));

    final result = await leave(params);

    expect(
      result,
      isA<Left<Failure, void>>().having(
        (left) => left.value,
        'failure',
        isA<NetworkTimeoutFailure>(),
      ),
    );
    verifyNever(() => bases.leaveBase(
          baseId: any(named: 'baseId'),
          userId: any(named: 'userId'),
        ));
  });

  test("returns the leave failure when the base won't let you go", () async {
    when(() => locations.stopSharing(
          baseId: any(named: 'baseId'),
          uid: any(named: 'uid'),
        )).thenAnswer((_) async => const Right(null));
    when(() => bases.leaveBase(
          baseId: any(named: 'baseId'),
          userId: any(named: 'userId'),
        )).thenAnswer((_) async => const Left(CacheFailure('Local data error')));

    final result = await leave(params);

    expect(result.isLeft, isTrue);
  });
}
