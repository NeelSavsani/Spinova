import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/wheel_segment.dart';
import '../services/wheel_sound_player.dart';

/// Controller that allows external widgets (like a Spin button) to trigger
/// a [SpinningWheel] animation and observe whether a spin is in progress.
class SpinningWheelController extends ChangeNotifier {
  VoidCallback? _spinHandler;
  bool _isSpinning = false;

  /// Whether the attached wheel is currently spinning.
  bool get isSpinning => _isSpinning;

  /// Starts a spin if the wheel is attached and not already spinning.
  void spin() {
    if (_isSpinning) return;
    _spinHandler?.call();
  }

  void _attach(VoidCallback handler) {
    _spinHandler = handler;
  }

  void _detach(VoidCallback handler) {
    if (_spinHandler == handler) {
      _spinHandler = null;
    }
  }

  void _setSpinning(bool spinning) {
    if (_isSpinning == spinning) return;
    _isSpinning = spinning;
    notifyListeners();
  }
}

/// Interactive spinning prize wheel with a top pointer and center spin hub.
class SpinningWheel extends StatefulWidget {
  const SpinningWheel({
    super.key,
    required this.segments,
    this.segmentWeights,
    this.canSpin = true,
    this.controller,
    this.soundPlayer,
    this.onSpinStart,
    this.onPegHit,
    this.onSpinEnd,
    this.onSpinEndIndex,
    this.spinDuration = const Duration(milliseconds: 4200),
    this.size = 320,
    this.random,
  });

  /// Ordered segments drawn clockwise starting at 12 o'clock.
  final List<WheelSegment> segments;

  /// Optional per-segment spin weights matching [segments.length].
  final List<int>? segmentWeights;

  /// Whether spinning is currently allowed (false when spin quota is exhausted).
  final bool canSpin;

  /// Optional controller to trigger spins programmatically.
  final SpinningWheelController? controller;

  /// Optional sound player for peg-hit ticks and result chimes.
  final WheelSoundPlayer? soundPlayer;

  /// Called when a spin animation starts.
  final VoidCallback? onSpinStart;

  /// Called each time a circumference peg hits the top triangle needle.
  final VoidCallback? onPegHit;

  /// Called when the wheel settles with the winning [WheelSegment].
  final ValueChanged<WheelSegment>? onSpinEnd;

  /// Called when the wheel settles with the winning segment index.
  final ValueChanged<int>? onSpinEndIndex;

  /// Total duration of a single spin animation.
  final Duration spinDuration;

  /// Diameter of the wheel in logical pixels.
  final double size;

  /// Optional [math.Random] instance for deterministic testing.
  final math.Random? random;

  @override
  State<SpinningWheel> createState() => _SpinningWheelState();
}

