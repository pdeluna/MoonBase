package com.deluna.moonbase

import io.flutter.plugin.common.MethodChannel

/** Lets the location service tell Dart that the notification Stop was tapped,
 * and that a self-stop notification should open the Location tab. */
object LiveLocationBridge {
    var channel: MethodChannel? = null

    /** Set when a tap launches the process before Dart is listening. */
    var pendingOpenLocation: Boolean = false

    fun requestStop() {
        channel?.invokeMethod("notificationStop", null)
    }

    fun openLocation() {
        pendingOpenLocation = true
        channel?.invokeMethod("openLocation", null)
    }

    fun startFailed() {
        channel?.invokeMethod("startFailed", null)
    }

    fun notificationsBlocked() {
        channel?.invokeMethod("notificationsBlocked", null)
    }
}
