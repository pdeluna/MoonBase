package com.deluna.moonbase

import io.flutter.plugin.common.MethodChannel

/** Lets the location service tell Dart that the notification Stop was tapped. */
object LiveLocationBridge {
    var channel: MethodChannel? = null

    fun requestStop() {
        channel?.invokeMethod("notificationStop", null)
    }
}