class _SpinningWheelState extends State<SpinningWheel>
    with TickerProviderStateMixin {
  late final AnimationController _animationController;
  late final AnimationController _needleController;
  late final Animation<double> _needleAngleAnimation;
  late final Animation<double> _needleImpactAnimation;
  late final math.Random _random;
  late Animation<double> _rotationAnimation;

  double _currentAngle = 0;
  int _lastPegIndex = 0;
  bool _isPegPhaseEven = true;
  Timer? _pegBlinkTimer;

  @override
  void initState() {
    super.initState();
    _random = widget.random ?? math.Random();
    _lastPegIndex = widget.segments.isEmpty
        ? 0
        : computePegCrossingIndex(_currentAngle, widget.segments.length);

    _animationController = AnimationController(
      vsync: this,
      duration: widget.spinDuration,
    );
    _rotationAnimation = AlwaysStoppedAnimation<double>(_currentAngle);

    _needleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 145),
    );

    // Negative rotation around the top pivot pushes the needle tip rightward,
    // matching the clockwise motion of the peg striking it.
    _needleAngleAnimation = TweenSequence<double>([
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0.0, end: -0.40)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 26,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: -0.40, end: 0.09)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0.09, end: 0.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 34,
      ),
    ]).animate(_needleController);

    _needleImpactAnimation = TweenSequence<double>([
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        weight: 20,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 80,
      ),
    ]).animate(_needleController);

    _animationController.addListener(() {
      final double nextAngle = _rotationAnimation.value;
      if (widget.segments.isNotEmpty) {
        final int pegIndex =
            computePegCrossingIndex(nextAngle, widget.segments.length);
        if (_animationController.isAnimating && pegIndex != _lastPegIndex) {
          _lastPegIndex = pegIndex;
          _onPegCrossedNeedle();
        }
      }
      setState(() {
        _currentAngle = nextAngle;
      });
    });

    _animationController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.controller?._setSpinning(false);
        final int winningIndex = resolveSegmentIndex(
          _currentAngle,
          widget.segments.length,
        );
        final WheelSegment winningSegment = widget.segments[winningIndex];
        widget.soundPlayer?.playResult(isWin: winningSegment.isWin);
        widget.onSpinEndIndex?.call(winningIndex);
        widget.onSpinEnd?.call(winningSegment);
      }
    });

    widget.controller?._attach(_startSpin);

    _pegBlinkTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      setState(() {
        _isPegPhaseEven = !_isPegPhaseEven;
      });
    });
  }

  void _onPegCrossedNeedle() {
    _needleController.forward(from: 0);
    widget.soundPlayer?.playPegTick();
    widget.onPegHit?.call();
  }

  @override
  void didUpdateWidget(covariant SpinningWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(_startSpin);
      widget.controller?._attach(_startSpin);
      widget.controller?._setSpinning(_animationController.isAnimating);
    }
    if (oldWidget.spinDuration != widget.spinDuration) {
      _animationController.duration = widget.spinDuration;
    }
    if (!listEquals(oldWidget.segments, widget.segments)) {
      _lastPegIndex = widget.segments.isEmpty
          ? 0
          : computePegCrossingIndex(_currentAngle, widget.segments.length);
    }
  }

  @override
  void dispose() {
    _pegBlinkTimer?.cancel();
    widget.controller?._detach(_startSpin);
    _needleController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _startSpin() {
    if (!widget.canSpin ||
        _animationController.isAnimating ||
        widget.segments.isEmpty) {
      return;
    }

    const double fullTurn = 2 * math.pi;
    final int segmentCount = widget.segments.length;
    final double sliceAngle = fullTurn / segmentCount;

    _lastPegIndex = computePegCrossingIndex(_currentAngle, segmentCount);

    // Pick a target slice (using configured weights when provided) and an
    // interior offset (avoiding slice borders).
    final List<int>? weights = widget.segmentWeights;
    final int targetIndex =
        (weights != null && weights.length == segmentCount)
            ? pickWeightedSegmentIndex(weights, _random)
            : _random.nextInt(segmentCount);
    final double jitter = (_random.nextDouble() * 2 - 1) * (sliceAngle * 0.34);

    // Angle in [0, 2*pi) that places `targetIndex` + jitter under top pointer.
    final double desiredModAngle =
        ((-targetIndex * sliceAngle) + jitter) % fullTurn;
    final double normalizedTarget =
        desiredModAngle < 0 ? desiredModAngle + fullTurn : desiredModAngle;

    final double currentMod = _currentAngle % fullTurn;
    final double normalizedCurrent =
        currentMod < 0 ? currentMod + fullTurn : currentMod;

    double deltaToTarget = normalizedTarget - normalizedCurrent;
    if (deltaToTarget <= 0) {
      deltaToTarget += fullTurn;
    }

    // Add 5 to 8 full clockwise revolutions for realistic momentum.
    final int extraTurns = 5 + _random.nextInt(4);
    final double endAngle = _currentAngle + (extraTurns * fullTurn) + deltaToTarget;

    _rotationAnimation = Tween<double>(
      begin: _currentAngle,
      end: endAngle,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Cubic(0.12, 0.86, 0.22, 1.0),
      ),
    );

    widget.controller?._setSpinning(true);
    widget.onSpinStart?.call();
    _animationController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final double wheelSize = widget.size;
    final double pointerSize = wheelSize * 0.125;
    final double hubSize = wheelSize * 0.24;
    final bool isSpinning = _animationController.isAnimating;

    return SizedBox(
      width: wheelSize,
      height: wheelSize + pointerSize * 0.45,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: pointerSize * 0.45,
            child: Container(
              width: wheelSize,
              height: wheelSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 28,
                    spreadRadius: 2,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Transform.rotate(
                angle: _currentAngle,
                child: CustomPaint(
                  size: Size.square(wheelSize),
                  painter: _WheelPainter(
                    segments: widget.segments,
                    isPegPhaseEven: _isPegPhaseEven,
                  ),
                ),
              ),
            ),
          ),
          // Center interactive SPIN hub
          Positioned(
            top: pointerSize * 0.45 + (wheelSize - hubSize) / 2,
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: (isSpinning || !widget.canSpin) ? null : _startSpin,
                customBorder: const CircleBorder(),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: hubSize,
                  height: hubSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: (isSpinning || !widget.canSpin)
                          ? const [Color(0xFF475569), Color(0xFF1E293B)]
                          : const [Color(0xFFFFFFFF), Color(0xFFE2E8F0)],
                    ),
                    border: Border.all(
                      color: const Color(0xFF0F172A),
                      width: wheelSize * 0.016,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    isSpinning ? '...' : (widget.canSpin ? 'SPIN' : 'DONE'),
                    style: TextStyle(
                      fontSize: hubSize * 0.25,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      color: (isSpinning || !widget.canSpin)
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Animated top triangle needle that flicks & sparks on each peg hit
          Positioned(
            top: 0,
            child: AnimatedBuilder(
              animation: _needleController,
              builder: (context, child) {
                return Transform.rotate(
                  angle: _needleAngleAnimation.value,
                  alignment: const Alignment(0, -0.68),
                  child: CustomPaint(
                    size: Size(pointerSize, pointerSize * 1.18),
                    painter: _PointerPainter(
                      impactIntensity: _needleImpactAnimation.value,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter({
    required this.segments,
    required this.isPegPhaseEven,
  });

  final List<WheelSegment> segments;
  final bool isPegPhaseEven;

  @override
  void paint(Canvas canvas, Size size) {
    if (segments.isEmpty) return;

    final Offset center = size.center(Offset.zero);
    final double outerRadius = size.width / 2;
    final double rimWidth = outerRadius * 0.075;
    final double sliceRadius = outerRadius - rimWidth;
    final double sliceAngle = (2 * math.pi) / segments.length;
    final double baseStartAngle = -math.pi / 2 - sliceAngle / 2;

    // Outer metallic rim
    final Paint rimPaint = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0xFF1E293B),
          Color(0xFF334155),
          Color(0xFF0F172A),
          Color(0xFF334155),
          Color(0xFF1E293B),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius));
    canvas.drawCircle(center, outerRadius, rimPaint);

    // Subtle outer border ring
    final Paint outerStroke = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, outerRadius - 1, outerStroke);

    final Rect sliceRect = Rect.fromCircle(center: center, radius: sliceRadius);

    // Draw each colored slice
    for (int i = 0; i < segments.length; i++) {
      final WheelSegment segment = segments[i];
      final double startAngle = baseStartAngle + i * sliceAngle;

      final Paint slicePaint = Paint()
        ..color = segment.color
        ..style = PaintingStyle.fill;
      canvas.drawArc(sliceRect, startAngle, sliceAngle, true, slicePaint);
    }

    // Crisp divider lines between slices
    final Paint dividerPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = math.max(1.8, outerRadius * 0.012)
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < segments.length; i++) {
      final double borderAngle = baseStartAngle + i * sliceAngle;
      final Offset edge = Offset(
        center.dx + sliceRadius * math.cos(borderAngle),
        center.dy + sliceRadius * math.sin(borderAngle),
      );
      canvas.drawLine(center, edge, dividerPaint);
    }

    // Inner rim shadow ring for depth
    final Paint innerRimStroke = Paint()
      ..color = Colors.black.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawCircle(center, sliceRadius, innerRimStroke);

    // Rim pegs on every slice boundary, alternating state1 (goldLight + glow)
    // and state2 (goldDark, no drop shadow) every second.
    const Color goldLight = Color(0xFFFDD673);
    const Color goldDark = Color(0xFF875401);
    const BoxShadow goldLightShadow = BoxShadow(
      color: goldLight,
      offset: Offset.zero,
      blurRadius: 10,
      spreadRadius: 3,
    );

    final double pegRadius = rimWidth * 0.28;
    final double pegRingRadius = sliceRadius + rimWidth * 0.5;
    final Paint goldLightPaint = Paint()..color = goldLight;
    final Paint goldDarkPaint = Paint()..color = goldDark;
    final Paint goldLightGlowPaint = goldLightShadow.toPaint();

    for (int i = 0; i < segments.length; i++) {
      final double borderAngle = baseStartAngle + i * sliceAngle;
      final Offset pegPos = Offset(
        center.dx + pegRingRadius * math.cos(borderAngle),
        center.dy + pegRingRadius * math.sin(borderAngle),
      );
      final WheelPegState pegState =
          resolveWheelPegState(i, isEvenPhase: isPegPhaseEven);
      if (pegState == WheelPegState.state1) {
        canvas.drawCircle(
          pegPos,
          pegRadius + goldLightShadow.spreadRadius,
          goldLightGlowPaint,
        );
        canvas.drawCircle(pegPos, pegRadius, goldLightPaint);
      } else {
        canvas.drawCircle(pegPos, pegRadius, goldDarkPaint);
      }
    }

    // Draw centered text inside each slice (upright when at 12 o'clock)
    final double countScale = (6 / math.max(6, segments.length)).clamp(0.55, 1.0);
    for (int i = 0; i < segments.length; i++) {
      final WheelSegment segment = segments[i];
      final double midAngle = baseStartAngle + (i + 0.5) * sliceAngle;
      final bool isLongLabel = segment.label.length > 10;
      final double textDistance = sliceRadius * (isLongLabel ? 0.65 : 0.62);
      final double fontSize =
          sliceRadius * (isLongLabel ? 0.092 : 0.135) * countScale;
      final double chordWidth =
          2 * textDistance * math.sin(math.pi / segments.length);
      final double maxTextWidth = math.min(textDistance * 0.9, chordWidth * 0.82);

      final TextPainter textPainter = TextPainter(
        text: TextSpan(
          text: segment.label,
          style: TextStyle(
            color: segment.textColor,
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            height: 1.12,
            letterSpacing: 0.2,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: isLongLabel ? 3 : 2,
        ellipsis: '…',
      )..layout(maxWidth: maxTextWidth);

      canvas.save();
      canvas.translate(
        center.dx + textDistance * math.cos(midAngle),
        center.dy + textDistance * math.sin(midAngle),
      );
      // Orient text tangentially so it reads horizontally at 12 o'clock.
      canvas.rotate(midAngle + math.pi / 2);
      textPainter.paint(
        canvas,
        Offset(-textPainter.width / 2, -textPainter.height / 2),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) {
    return !listEquals(oldDelegate.segments, segments) ||
        oldDelegate.isPegPhaseEven != isPegPhaseEven;
  }
}

/// Static miniature preview of the wheel used in Admin Settings.
class WheelPreview extends StatelessWidget {
  const WheelPreview({
    super.key,
    required this.segments,
    this.size = 140,
  });

  final List<WheelSegment> segments;
  final double size;

  @override
  Widget build(BuildContext context) {
    final double hubSize = size * 0.24;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _WheelPainter(
              segments: segments,
              isPegPhaseEven: true,
            ),
          ),
          Container(
            width: hubSize,
            height: hubSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFE2E8F0),
              border: Border.all(
                color: const Color(0xFF0F172A),
                width: size * 0.018,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PointerPainter extends CustomPainter {
  const _PointerPainter({this.impactIntensity = 0.0});

  final double impactIntensity;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset tip = Offset(size.width * 0.5, size.height);
    final Offset pivot = Offset(size.width * 0.5, size.height * 0.16);

    // Impact glow pulse at the needle tip when struck by a peg
    if (impactIntensity > 0.01) {
      final double glowRadius = size.width * (0.34 + 0.24 * (1 - impactIntensity));
      final Paint glowPaint = Paint()
        ..color = const Color(0xFFFDE047).withValues(alpha: 0.65 * impactIntensity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawCircle(tip, glowRadius, glowPaint);

      final Paint ringPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.85 * impactIntensity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(tip, glowRadius * 0.72, ringPaint);
    }

    final Path path = Path()
      ..moveTo(size.width * 0.14, size.height * 0.12)
      ..quadraticBezierTo(
        size.width * 0.5,
        0,
        size.width * 0.86,
        size.height * 0.12,
      )
      ..lineTo(tip.dx, tip.dy)
      ..close();

    // Drop shadow
    canvas.drawShadow(path, Colors.black, 6, false);

    final Paint fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(
            const Color(0xFFFACC15),
            Colors.white,
            impactIntensity * 0.35,
          )!,
          const Color(0xFFEA580C),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(path, fillPaint);

    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, borderPaint);

    // Metallic pivot pin on the top of the triangle needle
    final double pinRadius = size.width * 0.11;
    canvas.drawCircle(
      pivot,
      pinRadius,
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawCircle(
      pivot,
      pinRadius * 0.58,
      Paint()..color = const Color(0xFFE2E8F0),
    );
  }

  @override
  bool shouldRepaint(covariant _PointerPainter oldDelegate) {
    return oldDelegate.impactIntensity != impactIntensity;
  }
}
