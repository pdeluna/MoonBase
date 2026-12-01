package com.deluna.moonbase.ring

/** Paints the incoming-call screen. Light fallback is only for an empty store. */
internal data class RingColors(
    val background: Int,
    val primaryText: Int,
    val secondaryText: Int,
    val track: Int,
    val thumb: Int,
    val accept: Int,
    val decline: Int,
) {
    companion object {
        val lightFallback = RingColors(
            background = 0xFFFFFFFF.toInt(),
            primaryText = 0xFF1C1B1F.toInt(),
            secondaryText = 0xFF49454F.toInt(),
            track = 0xFFE6E0E9.toInt(),
            thumb = 0xFFFFFFFF.toInt(),
            accept = 0xFF06B6D4.toInt(),
            decline = 0xFFB3261E.toInt(),
        )
    }
}
