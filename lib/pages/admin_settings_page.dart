import 'package:flutter/material.dart';

import '../models/wheel_segment.dart';
import '../widgets/spinning_wheel.dart';

/// Admin configuration page for editing wheel slice count, reward labels,
/// win status, and slice colors.
class AdminSettingsPage extends StatefulWidget {
  const AdminSettingsPage({
    super.key,
    required this.initialSegments,
    this.drawer,
    this.onSave,
  });

  /// Current wheel segments to populate the settings form.
  final List<WheelSegment> initialSegments;

  /// Optional navigation drawer shown via a menu button instead of a back button.
  final Widget? drawer;

  /// Optional callback invoked with saved segments instead of popping the route.
  final ValueChanged<List<WheelSegment>>? onSave;

  @override
  State<AdminSettingsPage> createState() => _AdminSettingsPageState();
}

class _AdminSettingsPageState extends State<AdminSettingsPage> {
  static const int minPieces = 2;
  static const int maxPieces = 12;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late List<_DraftPiece> _pieces;

  @override
  void initState() {
    super.initState();
    _pieces = widget.initialSegments
        .map(
          (segment) => _DraftPiece(
            controller: TextEditingController(text: segment.label),
            color: segment.color,
            isWin: segment.isWin,
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    for (final _DraftPiece piece in _pieces) {
      piece.controller.dispose();
    }
    super.dispose();
  }

  List<WheelSegment> _buildSegments() {
    return _pieces.map((piece) {
      final String raw = piece.controller.text.trim();
      return WheelSegment(
        label: raw.isEmpty ? 'Reward' : raw,
        color: piece.color,
        textColor: contrastTextColorFor(piece.color),
        isWin: piece.isWin,
      );
    }).toList();
  }

  void _addPiece() {
    if (_pieces.length >= maxPieces) return;
    final Color nextColor =
        wheelPaletteColors[_pieces.length % wheelPaletteColors.length];
    setState(() {
      _pieces.add(
        _DraftPiece(
          controller: TextEditingController(
            text: 'Reward ${_pieces.length + 1}',
          ),
          color: nextColor,
          isWin: true,
        ),
      );
    });
  }

  void _removePiece(int index) {
    if (_pieces.length <= minPieces) return;
    setState(() {
      final _DraftPiece removed = _pieces.removeAt(index);
      removed.controller.dispose();
    });
  }

  void _resetDefaults() {
    setState(() {
      for (final _DraftPiece piece in _pieces) {
        piece.controller.dispose();
      }
      _pieces = defaultWheelSegments
          .map(
            (segment) => _DraftPiece(
              controller: TextEditingController(text: segment.label),
              color: segment.color,
              isWin: segment.isWin,
            ),
          )
          .toList();
    });
  }

  void _saveSettings() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final List<WheelSegment> result =
        List<WheelSegment>.unmodifiable(_buildSegments());
    if (widget.onSave != null) {
      widget.onSave!(result);
    } else {
      Navigator.of(context).pop<List<WheelSegment>>(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<WheelSegment> previewSegments = _buildSegments();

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
          'Admin Settings',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Reset to defaults',
            onPressed: _resetDefaults,
            icon: const Icon(Icons.restart_alt_rounded),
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
                    _PreviewHeaderCard(
                      previewSegments: previewSegments,
                      pieceCount: _pieces.length,
                      minPieces: minPieces,
                      maxPieces: maxPieces,
                      onIncrement:
                          _pieces.length < maxPieces ? _addPiece : null,
                      onDecrement: _pieces.length > minPieces
                          ? () => _removePiece(_pieces.length - 1)
                          : null,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Rewards & Piece Colors',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextButton.icon(
                          onPressed:
                              _pieces.length < maxPieces ? _addPiece : null,
                          icon: const Icon(Icons.add_circle_outline_rounded),
                          label: const Text('Add Piece'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (int i = 0; i < _pieces.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _PieceEditorCard(
                          index: i,
                          piece: _pieces[i],
                          canDelete: _pieces.length > minPieces,
                          onChanged: () => setState(() {}),
                          onColorSelected: (color) {
                            setState(() {
                              _pieces[i].color = color;
                            });
                          },
                          onWinChanged: (value) {
                            setState(() {
                              _pieces[i].isWin = value;
                            });
                          },
                          onDelete: () => _removePiece(i),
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
                  onPressed: _saveSettings,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFACC15),
                    foregroundColor: const Color(0xFF0F172A),
                    minimumSize: const Size.fromHeight(56),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('Save Wheel Settings'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DraftPiece {
  _DraftPiece({
    required this.controller,
    required this.color,
    required this.isWin,
  });

  final TextEditingController controller;
  Color color;
  bool isWin;
}

class _PreviewHeaderCard extends StatelessWidget {
  const _PreviewHeaderCard({
    required this.previewSegments,
    required this.pieceCount,
    required this.minPieces,
    required this.maxPieces,
    required this.onIncrement,
    required this.onDecrement,
  });

  final List<WheelSegment> previewSegments;
  final int pieceCount;
  final int minPieces;
  final int maxPieces;
  final VoidCallback? onIncrement;
  final VoidCallback? onDecrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          WheelPreview(segments: previewSegments, size: 112),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pieces & Rewards: $pieceCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Number of rewards equals number of wheel pieces ($minPieces–$maxPieces).',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Decrease pieces',
                      onPressed: onDecrement,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        '$pieceCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Increase pieces',
                      onPressed: onIncrement,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PieceEditorCard extends StatelessWidget {
  const _PieceEditorCard({
    required this.index,
    required this.piece,
    required this.canDelete,
    required this.onChanged,
    required this.onColorSelected,
    required this.onWinChanged,
    required this.onDelete,
  });

  final int index;
  final _DraftPiece piece;
  final bool canDelete;
  final VoidCallback onChanged;
  final ValueChanged<Color> onColorSelected;
  final ValueChanged<bool> onWinChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final List<Color> swatches = wheelPaletteColors.contains(piece.color)
        ? wheelPaletteColors
        : [piece.color, ...wheelPaletteColors];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: piece.color.withValues(alpha: 0.55),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: piece.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Piece ${index + 1}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                piece.isWin ? 'Win prize' : 'No prize',
                style: TextStyle(
                  color: piece.isWin
                      ? const Color(0xFF34D399)
                      : Colors.white.withValues(alpha: 0.65),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Switch.adaptive(
                value: piece.isWin,
                onChanged: onWinChanged,
              ),
              IconButton(
                tooltip: canDelete
                    ? 'Remove piece ${index + 1}'
                    : 'Minimum 2 pieces required',
                onPressed: canDelete ? onDelete : null,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: piece.controller,
            onChanged: (_) => onChanged(),
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Reward label',
              hintText: 'e.g. 25% off',
              filled: true,
              fillColor: Colors.black.withValues(alpha: 0.25),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Please enter a reward label';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          Text(
            'Piece color',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final Color swatch in swatches)
                GestureDetector(
                  onTap: () => onColorSelected(swatch),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: piece.color == swatch
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.2),
                        width: piece.color == swatch ? 2.6 : 1,
                      ),
                    ),
                    child: piece.color == swatch
                        ? Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: contrastTextColorFor(swatch),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
