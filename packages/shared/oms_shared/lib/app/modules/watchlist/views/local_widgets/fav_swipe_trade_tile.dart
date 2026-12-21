import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Pro-level, crash-proof horizontal swipe wrapper for live stock lists
/// (Watch List & Favourites):
/// - Swipe right (`+dx`) → Quick **BUY** (emerald backdrop)
/// - Swipe left (`-dx`) → Quick **SELL** (crimson backdrop)
///
/// Unlike [Dismissible], this never removes the widget from the tree, has zero
/// idle layout/paint overhead across 400+ live rows, uses rubber-band damping
/// with a threshold haptic tick, and always springs cleanly back to `0` on
/// release, cancel, dialog interruption, or live 500ms tick re-sorts.
class FavSwipeTradeTile extends StatefulWidget {
  const FavSwipeTradeTile({
    super.key,
    required this.itemKey,
    required this.symbol,
    required this.onBuy,
    required this.onSell,
    required this.child,
    this.enabled = true,
  });

  /// Logical identity of the underlying row (e.g. orderBook id). If the row
  /// recycled to a different stock mid-drag, the swipe resets cleanly to `0`.
  final Key itemKey;
  final String symbol;
  final VoidCallback onBuy;
  final VoidCallback onSell;
  final Widget child;
  final bool enabled;

  /// Horizontal drag distance required to arm BUY / SELL.
  static const double triggerThreshold = 68.0;

  /// Hard visual cap with rubber-band damping beyond [triggerThreshold].
  static const double maxExtent = 104.0;

  /// Minimum horizontal fling velocity (px/s) that also triggers an action
  /// when dragged past 36px.
  static const double flingVelocityThreshold = 480.0;

  @override
  State<FavSwipeTradeTile> createState() => _FavSwipeTradeTileState();
}

