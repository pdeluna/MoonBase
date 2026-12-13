const notificationDeviceIdKey = 'notifications.deviceId';

/// v2: the first key was set by the old "Not now" path, which never called
/// the system API. Reading a new key gives those installs one real prompt.
const notificationPermissionAskedKey = 'notifications.permissionAsked.v2';
const notificationTokenDeletePendingKey = 'notifications.tokenDeletePending';
