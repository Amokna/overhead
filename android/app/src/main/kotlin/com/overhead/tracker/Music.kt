package com.overhead.tracker

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer

/** Loops the Kitty Paws bells while the Christmas look is on. Nothing is loaded until then. */
class ChristmasMusic(private val context: Context) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val kind = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
    /** Calls and alarms pause it for a while. Another music app keeps it quiet until this app is opened again. */
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN).setAudioAttributes(kind).setOnAudioFocusChangeListener { change ->
        runCatching { if (change == AudioManager.AUDIOFOCUS_GAIN) player?.start() else if (change != AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK) player?.pause() }
    }.build()
    private var player: MediaPlayer? = null
    val isPlaying get() = player?.isPlaying == true

    fun update(isWanted: Boolean) {
        if (isWanted == (player != null)) return
        if (!isWanted) { player?.release(); player = null; audio.abandonAudioFocusRequest(focus); return }
        runCatching {
            val new = MediaPlayer()
            context.assets.openFd("KittyPaws.flac").use { new.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
            new.setAudioAttributes(kind); new.isLooping = true; new.setVolume(0.5f, 0.5f); new.prepare()
            player = new
            if (audio.requestAudioFocus(focus) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) new.start()
        }
    }
}
