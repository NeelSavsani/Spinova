import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'models/spin_history_entry.dart';
import 'models/wheel_segment.dart';
import 'pages/admin_settings_page.dart';
import 'pages/history_page.dart';
import 'pages/winning_chances_page.dart';
import 'services/qr_session_service.dart';
import 'services/spin_history_service.dart';
import 'services/wheel_sound_player.dart';
import 'utils/debug_route_observer.dart';
import 'widgets/qr_code_view.dart';
import 'widgets/spinning_wheel.dart';

void main() {
  runApp(const SpinovaApp());
}

/// Root application widget for Spinova.
class SpinovaApp extends StatelessWidget {
  const SpinovaApp({
    super.key,
    this.qrSessionService,
    this.historyService,
    this.routeObserver,
    this.routes,
  });

  static final DebugRouteObserver _defaultRouteObserver = DebugRouteObserver();

  /// Optional QR session service override for testing.
  final QrSessionService? qrSessionService;

  /// Optional spin history persistence service override for testing.
  final SpinHistoryService? historyService;

  /// Optional route observer override (primarily for tests).
  final DebugRouteObserver? routeObserver;

  /// Optional named routes registered centrally alongside [home].
  final Map<String, WidgetBuilder>? routes;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Spinova',
      debugShowCheckedModeBanner: false,
      navigatorObservers: <NavigatorObserver>[
        routeObserver ?? _defaultRouteObserver,
      ],
      routes: routes ?? const <String, WidgetBuilder>{},
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: SpinWheelPage(
        qrSessionService: qrSessionService,
        historyService: historyService,
      ),
    );
  }
}

/// Main screen displaying the centered spinning wheel, result card, and a
/// single-use QR code below the wheel that triggers a spin when scanned and
/// regenerates 10 seconds later.
class SpinWheelPage extends StatefulWidget {
  const SpinWheelPage({
    super.key,
    this.qrSessionService,
    this.historyService,
  });

  /// Optional QR session service override for testing.
  final QrSessionService? qrSessionService;

  /// Optional spin history persistence service override for testing.
  final SpinHistoryService? historyService;

  @override
  State<SpinWheelPage> createState() => _SpinWheelPageState();
}

enum _HomeSection { spinWheel, adminSettings, winningChances, history }

class _SpinWheelPageState extends State<SpinWheelPage> {
  static const Duration _qrRegenDelay = Duration(seconds: 10);

  final SpinningWheelController _wheelController = SpinningWheelController();
  final WheelSoundPlayer _soundPlayer = WheelSoundPlayer();

  late final QrSessionService _qrService;
  late final bool _ownsQrService;
  late final SpinHistoryService _historyService;

  StreamSubscription<bool>? _scanSubscription;
  Timer? _qrRegenTimer;
  Timer? _qrCountdownTimer;

  List<WheelSegment> _segments = List<WheelSegment>.of(defaultWheelSegments);
  List<int> _rewardSpins = List<int>.filled(defaultWheelSegments.length, 10);
  List<int> _remainingRewardSpins =
      List<int>.filled(defaultWheelSegments.length, 10);
  List<SpinHistoryEntry> _history = <SpinHistoryEntry>[];
  int _completedSpins = 0;
  WheelSegment? _lastResult;
  bool _isSpinning = false;
  bool _soundEnabled = true;
  _HomeSection _currentSection = _HomeSection.spinWheel;
  String _pendingTriggerSource = 'Manual Spin';

  QrSession? _qrSession;
  bool _qrLoading = true;
  String? _qrError;
  bool _pendingRegenAfterSpin = false;
  String? _activeScannedToken;
  int _regenSecondsRemaining = 0;

  @override
  void initState() {
    super.initState();
    _ownsQrService = widget.qrSessionService == null;
    _qrService = widget.qrSessionService ?? QrSessionService();
    _historyService = widget.historyService ?? SpinHistoryService();
    _loadHistory();
    _createQrSession();
  }

