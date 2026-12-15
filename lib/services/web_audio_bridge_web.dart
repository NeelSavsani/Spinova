import 'dart:js_interop';

@JS('AudioContext')
extension type _AudioContext._(JSObject _) implements JSObject {
  external factory _AudioContext();
  external double get currentTime;
  external String get state;
  external JSPromise<JSAny?> resume();
  external _GainNode createGain();
  external _OscillatorNode createOscillator();
  external _AudioDestinationNode get destination;
}

extension type _AudioDestinationNode._(JSObject _) implements JSObject {}

extension type _AudioParam._(JSObject _) implements JSObject {
  external void setValueAtTime(double value, double startTime);
  external void exponentialRampToValueAtTime(double value, double endTime);
}

extension type _GainNode._(JSObject _) implements JSObject {
  external _AudioParam get gain;
  external void connect(JSObject destination);
}

extension type _OscillatorNode._(JSObject _) implements JSObject {
  external set type(String value);
  external _AudioParam get frequency;
  external void connect(JSObject destination);
  external void start([double when]);
  external void stop([double when]);
}

/// Plays synthesized ticks and chimes in web browsers using the Web Audio API.
class WebAudioBridge {
  _AudioContext? _context;

  _AudioContext? _ensureContext() {
    try {
      final _AudioContext ctx = _context ??= _AudioContext();
      if (ctx.state == 'suspended') {
        ctx.resume();
      }
      return ctx;
    } catch (_) {
      return null;
    }
  }

  bool playPegTick() {
    final _AudioContext? ctx = _ensureContext();
    if (ctx == null) return false;

    final double now = ctx.currentTime;
    final _OscillatorNode osc = ctx.createOscillator();
    final _GainNode gain = ctx.createGain();

    osc.type = 'triangle';
    osc.frequency.setValueAtTime(1250, now);
    osc.frequency.exponentialRampToValueAtTime(360, now + 0.035);

    gain.gain.setValueAtTime(0.28, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.04);

    osc.connect(gain);
    gain.connect(ctx.destination);

    osc.start(now);
    osc.stop(now + 0.042);
    return true;
  }

  bool playWinChime() {
    final _AudioContext? ctx = _ensureContext();
    if (ctx == null) return false;

    const List<double> notes = [1046.50, 1318.51, 1567.98];
    final double base = ctx.currentTime;
    for (int i = 0; i < notes.length; i++) {
      _playTone(ctx, notes[i], base + i * 0.085, 0.24, 0.22);
    }
    return true;
  }

  bool playMissTone() {
    final _AudioContext? ctx = _ensureContext();
    if (ctx == null) return false;

    const List<double> notes = [659.25, 523.25];
    final double base = ctx.currentTime;
    for (int i = 0; i < notes.length; i++) {
      _playTone(ctx, notes[i], base + i * 0.11, 0.18, 0.18);
    }
    return true;
  }

  void _playTone(
    _AudioContext ctx,
    double freq,
    double startTime,
    double duration,
    double peakGain,
  ) {
    final _OscillatorNode osc = ctx.createOscillator();
    final _GainNode gain = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(freq, startTime);

    gain.gain.setValueAtTime(0.001, startTime);
    gain.gain.exponentialRampToValueAtTime(peakGain, startTime + 0.015);
    gain.gain.exponentialRampToValueAtTime(0.001, startTime + duration);

    osc.connect(gain);
    gain.connect(ctx.destination);

    osc.start(startTime);
    osc.stop(startTime + duration + 0.01);
  }
}
