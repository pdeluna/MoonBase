package com.deluna.moonbase

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import kotlin.math.PI
import kotlin.math.sin

/**
 * Synthesised MoonBase chime. 16-bit mono PCM at 44.1 kHz.
 *
 * Join is C6 then G6. Leave is G6 then C6. Each note is 90 ms with a
 * 10 ms linear fade in and out, and the notes are 20 ms apart. Peak
 * amplitude is 0.35 of full scale. Playback uses the voice-communication
 * route and does not request audio focus, so it follows the call.
 */
private const val sampleRate = 44100
private const val noteSamples = sampleRate * 90 / 1000
private const val gapSamples = sampleRate * 20 / 1000
private const val fadeSamples = sampleRate * 10 / 1000
private const val peak = 0.35
private const val fullScale = 32767.0

internal fun playCallChime(id: String) {
    val pcm = when (id) {
        "join" -> callChimePcm(1046.5, 1568.0)
        "leave" -> callChimePcm(1568.0, 1046.5)
        else -> throw IllegalArgumentException("Unknown call sound")
    }
    val track = newTrack(pcm.size)
    try {
        if (track.state == AudioTrack.STATE_UNINITIALIZED) {
            throw IllegalStateException("AudioTrack could not be created")
        }
        val written = track.write(pcm, 0, pcm.size)
        if (written != pcm.size) {
            throw IllegalStateException("AudioTrack wrote $written of ${pcm.size}")
        }
        // MODE_STATIC stays STATE_NO_STATIC_DATA until write supplies the buffer.
        if (track.state != AudioTrack.STATE_INITIALIZED) {
            throw IllegalStateException(
                "AudioTrack had no data after write (state=${track.state})",
            )
        }
        track.play()
    } catch (error: Exception) {
        track.release()
        throw error
    }
    val releaseAfterMs = pcm.size * 1000L / sampleRate + 50L
    Handler(Looper.getMainLooper()).postDelayed({
        try {
            track.stop()
        } catch (_: IllegalStateException) {
        }
        track.release()
    }, releaseAfterMs)
}

internal fun callChimePcm(firstHz: Double, secondHz: Double): ShortArray {
    val pcm = ShortArray(noteSamples * 2 + gapSamples)
    writeNote(pcm, 0, firstHz)
    writeNote(pcm, noteSamples + gapSamples, secondHz)
    return pcm
}

private fun writeNote(pcm: ShortArray, start: Int, hz: Double) {
    val omega = 2.0 * PI * hz / sampleRate
    val fadeOutStart = noteSamples - fadeSamples
    for (i in 0 until noteSamples) {
        val envelope = when {
            i < fadeSamples -> i.toDouble() / fadeSamples
            i >= fadeOutStart -> (noteSamples - i).toDouble() / fadeSamples
            else -> 1.0
        }
        val sample = sin(omega * i) * peak * envelope
        pcm[start + i] = (sample * fullScale).toInt().coerceIn(-32767, 32767).toShort()
    }
}

private fun newTrack(sampleCount: Int): AudioTrack {
    return AudioTrack.Builder()
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .setAudioFormat(
            AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(sampleRate)
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                .build(),
        )
        .setBufferSizeInBytes(sampleCount * 2)
        .setTransferMode(AudioTrack.MODE_STATIC)
        .build()
}
