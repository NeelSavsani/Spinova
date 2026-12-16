import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spinova/main.dart';
import 'package:spinova/models/spin_history_entry.dart';
import 'package:spinova/models/wheel_segment.dart';
import 'package:spinova/pages/winning_chances_page.dart';
import 'package:spinova/services/qr_session_service.dart';
import 'package:spinova/services/spin_history_service.dart';
import 'package:spinova/services/wav_synthesizer.dart';
import 'package:spinova/services/wheel_sound_player.dart';
import 'package:spinova/widgets/qr_code_view.dart';
import 'package:spinova/widgets/spinning_wheel.dart';

class _FakeQrSessionService extends QrSessionService {
  _FakeQrSessionService()
      : super(client: MockClient((_) async => http.Response('{}', 200)));

  int createdCount = 0;
  final List<String> disposedTokens = <String>[];
  final Map<String, ({String label, bool isWin})> completedAwards =
      <String, ({String label, bool isWin})>{};
  StreamController<bool>? _scanController;

  @override
  Future<QrSession> createSession() async {
    unawaited(_scanController?.close());
    _scanController = StreamController<bool>();
    createdCount++;
    final String token = 'test_token_$createdCount';
    return QrSession(
      token: token,
      scanUrl: 'https://spinova-app-9482.web.app/scan?token=$token',
    );
  }

  @override
  Future<void> completeSession(
    String token, {
    required String rewardLabel,
    required bool isWin,
  }) async {
    completedAwards[token] = (label: rewardLabel, isWin: isWin);
  }

  @override
  Future<void> disposeSession(String token) async {
    disposedTokens.add(token);
  }

  void triggerScan() {
    _scanController?.add(true);
  }

  @override
  Stream<bool> watchSessionScanned(
    String token, {
    Duration pollInterval = const Duration(milliseconds: 900),
  }) {
    return _scanController?.stream ?? const Stream<bool>.empty();
  }

