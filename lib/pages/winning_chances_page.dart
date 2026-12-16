import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/wheel_segment.dart';

/// Screen for configuring [totalSpins] (0–999) and distributing spins across
/// each of the `N` configured wheel rewards so their sum equals [totalSpins].
class WinningChancesPage extends StatefulWidget {
  const WinningChancesPage({
    super.key,
    required this.segments,
    required this.initialRewardSpins,
    this.remainingRewardSpins,
    this.completedSpins = 0,
    this.onResetCompletedSpins,
    this.drawer,
    this.onSave,
  });

  /// Active wheel segments (`2 <= segments.length <= 12`).
  final List<WheelSegment> segments;

  /// Initial spin allocation per segment.
  final List<int> initialRewardSpins;

  /// Optional remaining spins per segment in the active cycle.
  final List<int>? remainingRewardSpins;

  /// Number of spins completed so far.
  final int completedSpins;

  /// Optional callback invoked when the user resets the completed spin count.
  final VoidCallback? onResetCompletedSpins;

  /// Optional navigation drawer shown via a menu button instead of a back button.
  final Widget? drawer;

  /// Optional callback invoked with saved spin allocations instead of popping.
  final ValueChanged<List<int>>? onSave;

  @override
  State<WinningChancesPage> createState() => _WinningChancesPageState();
}

class _WinningChancesPageState extends State<WinningChancesPage> {
  static const int minSpins = 0;
  static const int maxSpins = 999;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _totalSpinsController;
  late final List<TextEditingController> _rewardControllers;
  late int _completedSpins;
  late List<int>? _remainingSpins;
  String? _balanceError;

  @override
  void initState() {
    super.initState();
    _completedSpins = widget.completedSpins < 0 ? 0 : widget.completedSpins;
    _remainingSpins = widget.remainingRewardSpins != null
        ? List<int>.of(widget.remainingRewardSpins!)
        : null;
    final int initialTotal = widget.initialRewardSpins.fold<int>(
      0,
      (sum, value) => sum + value,
    ).clamp(minSpins, maxSpins);

    _totalSpinsController = TextEditingController(text: '$initialTotal');
    _rewardControllers = List<TextEditingController>.generate(
      widget.segments.length,
      (index) {
        final int value = index < widget.initialRewardSpins.length
            ? widget.initialRewardSpins[index].clamp(minSpins, maxSpins)
            : 0;
        return TextEditingController(text: '$value');
      },
    );
  }

