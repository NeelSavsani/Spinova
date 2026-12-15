package com.example.spinova

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
  private val audioExecutor = Executors.newSingleThreadExecutor()
  private var activeTrack: AudioTrack? = null

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "spinova/sound")
      .setMethodCallHandler { call, result ->
        if (call.method == "playWav") {
          val bytes = call.argument<ByteArray>("bytes")
          if (bytes == null || bytes.size <= 44) {
            result.error("INVALID_ARGS", "Expected WAV byte array", null)
            return@setMethodCallHandler
          }
          playPcmFromWav(bytes)
          result.success(null)
        } else {
          result.notImplemented()
        }
      }
  }

  private fun playPcmFromWav(wavBytes: ByteArray) {
    val pcmBytes = wavBytes.copyOfRange(44, wavBytes.size)
    audioExecutor.execute {
      try {
        activeTrack?.let { prev ->
          if (prev.playState == AudioTrack.PLAYSTATE_PLAYING) {
            prev.stop()
          }
          prev.release()
        }

        val track = AudioTrack.Builder()
          .setAudioAttributes(
            AudioAttributes.Builder()
              .setUsage(AudioAttributes.USAGE_GAME)
              .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
              .build()
          )
          .setAudioFormat(
            AudioFormat.Builder()
              .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
              .setSampleRate(44100)
              .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
              .build()
          )
          .setTransferMode(AudioTrack.MODE_STATIC)
          .setBufferSizeInBytes(pcmBytes.size)
          .build()

        track.write(pcmBytes, 0, pcmBytes.size)
        track.play()
        activeTrack = track
      } catch (_: Throwable) {
        // Ignore transient audio playback errors.
      }
    }
  }

  override fun onDestroy() {
    audioExecutor.execute {
      try {
        activeTrack?.release()
        activeTrack = null
      } catch (_: Throwable) {}
    }
    audioExecutor.shutdown()
    super.onDestroy()
  }
}
