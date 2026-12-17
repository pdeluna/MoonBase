import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/app.dart';
import 'package:moonbase_skeleton/core/debug/firebase_debug_harness.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/firebase_options.dart';

import 'package:moonbase_skeleton/features/profile/data/datasources/profile_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/profile/data/repositories/profile_repository_impl.dart';
import 'package:moonbase_skeleton/features/profile/presentation/providers/profile_providers.dart'
    as profile_providers;

import 'package:moonbase_skeleton/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/auth/data/datasources/auth_local_data_source_impl.dart';
import 'package:moonbase_skeleton/features/auth/data/datasources/firebase_auth_remote_data_source.dart';

import 'package:moonbase_skeleton/features/chat/data/datasources/chat_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_game_remote_data_source.dart';
import 'package:moonbase_skeleton/features/chat/data/datasources/chat_outbox_shared_prefs_data_source.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_game_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_outbox_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/data/repositories/chat_repository_impl.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_providers.dart';

import 'package:moonbase_skeleton/features/calendar/data/datasources/calendar_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/calendar/data/repositories/calendar_repository_impl.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/providers/calendar_providers.dart';
import 'package:moonbase_skeleton/features/location/data/datasources/location_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/location/data/device/geolocator_device_location.dart';
import 'package:moonbase_skeleton/features/location/data/repositories/location_repository_impl.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';

import 'package:moonbase_skeleton/features/calls/data/call_sound_cues.dart';
import 'package:moonbase_skeleton/features/calls/data/call_sound_prefs.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/call_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/call_keep_alive.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/method_channel_call_foreground_service.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/method_channel_call_sound_player.dart';
import 'package:moonbase_skeleton/features/calls/domain/call_sound_choices.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/call_functions_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/media/livekit_call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/data/media/livekit_call_video_views.dart';
import 'package:moonbase_skeleton/features/calls/data/media/livekit_room_call_media_driver.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/ring_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/ring_functions_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/repositories/call_repository_impl.dart';
import 'package:moonbase_skeleton/features/calls/data/repositories/ring_repository_impl.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_camera_enabled.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_camera_pauser.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_sheet_providers.dart';

import 'package:moonbase_skeleton/features/notifications/data/datasources/chat_mute_remote_data_source.dart';
import 'package:moonbase_skeleton/features/notifications/data/datasources/member_call_settings_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/notifications/data/firebase_notification_permission.dart';
import 'package:moonbase_skeleton/features/notifications/data/firestore_device_registration_store.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/firebase_push_message_opens.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/firebase_push_messaging.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/push_platform.dart';
import 'package:moonbase_skeleton/features/notifications/data/repositories/chat_mute_repository_impl.dart';
import 'package:moonbase_skeleton/features/notifications/data/repositories/device_registration_repository_impl.dart';
import 'package:moonbase_skeleton/features/notifications/data/repositories/member_call_settings_repository_impl.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/chat_notification_tray_for_platform.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_mute_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/member_call_settings_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/unregister_current_device.dart';
import 'package:moonbase_skeleton/ring_push.dart';

import 'package:moonbase_skeleton/features/bases/data/datasources/base_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/bases/data/repositories/base_repository_impl.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';

import 'package:moonbase_skeleton/features/media/data/datasources/firebase_media_storage.dart';
import 'package:moonbase_skeleton/features/media/data/datasources/image_picker_media_picker.dart';
import 'package:moonbase_skeleton/features/media/data/device/gal_device_gallery.dart';
import 'package:moonbase_skeleton/features/media/data/datasources/local_file_media_storage.dart';
import 'package:moonbase_skeleton/features/media/data/datasources/resolving_media_storage.dart';
import 'package:moonbase_skeleton/features/media/data/firebase_storage_retry.dart';
import 'package:moonbase_skeleton/features/media/data/video_transcoder.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';

import 'package:moonbase_skeleton/features/reactions/data/datasources/reaction_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/reactions/data/repositories/reaction_repository_impl.dart';
import 'package:moonbase_skeleton/features/reactions/presentation/providers/reaction_providers.dart';

