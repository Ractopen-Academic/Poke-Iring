import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

class TutorialStep {
  final GlobalKey? targetKey;
  final String title;
  final String description;
  final IconData icon;
  final EdgeInsets highlightPadding;

  const TutorialStep({
    this.targetKey,
    required this.title,
    required this.description,
    required this.icon,
    this.highlightPadding = const EdgeInsets.all(8),
  });
}

class GuidedTutorialOverlay {
  GuidedTutorialOverlay._();

  @visibleForTesting
  static Rect? lastSpotlightRect;

  static Future<void> show(
    BuildContext context, {
    required String screenLabel,
    required List<TutorialStep> steps,
    required VoidCallback onComplete,
    required VoidCallback onSkip,
    VoidCallback? onSkipAll,
  }) async {
    if (steps.isEmpty || !context.mounted) return;
    lastSpotlightRect = null;

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: '$screenLabel tutorial',
      barrierColor: Colors.transparent,
      useRootNavigator: true,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, _) {
        return _GuidedTutorialDialog(
          screenLabel: screenLabel,
          steps: steps,
          onComplete: onComplete,
          onSkip: onSkip,
          onSkipAll: onSkipAll,
        );
      },
      transitionBuilder: (context, animation, _, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        );
      },
    );
  }
}

class _GuidedTutorialDialog extends StatefulWidget {
  final String screenLabel;
  final List<TutorialStep> steps;
  final VoidCallback onComplete;
  final VoidCallback onSkip;
  final VoidCallback? onSkipAll;

  const _GuidedTutorialDialog({
    required this.screenLabel,
    required this.steps,
    required this.onComplete,
    required this.onSkip,
    this.onSkipAll,
  });

  @override
  State<_GuidedTutorialDialog> createState() => _GuidedTutorialDialogState();
}

