import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/layout/responsive.dart';
import '../../core/sketch/symbol_icon.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/secondary_button.dart';
import '../scan/scan_screen.dart';
import 'placed_shape.dart';

/// Makes a level on the phone by placing the six symbols on a sheet: drag
/// one from the palette onto the sheet (or tap it to drop it in the
/// middle), drag placed shapes to move them, stretch platforms and spikes
/// by their end handles, tap a shape and its × to delete it.
///
/// "Use level" opens the scan result for exactly the placed shapes, so the
/// same level rules and playtester bot apply as for a photo. Going back
/// from there returns here with the layout intact.
class DrawScreen extends StatefulWidget {
  const DrawScreen({super.key});

  /// Width to height of the sheet: wide, like a level.
  static const double aspectRatio = 3 / 2;

  @override
  State<DrawScreen> createState() => DrawScreenState();
}

class DrawScreenState extends State<DrawScreen> {
  final List<PlacedShape> _shapes = [];

  /// The placed shapes, for tests.
  @visibleForTesting
  List<PlacedShape> get shapes => List.unmodifiable(_shapes);

  /// Earlier layouts, for Undo.
  final List<List<PlacedShape>> _history = [];
  int _nextId = 1;
  int? _selected;
  bool _opening = false;

  /// The sheet's size on screen, for snapping shapes added by a tap.
  Size _sheetSize = const Size(600, 400);

  /// Scrolls the sheet sideways when it is wider than the screen.
  final ScrollController _scroll = ScrollController();
  double _viewportWidth = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The middle of the part of the sheet on screen, as a share.
  Offset get _visibleCenter {
    if (!_scroll.hasClients || _sheetSize.width <= _viewportWidth) {
      return const Offset(0.5, 0.5);
    }
    final x = (_scroll.offset + _viewportWidth / 2) / _sheetSize.width;
    return Offset(x, 0.5);
  }

  void _remember() => _history.add([for (final s in _shapes) s.copy()]);

  void _add(SketchSymbol symbol, Offset share, Size sheet) {
    setState(() {
      _remember();
      final shape = PlacedShape(
        id: _nextId++,
        symbol: symbol,
        center: PlacedLayout.clampToSheet(share),
      );
      PlacedLayout.snap(shape, _shapes, sheet);
      _shapes.add(shape);
      _selected = shape.id;
    });
  }

  void _delete(int id) => setState(() {
    _remember();
    _shapes.removeWhere((s) => s.id == id);
    _selected = null;
  });

  void _undo() => setState(() {
    _shapes
      ..clear()
      ..addAll(_history.removeLast());
    _selected = null;
  });

  void _clear() => setState(() {
    _remember();
    _shapes.clear();
    _selected = null;
  });

