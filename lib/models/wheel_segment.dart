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

  /// Returns a copy of this segment with the specified fields replaced.
  WheelSegment copyWith({
    String? label,
    Color? color,
    Color? textColor,
    bool? isWin,
  }) {
    return WheelSegment(
      label: label ?? this.label,
      color: color ?? this.color,
      textColor: textColor ?? this.textColor,
      isWin: isWin ?? this.isWin,
    );
  }
}

/// Curated palette of high-contrast slice colors selectable in Admin Settings.
const List<Color> wheelPaletteColors = [
  Color(0xFF4F46E5),
  Color(0xFF0EA5E9),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF334155),
  Color(0xFFEF4444),
  Color(0xFF8B5CF6),
  Color(0xFF14B8A6),
  Color(0xFFF97316),
  Color(0xFF84CC16),
  Color(0xFFE11D48),
];

/// Returns a legible foreground color (`white` or dark indigo) for [background].
Color contrastTextColorFor(Color background) {
  return background.computeLuminance() > 0.42
      ? const Color(0xFF1E1B4B)
      : Colors.white;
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

/// Visual state of a circumference rim circle on the spinning wheel.
enum WheelPegState {
  /// Gold light fill (`#FDD673`) with a matching gold light drop shadow.
  state1,

  /// Gold dark fill (`#875401`) with no drop shadow.
  state2,
}

/// Resolves the visual state for circumference circle [index] at the current
/// 1-second phase ([isEvenPhase] is `true` at `t = 0, 2, 4...` and `false` at
/// `t = 1, 3, 5...`).
WheelPegState resolveWheelPegState(int index, {required bool isEvenPhase}) {
  final bool isState1 = isEvenPhase ? index.isEven : index.isOdd;
  return isState1 ? WheelPegState.state1 : WheelPegState.state2;
}

/// Selects a segment index proportional to non-negative [weights], falling back
/// to uniform selection if all weights are `0`.
int pickWeightedSegmentIndex(List<int> weights, math.Random random) {
  if (weights.isEmpty) {
    throw ArgumentError.value(weights, 'weights', 'Must not be empty');
  }
  int totalWeight = 0;
  for (final int w in weights) {
    if (w > 0) {
      totalWeight += w;
    }
  }
  if (totalWeight <= 0) {
    return random.nextInt(weights.length);
  }
  int roll = random.nextInt(totalWeight);
  for (int i = 0; i < weights.length; i++) {
    final int w = weights[i] > 0 ? weights[i] : 0;
    if (roll < w) {
      return i;
    }
    roll -= w;
  }
  return weights.length - 1;
}

/// Evenly distributes [totalSpins] across [count] rewards, placing any extra
/// remainder spins on the last rewards.
List<int> distributeSpinsEvenly(int totalSpins, int count) {
  if (count <= 0) {
    throw ArgumentError.value(count, 'count', 'Must be positive');
  }
  final int safeTotal = totalSpins < 0 ? 0 : totalSpins;
  final int base = safeTotal ~/ count;
  final int remainder = safeTotal % count;
  return List<int>.generate(
    count,
    (index) => base + (index >= count - remainder ? 1 : 0),
  );
}

/// Redistributes [totalSpins] across rewards when the reward at [editedIndex]
/// is updated to [editedValue] (clamped to `0..totalSpins`).
///
/// For any reward before the last (`editedIndex < count - 1`), earlier rewards
/// keep their counts (unless `prefixSum + editedValue > totalSpins`) and the
/// remaining spins are divided across the following rewards with any odd
/// remainder added to the last rewards. When [editedIndex] is the last reward,
/// the remaining spins are divided across the preceding rewards with any
/// remainder added to the end of that preceding range.
List<int> redistributeRewardSpins({
  required List<int> currentSpins,
  required int totalSpins,
  required int editedIndex,
  required int editedValue,
}) {
  final int count = currentSpins.length;
  if (count == 0) return const <int>[];
  if (editedIndex < 0 || editedIndex >= count) {
    throw RangeError.index(editedIndex, currentSpins, 'editedIndex');
  }

  final int safeTotal = totalSpins < 0 ? 0 : totalSpins;
  final int clampedValue = editedValue.clamp(0, safeTotal);
  final List<int> next = List<int>.of(currentSpins);
  next[editedIndex] = clampedValue;

  if (count == 1) {
    next[0] = safeTotal;
    return next;
  }

  if (editedIndex < count - 1) {
    int prefixSum = 0;
    for (int i = 0; i < editedIndex; i++) {
      prefixSum += next[i].clamp(0, safeTotal);
    }

    final int followingCount = count - 1 - editedIndex;
    if (prefixSum + clampedValue <= safeTotal) {
      final int remaining = safeTotal - prefixSum - clampedValue;
      final List<int> tail = distributeSpinsEvenly(remaining, followingCount);
      for (int i = 0; i < followingCount; i++) {
        next[editedIndex + 1 + i] = tail[i];
      }
    } else {
      // Overflowed earlier allocations: zero out following rewards and
      // distribute remaining budget across the earlier rewards.
      for (int i = editedIndex + 1; i < count; i++) {
        next[i] = 0;
      }
      final int remainingPrefix = safeTotal - clampedValue;
      final List<int> head = distributeSpinsEvenly(remainingPrefix, editedIndex);
      for (int i = 0; i < editedIndex; i++) {
        next[i] = head[i];
      }
    }
  } else {
    final int remaining = safeTotal - clampedValue;
    final List<int> head = distributeSpinsEvenly(remaining, count - 1);
    for (int i = 0; i < count - 1; i++) {
      next[i] = head[i];
    }
  }

  return next;
}
