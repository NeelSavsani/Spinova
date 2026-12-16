import 'package:flutter/material.dart';

/// Represents a single completed wheel spin stored in the spin history log.
class SpinHistoryEntry {
  const SpinHistoryEntry({
    required this.id,
    required this.rewardLabel,
    required this.color,
    required this.isWin,
    required this.triggerSource,
    required this.timestamp,
  });

  final String id;
  final String rewardLabel;
  final Color color;
  final bool isWin;
  final String triggerSource;
  final DateTime timestamp;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'rewardLabel': rewardLabel,
      'colorValue': color.toARGB32(),
      'isWin': isWin,
      'triggerSource': triggerSource,
      'timestampMs': timestamp.millisecondsSinceEpoch,
    };
  }

  static SpinHistoryEntry? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final Object? id = raw['id'];
    final Object? rewardLabel = raw['rewardLabel'];
    final Object? colorValue = raw['colorValue'];
    final Object? isWin = raw['isWin'];
    final Object? triggerSource = raw['triggerSource'];
    final Object? timestampMs = raw['timestampMs'];

    if (id is! String ||
        rewardLabel is! String ||
        colorValue is! int ||
        isWin is! bool ||
        timestampMs is! int) {
      return null;
    }

    return SpinHistoryEntry(
      id: id,
      rewardLabel: rewardLabel,
      color: Color(colorValue),
      isWin: isWin,
      triggerSource: triggerSource is String ? triggerSource : 'Manual Spin',
      timestamp: DateTime.fromMillisecondsSinceEpoch(timestampMs),
    );
  }
}