  @override
  void dispose() {
    _totalSpinsController.dispose();
    for (final TextEditingController controller in _rewardControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  int _parseField(TextEditingController controller) {
    final int? parsed = int.tryParse(controller.text.trim());
    if (parsed == null) return 0;
    return parsed.clamp(minSpins, maxSpins);
  }

  int get _totalSpins => _parseField(_totalSpinsController);

  List<int> get _rewardSpins =>
      _rewardControllers.map(_parseField).toList(growable: false);

  int get _allocatedSum =>
      _rewardSpins.fold<int>(0, (sum, count) => sum + count);

  bool get _isBalanced => _allocatedSum == _totalSpins;

  void _distributeEvenly() {
    final int count = _rewardControllers.length;
    if (count == 0) return;

    final List<int> distributed = distributeSpinsEvenly(_totalSpins, count);
    setState(() {
      _balanceError = null;
      for (int i = 0; i < count; i++) {
        _rewardControllers[i].text = '${distributed[i]}';
      }
    });
  }

  void _onTotalSpinsChanged(String _) {
    _distributeEvenly();
  }

  void _onRewardSpinsChanged(int index, String raw) {
    final int total = _totalSpins;
    final int editedValue = int.tryParse(raw.trim()) ?? 0;
    final List<int> nextSpins = redistributeRewardSpins(
      currentSpins: _rewardSpins,
      totalSpins: total,
      editedIndex: index,
      editedValue: editedValue,
    );

    setState(() {
      _balanceError = null;
      if (editedValue > total) {
        final String clampedText = '${nextSpins[index]}';
        _rewardControllers[index].value = TextEditingValue(
          text: clampedText,
          selection: TextSelection.collapsed(offset: clampedText.length),
        );
      }
      for (int i = 0; i < _rewardControllers.length; i++) {
        if (i == index) continue;
        _rewardControllers[i].text = '${nextSpins[i]}';
      }
    });
  }

  void _resetCompletedSpins() {
    setState(() {
      _completedSpins = 0;
      _remainingSpins = List<int>.of(_rewardSpins);
    });
    widget.onResetCompletedSpins?.call();
  }

  void _save() {
    final bool fieldsValid = _formKey.currentState?.validate() ?? false;
    if (!fieldsValid) return;

    final int total = _totalSpins;
    final int allocated = _allocatedSum;
    if (allocated != total) {
      setState(() {
        _balanceError =
            'Sum of reward spins ($allocated) must equal total spins ($total).';
      });
      return;
    }

    final List<int> result = List<int>.unmodifiable(_rewardSpins);
    if (widget.onSave != null) {
      widget.onSave!(result);
    } else {
      Navigator.of(context).pop<List<int>>(result);
    }
  }

  String? _validateCount(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return '0–999';
    }
    final int? value = int.tryParse(raw.trim());
    if (value == null || value < minSpins || value > maxSpins) {
      return '0–999';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final int totalSpins = _totalSpins;
    final int allocatedSum = _allocatedSum;
    final int diff = totalSpins - allocatedSum;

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
          'Winning chances',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded, color: Color(0xFFFACC15)),
            label: const Text(
              'Save',
              style: TextStyle(
                color: Color(0xFFFACC15),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TotalSpinsCard(
                      controller: _totalSpinsController,
                      completedSpins: _completedSpins,
                      totalSpins: totalSpins,
                      onResetCompleted:
                          _completedSpins > 0 && widget.onResetCompletedSpins != null
                              ? _resetCompletedSpins
                              : null,
                      validator: _validateCount,
                      onChanged: _onTotalSpinsChanged,
                    ),
                    const SizedBox(height: 12),
                    _AllocationStatusBanner(
                      totalSpins: totalSpins,
                      allocatedSum: allocatedSum,
                      difference: diff,
                      errorMessage: _balanceError,
                      onDistributeEvenly: _distributeEvenly,
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Spins per Reward (${widget.segments.length} pieces)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (int i = 0; i < widget.segments.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _RewardSpinRowCard(
                          index: i,
                          segment: widget.segments[i],
                          controller: _rewardControllers[i],
                          totalSpins: totalSpins,
                          currentSpins: _parseField(_rewardControllers[i]),
                          remainingSpins:
                              (_remainingSpins != null && i < _remainingSpins!.length)
                                  ? _remainingSpins![i]
                                  : null,
                          validator: _validateCount,
                          onChanged: (value) => _onRewardSpinsChanged(i, value),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF020617).withValues(alpha: 0.7),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                child: FilledButton.icon(
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: _isBalanced
                        ? const Color(0xFFFACC15)
                        : const Color(0xFF475569),
                    foregroundColor: _isBalanced
                        ? const Color(0xFF0F172A)
                        : Colors.white,
                    minimumSize: const Size.fromHeight(56),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('Save Winning Chances'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Restricts integer text input to values `<= max`.
class _RangeIntTextInputFormatter extends TextInputFormatter {
  const _RangeIntTextInputFormatter({required this.max});

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }
    final int? parsed = int.tryParse(newValue.text);
    if (parsed == null || parsed < 0 || parsed > max) {
      return oldValue;
    }
    return newValue;
  }
}

class _TotalSpinsCard extends StatelessWidget {
  const _TotalSpinsCard({
    required this.controller,
    required this.completedSpins,
    required this.totalSpins,
    required this.onResetCompleted,
    required this.validator,
    required this.onChanged,
  });

  final TextEditingController controller;
  final int completedSpins;
  final int totalSpins;
  final VoidCallback? onResetCompleted;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  'Spins: $completedSpins/$totalSpins',
                  style: const TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              if (onResetCompleted != null)
                TextButton.icon(
                  onPressed: onResetCompleted,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Reset'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total spins',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Numbers only (0 to 999)',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 112,
                child: TextFormField(
                  key: const ValueKey<String>('total_spins_field'),
                  controller: controller,
                  textAlign: TextAlign.right,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    const _RangeIntTextInputFormatter(max: 999),
                  ],
                  validator: validator,
                  onChanged: onChanged,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Colors.black.withValues(alpha: 0.3),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AllocationStatusBanner extends StatelessWidget {
  const _AllocationStatusBanner({
    required this.totalSpins,
    required this.allocatedSum,
    required this.difference,
    required this.errorMessage,
    required this.onDistributeEvenly,
  });

  final int totalSpins;
  final int allocatedSum;
  final int difference;
  final String? errorMessage;
  final VoidCallback onDistributeEvenly;

  @override
  Widget build(BuildContext context) {
    final bool isBalanced = difference == 0;
    final Color accent = isBalanced
        ? const Color(0xFF34D399)
        : (errorMessage != null
            ? const Color(0xFFF87171)
            : const Color(0xFFFBBF24));

    final String statusText;
    if (errorMessage != null) {
      statusText = errorMessage!;
    } else if (isBalanced) {
      statusText = 'Balanced: $allocatedSum / $totalSpins spins allocated';
    } else if (difference > 0) {
      statusText = 'Remaining to allocate: $difference ($allocatedSum / $totalSpins)';
    } else {
      statusText = 'Over by ${-difference} ($allocatedSum / $totalSpins)';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            isBalanced
                ? Icons.check_circle_outline_rounded
                : Icons.warning_amber_rounded,
            color: accent,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              statusText,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onDistributeEvenly,
            child: const Text('Distribute evenly'),
          ),
        ],
      ),
    );
  }
}

class _RewardSpinRowCard extends StatelessWidget {
  const _RewardSpinRowCard({
    required this.index,
    required this.segment,
    required this.controller,
    required this.totalSpins,
    required this.currentSpins,
    required this.remainingSpins,
    required this.validator,
    required this.onChanged,
  });

  final int index;
  final WheelSegment segment;
  final TextEditingController controller;
  final int totalSpins;
  final int currentSpins;
  final int? remainingSpins;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final String chancePct = totalSpins > 0
        ? ((currentSpins / totalSpins) * 100).toStringAsFixed(1)
        : '0.0';
    final String subtitle = remainingSpins != null
        ? 'Reward ${index + 1} • Chance: $chancePct% • Left: $remainingSpins/$currentSpins'
        : 'Reward ${index + 1} • Chance: $chancePct%';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: segment.color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: segment.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Number of spins for ${segment.label}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 96,
            child: TextFormField(
              key: ValueKey<String>('reward_spins_field_$index'),
              controller: controller,
              textAlign: TextAlign.right,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                const _RangeIntTextInputFormatter(max: 999),
              ],
              validator: validator,
              onChanged: onChanged,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.black.withValues(alpha: 0.25),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
