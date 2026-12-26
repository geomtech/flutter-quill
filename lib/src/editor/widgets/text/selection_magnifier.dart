import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:meta/meta.dart';

import 'glass_loupe.dart';

/// Shows the iOS loupe above the line that a finger is selecting.
@internal
class SelectionMagnifier {
  final MagnifierController _controller = MagnifierController();
  final ValueNotifier<MagnifierInfo> _info = ValueNotifier(MagnifierInfo.empty);

  /// Shows the loupe for [info], or moves it there.
  void show(BuildContext context, MagnifierInfo info) {
    _info.value = info;
    // The loupe stays in the overlay while it fades out.
    if (_controller.overlayEntry != null) {
      final animation = _controller.animationController;
      if (_isNeeded(info)) {
        animation?.forward();
      } else {
        animation?.reverse();
      }
      return;
    }
    _controller.show(
      context: context,
      builder: (_) => _IosTextMagnifier(controller: _controller, info: _info),
    );
  }

  // A finger this far below the line no longer covers it.
  static const _hideDistance = 48.0;

  static bool _isNeeded(MagnifierInfo info) =>
      info.globalGesturePosition.dy - info.caretRect.bottom <= _hideDistance;

  /// Fades the loupe out.
  void hide() => _controller.hide();

  /// Removes the loupe at once.
  void dispose() {
    _controller
      ..animationController = null
      ..hide();
    _info.dispose();
  }
}

/// Places a [GlassLoupe] like [CupertinoTextMagnifier] places its magnifier.
class _IosTextMagnifier extends StatefulWidget {
  const _IosTextMagnifier({required this.controller, required this.info});

  final MagnifierController controller;
  final ValueNotifier<MagnifierInfo> info;

  @override
  State<_IosTextMagnifier> createState() => _IosTextMagnifierState();
}

class _IosTextMagnifierState extends State<_IosTextMagnifier>
    with SingleTickerProviderStateMixin {
  // From the center of the line to the bottom of the loupe.
  static const _gap = 26.0;
  static const _screenPadding = 10.0;

  // How little the loupe follows a finger that goes below the line.
  static const _dragResistance = 10.0;

  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _animation,
    curve: Curves.easeOut,
  );

  @override
  void initState() {
    super.initState();
    widget.controller.animationController = _animation;
    if (SelectionMagnifier._isNeeded(widget.info.value)) _animation.forward();
  }

  @override
  void dispose() {
    if (widget.controller.animationController == _animation) {
      widget.controller.animationController = null;
    }
    _curve.dispose();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.info, _curve]),
      builder: (context, _) {
        const size = GlassLoupe.size;
        final info = widget.info.value;
        final lineCenter = info.caretRect.center.dy;
        final drop =
            math.max(0, info.globalGesturePosition.dy - lineCenter) /
            _dragResistance;
        final maxLeft =
            MediaQuery.widthOf(context) - _screenPadding - size.width;
        final wantedLeft = info.globalGesturePosition.dx - size.width / 2;
        final left = wantedLeft
            .clamp(_screenPadding, math.max(_screenPadding, maxLeft))
            .toDouble();
        return AnimatedPositioned(
          duration: const Duration(milliseconds: 45),
          curve: Curves.easeOut,
          left: left,
          top: lineCenter + drop - _gap - size.height,
          child: IgnorePointer(
            child: GlassLoupe(
              animation: _curve,
              // Keep the line in the middle when the loupe is pulled down.
              focusBelowCenter: size.height / 2 + _gap - drop,
            ),
          ),
        );
      },
    );
  }
}