  Future<void> _loadHistory() async {
    final List<SpinHistoryEntry> loaded = await _historyService.loadHistory();
    final int completed = await _historyService.loadCompletedSpins();
    final List<int>? savedQuotas = await _historyService.loadRewardSpins();
    final List<int>? savedRemaining =
        await _historyService.loadRemainingSpins();
    if (!mounted) return;
    setState(() {
      if (loaded.isNotEmpty) {
        _history = <SpinHistoryEntry>[..._history, ...loaded];
      }
      if (savedQuotas != null && savedQuotas.length == _segments.length) {
        _rewardSpins = savedQuotas;
      }
      if (savedRemaining != null &&
          savedRemaining.length == _segments.length) {
        _remainingRewardSpins = savedRemaining;
      } else {
        _remainingRewardSpins = List<int>.of(_rewardSpins);
      }
      if (completed > _completedSpins) {
        _completedSpins = completed;
      }
      if (!_hasRemainingSpins) {
        _qrSession = null;
        _qrLoading = false;
      }
    });
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
    _qrRegenTimer?.cancel();
    _qrCountdownTimer?.cancel();
    final String? tokenToDispose = _activeScannedToken;
    _activeScannedToken = null;
    if (tokenToDispose != null) {
      unawaited(_qrService.disposeSession(tokenToDispose));
    }
    if (_ownsQrService) {
      _qrService.dispose();
    }
    _wheelController.dispose();
    super.dispose();
  }

  Future<void> _createQrSession() async {
    final StreamSubscription<bool>? prevSub = _scanSubscription;
    _scanSubscription = null;
    if (prevSub != null) {
      unawaited(prevSub.cancel());
    }
    _qrRegenTimer?.cancel();
    _qrRegenTimer = null;
    _qrCountdownTimer?.cancel();
    _qrCountdownTimer = null;

    final String? oldScannedToken = _activeScannedToken;
    _activeScannedToken = null;
    if (oldScannedToken != null) {
      unawaited(_qrService.disposeSession(oldScannedToken));
    }

    if (!mounted) return;
    if (!_hasRemainingSpins) {
      setState(() {
        _qrLoading = false;
        _qrError = null;
        _qrSession = null;
        _pendingRegenAfterSpin = false;
        _regenSecondsRemaining = 0;
      });
      return;
    }

    setState(() {
      _qrLoading = true;
      _qrError = null;
      _qrSession = null;
      _pendingRegenAfterSpin = false;
      _regenSecondsRemaining = 0;
    });

    try {
      final QrSession session = await _qrService.createSession();
      if (!mounted) return;
      setState(() {
        _qrSession = session;
        _qrLoading = false;
      });
      _scanSubscription =
          _qrService.watchSessionScanned(session.token).listen((bool scanned) {
        if (!mounted || !scanned) return;
        _onQrScanned(session.token);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _qrLoading = false;
        _qrError = 'Could not load QR code';
      });
    }
  }

  void _onQrScanned(String scannedToken) {
    _scanSubscription?.cancel();
    _scanSubscription = null;
    _qrRegenTimer?.cancel();
    _qrCountdownTimer?.cancel();

    setState(() {
      _qrSession = null;
      _qrLoading = false;
      _qrError = null;
      _activeScannedToken = scannedToken;
      _pendingRegenAfterSpin = true;
      _pendingTriggerSource = 'QR Scan';
      _regenSecondsRemaining = 0;
    });

    _wheelController.spin();
  }

