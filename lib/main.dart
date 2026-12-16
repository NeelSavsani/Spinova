import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'models/wheel_segment.dart';
import 'pages/admin_settings_page.dart';
import 'pages/qr_screen.dart';
import 'pages/winning_chances_page.dart';
import 'services/wheel_sound_player.dart';
import 'widgets/spinning_wheel.dart';

void main() {
  runApp(const SpinovaApp());
}

/// Root application widget for Spinova.
class SpinovaApp extends StatelessWidget {
  const SpinovaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Spinova',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SpinWheelPage(),
    );
  }
}

/// Main screen displaying the centered 6-piece spinning wheel and result card.
class SpinWheelPage extends StatefulWidget {
  const SpinWheelPage({super.key});

  @override
  State<SpinWheelPage> createState() => _SpinWheelPageState();
}

class _SpinWheelPageState extends State<SpinWheelPage> {
  final SpinningWheelController _wheelController = SpinningWheelController();
  final WheelSoundPlayer _soundPlayer = WheelSoundPlayer();
  List<WheelSegment> _segments = List<WheelSegment>.of(defaultWheelSegments);
  List<int> _rewardSpins = List<int>.filled(defaultWheelSegments.length, 10);
  WheelSegment? _lastResult;
  bool _isSpinning = false;
  bool _soundEnabled = true;

  @override
  void dispose() {
    _wheelController.dispose();
    super.dispose();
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

  void _handleSpinEnd(WheelSegment segment) {
    setState(() {
      _isSpinning = false;
      _lastResult = segment;
    });
  }

  Future<void> _openAdminSettings() async {
    if (_isSpinning) return;
    final List<WheelSegment>? updated =
        await Navigator.of(context).push<List<WheelSegment>>(
      MaterialPageRoute<List<WheelSegment>>(
        builder: (_) => AdminSettingsPage(initialSegments: _segments),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _segments = updated;
        if (_rewardSpins.length != updated.length) {
          _rewardSpins = List<int>.filled(updated.length, 10);
        }
        _lastResult = null;
      });
    }
  }

  Future<void> _openWinningChances() async {
    if (_isSpinning) return;
    final List<int>? updatedSpins =
        await Navigator.of(context).push<List<int>>(
      MaterialPageRoute<List<int>>(
        builder: (_) => WinningChancesPage(
          segments: _segments,
          initialRewardSpins: _rewardSpins,
        ),
      ),
    );
    if (updatedSpins != null && mounted) {
      setState(() {
        _rewardSpins = updatedSpins;
      });
    }
  }

  Future<void> _openQrScreen() async {
    if (_isSpinning) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const QrScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: _HomeDrawer(
        segmentCount: _segments.length,
        isSpinning: _isSpinning,
        onOpenAdminSettings: _openAdminSettings,
        onOpenWinningChances: _openWinningChances,
        onOpenQrScreen: _openQrScreen,
      ),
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
                  final double maxWheelByHeight = constraints.maxHeight - 280;
                  final double wheelSize = math
                      .min(maxWheelByWidth, maxWheelByHeight)
                      .clamp(200.0, 380.0);

                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Spin & Win',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tap SPIN across ${_segments.length} rewards',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                          ),
                          const SizedBox(height: 20),
                          SpinningWheel(
                            segments: _segments,
                            segmentWeights: _rewardSpins,
                            controller: _wheelController,
                            soundPlayer: _soundPlayer,
                            size: wheelSize,
                            onSpinStart: _handleSpinStart,
                            onSpinEnd: _handleSpinEnd,
                          ),
                          const SizedBox(height: 20),
                          _ResultBanner(
                            result: _lastResult,
                            isSpinning: _isSpinning,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed:
                                _isSpinning ? null : _wheelController.spin,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFFACC15),
                              foregroundColor: const Color(0xFF0F172A),
                              disabledBackgroundColor:
                                  Colors.white.withValues(alpha: 0.14),
                              disabledForegroundColor:
                                  Colors.white.withValues(alpha: 0.5),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                                vertical: 16,
                              ),
                              textStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            icon: Icon(
                              _isSpinning
                                  ? Icons.hourglass_top_rounded
                                  : Icons.card_giftcard_rounded,
                            ),
                            label: Text(
                              _isSpinning ? 'SPINNING...' : 'SPIN THE WHEEL',
                            ),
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
      message = 'Press SPIN to reveal your reward';
      icon = Icons.card_giftcard_rounded;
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
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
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
            Icon(icon, color: accentColor, size: 22),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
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
    required this.segmentCount,
    required this.isSpinning,
    required this.onOpenAdminSettings,
    required this.onOpenWinningChances,
    required this.onOpenQrScreen,
  });

  final int segmentCount;
  final bool isSpinning;
  final VoidCallback onOpenAdminSettings;
  final VoidCallback onOpenWinningChances;
  final VoidCallback onOpenQrScreen;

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
              selected: true,
              onTap: () => Navigator.of(context).pop(),
            ),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_rounded),
              title: const Text('Admin Settings'),
              subtitle: Text(
                isSpinning
                    ? 'Wait for current spin to finish'
                    : 'Configure rewards, pieces & colors',
              ),
              enabled: !isSpinning,
              onTap: () {
                Navigator.of(context).pop();
                onOpenAdminSettings();
              },
            ),
            ListTile(
              leading: const Icon(Icons.bar_chart_rounded),
              title: const Text('Winning chances'),
              subtitle: Text(
                isSpinning
                    ? 'Wait for current spin to finish'
                    : 'Configure total & per-reward spins',
              ),
              enabled: !isSpinning,
              onTap: () {
                Navigator.of(context).pop();
                onOpenWinningChances();
              },
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_2_rounded),
              title: const Text('QR Code'),
              subtitle: Text(
                isSpinning
                    ? 'Wait for current spin to finish'
                    : 'Display QR for another device to scan',
              ),
              enabled: !isSpinning,
              onTap: () {
                Navigator.of(context).pop();
                onOpenQrScreen();
              },
            ),
          ],
        ),
      ),
    );
  }
}