class _GuidedTutorialDialogState extends State<_GuidedTutorialDialog>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  late final AnimationController _pulseController;
  final GlobalKey _dialogRootKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureTargetVisible());
  }

  @override
  void dispose() {
    GuidedTutorialOverlay.lastSpotlightRect = null;
    _pulseController.dispose();
    super.dispose();
  }

  RenderBox? _resolveOverlayBox() {
    final dialogObj = _dialogRootKey.currentContext?.findRenderObject();
    if (dialogObj is RenderBox && dialogObj.hasSize && dialogObj.attached) {
      return dialogObj;
    }
    try {
      final overlayObj = Overlay.of(
        context,
        rootOverlay: true,
      ).context.findRenderObject();
      if (overlayObj is RenderBox &&
          overlayObj.hasSize &&
          overlayObj.attached) {
        return overlayObj;
      }
    } catch (_) {}
    return null;
  }

  Offset _globalToOverlay(Offset globalOffset, RenderBox? overlayBox) {
    if (overlayBox == null || !overlayBox.attached) return globalOffset;
    return overlayBox.globalToLocal(globalOffset);
  }

  Future<void> _ensureTargetVisible() async {
    if (!mounted) return;
    final targetContext = widget.steps[_index].targetKey?.currentContext;
    if (targetContext == null || !targetContext.mounted) return;
    try {
      final renderObj = targetContext.findRenderObject();
      if (renderObj is! RenderBox ||
          !renderObj.hasSize ||
          !renderObj.attached) {
        return;
      }
      final overlayBox = _resolveOverlayBox();
      final localTopLeft = _globalToOverlay(
        renderObj.localToGlobal(Offset.zero),
        overlayBox,
      );
      final boundsHeight =
          overlayBox?.size.height ?? MediaQuery.of(context).size.height;
      final isOutside =
          localTopLeft.dy < 64 ||
          localTopLeft.dy + renderObj.size.height > boundsHeight - 90;
      if (isOutside) {
        await Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 220),
          alignment: 0.22,
          curve: Curves.easeOutCubic,
        );
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Rect? _resolveSpotlightRect(Size fallbackSize, RenderBox? overlayBox) {
    final targetContext = widget.steps[_index].targetKey?.currentContext;
    if (targetContext == null || !targetContext.mounted) return null;

    try {
      final renderObj = targetContext.findRenderObject();
      if (renderObj is! RenderBox ||
          !renderObj.hasSize ||
          !renderObj.attached) {
        return null;
      }
      final globalTopLeft = renderObj.localToGlobal(Offset.zero);
      if (!globalTopLeft.dx.isFinite || !globalTopLeft.dy.isFinite) {
        return null;
      }

      final bounds = overlayBox?.size ?? fallbackSize;
      final localTopLeft = _globalToOverlay(globalTopLeft, overlayBox);
      final targetHeight = math.min(
        renderObj.size.height,
        bounds.height * 0.34,
      );
      final rawRect = Rect.fromLTWH(
        localTopLeft.dx,
        localTopLeft.dy,
        renderObj.size.width,
        targetHeight,
      );
      if (rawRect.isEmpty) return null;

      final padded = widget.steps[_index].highlightPadding.inflateRect(rawRect);
      final clampedLeft = padded.left
          .clamp(4.0, math.max(4.0, bounds.width - 20.0))
          .toDouble();
      final clampedTop = padded.top
          .clamp(4.0, math.max(4.0, bounds.height - 20.0))
          .toDouble();
      final clampedRight = padded.right
          .clamp(clampedLeft + 16.0, bounds.width - 4.0)
          .toDouble();
      final clampedBottom = padded.bottom
          .clamp(clampedTop + 16.0, bounds.height - 4.0)
          .toDouble();
      return Rect.fromLTRB(
        clampedLeft,
        clampedTop,
        clampedRight,
        clampedBottom,
      );
    } catch (_) {
      return null;
    }
  }

  void _advance() {
    if (_index < widget.steps.length - 1) {
      setState(() => _index++);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _ensureTargetVisible(),
      );
    } else {
      Navigator.of(context, rootNavigator: true).pop();
      widget.onComplete();
    }
  }

  void _goBack() {
    if (_index > 0) {
      setState(() => _index--);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _ensureTargetVisible(),
      );
    }
  }

  void _skipCurrent() {
    Navigator.of(context, rootNavigator: true).pop();
    widget.onSkip();
  }

  void _skipAll() {
    Navigator.of(context, rootNavigator: true).pop();
    (widget.onSkipAll ?? widget.onSkip)();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final overlayBox = _resolveOverlayBox();

    return LayoutBuilder(
      builder: (context, constraints) {
        final bounds = Size(
          constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : (overlayBox?.size.width ?? media.size.width),
          constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : (overlayBox?.size.height ?? media.size.height),
        );
        final safeTop = media.padding.top + 12.0;
        final safeBottom = bounds.height - media.padding.bottom - 12.0;
        final spotlight = _resolveSpotlightRect(bounds, overlayBox);
        GuidedTutorialOverlay.lastSpotlightRect = spotlight;
        final step = widget.steps[_index];
        final isLast = _index == widget.steps.length - 1;

        final cardWidth = math.min(400.0, math.max(220.0, bounds.width - 32.0));
        final cardLeft = (bounds.width - cardWidth) / 2;

        Widget positionedCard;
        if (spotlight == null) {
          positionedCard = Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: cardWidth),
                child: _buildInstructionCard(step: step, isLast: isLast),
              ),
            ),
          );
        } else {
          final spaceBelow = safeBottom - spotlight.bottom;
          final spaceAbove = spotlight.top - safeTop;
          final placeBelow = spaceBelow >= 210 || spaceBelow >= spaceAbove;
          final pointerTipGlobalX = spotlight.center.dx
              .clamp(cardLeft + 26.0, cardLeft + cardWidth - 26.0)
              .toDouble();
          final pointerLeftInCard = (pointerTipGlobalX - cardLeft - 11.0)
              .clamp(16.0, math.max(16.0, cardWidth - 38.0))
              .toDouble();

          final cardWithPointer = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (placeBelow)
                Transform.translate(
                  offset: Offset(pointerLeftInCard, 1.5),
                  child: const SizedBox(
                    width: 22,
                    height: 11,
                    child: CustomPaint(
                      painter: _CardPointerPainter(pointsUp: true),
                    ),
                  ),
                ),
              _buildInstructionCard(step: step, isLast: isLast),
              if (!placeBelow)
                Transform.translate(
                  offset: Offset(pointerLeftInCard, -1.5),
                  child: const SizedBox(
                    width: 22,
                    height: 11,
                    child: CustomPaint(
                      painter: _CardPointerPainter(pointsUp: false),
                    ),
                  ),
                ),
            ],
          );

          if (placeBelow) {
            final topPos = math.min(
              spotlight.bottom + 6.0,
              math.max(safeTop, safeBottom - 240.0),
            );
            positionedCard = Positioned(
              top: topPos,
              left: 16,
              right: 16,
              bottom: 12,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: cardWidth),
                  child: cardWithPointer,
                ),
              ),
            );
          } else {
            final bottomOffset = math.min(
              bounds.height - spotlight.top + 6.0,
              math.max(
                media.padding.bottom + 12.0,
                bounds.height - safeTop - 240.0,
              ),
            );
            positionedCard = Positioned(
              top: safeTop,
              left: 16,
              right: 16,
              bottom: bottomOffset,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: cardWidth),
                  child: cardWithPointer,
                ),
              ),
            );
          }
        }

        return Material(
          type: MaterialType.transparency,
          child: Stack(
            key: _dialogRootKey,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) {
                    if (spotlight != null &&
                        spotlight.contains(details.localPosition)) {
                      _advance();
                    }
                  },
                  child: AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, _) {
                      return CustomPaint(
                        key: const ValueKey('tutorial_spotlight_painter'),
                        painter: _SpotlightPainter(
                          spotlight: spotlight,
                          pulse: _pulseController.value,
                        ),
                      );
                    },
                  ),
                ),
              ),
              positionedCard,
            ],
          ),
        );
      },
    );
  }

  Widget _buildInstructionCard({
    required TutorialStep step,
    required bool isLast,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: AppColors.dynamicSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withAlpha(150), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(110),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withAlpha(26),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${widget.screenLabel.toUpperCase()} GUIDE · ${_index + 1}/${widget.steps.length}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _skipCurrent,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.dynamicTextSecondary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Skip',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withAlpha(24),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(step.icon, size: 20, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        step.title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.dynamicTextPrimary,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        step.description,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.dynamicTextSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(widget.steps.length, (i) {
                    final active = i == _index;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(right: 5),
                      width: active ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: active
                            ? AppColors.primary
                            : AppColors.dynamicBorder,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    );
                  }),
                ),
                if (widget.onSkipAll != null) ...[
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: _skipAll,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.dynamicTextSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Skip all',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (_index > 0) ...[
                  TextButton(
                    onPressed: _goBack,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.dynamicTextSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Back',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                ElevatedButton(
                  onPressed: _advance,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    minimumSize: const Size(0, 36),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    isLast ? 'Done' : 'Next',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CardPointerPainter extends CustomPainter {
  final bool pointsUp;

  const _CardPointerPainter({required this.pointsUp});

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = AppColors.dynamicSurface
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = AppColors.primary.withAlpha(150)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    final fillPath = Path();
    final borderPath = Path();

    if (pointsUp) {
      fillPath
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..close();
      borderPath
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height);
    } else {
      fillPath
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0)
        ..close();
      borderPath
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0);
    }

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(borderPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CardPointerPainter oldDelegate) {
    return oldDelegate.pointsUp != pointsUp;
  }
}

class _SpotlightPainter extends CustomPainter {
  final Rect? spotlight;
  final double pulse;

  const _SpotlightPainter({required this.spotlight, required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final scrimPaint = Paint()..color = Colors.black.withAlpha(178);
    final outerPath = Path()..addRect(Offset.zero & size);

    if (spotlight == null) {
      canvas.drawPath(outerPath, scrimPaint);
      return;
    }

    final holeRRect = RRect.fromRectAndRadius(
      spotlight!,
      const Radius.circular(18),
    );
    final combinedPath = Path.combine(
      PathOperation.difference,
      outerPath,
      Path()..addRRect(holeRRect),
    );
    canvas.drawPath(combinedPath, scrimPaint);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 + (pulse * 1.4)
      ..color = AppColors.primary.withAlpha((185 + (pulse * 65)).round());
    canvas.drawRRect(holeRRect, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) {
    return oldDelegate.spotlight != spotlight || oldDelegate.pulse != pulse;
  }
}