  void _startQrRegenCountdown() {
    _qrRegenTimer?.cancel();
    _qrCountdownTimer?.cancel();

    setState(() {
      _regenSecondsRemaining = _qrRegenDelay.inSeconds;
    });

    _qrCountdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_regenSecondsRemaining > 1) {
          _regenSecondsRemaining--;
        } else {
          _regenSecondsRemaining = 0;
          timer.cancel();
        }
      });
    });

    _qrRegenTimer = Timer(_qrRegenDelay, _createQrSession);
  }

  void _toggleSound() {
    setState(() {
      _soundEnabled = !_soundEnabled;
      _soundPlayer.enabled = _soundEnabled;
    });
  }

  void _handleSpinStart() {
    setState(() {
      _isSpinning = true;
    });
  }

  void _handleSpinEndAtIndex(int winningIndex) {
    final WheelSegment segment = _segments[winningIndex];
    final bool shouldRegenerate = _pendingRegenAfterSpin;
    final String? scannedToken = _activeScannedToken;
    final DateTime now = DateTime.now();
    final SpinHistoryEntry entry = SpinHistoryEntry(
      id: '${now.microsecondsSinceEpoch}',
      rewardLabel: segment.label,
      color: segment.color,
      isWin: segment.isWin,
      triggerSource: _pendingTriggerSource,
      timestamp: now,
    );

    final List<int> nextRemaining = List<int>.of(_remainingRewardSpins);
    if (winningIndex >= 0 &&
        winningIndex < nextRemaining.length &&
        nextRemaining[winningIndex] > 0) {
      nextRemaining[winningIndex]--;
    }
    final bool stillHasSpins =
        nextRemaining.fold<int>(0, (sum, value) => sum + value) > 0;

    if (!stillHasSpins) {
      unawaited(_scanSubscription?.cancel());
      _scanSubscription = null;
    }

    setState(() {
      _isSpinning = false;
      _lastResult = segment;
      _pendingRegenAfterSpin = false;
      _pendingTriggerSource = 'Manual Spin';
      _completedSpins++;
      _remainingRewardSpins = nextRemaining;
      _history = <SpinHistoryEntry>[entry, ..._history];
      if (!stillHasSpins) {
        _qrSession = null;
        _qrLoading = false;
        _regenSecondsRemaining = 0;
      }
    });
    unawaited(_historyService.saveHistory(_history));
    unawaited(_historyService.saveCompletedSpins(_completedSpins));
    unawaited(_historyService.saveRemainingSpins(_remainingRewardSpins));

    if (scannedToken != null) {
      unawaited(
        _qrService.completeSession(
          scannedToken,
          rewardLabel: segment.label,
          isWin: segment.isWin,
        ),
      );
    }
    if (shouldRegenerate && stillHasSpins) {
      _startQrRegenCountdown();
    }
  }

  void _clearHistory() {
    setState(() {
      _history = <SpinHistoryEntry>[];
    });
    unawaited(_historyService.clearHistory());
  }

  void _resetCompletedSpins() {
    final bool needNewQr =
        _qrSession == null && !_qrLoading && _qrRegenTimer == null;
    setState(() {
      _completedSpins = 0;
      _remainingRewardSpins = List<int>.of(_rewardSpins);
    });
    unawaited(_historyService.saveCompletedSpins(0));
    unawaited(_historyService.saveRemainingSpins(_remainingRewardSpins));
    if (needNewQr && _hasRemainingSpins) {
      unawaited(_createQrSession());
    }
  }

  void _selectSection(_HomeSection section) {
    if (_isSpinning && section != _HomeSection.spinWheel) return;
    setState(() {
      _currentSection = section;
    });
  }

  void _handleAdminSave(List<WheelSegment> updated) {
    setState(() {
      _segments = updated;
      if (_rewardSpins.length != updated.length) {
        _rewardSpins = List<int>.filled(updated.length, 10);
        _remainingRewardSpins = List<int>.filled(updated.length, 10);
        _completedSpins = 0;
        unawaited(_historyService.saveRewardSpins(_rewardSpins));
        unawaited(_historyService.saveRemainingSpins(_remainingRewardSpins));
        unawaited(_historyService.saveCompletedSpins(0));
      }
      _lastResult = null;
      _currentSection = _HomeSection.spinWheel;
    });
  }

  void _handleWinningChancesSave(List<int> updatedSpins) {
    final bool quotasChanged = !_listsEqual(_rewardSpins, updatedSpins);
    final bool shouldResetPool = quotasChanged || !_hasRemainingSpins;
    final bool needNewQr =
        _qrSession == null && !_qrLoading && _qrRegenTimer == null;

    setState(() {
      _rewardSpins = updatedSpins;
      if (shouldResetPool) {
        _remainingRewardSpins = List<int>.of(updatedSpins);
        _completedSpins = 0;
      }
      _currentSection = _HomeSection.spinWheel;
    });

    unawaited(_historyService.saveRewardSpins(_rewardSpins));
    if (shouldResetPool) {
      unawaited(_historyService.saveRemainingSpins(_remainingRewardSpins));
      unawaited(_historyService.saveCompletedSpins(0));
    }
    if (needNewQr && _hasRemainingSpins) {
      unawaited(_createQrSession());
    }
  }

  bool _listsEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  int get _totalConfiguredSpins =>
      _rewardSpins.fold<int>(0, (sum, value) => sum + value);

  int get _remainingTotal =>
      _remainingRewardSpins.fold<int>(0, (sum, value) => sum + value);

  bool get _hasRemainingSpins => _remainingTotal > 0;

  Widget _buildDrawer() {
    return _HomeDrawer(
      currentSection: _currentSection,
      segmentCount: _segments.length,
      completedSpins: _completedSpins,
      totalConfiguredSpins: _totalConfiguredSpins,
      historyCount: _history.length,
      isSpinning: _isSpinning,
      onSelectSection: _selectSection,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget page;
    switch (_currentSection) {
      case _HomeSection.adminSettings:
        page = AdminSettingsPage(
          key: ValueKey<int>(_segments.hashCode),
          initialSegments: _segments,
          drawer: _buildDrawer(),
          onSave: _handleAdminSave,
        );
      case _HomeSection.winningChances:
        page = WinningChancesPage(
          key: ValueKey<int>(
            Object.hash(
              _segments.length,
              _rewardSpins.hashCode,
              _remainingRewardSpins.hashCode,
              _completedSpins,
            ),
          ),
          segments: _segments,
          initialRewardSpins: _rewardSpins,
          remainingRewardSpins: _remainingRewardSpins,
          completedSpins: _completedSpins,
          onResetCompletedSpins: _resetCompletedSpins,
          drawer: _buildDrawer(),
          onSave: _handleWinningChancesSave,
        );
      case _HomeSection.history:
        page = HistoryPage(
          entries: _history,
          drawer: _buildDrawer(),
          onClearHistory: _clearHistory,
        );
      case _HomeSection.spinWheel:
        page = Scaffold(
          drawer: _buildDrawer(),
          body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.15),
            radius: 1.15,
            colors: [
              Color(0xFF1E1B4B),
              Color(0xFF0F172A),
              Color(0xFF020617),
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final double maxWheelByWidth = constraints.maxWidth - 48;
                  final double maxWheelByHeight = constraints.maxHeight - 335;
                  final double wheelSize = math
                      .min(maxWheelByWidth, maxWheelByHeight)
                      .clamp(180.0, 340.0);
                  final double qrSize =
                      (constraints.maxHeight * 0.22).clamp(124.0, 168.0);

                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Spin & Win',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Scan QR to spin across ${_segments.length} rewards',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SpinningWheel(
                            segments: _segments,
                            segmentWeights: _remainingRewardSpins,
                            canSpin: _hasRemainingSpins,
                            controller: _wheelController,
                            soundPlayer: _soundPlayer,
                            size: wheelSize,
                            onSpinStart: _handleSpinStart,
                            onSpinEndIndex: _handleSpinEndAtIndex,
                          ),
                          const SizedBox(height: 16),
                          _ResultBanner(
                            result: _lastResult,
                            isSpinning: _isSpinning,
                          ),
                          const SizedBox(height: 14),
                          _QrSpinSection(
                            session: _qrSession,
                            isLoading: _qrLoading,
                            isSpinning: _isSpinning,
                            hasRemainingSpins: _hasRemainingSpins,
                            completedSpins: _completedSpins,
                            totalConfiguredSpins: _totalConfiguredSpins,
                            errorMessage: _qrError,
                            regenSecondsRemaining: _regenSecondsRemaining,
                            qrSize: qrSize,
                            onRetry: _createQrSession,
                            onResetSpins: _resetCompletedSpins,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              Positioned(
                top: 8,
                left: 12,
                child: Builder(
                  builder: (scaffoldContext) => IconButton(
                    tooltip: 'Open menu',
                    onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.menu_rounded),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 12,
                child: IconButton(
                  tooltip: _soundEnabled ? 'Mute sound' : 'Unmute sound',
                  onPressed: _toggleSound,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    foregroundColor: Colors.white,
                  ),
                  icon: Icon(
                    _soundEnabled
                        ? Icons.volume_up_rounded
                        : Icons.volume_off_rounded,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    }

    return PopScope(
      canPop: _currentSection == _HomeSection.spinWheel,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop && _currentSection != _HomeSection.spinWheel) {
          setState(() {
            _currentSection = _HomeSection.spinWheel;
          });
        }
      },
      child: page,
    );
  }
}

class _QrSpinSection extends StatelessWidget {
  const _QrSpinSection({
    required this.session,
    required this.isLoading,
    required this.isSpinning,
    required this.hasRemainingSpins,
    required this.completedSpins,
    required this.totalConfiguredSpins,
    required this.errorMessage,
    required this.regenSecondsRemaining,
    required this.qrSize,
    required this.onRetry,
    required this.onResetSpins,
  });

  final QrSession? session;
  final bool isLoading;
  final bool isSpinning;
  final bool hasRemainingSpins;
  final int completedSpins;
  final int totalConfiguredSpins;
  final String? errorMessage;
  final int regenSecondsRemaining;
  final double qrSize;
  final VoidCallback onRetry;
  final VoidCallback onResetSpins;

  @override
  Widget build(BuildContext context) {
    if (session != null) {
      return Column(
        key: ValueKey<String>('qr_${session!.token}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          QrCodeView(data: session!.scanUrl, size: qrSize),
          const SizedBox(height: 8),
          Text(
            'Scan QR code to spin',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    if (isLoading) {
      return SizedBox(
        height: qrSize,
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Color(0xFFFACC15)),
              SizedBox(height: 10),
              Text(
                'Generating QR...',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (errorMessage != null) {
      return SizedBox(
        height: qrSize,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                errorMessage!,
                style: const TextStyle(color: Color(0xFFF87171), fontSize: 13),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry QR'),
              ),
            ],
          ),
        ),
      );
    }

    if (!hasRemainingSpins && !isSpinning) {
      return SizedBox(
        height: qrSize,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'All $completedSpins/$totalConfiguredSpins spins completed',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: onResetSpins,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFACC15),
                  foregroundColor: const Color(0xFF0F172A),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Reset Spins'),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: qrSize,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: Text(
            isSpinning
                ? 'Wheel is spinning...'
                : (regenSecondsRemaining > 0
                    ? 'New QR in ${regenSecondsRemaining}s...'
                    : 'Preparing new QR...'),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultBanner extends StatelessWidget {
  const _ResultBanner({
    required this.result,
    required this.isSpinning,
  });

  final WheelSegment? result;
  final bool isSpinning;

  @override
  Widget build(BuildContext context) {
    final String message;
    final IconData icon;
    final Color accentColor;

    if (isSpinning) {
      message = 'Good luck! Wheel is spinning...';
      icon = Icons.autorenew_rounded;
      accentColor = const Color(0xFF38BDF8);
    } else if (result == null) {
      message = 'Scan the QR code below to spin';
      icon = Icons.qr_code_scanner_rounded;
      accentColor = Colors.white70;
    } else if (result!.isWin) {
      message = 'Congratulations! You won ${result!.label}!';
      icon = Icons.celebration_rounded;
      accentColor = const Color(0xFF34D399);
    } else {
      message = 'Better luck next time! Spin again.';
      icon = Icons.sentiment_satisfied_alt_rounded;
      accentColor = const Color(0xFFFBBF24);
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: Container(
        key: ValueKey<String>(message),
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: accentColor, size: 20),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeDrawer extends StatelessWidget {
  const _HomeDrawer({
    required this.currentSection,
    required this.segmentCount,
    required this.completedSpins,
    required this.totalConfiguredSpins,
    required this.historyCount,
    required this.isSpinning,
    required this.onSelectSection,
  });

  final _HomeSection currentSection;
  final int segmentCount;
  final int completedSpins;
  final int totalConfiguredSpins;
  final int historyCount;
  final bool isSpinning;
  final ValueChanged<_HomeSection> onSelectSection;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: const Color(0xFF0F172A),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF312E81), Color(0xFF1E1B4B)],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset(
                      'assets/images/Spinova.png',
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Spinova',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$segmentCount active wheel pieces',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.play_circle_outline_rounded),
              title: const Text('Spin Wheel'),
              selected: currentSection == _HomeSection.spinWheel,
              onTap: () {
                Navigator.of(context).pop();
                onSelectSection(_HomeSection.spinWheel);
              },
            ),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_rounded),
              title: const Text('Admin Settings'),
              subtitle: Text(
                isSpinning
                    ? 'Wait for current spin to finish'
                    : 'Configure rewards, pieces & colors',
              ),
              selected: currentSection == _HomeSection.adminSettings,
              enabled: !isSpinning,
              onTap: () {
                Navigator.of(context).pop();
                onSelectSection(_HomeSection.adminSettings);
              },
            ),
            ListTile(
              leading: const Icon(Icons.bar_chart_rounded),
              title: const Text('Winning chances'),
              subtitle: Text(
                isSpinning
                    ? 'Wait for current spin to finish'
                    : 'Spins: $completedSpins/$totalConfiguredSpins',
              ),
              selected: currentSection == _HomeSection.winningChances,
              enabled: !isSpinning,
              onTap: () {
                Navigator.of(context).pop();
                onSelectSection(_HomeSection.winningChances);
              },
            ),
            ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('History'),
              subtitle: Text(
                isSpinning
                    ? 'Wait for current spin to finish'
                    : '$historyCount recorded ${historyCount == 1 ? 'spin' : 'spins'}',
              ),
              selected: currentSection == _HomeSection.history,
              enabled: !isSpinning,
              onTap: () {
                Navigator.of(context).pop();
                onSelectSection(_HomeSection.history);
              },
            ),
          ],
        ),
      ),
    );
  }
}
