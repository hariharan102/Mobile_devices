import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/layout/responsive.dart';
import '../../core/sketch/symbol_icon.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/secondary_button.dart';
import '../../data/my_levels_store.dart';
import '../../models/level.dart';
import '../game/game_screen.dart';
import '../levels/level_preview_painter.dart';
import '../playtest/playtester.dart';
import 'drawing_detector.dart';
import 'level_builder.dart';

/// Where the scan of one photo is.
enum _Step { finding, testing, done, failed }

/// Turns one photo into a level: finds the symbols, builds the level, lets
/// the playtester bot try it, and shows the result before saving.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.photo, this.detection});

  /// The picked or taken photo, as encoded image bytes.
  final Uint8List photo;

  /// The shapes, when they are already known (a level made with the
  /// on-screen editor); then [photo] is only shown, not read.
  final DetectionResult? detection;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  _Step _step = _Step.finding;
  DetectionResult? _detection;
  Level? _level;
  PlaytestResult? _playtest;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final detection =
          widget.detection ??
          await DrawingDetector.detectInBackground(widget.photo);
      if (!mounted) return;
      setState(() {
        _detection = detection;
        _step = _Step.testing;
      });
      final store = MyLevelsStore.instance;
      await store.load();
      final level = LevelBuilder.build(
        detection,
        id: 'scan_${DateTime.now().millisecondsSinceEpoch}',
        name: store.nextName(),
      );
      final playtest = await Playtester.runInBackground(level);
      if (!mounted) return;
      setState(() {
        _level = level;
        _playtest = playtest;
        _step = _Step.done;
      });
    } on LevelBuildException catch (e) {
      _fail(e.message);
    } on DetectorException catch (e) {
      _fail(e.message);
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _step = _Step.failed;
    });
  }

  Future<void> _saveAndPlay() async {
    final level = _level!;
    setState(() => _saving = true);
    await MyLevelsStore.instance.save(level);
    PlaytestCache.instance.remember(level.id, _playtest!);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      CupertinoPageRoute<void>(
        builder: (_) => GameScreen(levels: [level], index: 0),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = _PhotoCard(photo: widget.photo, detection: _detection);
    if (context.isLandscape) {
      // The photo on the left; what was found, the verdict and the buttons
      // on the right.
      return AppScaffold(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppHeader(title: 'New level'),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          photo,
                          if (_detection != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            _ShapeCounts(_detection!),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xl),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            // The counts are under the photo here.
                            children: _body(landscape: true),
                          ),
                        ),
                        ..._actions(),
                        const SizedBox(height: AppSpacing.md),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return AppScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppHeader(title: 'New level'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              children: [
                photo,
                const SizedBox(height: AppSpacing.lg),
                ..._body(),
              ],
            ),
          ),
          ..._actions(),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    );
  }

  /// The progress, results and verdict. In [landscape] the found-shape
  /// chips are under the photo instead, and the verdict comes before the
  /// level preview so it is visible without scrolling.
  List<Widget> _body({bool landscape = false}) {
    final counts = !landscape;
    switch (_step) {
      case _Step.finding:
        return [const _Progress('Finding your shapes…')];
      case _Step.testing:
        return [
          if (counts) ...[
            _ShapeCounts(_detection!),
            const SizedBox(height: AppSpacing.lg),
          ],
          const _Progress('The bot is testing your level…'),
        ];
      case _Step.failed:
        return [
          if (counts && _detection != null) ...[
            _ShapeCounts(_detection!),
            const SizedBox(height: AppSpacing.lg),
          ],
          _Verdict(ok: false, title: 'Not a level yet', detail: _error!),
        ];
      case _Step.done:
        final playtest = _playtest!;
        final preview = _LevelPreview(level: _level!, playtest: playtest);
        final verdict = playtest.solvable
            ? _Verdict(
                ok: true,
                title: 'The bot finished it',
                detail:
                    'In ${Format.duration(playtest.runTime)}. '
                    'It will play first, then it is your turn.',
              )
            : const _Verdict(
                ok: false,
                title: 'The bot got stuck',
                detail:
                    'It could not get past the red ring. Redraw that gap '
                    'shorter or that step lower, then scan again.',
              );
        if (landscape) {
          return [verdict, const SizedBox(height: AppSpacing.md), preview];
        }
        return [
          _ShapeCounts(_detection!),
          const SizedBox(height: AppSpacing.lg),
          preview,
          const SizedBox(height: AppSpacing.md),
          verdict,
        ];
    }
  }

  List<Widget> _actions() {
    final again = SecondaryButton(
      label: 'Try again',
      icon: Icons.photo_library_outlined,
      onPressed: () => Navigator.of(context).pop(),
    );
    if (_step != _Step.done) return [again];
    return [
      PrimaryButton(
        label: _playtest!.solvable ? 'Save and play' : 'Save anyway',
        icon: Icons.play_arrow_rounded,
        onPressed: _saving ? null : _saveAndPlay,
      ),
      const SizedBox(height: AppSpacing.md),
      again,
    ];
  }
}