class _FavSwipeTradeTileState extends State<FavSwipeTradeTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _snapController;
  Animation<double>? _snapAnimation;

  double _rawDrag = 0.0;
  double _visualOffset = 0.0;
  bool _crossedThreshold = false;

  static const Color _buyStart = Color(0xFF15803D);
  static const Color _buyEnd = Color(0xFF22C55E);
  static const Color _sellStart = Color(0xFFDC2626);
  static const Color _sellEnd = Color(0xFFB91C1C);

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 190),
    )..addListener(_onSnapTick);
  }

  @override
  void didUpdateWidget(covariant FavSwipeTradeTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If a live sort/filter reassigned this slot to a different instrument
    // while dragging, reset immediately so the row can never stick or trigger
    // on the wrong stock.
    if (oldWidget.itemKey != widget.itemKey || !widget.enabled) {
      _resetImmediate();
    }
  }

  @override
  void dispose() {
    _snapController.removeListener(_onSnapTick);
    _snapController.dispose();
    super.dispose();
  }

  void _onSnapTick() {
    final anim = _snapAnimation;
    if (anim == null || !mounted) return;
    setState(() {
      _visualOffset = anim.value;
    });
  }

  void _resetImmediate() {
    _snapController.stop();
    _snapAnimation = null;
    _rawDrag = 0.0;
    _crossedThreshold = false;
    if (_visualOffset != 0.0) {
      _visualOffset = 0.0;
    }
  }

  /// Applies soft rubber-band resistance beyond [FavSwipeTradeTile.triggerThreshold].
  static double _applyRubberBand(double raw) {
    final absRaw = raw.abs();
    const threshold = FavSwipeTradeTile.triggerThreshold;
    const maxCap = FavSwipeTradeTile.maxExtent;
    final double damped;
    if (absRaw <= threshold) {
      damped = absRaw;
    } else {
      final excess = absRaw - threshold;
      final extra = (maxCap - threshold) * (1.0 - math.exp(-excess / 70.0));
      damped = threshold + extra;
    }
    return raw.isNegative ? -damped : damped;
  }

  void _onDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    _snapController.stop();
    _snapAnimation = null;
    _rawDrag = _visualOffset;
    _crossedThreshold = _visualOffset.abs() >= FavSwipeTradeTile.triggerThreshold;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final delta = details.primaryDelta ?? 0.0;
    if (delta == 0.0) return;

    _rawDrag += delta;
    final nextOffset = _applyRubberBand(_rawDrag);
    final nowCrossed = nextOffset.abs() >= FavSwipeTradeTile.triggerThreshold;
    if (nowCrossed && !_crossedThreshold) {
      HapticFeedback.selectionClick();
    }
    _crossedThreshold = nowCrossed;

    if (nextOffset != _visualOffset) {
      setState(() {
        _visualOffset = nextOffset;
      });
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.enabled) {
      _snapBack();
      return;
    }
    final velocity = details.primaryVelocity ?? 0.0;
    final absOffset = _visualOffset.abs();
    final triggeredByDistance = absOffset >= FavSwipeTradeTile.triggerThreshold;
    final triggeredByFling =
        absOffset >= 36.0 &&
        velocity.abs() >= FavSwipeTradeTile.flingVelocityThreshold &&
        velocity.sign == _visualOffset.sign;

    final bool fireBuy =
        (triggeredByDistance || triggeredByFling) && _visualOffset > 0;
    final bool fireSell =
        (triggeredByDistance || triggeredByFling) && _visualOffset < 0;

    // Always snap back FIRST so dialogs, route changes, or live rebuilds can
    // never leave the row stuck mid-swipe.
    _snapBack();

    if (fireBuy) {
      HapticFeedback.lightImpact();
      widget.onBuy();
    } else if (fireSell) {
      HapticFeedback.lightImpact();
      widget.onSell();
    }
  }

  void _onDragCancel() {
    _snapBack();
  }

  void _snapBack() {
    _rawDrag = 0.0;
    _crossedThreshold = false;
    if (_visualOffset == 0.0) return;

    _snapAnimation = Tween<double>(begin: _visualOffset, end: 0.0).animate(
      CurvedAnimation(parent: _snapController, curve: Curves.easeOutCubic),
    );
    _snapController
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    final isIdle = _visualOffset.abs() < 0.5;
    if (!widget.enabled) {
      return widget.child;
    }

    // Fast path for idle rows (zero extra Stack/backdrop cost across 400+ rows).
    if (isIdle) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        onHorizontalDragCancel: _onDragCancel,
        child: widget.child,
      );
    }

    final isBuy = _visualOffset > 0;
    final progress = (_visualOffset.abs() / FavSwipeTradeTile.triggerThreshold)
        .clamp(0.0, 1.0);
    final armed = progress >= 1.0;
    final label = widget.symbol.trim().isNotEmpty
        ? widget.symbol.trim()
        : 'Stock';

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: _onDragCancel,
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: _ProSwipeBackdrop(
                  isBuy: isBuy,
                  armed: armed,
                  progress: progress,
                  symbol: label,
                  colors: isBuy
                      ? const [_buyStart, _buyEnd]
                      : const [_sellStart, _sellEnd],
                ),
              ),
              Transform.translate(
                offset: Offset(_visualOffset, 0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProSwipeBackdrop extends StatelessWidget {
  const _ProSwipeBackdrop({
    required this.isBuy,
    required this.armed,
    required this.progress,
    required this.symbol,
    required this.colors,
  });

  final bool isBuy;
  final bool armed;
  final double progress;
  final String symbol;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final alpha = armed ? 1.0 : (0.55 + 0.35 * progress);
    final iconScale = armed ? 1.15 : (0.85 + 0.25 * progress);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: isBuy ? Alignment.centerLeft : Alignment.centerRight,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: isBuy ? Alignment.centerLeft : Alignment.centerRight,
          end: isBuy ? Alignment.centerRight : Alignment.centerLeft,
          colors: [
            colors[0].withValues(alpha: alpha),
            colors[1].withValues(alpha: alpha * 0.88),
          ],
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Opacity(
        opacity: (0.35 + 0.65 * progress).clamp(0.0, 1.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isBuy) ...[
              Transform.scale(
                scale: iconScale,
                child: Icon(
                  armed
                      ? Icons.check_circle_rounded
                      : Icons.trending_up_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: isBuy
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: [
                Text(
                  isBuy ? 'BUY' : 'SELL',
                  maxLines: 1,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    height: 1.05,
                  ),
                ),
                Text(
                  symbol,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ],
            ),
            if (!isBuy) ...[
              const SizedBox(width: 6),
              Transform.scale(
                scale: iconScale,
                child: Icon(
                  armed
                      ? Icons.check_circle_rounded
                      : Icons.trending_down_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
