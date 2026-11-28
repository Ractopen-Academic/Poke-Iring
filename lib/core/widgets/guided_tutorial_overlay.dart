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

  static Future<void> show(
    BuildContext context, {
    required String screenLabel,
    required List<TutorialStep> steps,
    required VoidCallback onComplete,
    required VoidCallback onSkip,
    VoidCallback? onSkipAll,
  }) async {
    if (steps.isEmpty || !context.mounted) return;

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
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _ensureTargetVisible() async {
    if (!mounted) return;
    final targetContext = widget.steps[_index].targetKey?.currentContext;
    if (targetContext == null || !targetContext.mounted) return;
    try {
      final renderObj = targetContext.findRenderObject();
      if (renderObj is! RenderBox || !renderObj.hasSize) return;
      final offset = renderObj.localToGlobal(Offset.zero);
      final screenHeight = MediaQuery.of(context).size.height;
      final isOutside =
          offset.dy < 64 ||
          offset.dy + renderObj.size.height > screenHeight - 90;
      if (isOutside) {
        await Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 220),
          alignment: 0.25,
          curve: Curves.easeOutCubic,
        );
        if (mounted) setState(() {});
      }
    } catch (_) {}
  }

  Rect? _resolveSpotlightRect(Size screenSize) {
    final targetContext = widget.steps[_index].targetKey?.currentContext;
    if (targetContext == null || !targetContext.mounted) return null;

    try {
      final renderObj = targetContext.findRenderObject();
      if (renderObj is! RenderBox ||
          !renderObj.hasSize ||
          !renderObj.attached) {
        return null;
      }
      final topLeft = renderObj.localToGlobal(Offset.zero);
      if (!topLeft.dx.isFinite || !topLeft.dy.isFinite) return null;

      final rawRect = topLeft & renderObj.size;
      if (rawRect.isEmpty) return null;

      final padded = widget.steps[_index].highlightPadding.inflateRect(rawRect);
      final clampedLeft = padded.left
          .clamp(4.0, math.max(4.0, screenSize.width - 20.0))
          .toDouble();
      final clampedTop = padded.top
          .clamp(4.0, math.max(4.0, screenSize.height - 20.0))
          .toDouble();
      final clampedRight = padded.right
          .clamp(clampedLeft + 16.0, screenSize.width - 4.0)
          .toDouble();
      final clampedBottom = padded.bottom
          .clamp(clampedTop + 16.0, screenSize.height - 4.0)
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
    final screenSize = media.size;
    final safeTop = media.padding.top + 12.0;
    final safeBottom = screenSize.height - media.padding.bottom - 12.0;
    final spotlight = _resolveSpotlightRect(screenSize);
    final step = widget.steps[_index];
    final isLast = _index == widget.steps.length - 1;

    final card = _buildInstructionCard(step: step, isLast: isLast);

    Widget positionedCard;
    if (spotlight == null) {
      positionedCard = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: card,
          ),
        ),
      );
    } else {
      final spaceBelow = safeBottom - spotlight.bottom;
      final spaceAbove = spotlight.top - safeTop;
      final placeBelow = spaceBelow >= 210 || spaceBelow >= spaceAbove;

      if (placeBelow) {
        final topPos = math.min(
          spotlight.bottom + 14.0,
          math.max(safeTop, safeBottom - 230.0),
        );
        positionedCard = Positioned(
          top: topPos,
          left: 16,
          right: 16,
          bottom: 12,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: card,
            ),
          ),
        );
      } else {
        final bottomOffset = math.min(
          screenSize.height - spotlight.top + 14.0,
          math.max(
            media.padding.bottom + 12.0,
            screenSize.height - safeTop - 230.0,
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
              constraints: const BoxConstraints(maxWidth: 400),
              child: card,
            ),
          ),
        );
      }
    }

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                if (spotlight != null &&
                    spotlight.contains(details.globalPosition)) {
                  _advance();
                }
              },
              child: AnimatedBuilder(
                animation: _pulseController,
                builder: (context, _) {
                  return CustomPaint(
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
