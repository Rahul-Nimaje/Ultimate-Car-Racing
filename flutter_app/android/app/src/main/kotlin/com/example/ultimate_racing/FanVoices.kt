package com.example.ultimate_racing

import android.content.Context
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import java.io.File
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList

/**
 * Records spectators calling the racer's name, with the phone's own voice.
 *
 * Only voices that work without a network are used, so the name never leaves the phone. Without such
 * a voice nothing is recorded, and the crowd just cheers.
 */
class FanVoices(context: Context, private val name: String) {
    /** Recordings that are complete. */
    val ready = CopyOnWriteArrayList<String>()

    private val folder = File(context.cacheDir, "cheers").apply {
        deleteRecursively()
        mkdirs()
    }
    private var speech: TextToSpeech? = null

    init {
        speech = TextToSpeech(context.applicationContext) { status ->
            if (status == TextToSpeech.SUCCESS) speech?.let(::record)
        }
    }

    private fun record(speech: TextToSpeech) {
        val voices = offline(speech)
        if (voices.isEmpty()) return
        speech.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) = Unit
            override fun onDone(id: String) {
                if (id != ANNOUNCEMENT) ready.add(File(folder, id).path)
            }

            @Deprecated("Deprecated in Java")
            override fun onError(id: String) = Unit
        })
        CALLS.forEachIndexed { i, (words, pitch, rate) ->
            speech.voice = voices[i % voices.size]
            speech.setPitch(pitch)
            speech.setSpeechRate(rate)
            val id = "$i.wav"
            speech.synthesizeToFile(words.format(name), Bundle(), File(folder, id), id)
        }
    }

    /** Says something once, in a calm voice. Nothing happens without an offline voice. */
    fun announce(words: String) {
        val speech = speech ?: return
        speech.voice = offline(speech).firstOrNull() ?: return
        speech.setPitch(0.95f)
        speech.setSpeechRate(0.95f)
        speech.speak(words, TextToSpeech.QUEUE_ADD, Bundle(), ANNOUNCEMENT)
    }

    private fun offline(speech: TextToSpeech): List<Voice> {
        val all = try {
            speech.voices.orEmpty()
        } catch (_: RuntimeException) {
            emptySet() // Some speech engines fail here instead of returning nothing.
        }
        val usable = all.filter {
            !it.isNetworkConnectionRequired && it.locale.language == Locale.ENGLISH.language &&
                TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
        }
        // One accent, in several voices, sounds like one crowd.
        val home = usable.groupBy { it.locale }.maxByOrNull { it.value.size }?.value.orEmpty()
        return home.sortedBy { it.name }.take(CALLS.size)
    }

    fun close() {
        speech?.shutdown()
        speech = null
    }

    private companion object {
        const val ANNOUNCEMENT = "announcement"

        /** Words, pitch and speed. */
        val CALLS = listOf(
            Triple("Go, %s!", 1.25f, 1.0f),
            Triple("%1\$s! %1\$s!", 0.9f, 1.1f),
            Triple("Come on, %s!", 1.4f, 1.1f),
            Triple("Yes, %s!", 0.8f, 0.95f),
        )
    }
}
