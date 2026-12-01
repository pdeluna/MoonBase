package com.deluna.moonbase

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Synthesised MoonBase chime. 16-bit mono PCM at 44.1 kHz.
 *
 * Join is A4 then E5. Leave is E5 then A4. The second note starts
 * during the first note's decay. Each note is a detuned sine pair plus
 * a quiet triangle, with a short attack and an exponential decay, then
 * one low-pass over the mix. Peak amplitude is 0.35 of full scale.
 * Playback uses the voice-communication route and does not request
 * audio focus, so it follows the call.
 */
private const val sampleRate = 44100
private const val fullScale = 32767.0

/** A4 (440.0 Hz) then E5 (659.26 Hz). */
private val JOIN_NOTES = doubleArrayOf(440.0, 659.26)

/** E5 (659.26 Hz) then A4 (440.0 Hz). */
private val LEAVE_NOTES = doubleArrayOf(659.26, 440.0)

private const val NOTE_MS = 170
private const val NOTE_OFFSET_MS = 110
private const val ATTACK_MS = 15
private const val DETUNE_CENTS = 7
private const val TRIANGLE_MIX = 0.25
private const val LOW_PASS_HZ = 2500.0
private const val PEAK = 0.35

private const val noteSamples = sampleRate * NOTE_MS / 1000
private const val noteOffsetSamples = sampleRate * NOTE_OFFSET_MS / 1000
private const val attackSamples = sampleRate * ATTACK_MS / 1000
private const val chimeSamples = noteOffsetSamples + noteSamples

internal fun playCallChime(id: String) {
    val pcm = when (id) {
        "join" -> callChimePcm(JOIN_NOTES)
        "leave" -> callChimePcm(LEAVE_NOTES)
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

internal fun callChimePcm(notes: DoubleArray): ShortArray {
    val mix = DoubleArray(chimeSamples)
    renderNote(mix, 0, notes[0])
    renderNote(mix, noteOffsetSamples, notes[1])
    lowPass(mix)
    return toPcm(mix)
}

private fun renderNote(buffer: DoubleArray, start: Int, hz: Double) {
    val detune = 2.0.pow(DETUNE_CENTS / 1200.0) - 1.0
    val up = hz * (1.0 + detune)
    val down = hz * (1.0 - detune)
    val decaySamples = (noteSamples - attackSamples).toDouble()
    for (i in 0 until noteSamples) {
        val t = i.toDouble() / sampleRate
        val osc = 0.5 * sin(2.0 * PI * up * t) +
            0.5 * sin(2.0 * PI * down * t) +
            TRIANGLE_MIX * triangle(hz * t)
        // Linear attack, then exponential decay to about 1% at NOTE_MS.
        val envelope = if (i < attackSamples) {
            i.toDouble() / attackSamples
        } else {
            exp(ln(0.01) * (i - attackSamples) / decaySamples)
        }
        buffer[start + i] += osc * envelope
    }
}

/** Unit triangle in [-1, 1]. [cycles] is the phase in cycles. */
private fun triangle(cycles: Double): Double {
    val phase = cycles - floor(cycles)
    return 1.0 - 4.0 * abs(phase - 0.5)
}

/** One forward pass of a one-pole low-pass. */
private fun lowPass(buffer: DoubleArray) {
    val coefficient = 1.0 - exp(-2.0 * PI * LOW_PASS_HZ / sampleRate)
    var previous = 0.0
    for (i in buffer.indices) {
        previous += coefficient * (buffer[i] - previous)
        buffer[i] = previous
    }
}

private fun toPcm(buffer: DoubleArray): ShortArray {
    var loudest = 0.0
    for (sample in buffer) {
        val magnitude = abs(sample)
        if (magnitude > loudest) loudest = magnitude
    }
    val gain = if (loudest == 0.0) 0.0 else PEAK / loudest
    val pcm = ShortArray(buffer.size)
    for (i in buffer.indices) {
        pcm[i] = (buffer[i] * gain * fullScale)
            .roundToInt()
            .coerceIn(-32768, 32767)
            .toShort()
    }
    return pcm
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
