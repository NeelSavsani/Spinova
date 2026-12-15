import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Represents a single slice on the spinning prize wheel.
class WheelSegment {
  const WheelSegment({
    required this.label,
    required this.color,
    this.textColor = Colors.white,
    this.isWin = true,
  });

  /// Display text drawn inside the wheel slice and shown in the result banner.
  final String label;

  /// Background fill color of the slice.
  final Color color;

  /// Foreground color of the slice label.
  final Color textColor;

  /// Whether landing on this slice counts as a winning reward.
  final bool isWin;
}

/// Default 6-slice configuration for the Spinova wheel.
const List<WheelSegment> defaultWheelSegments = [
  WheelSegment(
    label: '10% off',
    color: Color(0xFF4F46E5),
  ),
  WheelSegment(
    label: '20% off',
    color: Color(0xFF0EA5E9),
  ),
  WheelSegment(
    label: '30% off',
    color: Color(0xFF10B981),
  ),
  WheelSegment(
    label: '40% off',
    color: Color(0xFFF59E0B),
    textColor: Color(0xFF1E1B4B),
  ),
  WheelSegment(
    label: '50% off',
    color: Color(0xFFEC4899),
  ),
  WheelSegment(
    label: 'Better luck next time',
    color: Color(0xFF334155),
    isWin: false,
  ),
];

/// Resolves which segment index is currently aligned under the top pointer
/// (`-pi / 2` in screen coordinates) for a given clockwise [rotationRadians].
///
/// Segment 0 is centered at the top pointer when [rotationRadians] is `0`.
int resolveSegmentIndex(double rotationRadians, int segmentCount) {
  if (segmentCount <= 0) {
    throw ArgumentError.value(segmentCount, 'segmentCount', 'Must be positive');
  }
  const double fullTurn = 2 * math.pi;
  final double sliceAngle = fullTurn / segmentCount;

  // Slice 0 starts at (-pi / 2 - sliceAngle / 2) in local wheel coordinates.
  // Rotating clockwise by `theta` shifts wheel angle `alpha` to `alpha + theta`,
  // so the top pointer (-pi / 2) samples local angle (-pi / 2 - theta).
  final double rawOffset = (sliceAngle / 2 - rotationRadians) % fullTurn;
  final double normalizedOffset =
      rawOffset < 0 ? rawOffset + fullTurn : rawOffset;

  return (normalizedOffset ~/ sliceAngle) % segmentCount;
}

/// Returns a monotonically changing integer index that increments each time a
/// slice-boundary peg on the wheel circumference crosses the top pointer
/// (`-pi / 2`) during rotation.
int computePegCrossingIndex(double rotationRadians, int segmentCount) {
  if (segmentCount <= 0) {
    throw ArgumentError.value(segmentCount, 'segmentCount', 'Must be positive');
  }
  final double sliceAngle = (2 * math.pi) / segmentCount;
  return ((rotationRadians + sliceAngle / 2) / sliceAngle).floor();
}