  Future<void> _use() async {
    setState(() {
      _opening = true;
      _selected = null;
    });
    final layout = [for (final s in _shapes) s.copy()];
    final png = await PlacedLayout.png(layout);
    if (!mounted) return;
    setState(() => _opening = false);
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) =>
            ScanScreen(photo: png, detection: PlacedLayout.detection(layout)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final empty = _shapes.isEmpty;
    final sheet = _Sheet(
      shapes: _shapes,
      selected: _selected,
      scroll: _scroll,
      onLayout: (size) => _sheetSize = size,
      onDrop: _add,
      onSelect: (id) => setState(() => _selected = id),
      onEditStart: _remember,
      onEdited: () => setState(() {}),
      onDelete: _delete,
    );
    final palette = _Palette(
      // A tap drops the symbol in the middle of the sheet.
      onTap: (symbol) => _add(symbol, _visibleCenter, _sheetSize),
      oneRow: !context.isLandscape,
    );
    final undo = SecondaryButton(
      label: 'Undo',
      icon: Icons.undo_rounded,
      onPressed: _history.isEmpty ? null : _undo,
    );
    final clear = SecondaryButton(
      label: 'Clear',
      icon: Icons.delete_outline_rounded,
      onPressed: empty ? null : _clear,
    );
    final use = PrimaryButton(
      label: 'Use level',
      icon: Icons.check_rounded,
      onPressed: empty || _opening ? null : _use,
    );
    final hint = Text(
      'Drag shapes onto the sheet. Drag a shape to move it, pull a blue dot '
      'to stretch, tap × to delete. Swipe empty paper to scroll. A divider '
      'means the level continues below.',
      style: AppText.caption,
    );

    if (context.isLandscape) {
      return AppScaffold(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppHeader(title: 'Make a level'),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _SheetArea(
                      controller: _scroll,
                      onViewport: (w) => _viewportWidth = w,
                      child: sheet,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xl),
                  SizedBox(
                    width: 240,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          palette,
                          const SizedBox(height: AppSpacing.sm),
                          hint,
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Expanded(child: undo),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(child: clear),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          use,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      );
    }
    return AppScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppHeader(title: 'Make a level'),
          palette,
          const SizedBox(height: AppSpacing.sm),
          hint,
          const SizedBox(height: AppSpacing.lg),
          Expanded(
            child: _SheetArea(
              controller: _scroll,
              onViewport: (w) => _viewportWidth = w,
              child: sheet,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(child: undo),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: clear),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          use,
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    );
  }
}

/// Gives the sheet as much height as there is, at [DrawScreen.aspectRatio].
/// When that is wider than the screen (portrait), the sheet scrolls
/// sideways, so shapes stay big enough to hold with a finger.
class _SheetArea extends StatelessWidget {
  const _SheetArea({
    required this.controller,
    required this.onViewport,
    required this.child,
  });

  final ScrollController controller;
  final ValueChanged<double> onViewport;
  final Widget child;

  /// The sheet is never more than this many screens wide.
  static const double maxScreens = 2.4;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        onViewport(box.maxWidth);
        final scrolls = box.maxHeight * DrawScreen.aspectRatio > box.maxWidth;
        // Room under a scrolling sheet for its scroll bar.
        var height = box.maxHeight - (scrolls ? AppSpacing.md : 0);
        var width = height * DrawScreen.aspectRatio;
        if (width > box.maxWidth * maxScreens) {
          width = box.maxWidth * maxScreens;
          height = width / DrawScreen.aspectRatio;
        }
        final sheet = SizedBox(width: width, height: height, child: child);
        if (!scrolls || width <= box.maxWidth) return Center(child: sheet);
        return Scrollbar(
          controller: controller,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: controller,
            scrollDirection: Axis.horizontal,
            // Scrolled by dragging empty paper (see _SheetState), so a
            // drag on a shape moves the shape.
            physics: const NeverScrollableScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: sheet,
            ),
          ),
        );
      },
    );
  }
}

/// The six symbols and the divider, each draggable onto the sheet (or tapped).
class _Palette extends StatelessWidget {
  const _Palette({required this.onTap, this.oneRow = false});

  final ValueChanged<SketchSymbol> onTap;

  /// All six in one row sharing the width (portrait), instead of wrapping.
  final bool oneRow;

  static const items = [
    (SketchSymbol.line, 'Platform'),
    (SketchSymbol.triangle, 'Start'),
    (SketchSymbol.x, 'Goal'),
    (SketchSymbol.circle, 'Coin'),
    (SketchSymbol.zigzag, 'Spikes'),
    (SketchSymbol.square, 'Box'),
    (SketchSymbol.divider, 'Divider'),
  ];

  /// Size of the shape under the finger while dragging.
  static const double dragged = 48;

  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final (symbol, label) in items)
        Draggable<SketchSymbol>(
          data: symbol,
          // Keep the shape centred under the finger while dragging.
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: Transform.translate(
            offset: const Offset(-dragged / 2, -dragged / 2),
            child: SymbolIcon(symbol, size: dragged),
          ),
          child: Semantics(
            button: true,
            label: label,
            child: GestureDetector(
              onTap: () => onTap(symbol),
              // The button's label already says it; read it once.
              child: ExcludeSemantics(
                child: _PaletteChip(symbol: symbol, label: label),
              ),
            ),
          ),
        ),
    ];
    if (oneRow) {
      return Row(
        children: [
          for (final (i, chip) in chips.indexed) ...[
            if (i > 0) const SizedBox(width: AppSpacing.xs),
            Expanded(child: chip),
          ],
        ],
      );
    }
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      alignment: WrapAlignment.center,
      children: [for (final chip in chips) SizedBox(width: 50, child: chip)],
    );
  }
}