/// The photo with an outline and label over every recognised symbol.
class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.photo, required this.detection});

  final Uint8List photo;
  final DetectionResult? detection;

  @override
  Widget build(BuildContext context) {
    final d = detection;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: ClipRRect(
        borderRadius: AppRadius.small,
        child: d == null
            ? Image.memory(photo, fit: BoxFit.contain)
            : AspectRatio(
                aspectRatio: d.width / d.height,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(photo, fit: BoxFit.fill),
                    CustomPaint(painter: _DetectionPainter(d)),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Colour and short name for each kind of symbol, shared by the photo
/// labels and the count chips so it is obvious what each mark was read as.
({Color color, String label}) _look(ShapeKind kind) => switch (kind) {
  ShapeKind.line => (color: AppColors.primary, label: 'platform'),
  ShapeKind.circle => (color: AppColors.coin, label: 'coin'),
  ShapeKind.triangle => (color: AppColors.start, label: 'start'),
  ShapeKind.cross => (color: AppColors.goal, label: 'goal'),
  ShapeKind.zigzag => (color: AppColors.danger, label: 'spikes'),
  ShapeKind.square => (color: AppColors.box, label: 'box'),
};

/// An outline and a small name tag over every recognised mark.
/// The tag on a line across the page: the level continues below it.
const ({Color color, String label}) _divider = (
  color: AppColors.ink,
  label: 'continues below',
);

/// The tag on a straight stroke too short to be a platform.
const ({Color color, String label}) _tooShort = (
  color: AppColors.inkSoft,
  label: 'too short',
);

class _DetectionPainter extends CustomPainter {
  _DetectionPainter(this.detection);

  final DetectionResult detection;

  static const double padding = 6;
  static const double labelSize = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / detection.width;
    final sy = size.height / detection.height;
    // Platforms first, so symbol tags are drawn on top of them.
    // Short strokes are drawn too, in grey, so the player sees why a line
    // did not count as a platform.
    final shapes = [
      for (final s in detection.shortLines) (s, _tooShort),
      for (final s in detection.dividers) (s, _divider),
      for (final s in detection.shapes)
        if (s.kind == ShapeKind.line) (s, _look(s.kind)),
      for (final s in detection.shapes)
        if (s.kind != ShapeKind.line) (s, _look(s.kind)),
    ];
    for (final (s, look) in shapes) {
      final r = Rect.fromLTRB(
        s.bounds.left * sx - padding,
        s.bounds.top * sy - padding,
        s.bounds.right * sx + padding,
        s.bounds.bottom * sy + padding,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(AppRadius.rSmall / 2)),
        Paint()
          ..color = look.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final text = TextPainter(
        text: TextSpan(
          text: look.label,
          style: const TextStyle(
            color: AppColors.card,
            fontSize: labelSize,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      // The tag sits on the top edge (platforms: their bottom edge, so it
      // does not cover what stands on them).
      final atBottom = s.kind == ShapeKind.line;
      final tag = Rect.fromLTWH(
        r.left,
        atBottom ? r.bottom : r.top - text.height - 2,
        text.width + 6,
        text.height + 2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(tag, const Radius.circular(3)),
        Paint()..color = look.color,
      );
      text.paint(canvas, tag.topLeft + const Offset(3, 1));
    }
  }

  @override
  bool shouldRepaint(covariant _DetectionPainter old) =>
      old.detection != detection;
}

/// One chip per kind of symbol found, with the same drawn icon as the
/// How to Draw legend.
class _ShapeCounts extends StatelessWidget {
  const _ShapeCounts(this.detection);

  final DetectionResult detection;

  static const _kinds = [
    (ShapeKind.line, SketchSymbol.line, 'platform', 'platforms'),
    (ShapeKind.circle, SketchSymbol.circle, 'coin', 'coins'),
    (ShapeKind.triangle, SketchSymbol.triangle, 'start', 'starts'),
    (ShapeKind.cross, SketchSymbol.x, 'goal', 'goals'),
    (ShapeKind.zigzag, SketchSymbol.zigzag, 'spikes', 'spikes'),
    (ShapeKind.square, SketchSymbol.square, 'box', 'boxes'),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final (kind, symbol, one, many) in _kinds)
          if (detection.count(kind) > 0)
            _Chip(
              color: _look(kind).color,
              symbol: symbol,
              label:
                  '${detection.count(kind)} '
                  '${detection.count(kind) == 1 ? one : many}',
            ),
        if (detection.dividers.isNotEmpty)
          _Chip(
            color: AppColors.ink,
            symbol: SketchSymbol.divider,
            label: '${detection.dividers.length + 1} parts',
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.color, required this.symbol, required this.label});

  /// Same colour as the tags on the photo.
  final Color color;
  final SketchSymbol symbol;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(
        left: AppSpacing.xs,
        right: AppSpacing.md,
        top: AppSpacing.xs,
        bottom: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppRadius.full,
        border: Border.all(color: color, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SymbolIcon(symbol, size: 28),
          const SizedBox(width: AppSpacing.xs),
          Text(label, style: AppText.caption.copyWith(color: AppColors.ink)),
        ],
      ),
    );
  }
}

class _LevelPreview extends StatelessWidget {
  const _LevelPreview({required this.level, required this.playtest});

  final Level level;
  final PlaytestResult playtest;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.paper,
          borderRadius: AppRadius.small,
        ),
        child: AspectRatio(
          aspectRatio: level.world.width / level.world.height,
          child: CustomPaint(
            painter: LevelPreviewPainter(
              level,
              stuckAt: playtest.solvable ? null : playtest.closest,
            ),
          ),
        ),
      ),
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict({required this.ok, required this.title, required this.detail});

  final bool ok;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.primary : AppColors.danger;
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.smart_toy_outlined : Icons.error_outline_rounded,
            color: color,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.body.copyWith(color: color)),
                Text(detail, style: AppText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          const CupertinoActivityIndicator(),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(label, style: AppText.body)),
        ],
      ),
    );
  }
}
