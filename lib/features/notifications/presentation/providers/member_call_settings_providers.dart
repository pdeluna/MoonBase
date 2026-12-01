import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/member_call_settings.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/member_call_settings_repository.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';

final memberCallSettingsRepositoryProvider =
    Provider<MemberCallSettingsRepository>((ref) {
  throw UnimplementedError(
    'Provide MemberCallSettingsRepository in main.dart',
  );
});

/// The signed-in user's call-alert settings for [baseId].
///
/// No signed-in user yields [MemberCallSettings.notMuted] and does not
/// open a listener. A missing doc from the repository also means not muted.
final memberCallSettingsProvider =
    StreamProvider.family<MemberCallSettings, BaseId>((ref, baseId) {
  final UserId? userId = ref.watch(signedInUserIdProvider).asData?.value;
  if (userId == null) {
    return Stream<MemberCallSettings>.value(MemberCallSettings.notMuted);
  }
  return ref.watch(memberCallSettingsRepositoryProvider).watch(
        baseId: baseId,
        userId: userId,
      );
});
