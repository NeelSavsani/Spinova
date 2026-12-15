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

  group('resolveWheelPegState', () {
    test('alternates circumference circles between state1 and state2 every second', () {
      // t = 0 (even phase): c1 (index 0) -> state1, c2 (index 1) -> state2
      expect(resolveWheelPegState(0, isEvenPhase: true), WheelPegState.state1);
      expect(resolveWheelPegState(1, isEvenPhase: true), WheelPegState.state2);
      expect(resolveWheelPegState(2, isEvenPhase: true), WheelPegState.state1);

      // t = 1 (odd phase): c1 (index 0) -> state2, c2 (index 1) -> state1
      expect(resolveWheelPegState(0, isEvenPhase: false), WheelPegState.state2);
      expect(resolveWheelPegState(1, isEvenPhase: false), WheelPegState.state1);
      expect(resolveWheelPegState(2, isEvenPhase: false), WheelPegState.state2);
    });
  });

  group('pickWeightedSegmentIndex', () {
    test('picks strictly from segments with positive spin allocations', () {
      final math.Random random = math.Random(42);
      final List<int> weights = [0, 0, 5, 0, 15, 0];
      final Set<int> picked = <int>{};
      for (int i = 0; i < 40; i++) {
        picked.add(pickWeightedSegmentIndex(weights, random));
      }
      expect(picked, equals(<int>{2, 4}));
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

      // Advance 1-second blink timer multiple ticks and confirm clean disposal.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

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

    testWidgets(
      'opens Admin Settings from sidebar and updates wheel rewards and pieces',
      (WidgetTester tester) async {
        await tester.pumpWidget(const SpinovaApp());

        // Open sidebar drawer from home screen
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();

        expect(find.text('Admin Settings'), findsOneWidget);

        // Navigate to Admin Settings
        await tester.tap(find.text('Admin Settings'));
        await tester.pumpAndSettle();

        expect(find.text('Pieces & Rewards: 6'), findsOneWidget);

        // Increase pieces/rewards from 6 to 7
        await tester.tap(find.byIcon(Icons.add_rounded));
        await tester.pumpAndSettle();

        expect(find.text('Pieces & Rewards: 7'), findsOneWidget);

        // Edit the newly added 7th reward label
        final Finder rewardFields = find.byType(TextFormField);
        expect(rewardFields, findsNWidgets(7));
        await tester.ensureVisible(rewardFields.last);
        await tester.enterText(rewardFields.last, 'Free Coffee');
        await tester.pump();

        // Save changes and return to home screen
        await tester.tap(find.text('Save Wheel Settings'));
        await tester.pumpAndSettle();

        final SpinningWheel updatedWheel =
            tester.widget<SpinningWheel>(find.byType(SpinningWheel));
        expect(updatedWheel.segments.length, 7);
        expect(updatedWheel.segments.last.label, 'Free Coffee');
        expect(find.text('Tap SPIN across 7 rewards'), findsOneWidget);
      },
    );

    testWidgets(
      'opens Winning chances from sidebar, validates 0..999 & sum == total',
      (WidgetTester tester) async {
        await tester.pumpWidget(const SpinovaApp());

        // Open sidebar drawer and tap Winning chances
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Winning chances'), findsOneWidget);

        await tester.tap(find.text('Winning chances'));
        await tester.pumpAndSettle();

        expect(find.text('Total spins'), findsOneWidget);

        final Finder totalFieldFinder =
            find.byKey(const ValueKey<String>('total_spins_field'));
        final TextField totalTextField = tester.widget<TextField>(
          find.descendant(
            of: totalFieldFinder,
            matching: find.byType(TextField),
          ),
        );
        expect(totalTextField.textAlign, TextAlign.right);

        // Values > 999 and non-digits are rejected by input formatters
        await tester.enterText(totalFieldFinder, '1000');
        await tester.pump();
        expect(totalTextField.controller?.text, isNot('1000'));

        // Set valid total spins = 100
        await tester.enterText(totalFieldFinder, '100');
        await tester.pump();

        // Attempting to save while sum (60) != totalSpins (100) stays on page
        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(
          find.text('Sum of reward spins (60) must equal total spins (100).'),
          findsOneWidget,
        );
        expect(find.text('Winning chances'), findsOneWidget);

        // Distribute evenly across the 6 rewards -> 17,17,17,17,16,16 (= 100)
        await tester.tap(find.text('Distribute evenly'));
        await tester.pump();
        expect(
          find.text('Balanced: 100 / 100 spins allocated'),
          findsOneWidget,
        );

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        final SpinningWheel wheelAfterSave =
            tester.widget<SpinningWheel>(find.byType(SpinningWheel));
        expect(
          wheelAfterSave.segmentWeights,
          equals(<int>[17, 17, 17, 17, 16, 16]),
        );
      },
    );
  });
}
