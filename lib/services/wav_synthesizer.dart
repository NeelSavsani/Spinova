import 'dart:math' as math;
import 'dart:typed_data';

/// Synthesizes uncompressed 16-bit mono PCM WAV audio buffers in memory.
class WavSynthesizer {
  WavSynthesizer._();

  static const int sampleRate = 44100;

  /// Generates a crisp 36ms percussive peg-hit tick sound.
  static Uint8List buildPegTickWav() {
    const double durationSec = 0.036;
    final int sampleCount = (sampleRate * durationSec).round();
    final Int16List samples = Int16List(sampleCount);

    double phase = 0;
    for (int i = 0; i < sampleCount; i++) {
      final double t = i / sampleRate;
      final double progress = i / sampleCount;

      // Rapidly decaying pitch sweep (1350 Hz -> 420 Hz) for a crisp clack.
      final double freq = 420 + 930 * math.exp(-t * 140);
      phase += 2 * math.pi * freq / sampleRate;

      final double envelope = math.exp(-t * 115) * (1 - progress);
      // Add a tiny 2nd harmonic snap at the attack.
      final double body =
          math.sin(phase) * 0.8 + math.sin(phase * 2.15) * 0.2 * math.exp(-t * 240);
      samples[i] = (body * envelope * 26000).round().clamp(-32767, 32767);
    }

    return _encodeMonoPcm16Wav(samples);
  }

  /// Generates a bright 3-note ascending chime (C6 -> E6 -> G6) for wins.
  static Uint8List buildWinChimeWav() {
    const List<double> notes = [1046.50, 1318.51, 1567.98];
    const double noteStepSec = 0.085;
    const double totalDurationSec = 0.44;
    final int sampleCount = (sampleRate * totalDurationSec).round();
    final Int16List samples = Int16List(sampleCount);

    for (int i = 0; i < sampleCount; i++) {
      final double t = i / sampleRate;
      double mix = 0;
      for (int n = 0; n < notes.length; n++) {
        final double noteStart = n * noteStepSec;
        if (t < noteStart) continue;
        final double localT = t - noteStart;
        final double attack = math.min(1.0, localT / 0.008);
        final double decay = math.exp(-localT * 8.5);
        final double tone =
            math.sin(2 * math.pi * notes[n] * localT) * 0.78 +
                math.sin(2 * math.pi * notes[n] * 2 * localT) * 0.22;
        mix += tone * attack * decay * 0.42;
      }
      samples[i] = (mix * 28000).round().clamp(-32767, 32767);
    }

    return _encodeMonoPcm16Wav(samples);
  }

  /// Generates a gentle descending two-note tone (E5 -> C5) for non-win spins.
  static Uint8List buildMissToneWav() {
    const List<double> notes = [659.25, 523.25];
    const double noteStepSec = 0.11;
    const double totalDurationSec = 0.30;
    final int sampleCount = (sampleRate * totalDurationSec).round();
    final Int16List samples = Int16List(sampleCount);

    for (int i = 0; i < sampleCount; i++) {
      final double t = i / sampleRate;
      double mix = 0;
      for (int n = 0; n < notes.length; n++) {
        final double noteStart = n * noteStepSec;
        if (t < noteStart) continue;
        final double localT = t - noteStart;
        final double attack = math.min(1.0, localT / 0.01);
        final double decay = math.exp(-localT * 10.5);
        mix += math.sin(2 * math.pi * notes[n] * localT) * attack * decay * 0.55;
      }
      samples[i] = (mix * 24000).round().clamp(-32767, 32767);
    }

    return _encodeMonoPcm16Wav(samples);
  }

  static Uint8List _encodeMonoPcm16Wav(Int16List samples) {
    final int dataByteLength = samples.length * 2;
    final ByteData buffer = ByteData(44 + dataByteLength);

    // RIFF header
    _writeAscii(buffer, 0, 'RIFF');
    buffer.setUint32(4, 36 + dataByteLength, Endian.little);
    _writeAscii(buffer, 8, 'WAVE');

    // fmt subchunk
    _writeAscii(buffer, 12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // AudioFormat = PCM
    buffer.setUint16(22, 1, Endian.little); // NumChannels = 1
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
    buffer.setUint16(32, 2, Endian.little); // BlockAlign
    buffer.setUint16(34, 16, Endian.little); // BitsPerSample

    // data subchunk
    _writeAscii(buffer, 36, 'data');
    buffer.setUint32(40, dataByteLength, Endian.little);

    for (int i = 0; i < samples.length; i++) {
      buffer.setInt16(44 + i * 2, samples[i], Endian.little);
    }

    return buffer.buffer.asUint8List();
  }

  static void _writeAscii(ByteData data, int offset, String value) {
    for (int i = 0; i < value.length; i++) {
      data.setUint8(offset + i, value.codeUnitAt(i));
    }
  }
}
