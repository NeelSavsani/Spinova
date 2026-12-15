import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'wav_synthesizer.dart';
import 'web_audio_bridge_stub.dart'
    if (dart.library.js_interop) 'web_audio_bridge_web.dart';

/// Plays interactive wheel sounds (peg hits against the needle and spin results)
/// and triggers light haptic feedback on supported devices.
class WheelSoundPlayer {
  WheelSoundPlayer({
    MethodChannel? channel,
    this.enabled = true,
  }) : _channel = channel ?? const MethodChannel('spinova/sound');

  final MethodChannel _channel;
  final WebAudioBridge _webAudio = WebAudioBridge();

  late final Uint8List _pegTickWav = WavSynthesizer.buildPegTickWav();
  late final Uint8List _winChimeWav = WavSynthesizer.buildWinChimeWav();
  late final Uint8List _missToneWav = WavSynthesizer.buildMissToneWav();

  /// Whether audio and tactile sound effects are enabled.
  bool enabled;

  /// Plays a crisp tick sound and selection haptic when a wheel peg strikes
  /// the top triangle needle.
  Future<void> playPegTick() async {
    if (!enabled) return;

    try {
      await HapticFeedback.selectionClick();
    } catch (_) {
      // Haptics may be unavailable on desktop or in widget tests.
    }

    if (kIsWeb && _webAudio.playPegTick()) {
      return;
    }

    await _playNativeWav(_pegTickWav, fallbackSystemClick: true);
  }

  /// Plays the outcome chime when the wheel stops spinning.
  Future<void> playResult({required bool isWin}) async {
    if (!enabled) return;

    if (isWin) {
      try {
        await HapticFeedback.mediumImpact();
      } catch (_) {}
    }

    if (kIsWeb) {
      final bool handled =
          isWin ? _webAudio.playWinChime() : _webAudio.playMissTone();
      if (handled) return;
    }

    await _playNativeWav(
      isWin ? _winChimeWav : _missToneWav,
      fallbackSystemClick: false,
    );
  }

  Future<void> _playNativeWav(
    Uint8List wavBytes, {
    required bool fallbackSystemClick,
  }) async {
    try {
      await _channel.invokeMethod<void>('playWav', {'bytes': wavBytes});
    } on MissingPluginException {
      if (fallbackSystemClick) {
        try {
          await SystemSound.play(SystemSoundType.click);
        } catch (_) {}
      }
    } catch (_) {
      // Ignore transient platform audio errors so spin animation stays smooth.
    }
  }
}
