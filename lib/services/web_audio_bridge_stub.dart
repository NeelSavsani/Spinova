/// No-op stub for non-web platforms where native channels handle sound playback.
class WebAudioBridge {
  bool playPegTick() => false;
  bool playWinChime() => false;
  bool playMissTone() => false;
}