  @override
  void dispose() {
    _scanController?.close();
    super.dispose();
  }
}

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

  group('distributeSpinsEvenly & redistributeRewardSpins', () {
    test('adds odd remainder spins to the last rewards', () {
      expect(distributeSpinsEvenly(61, 5), [12, 12, 12, 12, 13]);
      expect(distributeSpinsEvenly(100, 6), [16, 16, 17, 17, 17, 17]);
    });

    test('redistributes remaining spins after editing reward1 on 5 pieces', () {
      // 5 pieces, total 60 spins, reward1 = 2 -> remaining 58 across 4 -> 14,14,15,15
      expect(
        redistributeRewardSpins(
          currentSpins: [12, 12, 12, 12, 12],
          totalSpins: 60,
          editedIndex: 0,
          editedValue: 2,
        ),
        [2, 14, 14, 15, 15],
      );

      // Odd remainder 57 across 4 -> 14,14,14,15 (extra spin on last reward)
      expect(
        redistributeRewardSpins(
          currentSpins: [12, 12, 12, 12, 12],
          totalSpins: 60,
          editedIndex: 0,
          editedValue: 3,
        ),
        [3, 14, 14, 14, 15],
      );

      // Sequential edit of reward2 preserves reward1 = 2
      expect(
        redistributeRewardSpins(
          currentSpins: [2, 14, 14, 15, 15],
          totalSpins: 60,
          editedIndex: 1,
          editedValue: 10,
        ),
        [2, 10, 16, 16, 16],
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

      // Advance 1-second blink timer multiple ticks and confirm clean disposal.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      controller.dispose();
    });
  });

  group('SpinovaApp widget', () {
    testWidgets('renders centered spinning wheel, QR code, sound toggle, and spins', (
      WidgetTester tester,
    ) async {
      final _FakeQrSessionService fakeService = _FakeQrSessionService();
      await tester.pumpWidget(SpinovaApp(qrSessionService: fakeService));
      await tester.pump();

      expect(find.text('Spin & Win'), findsOneWidget);
      expect(find.text('SPIN'), findsOneWidget);
      expect(find.text('SPIN THE WHEEL'), findsNothing);
      expect(find.byType(SpinningWheel), findsOneWidget);
      expect(find.byType(QrCodeView), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.volume_up_rounded));
      await tester.pump();
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.volume_off_rounded));
      await tester.pump();
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

      await tester.tap(find.text('SPIN'));
      await tester.pump();

      expect(find.text('Good luck! Wheel is spinning...'), findsOneWidget);

      await tester.pumpAndSettle();

      expect(
        find.textContaining(RegExp(r'You won|Better luck next time')),
        findsOneWidget,
      );
      fakeService.dispose();
    });

    testWidgets(
      'opens Admin Settings from sidebar and updates wheel rewards and pieces',
      (WidgetTester tester) async {
        final _FakeQrSessionService fakeService = _FakeQrSessionService();
        await tester.pumpWidget(SpinovaApp(qrSessionService: fakeService));
        await tester.pump();

        // Open sidebar drawer from home screen
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();

        expect(find.text('Admin Settings'), findsOneWidget);
        expect(find.text('QR Code'), findsNothing);

        // Navigate to Admin Settings
        await tester.tap(find.text('Admin Settings'));
        await tester.pumpAndSettle();

        expect(find.text('Pieces & Rewards: 6'), findsOneWidget);
        expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
        expect(find.byType(BackButton), findsNothing);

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
        expect(find.text('Scan QR to spin across 7 rewards'), findsOneWidget);
        fakeService.dispose();
      },
    );

    testWidgets(
      'opens Winning chances from sidebar, shows menu button, validates 0..999 & sum == total',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final _FakeQrSessionService fakeService = _FakeQrSessionService();
        await tester.pumpWidget(
          SpinovaApp(
            qrSessionService: fakeService,
            historyService: SpinHistoryService(),
          ),
        );
        await tester.pump();

        // Open sidebar drawer and tap Winning chances
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Winning chances'), findsOneWidget);
        expect(find.text('Spins: 0/60'), findsOneWidget);

        await tester.tap(find.text('Winning chances'));
        await tester.pumpAndSettle();

        expect(find.text('Total spins'), findsOneWidget);
        expect(find.text('Spins: 0/60'), findsOneWidget);
        expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
        expect(find.byType(BackButton), findsNothing);

        // Verify menu button on Winning chances opens the sidebar drawer directly
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Spin Wheel'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Winning chances'),
          ),
        );
        await tester.pumpAndSettle();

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

        // Set valid total spins = 100 -> automatically distributes to 16,16,17,17,17,17
        await tester.enterText(totalFieldFinder, '100');
        await tester.pump();
        expect(find.text('Spins: 0/100'), findsOneWidget);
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
          equals(<int>[16, 16, 17, 17, 17, 17]),
        );
        fakeService.dispose();
      },
    );

    testWidgets(
      'Winning chances auto-balances 5 pieces and 60 spins when reward1 is set to 2',
      (WidgetTester tester) async {
        List<int>? savedSpins;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      savedSpins = await Navigator.of(context).push<List<int>>(
                        MaterialPageRoute<List<int>>(
                          builder: (_) => WinningChancesPage(
                            segments: defaultWheelSegments.take(5).toList(),
                            initialRewardSpins: const [12, 12, 12, 12, 12],
                          ),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey<String>('reward_spins_field_0')),
          '2',
        );
        await tester.pump();

        expect(
          find.text('Balanced: 60 / 60 spins allocated'),
          findsOneWidget,
        );

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(savedSpins, equals(<int>[2, 14, 14, 15, 15]));
      },
    );

    test('QrSessionService creates, reads, completes, and disposes session', () async {
      bool scanned = false;
      bool deleted = false;
      String? patchedReward;
      final MockClient mockClient = MockClient((http.Request request) async {
        if (request.method == 'POST') {
          expect(
            request.url.toString(),
            contains('firestore.googleapis.com/v1/projects/spinova-app-9482'),
          );
          return http.Response(request.body, 200);
        }
        if (request.method == 'PATCH') {
          final Map<String, dynamic> decoded =
              jsonDecode(request.body) as Map<String, dynamic>;
          final Map<String, dynamic> fields =
              decoded['fields'] as Map<String, dynamic>;
          patchedReward =
              (fields['rewardLabel'] as Map<String, dynamic>)['stringValue']
                  as String;
          return http.Response(request.body, 200);
        }
        if (request.method == 'DELETE') {
          deleted = true;
          return http.Response('', 200);
        }
        return http.Response(
          jsonEncode(<String, Object?>{
            'fields': <String, Object?>{
              'scanned': <String, Object?>{'booleanValue': scanned},
            },
          }),
          200,
        );
      });

      final QrSessionService service = QrSessionService(client: mockClient);
      final QrSession session = await service.createSession();
      expect(
        session.scanUrl,
        'https://spinova-app-9482.web.app/scan?token=${session.token}',
      );
      expect(await service.isSessionScanned(session.token), isFalse);

      scanned = true;
      expect(await service.isSessionScanned(session.token), isTrue);

      await service.completeSession(
        session.token,
        rewardLabel: '30% off',
        isWin: true,
      );
      expect(patchedReward, '30% off');

      await service.disposeSession(session.token);
      expect(deleted, isTrue);
      service.dispose();
    });

    testWidgets(
      'QR scan removes QR, spins wheel, publishes award to phone, and regenerates QR 10s after stopping',
      (WidgetTester tester) async {
        final _FakeQrSessionService fakeService = _FakeQrSessionService();
        await tester.pumpWidget(SpinovaApp(qrSessionService: fakeService));
        await tester.pump();

        // Initially shows QR #1 below the wheel
        expect(fakeService.createdCount, 1);
        expect(find.byType(QrCodeView), findsOneWidget);
        expect(
          tester.widget<QrCodeView>(find.byType(QrCodeView)).data,
          'https://spinova-app-9482.web.app/scan?token=test_token_1',
        );

        // Another device scans the QR
        fakeService.triggerScan();
        await tester.pump();

        // QR disappears immediately and wheel begins spinning
        expect(find.byType(QrCodeView), findsNothing);
        expect(find.text('Good luck! Wheel is spinning...'), findsOneWidget);
        expect(find.text('Wheel is spinning...'), findsOneWidget);
        expect(fakeService.completedAwards.containsKey('test_token_1'), isFalse);

        // Settle the 4.2s wheel spin animation -> reward is published for phone & 10s countdown begins
        await tester.pumpAndSettle();
        expect(find.byType(QrCodeView), findsNothing);
        expect(
          find.textContaining(RegExp(r'You won|Better luck next time')),
          findsOneWidget,
        );
        expect(fakeService.completedAwards.containsKey('test_token_1'), isTrue);
        expect(find.text('New QR in 10s...'), findsOneWidget);

        // Advance 5 seconds after stopping -> still waiting (New QR in 5s...)
        for (int i = 0; i < 5; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(find.byType(QrCodeView), findsNothing);
        expect(find.text('New QR in 5s...'), findsOneWidget);

        // Advance remaining 5 seconds (10s after stopping) -> old session disposed & new QR #2 regenerates
        for (int i = 0; i < 5; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.pump();
        await tester.pump();

        expect(fakeService.disposedTokens, equals(<String>['test_token_1']));
        expect(fakeService.createdCount, 2);
        expect(find.byType(QrCodeView), findsOneWidget);
        expect(
          tester.widget<QrCodeView>(find.byType(QrCodeView)).data,
          'https://spinova-app-9482.web.app/scan?token=test_token_2',
        );

        fakeService.dispose();
      },
    );

    test('SpinHistoryService persists, loads, and clears spin entries', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SpinHistoryService service = SpinHistoryService();

      expect(await service.loadHistory(), isEmpty);

      final SpinHistoryEntry entry = SpinHistoryEntry(
        id: '1',
        rewardLabel: '30% off',
        color: const Color(0xFF10B981),
        isWin: true,
        triggerSource: 'QR Scan',
        timestamp: DateTime(2026, 12, 16, 17, 15),
      );
      await service.saveHistory(<SpinHistoryEntry>[entry]);

      final List<SpinHistoryEntry> loaded = await service.loadHistory();
      expect(loaded.length, 1);
      expect(loaded.first.rewardLabel, '30% off');
      expect(loaded.first.isWin, isTrue);
      expect(loaded.first.triggerSource, 'QR Scan');

      await service.clearHistory();
      expect(await service.loadHistory(), isEmpty);

      await service.saveCompletedSpins(29);
      expect(await service.loadCompletedSpins(), 29);
    });

    testWidgets(
      'displays Spins: 29/60 in Total spins section and increments after spin',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          SpinHistoryService.completedSpinsKey: 29,
        });
        final _FakeQrSessionService fakeService = _FakeQrSessionService();
        final SpinHistoryService historyService = SpinHistoryService();

        await tester.pumpWidget(
          SpinovaApp(
            qrSessionService: fakeService,
            historyService: historyService,
          ),
        );
        await tester.pumpAndSettle();

        // Check drawer shows 29/60 before spinning
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Spins: 29/60'), findsOneWidget);

        await tester.tap(find.text('Winning chances'));
        await tester.pumpAndSettle();
        expect(find.text('Spins: 29/60'), findsOneWidget);
        expect(find.text('Total spins'), findsOneWidget);

        // Return to Spin Wheel, complete 1 spin -> becomes 30/60
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Spin Wheel'));
        await tester.pumpAndSettle();

        fakeService.triggerScan();
        await tester.pump();
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Winning chances'));
        await tester.pumpAndSettle();
        expect(find.text('Spins: 30/60'), findsOneWidget);

        // Reset completed spins count back to 0/60
        await tester.tap(find.text('Reset'));
        await tester.pump();
        expect(find.text('Spins: 0/60'), findsOneWidget);

        fakeService.dispose();
      },
    );

    testWidgets(
      'records completed spins in History page accessible from sidebar',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final _FakeQrSessionService fakeService = _FakeQrSessionService();
        final SpinHistoryService historyService = SpinHistoryService();

        await tester.pumpWidget(
          SpinovaApp(
            qrSessionService: fakeService,
            historyService: historyService,
          ),
        );
        await tester.pump();

        // Trigger a QR scan spin and wait for it to finish
        fakeService.triggerScan();
        await tester.pump();
        await tester.pumpAndSettle();

        // Open sidebar drawer -> History
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
        expect(find.text('History'), findsOneWidget);

        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();

        // Verify menu bar button (no back button) and recorded entry
        expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
        expect(find.byType(BackButton), findsNothing);
        expect(find.text('Total Spins'), findsOneWidget);
        expect(find.textContaining('QR Scan'), findsOneWidget);

        // Clear history via confirmation dialog
        await tester.tap(find.byIcon(Icons.delete_sweep_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Clear'));
        await tester.pumpAndSettle();

        expect(find.text('No spin history yet'), findsOneWidget);

        fakeService.dispose();
      },
    );

    testWidgets(
      'enforces finite per-reward quotas without replacement for 10 total spins',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final _FakeQrSessionService fakeService = _FakeQrSessionService();
        final SpinHistoryService historyService = SpinHistoryService();

        await tester.pumpWidget(
          SpinovaApp(
            qrSessionService: fakeService,
            historyService: historyService,
          ),
        );
        await tester.pumpAndSettle();

        // Set Total spins = 10 -> [1, 1, 2, 2, 2, 2]
        await tester.tap(find.byIcon(Icons.menu_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Winning chances'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey<String>('total_spins_field')),
          '10',
        );
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        // Spin all 10 spins
        for (int s = 0; s < 10; s++) {
          await tester.tap(find.text('SPIN'));
          await tester.pump();
          await tester.pumpAndSettle();
        }

        // Pool is now exhausted: 10/10 completed, DONE shown, QR hidden
        expect(find.text('All 10/10 spins completed'), findsOneWidget);
        expect(find.text('DONE'), findsOneWidget);
        expect(find.byType(QrCodeView), findsNothing);

        // Check persisted history counts match exact quotas [1, 1, 2, 2, 2, 2]
        final List<dynamic> recorded = await historyService.loadHistory();
        expect(recorded.length, 10);
        final Map<String, int> counts = <String, int>{};
        for (final dynamic entry in recorded) {
          final String label = (entry as dynamic).rewardLabel as String;
          counts[label] = (counts[label] ?? 0) + 1;
        }
        expect(counts['10% off'], 1);
        expect(counts['20% off'], 1);
        expect(counts['30% off'], 2);
        expect(counts['40% off'], 2);
        expect(counts['50% off'], 2);
        expect(counts['Better luck next time'], 2);

        // Reset Spins restores 0/10 and regenerates QR
        await tester.tap(find.text('Reset Spins'));
        await tester.pump();
        await tester.pump();
        expect(find.text('SPIN'), findsOneWidget);
        expect(find.byType(QrCodeView), findsOneWidget);

        fakeService.dispose();
      },
    );
  });
}