class _PaletteChip extends StatelessWidget {
  const _PaletteChip({required this.symbol, required this.label});

  final SketchSymbol symbol;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppRadius.small,
        border: AppTheme.cardBorder,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SymbolIcon(symbol, size: 28),
          Text(
            label,
            style: AppText.caption.copyWith(fontSize: 10),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
          ),
        ],
      ),
    );
  }
}

/// What a drag on the sheet is doing.
enum _Drag { none, move, stretchLeft, stretchRight, scroll }

/// The paper the level is laid out on, as large as fits at
/// [DrawScreen.aspectRatio].
class _Sheet extends StatefulWidget {
  const _Sheet({
    required this.shapes,
    required this.selected,
    required this.scroll,
    required this.onLayout,
    required this.onDrop,
    required this.onSelect,
    required this.onEditStart,
    required this.onEdited,
    required this.onDelete,
  });

  final List<PlacedShape> shapes;
  final int? selected;
  final ValueChanged<Size> onLayout;

  /// Scrolls the sheet when a drag starts on empty paper.
  final ScrollController scroll;
  final void Function(SketchSymbol symbol, Offset share, Size sheet) onDrop;
  final ValueChanged<int?> onSelect;

  /// Called before a move or stretch changes a shape (for Undo).
  final VoidCallback onEditStart;
  final VoidCallback onEdited;
  final ValueChanged<int> onDelete;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  _Drag _drag = _Drag.none;
  PlacedShape? _active;

  /// Size of the stretch handles and the delete button, in points.
  static const double handle = 26;

  PlacedShape? get _selectedShape {
    for (final s in widget.shapes) {
      if (s.id == widget.selected) return s;
    }
    return null;
  }

  /// The top-most shape under [p], if any.
  PlacedShape? _hit(Offset p, Size size) {
    final slop = PlacedLayout.touchSlop(size);
    for (final s in widget.shapes.reversed) {
      if (s.rectOn(size).inflate(slop).contains(p)) return s;
    }
    return null;
  }

  void _start(Offset p, Size size) {
    final sel = _selectedShape;
    if (sel != null && sel.stretches) {
      final r = sel.rectOn(size);
      if ((p - r.centerRight).distance <= handle) {
        _begin(sel, _Drag.stretchRight);
        return;
      }
      if ((p - r.centerLeft).distance <= handle) {
        _begin(sel, _Drag.stretchLeft);
        return;
      }
    }
    final hit = _hit(p, size);
    if (hit == null) {
      // A drag on empty paper scrolls a sheet wider than the screen.
      _drag = _Drag.scroll;
      return;
    }
    widget.onSelect(hit.id);
    _begin(hit, _Drag.move);
  }

  void _begin(PlacedShape shape, _Drag drag) {
    widget.onEditStart();
    _active = shape;
    _drag = drag;
  }

  void _update(Offset delta, Size size) {
    if (_drag == _Drag.scroll) {
      final c = widget.scroll;
      if (c.hasClients) {
        c.jumpTo((c.offset - delta.dx).clamp(0, c.position.maxScrollExtent));
      }
      return;
    }
    final s = _active;
    if (s == null) return;
    final dx = delta.dx / size.width;
    final dy = delta.dy / size.height;
    switch (_drag) {
      case _Drag.move:
        final moved = PlacedLayout.clampToSheet(s.center + Offset(dx, dy));
        // A divider always runs across the whole sheet: up and down only.
        s.center = s.symbol == SketchSymbol.divider
            ? Offset(0.5, moved.dy)
            : moved;
      case _Drag.stretchRight || _Drag.stretchLeft:
        // The other end stays where it is.
        final sign = _drag == _Drag.stretchRight ? 1 : -1;
        final length = (s.length + sign * dx).clamp(
          PlacedShape.minLength(s.symbol),
          PlacedShape.maxLength,
        );
        final change = length - s.length;
        s.length = length;
        s.center = Offset(s.center.dx + sign * change / 2, s.center.dy);
      case _Drag.none || _Drag.scroll:
        return;
    }
    widget.onEdited();
  }