import 'package:moonbase_skeleton/core/di/providers.dart'
    show sharedPrefsProvider;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Phase 4 foundation: Firebase must be initialized before any Firebase
  // plugin (Auth/Firestore/Storage) is touched. Options are generated by
  // `flutterfire configure` into lib/firebase_options.dart.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    final appName = Firebase.app().name;
    debugPrint('🚀 FIREBASE SUCCESS: Connected to app [$appName]');
  } catch (e) {
    debugPrint('❌ FIREBASE ERROR: Initialization failed: $e');
  }

  // Single Settings assignment site (canonical object lives here). Debug
  // harness may return a copyWith(host: ...) for BLACKHOLE; it never assigns.
  // persistenceEnabled is explicit so a later reader does not treat the SDK
  // default as an accident. Leave cacheSizeBytes unset (SDK default).
  // Do not introduce a second `settings =` elsewhere.
  if (Firebase.apps.isNotEmpty) {
    FirebaseMessaging.onBackgroundMessage(firebaseRingBackgroundHandler);
    const canonicalSettings = Settings(persistenceEnabled: true);
    FirebaseFirestore.instance.settings =
        applyFirestoreDebugSettings(canonicalSettings);
    // Awaited only so Storage blackhole config lands before first Storage use
    // (local platform channel + 3s timeout — not a network I/O wait; do not
    // "fix" this back to unawaited). disableNetwork stays unawaited inside.
    await applyFirebaseDebugNetworkEffects();

    // Native retry budgets — see firebase_storage_retry.dart. After the
    // emulator/offline harness so this is not "first Storage use" before
    // blackhole arms. Do not add a second call site.
    final storage = FirebaseStorage.instance;
    storage.setMaxOperationRetryTime(kFirebaseStorageMaxOperationRetry);
    storage.setMaxDownloadRetryTime(kFirebaseStorageMaxDownloadRetry);
    storage.setMaxUploadRetryTime(kFirebaseStorageMaxUploadRetry);
  }

  final prefs = await SharedPreferences.getInstance();

  // Phase 3 foundation: resolve the app documents directory once at startup
  // so the local media root (`<docsDir>/media/<baseId>/<uuid>.<ext>`) is
  // available to LocalFileMediaStorage. See docs/PHASE3_DOD_ACTION_LIST.md
  // §0.3.5.
  final docsDir = await getApplicationDocumentsDirectory();
  final localMediaStorage = LocalFileMediaStorage(docsDir);
  final cloudMediaStorage = FirebaseMediaStorage();
  // Widgets resolve through the facade (local staging keys + cloud keys with
  // sender local-first). Picker staging still writes through the local root.
  final mediaStorage = ResolvingMediaStorage(
    local: localMediaStorage,
    cloud: cloudMediaStorage,
  );
  final mediaPicker = ImagePickerMediaPicker(
    storage: localMediaStorage,
    videoDurationProbe: probeVideoDurationWithCompressor,
  );

  final profileFirestore = ProfileFirestoreDataSource();
  final memberSettingsSource = MemberCallSettingsFirestoreDataSource();
  final callRepository = CallRepositoryImpl(
    watch: CallFirestoreDataSource(),
    join: CallFunctionsDataSource(),
  );
  final ringRepository = RingRepositoryImpl(
    watch: RingFirestoreDataSource(),
    ring: RingFunctionsDataSource(),
  );
  // One LiveKit session for the app. The driver opens a room only on connect.
  final callMediaDriver = LiveKitRoomCallMediaDriver();
  final callMediaSession = LiveKitCallMediaSession(driver: callMediaDriver);
  // The session retains this listener for the process lifetime. Android
  // only: a connected call starts the microphone foreground service.
  CallKeepAlive(
    session: callMediaSession,
    service: const MethodChannelCallForegroundService(),
  );
  // App-wide: the camera stops in the background even off the call screen.
  CallCameraPauser(
    session: callMediaSession,
    setCameraEnabled: SetCameraEnabled(callMediaSession),
  ).attach();
  // The session retains this listener for the process lifetime. The
  // switch is read when a chime is about to play. Android only.
  CallSoundCues(
    session: callMediaSession,
    choices: const NoBaseCallSoundChoices(),
    player: callSoundPlayerFor(defaultTargetPlatform),
    soundsEnabled: () => callSoundsEnabled(prefs),
  );

  final overrides = <Override>[
    sharedPrefsProvider.overrideWithValue(prefs),

    profile_providers.profileRepositoryProvider.overrideWithValue(
      ProfileRepositoryImpl(local: profileFirestore, prefs: prefs),
    ),

    authRepositoryProvider.overrideWithValue(
      AuthRepositoryImpl(
        local: AuthLocalDataSourceImpl(prefs),
        remote: FirebaseAuthRemoteDataSource(),
        profiles: profileFirestore,
      ),
    ),

    chatRepositoryProvider.overrideWithValue(
      ChatRepositoryImpl(local: ChatFirestoreDataSource()),
    ),
    chatGameRepositoryProvider.overrideWithValue(
      ChatGameRepositoryImpl(remote: ChatGameFunctionsDataSource()),
    ),

    calendarRepositoryProvider.overrideWithValue(
      CalendarRepositoryImpl(source: CalendarFirestoreDataSource()),
    ),
    locationRepositoryProvider.overrideWithValue(
      LocationRepositoryImpl(source: LocationFirestoreDataSource()),
    ),
    deviceLocationProvider.overrideWithValue(GeolocatorDeviceLocation()),

    // Pending-send outbox (bug B-c): SharedPreferences-backed so unsent
    // messages survive termination and replay on reopen.
    chatOutboxProvider.overrideWithValue(
      ChatOutboxRepositoryImpl(
        local: ChatOutboxSharedPrefsDataSource(prefs),
      ),
    ),

    baseRepositoryProvider.overrideWithValue(
      BaseRepositoryImpl(
        local: BaseFirestoreDataSource(
          profiles: profileFirestore,
          prefs: prefs,
        ),
      ),
    ),

    // Reactions (R3 flat per-base collection) — see FIRESTORE_SCHEMA.md.
    reactionRepositoryProvider.overrideWithValue(
      ReactionRepositoryImpl(source: ReactionFirestoreDataSource()),
    ),

    // mediaStorageProvider: ResolvingMediaStorage (local put/delete + routed
    // resolveUri). cloudMediaStorageProvider: upload-only for SendMessage.
    mediaStorageProvider.overrideWithValue(mediaStorage),
    cloudMediaStorageProvider.overrideWithValue(cloudMediaStorage),
    mediaPickerProvider.overrideWithValue(mediaPicker),
    deviceGalleryProvider.overrideWithValue(GalDeviceGallery()),

    callRepositoryProvider.overrideWithValue(callRepository),
    ringRepositoryProvider.overrideWithValue(ringRepository),
    callMediaSessionProvider.overrideWithValue(callMediaSession),
    callVideoViewsProvider.overrideWithValue(
      LiveKitCallVideoViews.fromDriver(callMediaDriver),
    ),

    deviceRegistrationRepositoryProvider.overrideWithValue(
      DeviceRegistrationRepositoryImpl(
        messaging: FirebasePushMessaging(),
        store: FirestoreDeviceRegistrationStore(),
        prefs: prefs,
        platform: PushPlatform.current,
      ),
    ),
    notificationPermissionProvider.overrideWithValue(
      FirebaseNotificationPermission(prefs: prefs),
    ),
    memberCallSettingsRepositoryProvider.overrideWithValue(
      MemberCallSettingsRepositoryImpl(
        source: memberSettingsSource,
      ),
    ),
    chatMuteRepositoryProvider.overrideWithValue(
      ChatMuteRepositoryImpl(
        source: memberSettingsSource,
        remote: ChatMuteFunctionsDataSource(),
      ),
    ),
    pushMessageOpensProvider.overrideWithValue(FirebasePushMessageOpens()),
    ringPresenterProvider.overrideWithValue(ringPresenterForPlatform()),
    chatNotificationTrayProvider.overrideWithValue(
      chatNotificationTrayForPlatform(),
    ),
    signedInUserIdProvider.overrideWith((ref) {
      return ref.watch(currentUserProvider).when(
            data: (user) => AsyncData<UserId?>(user?.id),
            loading: () => const AsyncLoading<UserId?>(),
            error: (error, stackTrace) =>
                AsyncError<UserId?>(error, stackTrace),
          );
    }),
    beforeSignOutCallbacksProvider.overrideWith((ref) {
      return <Future<void> Function()>[
        () => unregisterCurrentDevice(
              readUserId: () => ref.read(currentUserProvider).asData?.value?.id,
              unregister: ref.read(unregisterDeviceProvider),
            ),
        () =>
            ref.read(liveLocationControllerProvider.notifier).stopForSignOut(),
      ];
    }),
  ];

  runApp(ProviderScope(overrides: overrides, child: const App()));
}
