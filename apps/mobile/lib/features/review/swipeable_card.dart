import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';

const _triggerDistance = 96.0;
const _triggerVelocity = 700.0;
const _labelFullAt = 120.0;

/// The card in the learning mode: follows the finger, shows the answer when
/// swiped up and leaves with an "again" rating when swiped right.
class SwipeableCard extends StatefulWidget {
  const SwipeableCard({
    super.key,
    required this.enabled,
    required this.canReveal,
    required this.onSwipeUp,
    required this.onSwipeRight,
    required this.child,
  });

  final bool enabled;
  final bool canReveal;
  final VoidCallback onSwipeUp;
  final VoidCallback onSwipeRight;
  final Widget child;

  @override
  State<SwipeableCard> createState() => _SwipeableCardState();
}

class _SwipeableCardState extends State<SwipeableCard>
    with SingleTickerProviderStateMixin {
  late final _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..addListener(_followAnimation);
  Animation<Offset>? _animation;
  var _offset = Offset.zero;

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  void _followAnimation() {
    final animation = _animation;
    if (animation != null) setState(() => _offset = animation.value);
  }

  Future<void> _animateTo(Offset target) async {
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _offset = target);
      return;
    }
    _animation = Tween(
      begin: _offset,
      end: target,
    ).chain(CurveTween(curve: Curves.easeOut)).animate(_settle);
    await _settle.forward(from: 0);
  }

  void _dragRight(DragUpdateDetails details) {
    if (!widget.enabled) return;
    setState(() {
      _offset = Offset(
        (_offset.dx + details.delta.dx).clamp(0, double.infinity),
        0,
      );
    });
  }

  void _dragUp(DragUpdateDetails details) {
    if (!widget.enabled || !widget.canReveal) return;
    setState(() {
      _offset = Offset(
        0,
        (_offset.dy + details.delta.dy).clamp(-_triggerDistance * 1.5, 0),
      );
    });
  }

  Future<void> _endRight(DragEndDetails details) async {
    final swiped =
        _offset.dx > _triggerDistance ||
        (_offset.dx > 0 && details.primaryVelocity! > _triggerVelocity);
    if (!swiped || !widget.enabled) {
      await _animateTo(Offset.zero);
      return;
    }
    HapticFeedback.lightImpact();
    await _animateTo(Offset(MediaQuery.sizeOf(context).width, 0));
    if (!mounted) return;
    widget.onSwipeRight();
    // Stays usable if saving fails and the same card remains on screen.
    setState(() => _offset = Offset.zero);
  }

  Future<void> _endUp(DragEndDetails details) async {
    final swiped =
        _offset.dy < -_triggerDistance / 2 ||
        (_offset.dy < 0 && details.primaryVelocity! < -_triggerVelocity);
    if (swiped && widget.enabled && widget.canReveal) {
      HapticFeedback.selectionClick();
      widget.onSwipeUp();
    }
    await _animateTo(Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final againProgress = (_offset.dx / _labelFullAt).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _dragRight,
      onHorizontalDragEnd: _endRight,
      onVerticalDragUpdate: _dragUp,
      onVerticalDragEnd: _endUp,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 8,
            child: Opacity(
              opacity: againProgress,
              child: Text(
                tr('Nochmal'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colors.danger,
                ),
              ),
            ),
          ),
          Transform.translate(
            offset: _offset,
            child: Transform.rotate(
              angle: _offset.dx / 3000,
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}