  void _end(Size size) {
    final s = _active;
    if (s != null && _drag == _Drag.move) {
      PlacedLayout.snap(s, widget.shapes, size);
      widget.onEdited();
    }
    _active = null;
    _drag = _Drag.none;
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: DrawScreen.aspectRatio,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          widget.onLayout(size);
          final sel = _selectedShape;
          final selRect = sel?.rectOn(size);
          return DragTarget<SketchSymbol>(
            onAcceptWithDetails: (details) {
              final local = (context.findRenderObject()! as RenderBox)
                  .globalToLocal(details.offset);
              widget.onDrop(
                details.data,
                Offset(local.dx / size.width, local.dy / size.height),
                size,
              );
            },
            builder: (context, candidates, _) {
              final hovering = candidates.isNotEmpty;
              return Semantics(
                label: 'Level sheet',
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: AppRadius.medium,
                    border: hovering
                        ? Border.all(color: AppColors.primary, width: 2)
                        : AppTheme.cardBorder,
                  ),
                  child: ClipRRect(
                    borderRadius: AppRadius.medium,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            dragStartBehavior: DragStartBehavior.down,
                            onTapUp: (d) => widget.onSelect(
                              _hit(d.localPosition, size)?.id,
                            ),
                            onPanStart: (d) => _start(d.localPosition, size),
                            onPanUpdate: (d) => _update(d.delta, size),
                            onPanEnd: (_) => _end(size),
                            onPanCancel: () => _end(size),
                            child: CustomPaint(
                              painter: _ShapesPainter(
                                widget.shapes,
                                _signature(widget.shapes),
                                selRect,
                              ),
                            ),
                          ),
                        ),
                        if (sel != null && selRect != null) ...[
                          if (sel.stretches) ...[
                            _Handle(at: selRect.centerLeft),
                            _Handle(at: selRect.centerRight),
                          ],
                          Positioned(
                            left: (selRect.right + 2).clamp(
                              0,
                              size.width - handle,
                            ),
                            top: (selRect.top - handle - 2).clamp(
                              0,
                              size.height - handle,
                            ),
                            child: Semantics(
                              button: true,
                              label: 'Delete shape',
                              child: GestureDetector(
                                onTap: () => widget.onDelete(sel.id),
                                child: Container(
                                  width: handle,
                                  height: handle,
                                  decoration: const BoxDecoration(
                                    color: AppColors.danger,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Changes whenever any shape moves, stretches, appears or goes.
  static int _signature(List<PlacedShape> shapes) => Object.hashAll([
    for (final s in shapes) Object.hash(s.id, s.center, s.length),
  ]);
}

/// A round handle at one end of a selected platform or spike strip. The
/// sheet's own gesture detector handles dragging it.
class _Handle extends StatelessWidget {
  const _Handle({required this.at});

  final Offset at;

  @override
  Widget build(BuildContext context) {
    const size = _SheetState.handle;
    return Positioned(
      left: at.dx - size / 2,
      top: at.dy - size / 2,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
        ),
      ),
    );
  }
}

class _ShapesPainter extends CustomPainter {
  _ShapesPainter(this.shapes, this.signature, this.selection);

  final List<PlacedShape> shapes;

  // The list is changed in place; this says when to repaint.
  final int signature;
  final Rect? selection;

  @override
  void paint(Canvas canvas, Size size) {
    final s = selection;
    if (s != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(s.inflate(8), const Radius.circular(8)),
        Paint()..color = AppColors.primary.withValues(alpha: 0.12),
      );
    }
    PlacedLayout.paint(canvas, size, shapes);
  }

  @override
  bool shouldRepaint(covariant _ShapesPainter old) =>
      old.signature != signature || old.selection != selection;
}
