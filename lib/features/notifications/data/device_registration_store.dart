abstract class DeviceRegistrationStore {
  const DeviceRegistrationStore();

  Future<void> write({
    required String uid,
    required String deviceId,
    required String token,
    required String platform,
  });

  Future<void> delete({
    required String uid,
    required String deviceId,
  });
}
