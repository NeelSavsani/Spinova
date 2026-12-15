import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:spinova/main.dart';
import 'package:spinova/models/wheel_segment.dart';
import 'package:spinova/services/wav_synthesizer.dart';
import 'package:spinova/services/wheel_sound_player.dart';
import 'package:spinova/widgets/spinning_wheel.dart';

class _RecordingSoundPlayer extends WheelSoundPlayer {
  int pegTickCount = 0;
  final List<bool> resultCalls = <bool>[];

  @override
  Future<void> playPegTick() async {
    if (!enabled) return;
    pegTickCount++;
  }

  @override
  Future<void> playResult({required bool isWin}) async {
    if (!enabled) return;
    resultCalls.add(isWin);
  }
}

void main() {
  group('defaultWheelSegments', () {
    test('contains the 6 requested labels in order', () {
      expect(
        defaultWheelSegments.map((s) => s.label).toList(),
        [
          '10% off',
          '20% off',
          '30% off',
          '40% off',
          '50% off',
          'Better luck next time',
        ],
      );
      expect(defaultWheelSegments.where((s) => s.isWin).length, 5);
      expect(defaultWheelSegments.last.isWin, isFalse);
    });
  });

  group('resolveSegmentIndex & computePegCrossingIndex', () {
    test('maps each centered clockwise rotation to the expected segment', () {
      const int count = 6;
      const double sliceAngle = (2 * math.pi) / count;

      expect(resolveSegmentIndex(0, count), 0);
      expect(resolveSegmentIndex(sliceAngle, count), 5);
      expect(resolveSegmentIndex(2 * sliceAngle, count), 4);
      expect(resolveSegmentIndex(3 * sliceAngle, count), 3);
      expect(resolveSegmentIndex(4 * sliceAngle, count), 2);
      expect(resolveSegmentIndex(5 * sliceAngle, count), 1);
      expect(resolveSegmentIndex(6 * sliceAngle, count), 0);
    });

    test('handles negative and multi-turn rotations accurately', () {
      const int count = 6;
      const double sliceAngle = (2 * math.pi) / count;

      expect(resolveSegmentIndex(-sliceAngle, count), 1);
      expect(resolveSegmentIndex(10 * math.pi + sliceAngle * 2, count), 4);
    });

    test('increments peg crossing index exactly at slice boundaries', () {
      const int count = 6;
      const double sliceAngle = (2 * math.pi) / count;

      final int initial = computePegCrossingIndex(0, count);
      expect(
        computePegCrossingIndex(sliceAngle * 0.45, count),
        initial,
      );
      expect(
        computePegCrossingIndex(sliceAngle * 0.55, count),
        initial + 1,
      );
      expect(
        computePegCrossingIndex(sliceAngle * 1.55, count),
        initial + 2,
      );
    });
  });

  group('WavSynthesizer', () {
    test('generates valid RIFF/WAVE buffers for tick, win, and miss', () {
      for (final Uint8List wav in [
        WavSynthesizer.buildPegTickWav(),
        WavSynthesizer.buildWinChimeWav(),
        WavSynthesizer.buildMissToneWav(),
      ]) {
        expect(wav.length, greaterThan(44));
        expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
        expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
        expect(String.fromCharCodes(wav.sublist(12, 16)), 'fmt ');
        expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
      }
    });
  });

  group('SpinningWheel peg hits & sound', () {
    testWidgets('triggers peg hits and sound ticks as pegs cross the needle', (
      WidgetTester tester,
    ) async {
      final SpinningWheelController controller = SpinningWheelController();
      final _RecordingSoundPlayer soundPlayer = _RecordingSoundPlayer();
      int pegHitCallbacks = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SpinningWheel(
                segments: defaultWheelSegments,
                controller: controller,
                soundPlayer: soundPlayer,
                random: math.Random(7),
                onPegHit: () => pegHitCallbacks++,
              ),
            ),
          ),
        ),
      );

      controller.spin();
      await tester.pump();
      await tester.pumpAndSettle(const Duration(milliseconds: 16));

      // 5–8 turns * 6 pegs = at least 30 peg crossings per spin at 60fps.
      expect(pegHitCallbacks, greaterThanOrEqualTo(30));
      expect(soundPlayer.pegTickCount, pegHitCallbacks);
      expect(soundPlayer.resultCalls.length, 1);

      controller.dispose();
    });
  });

  group('SpinovaApp widget', () {
    testWidgets('renders centered spinning wheel, sound toggle, and spins', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const SpinovaApp());

      expect(find.text('Spin & Win'), findsOneWidget);
      expect(find.text('SPIN'), findsOneWidget);
      expect(find.text('SPIN THE WHEEL'), findsOneWidget);
      expect(find.byType(SpinningWheel), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.volume_up_rounded));
      await tester.pump();
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.volume_off_rounded));
      await tester.pump();
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

      await tester.tap(find.text('SPIN THE WHEEL'));
      await tester.pump();

      expect(find.text('SPINNING...'), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.text('SPIN THE WHEEL'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'You won|Better luck next time')),
        findsOneWidget,
      );
    });
  });
}
