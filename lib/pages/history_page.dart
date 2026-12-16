import 'package:flutter/material.dart';

import '../models/spin_history_entry.dart';
import '../models/wheel_segment.dart';

enum _HistoryFilter { all, wins, noPrize }

/// Screen displaying stored spin history entries with summary stats, filtering,
/// and a clear-history action.
class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.entries,
    this.drawer,
    this.onClearHistory,
  });

  /// Spin history entries ordered newest first.
  final List<SpinHistoryEntry> entries;

  /// Optional navigation drawer opened via the AppBar menu button.
  final Widget? drawer;

  /// Callback invoked when the user confirms clearing all spin history.
  final VoidCallback? onClearHistory;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  _HistoryFilter _filter = _HistoryFilter.all;

  List<SpinHistoryEntry> get _filteredEntries {
    switch (_filter) {
      case _HistoryFilter.all:
        return widget.entries;
      case _HistoryFilter.wins:
        return widget.entries.where((e) => e.isWin).toList(growable: false);
      case _HistoryFilter.noPrize:
        return widget.entries.where((e) => !e.isWin).toList(growable: false);
    }
  }

  Future<void> _confirmClear() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      routeSettings: const RouteSettings(name: '/dialog/clear-history'),
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text(
          'Clear Spin History?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'All recorded spin rewards will be removed.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      widget.onClearHistory?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final int totalCount = widget.entries.length;
    final int winCount = widget.entries.where((e) => e.isWin).length;
    final int noPrizeCount = totalCount - winCount;
    final List<SpinHistoryEntry> visibleEntries = _filteredEntries;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      drawer: widget.drawer,
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1B4B),
        foregroundColor: Colors.white,
        automaticallyImplyLeading: widget.drawer == null,
        leading: widget.drawer != null
            ? Builder(
                builder: (scaffoldContext) => IconButton(
                  tooltip: 'Open menu',
                  onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
                  icon: const Icon(Icons.menu_rounded),
                ),
              )
            : null,
        title: const Text(
          'History',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (widget.entries.isNotEmpty && widget.onClearHistory != null)
            IconButton(
              tooltip: 'Clear history',
              onPressed: _confirmClear,
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HistorySummaryRow(
                  total: totalCount,
                  wins: winCount,
                  noPrize: noPrizeCount,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text('All ($totalCount)'),
                      selected: _filter == _HistoryFilter.all,
                      onSelected: (_) =>
                          setState(() => _filter = _HistoryFilter.all),
                    ),
                    ChoiceChip(
                      label: Text('Wins ($winCount)'),
                      selected: _filter == _HistoryFilter.wins,
                      onSelected: (_) =>
                          setState(() => _filter = _HistoryFilter.wins),
                    ),
                    ChoiceChip(
                      label: Text('No Prize ($noPrizeCount)'),
                      selected: _filter == _HistoryFilter.noPrize,
                      onSelected: (_) =>
                          setState(() => _filter = _HistoryFilter.noPrize),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: visibleEntries.isEmpty
                ? _EmptyHistoryView(hasAnyEntries: totalCount > 0)
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    itemCount: visibleEntries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _HistoryEntryCard(
                      entry: visibleEntries[index],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HistorySummaryRow extends StatelessWidget {
  const _HistorySummaryRow({
    required this.total,
    required this.wins,
    required this.noPrize,
  });

  final int total;
  final int wins;
  final int noPrize;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _SummaryStatCard(
            label: 'Total Spins',
            value: '$total',
            accentColor: const Color(0xFF38BDF8),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryStatCard(
            label: 'Wins',
            value: '$wins',
            accentColor: const Color(0xFF34D399),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryStatCard(
            label: 'No Prize',
            value: '$noPrize',
            accentColor: const Color(0xFFFBBF24),
          ),
        ),
      ],
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: accentColor,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryEntryCard extends StatelessWidget {
  const _HistoryEntryCard({required this.entry});

  final SpinHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final Color statusColor =
        entry.isWin ? const Color(0xFF34D399) : const Color(0xFFFBBF24);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: entry.color.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: entry.color,
              shape: BoxShape.circle,
            ),
            child: Icon(
              entry.isWin
                  ? Icons.emoji_events_rounded
                  : Icons.sentiment_satisfied_alt_rounded,
              color: contrastTextColorFor(entry.color),
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.rewardLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${entry.triggerSource} • ${_formatTimestamp(entry.timestamp)}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: statusColor.withValues(alpha: 0.45)),
            ),
            child: Text(
              entry.isWin ? 'WIN' : 'NO PRIZE',
              style: TextStyle(
                color: statusColor,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatTimestamp(DateTime dt) {
    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final int hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final String minute = dt.minute.toString().padLeft(2, '0');
    final String period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hour12:$minute $period';
  }
}

class _EmptyHistoryView extends StatelessWidget {
  const _EmptyHistoryView({required this.hasAnyEntries});

  final bool hasAnyEntries;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.history_rounded,
              size: 56,
              color: Colors.white.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 12),
            Text(
              hasAnyEntries
                  ? 'No spins match this filter'
                  : 'No spin history yet',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasAnyEntries
                  ? 'Try switching filters above.'
                  : 'Spin the wheel to record rewards here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.65),
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
