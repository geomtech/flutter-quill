import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../common/utils/platform.dart';
import '../../document/attribute.dart';
import '../../document/nodes/leaf.dart';
import '../editor.dart';
import '../raw_editor/raw_editor.dart';
import 'text/magnifier.dart';
import 'text/text_selection.dart';

typedef CustomStyleBuilder = TextStyle Function(Attribute attribute);

typedef CustomRecognizerBuilder =
    GestureRecognizer? Function(Attribute attribute, Leaf leaf);

/// Delegate interface for the [EditorTextSelectionGestureDetectorBuilder].
///
/// The interface is usually implemented by textfield implementations wrapping
/// [EditableText], that use a [EditorTextSelectionGestureDetectorBuilder]
/// to build a [EditorTextSelectionGestureDetector] for their [EditableText].
/// The delegate provides the builder with information about the current state
/// of the textfield.
/// Based on these information, the builder adds the correct gesture handlers
/// to the gesture detector.
///
/// See also:
///
///  * [TextField], which implements this delegate for the Material textfield.
///  * [CupertinoTextField], which implements this delegate for the Cupertino
///    textfield.
abstract class EditorTextSelectionGestureDetectorBuilderDelegate {
  /// [GlobalKey] to the [EditableText] for which the
  /// [EditorTextSelectionGestureDetectorBuilder] will build
  /// a [EditorTextSelectionGestureDetector].
  GlobalKey<EditorState> get editableTextKey;

  /// Whether the textfield should respond to force presses.
  bool get forcePressEnabled;

  /// Whether the user may select text in the textfield.
  bool get selectionEnabled;
}

/// Builds a [EditorTextSelectionGestureDetector] to wrap an [EditableText].
///
/// The class implements sensible defaults for many user interactions
/// with an [EditableText] (see the documentation of the various gesture handler
/// methods, e.g. [onTapDown], [onForcePressStart], etc.). Subclasses of
/// [EditorTextSelectionGestureDetectorBuilder] can change the behavior
/// performed in responds to these gesture events by overriding
/// the corresponding handler methods of this class.
///
/// The resulting [EditorTextSelectionGestureDetector] to wrap an [EditableText]
/// is obtained by calling [buildGestureDetector].
///
/// See also:
///
///  * [TextField], which uses a subclass to implement the Material-specific
///    gesture logic of an [EditableText].
///  * [CupertinoTextField], which uses a subclass to implement the
///    Cupertino-specific gesture logic of an [EditableText].
class EditorTextSelectionGestureDetectorBuilder {
  /// Creates a [EditorTextSelectionGestureDetectorBuilder].
  ///
  /// The [delegate] must not be null.
  EditorTextSelectionGestureDetectorBuilder({
    required this.delegate,
    this.detectWordBoundary = true,
  });

  /// The delegate for this [EditorTextSelectionGestureDetectorBuilder].
  ///
  /// The delegate provides the builder with information about what actions can
  /// currently be performed on the textfield. Based on this, the builder adds
  /// the correct gesture handlers to the gesture detector.
  @protected
  final EditorTextSelectionGestureDetectorBuilderDelegate delegate;

  /// Whether to show the selection toolbar.
  ///
  /// It is based on the signal source when a [onTapDown] is called. This getter
  /// will return true if current [onTapDown] event is triggered by a touch or
  /// a stylus.
  bool shouldShowSelectionToolbar = true;
  PointerDeviceKind? kind;

  /// Check if the selection toolbar should show.
  ///
  /// If mouse is used, the toolbar should only show when right click.
  /// Else, it should show when the selection is enabled.
  bool checkSelectionToolbarShouldShow({required bool isAdditionalAction}) {
    if (kind != PointerDeviceKind.mouse) {
      return shouldShowSelectionToolbar;
    }
    return shouldShowSelectionToolbar && isAdditionalAction;
  }

  bool detectWordBoundary = true;

  /// The [State] of the [EditableText] for which the builder will provide a
  /// [EditorTextSelectionGestureDetector].
  @protected
  EditorState? get editor => delegate.editableTextKey.currentState;

  /// The [RenderObject] of the [EditableText] for which the builder will
  /// provide a [EditorTextSelectionGestureDetector].
  @protected
  RenderEditor? get renderEditor => editor?.renderEditor;

  /// Handler for [EditorTextSelectionGestureDetector.onTapDown].
  ///
  /// By default, it forwards the tap to [RenderEditable.handleTapDown] and sets
  /// [shouldShowSelectionToolbar] to true if the tap was initiated by a finger
  /// or stylus.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onTapDown],
  ///  which triggers this callback.
  @protected
  void onTapDown(TapDownDetails details) {
    renderEditor!.handleTapDown(details);
    // The selection overlay should only be shown when the user is interacting
    // through a touch screen (via either a finger or a stylus).
    // A mouse shouldn't trigger the selection overlay.
    // For backwards-compatibility, we treat a null kind the same as touch.
    kind = details.kind;
    shouldShowSelectionToolbar =
        kind == null ||
        kind ==
            PointerDeviceKind
                .mouse || // Enable word selection by mouse double tap
        kind == PointerDeviceKind.touch ||
        kind == PointerDeviceKind.stylus;
  }

  /// Handler for [EditorTextSelectionGestureDetector.onForcePressStart].
  ///
  /// By default, it selects the word at the position of the force press,
  /// if selection is enabled.
  ///
  /// This callback is only applicable when force press is enabled.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onForcePressStart],
  ///  which triggers this callback.
  @protected
  void onForcePressStart(ForcePressDetails details) {
    assert(delegate.forcePressEnabled);
    shouldShowSelectionToolbar = true;
    if (delegate.selectionEnabled) {
      renderEditor!.selectWordsInRange(
        details.globalPosition,
        null,
        SelectionChangedCause.forcePress,
      );
    }
  }

  /// Handler for [EditorTextSelectionGestureDetector.onForcePressEnd].
  ///
  /// By default, it selects words in the range specified in [details] and shows
  /// toolbar if it is necessary.
  ///
  /// This callback is only applicable when force press is enabled.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onForcePressEnd],
  ///  which triggers this callback.
  @protected
  void onForcePressEnd(ForcePressDetails details) {
    assert(delegate.forcePressEnabled);
    renderEditor!.selectWordsInRange(
      details.globalPosition,
      null,
      SelectionChangedCause.forcePress,
    );
    if (checkSelectionToolbarShouldShow(isAdditionalAction: false)) {
      editor!.showToolbar();
    }
  }

  /// Handler for [EditorTextSelectionGestureDetector.onSingleTapUp].
  ///
  /// By default, it selects word edge if selection is enabled.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onSingleTapUp], which triggers
  ///    this callback.
  @protected
  void onSingleTapUp(TapUpDetails details) {
    if (delegate.selectionEnabled) {
      renderEditor!.selectWordEdge(SelectionChangedCause.tap);
    }
  }

  /// onSingleTapUp for mouse right click
  @protected
  void onSecondarySingleTapUp(TapUpDetails details) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      // added to show toolbar by right click
      if (checkSelectionToolbarShouldShow(isAdditionalAction: true)) {
        editor!.showToolbar();
      }
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  /// Handler for [EditorTextSelectionGestureDetector.onSingleTapCancel].
  ///
  /// By default, it services as place holder to enable subclass override.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onSingleTapCancel], which triggers
  ///    this callback.
  @protected
  void onSingleTapCancel() {
    /* Subclass should override this method if needed. */
  }

  /// Handler for [EditorTextSelectionGestureDetector.onSingleLongTapStart].
  ///
  /// By default, it selects text position specified in [details] if selection
  /// is enabled.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onSingleLongTapStart],
  ///  which triggers this callback.
  @protected
  void onSingleLongTapStart(LongPressStartDetails details) {
    if (delegate.selectionEnabled) {
      renderEditor!.selectPositionAt(
        from: details.globalPosition,
        cause: SelectionChangedCause.longPress,
      );
    }
  }

  /// Handler for [EditorTextSelectionGestureDetector.onSingleLongTapMoveUpdate]
  ///
  /// By default, it updates the selection location specified in [details] if
  /// selection is enabled.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onSingleLongTapMoveUpdate], which
  ///    triggers this callback.
  @protected
  void onSingleLongTapMoveUpdate(LongPressMoveUpdateDetails details) {
    if (delegate.selectionEnabled) {
      renderEditor!.selectPositionAt(
        from: details.globalPosition,
        cause: SelectionChangedCause.longPress,
      );
    }
  }

  /// Handler for [EditorTextSelectionGestureDetector.onSingleLongTapEnd].
  ///
  /// By default, it shows toolbar if necessary.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onSingleLongTapEnd],
  ///  which triggers this callback.
  @protected
  void onSingleLongTapEnd(LongPressEndDetails details) {
    if (checkSelectionToolbarShouldShow(isAdditionalAction: false)) {
      editor!.showToolbar();
    }
  }

  /// Handler for [EditorTextSelectionGestureDetector.onDoubleTapDown].
  ///
  /// By default, it selects a word through [RenderEditable.selectWord] if
  /// selectionEnabled and shows toolbar if necessary.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onDoubleTapDown],
  ///  which triggers this callback.
  @protected
  void onDoubleTapDown(TapDownDetails details) {
    if (delegate.selectionEnabled) {
      renderEditor!.selectWord(SelectionChangedCause.tap);
      // allow the selection to get updated before trying to bring up
      // toolbars.
      //
      // if double tap happens on an editor that doesn't
      // have focus, selection hasn't been set when the toolbars
      // get added
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (checkSelectionToolbarShouldShow(isAdditionalAction: false)) {
          editor!.showToolbar();
        }
      });
    }
  }

  /// Handler for [EditorTextSelectionGestureDetector.onDragSelectionStart].
  ///
  /// By default, it selects a text position specified in [details].
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onDragSelectionStart],
  ///  which triggers this callback.
  @protected
  void onDragSelectionStart(DragStartDetails details) {
    renderEditor!.handleDragStart(details);
  }

  /// Handler for [EditorTextSelectionGestureDetector.onDragSelectionUpdate].
  ///
  /// By default, it updates the selection location specified in the provided
  /// details objects.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onDragSelectionUpdate],
  ///  which triggers this callback./lib/src/material/text_field.dart
  @protected
  void onDragSelectionUpdate(
    //DragStartDetails startDetails,
    DragUpdateDetails updateDetails,
  ) {
    renderEditor!.extendSelection(
      updateDetails.globalPosition,
      cause: SelectionChangedCause.drag,
    );
  }

  /// Handler for [EditorTextSelectionGestureDetector.onDragSelectionEnd].
  ///
  /// By default, it services as place holder to enable subclass override.
  ///
  /// See also:
  ///
  ///  * [EditorTextSelectionGestureDetector.onDragSelectionEnd],
  ///  which triggers this callback.
  @protected
  void onDragSelectionEnd(DragEndDetails details) {
    renderEditor!.handleDragEnd(details);
    if (isDesktop &&
        delegate.selectionEnabled &&
        checkSelectionToolbarShouldShow(isAdditionalAction: false)) {
      // added to show selection copy/paste toolbar after drag to select
      editor!.showToolbar();
    }
  }

  /// Whether the touch gestures and the magnifier of iOS are available.
  @protected
  bool get hasIosTouchSelection => isIos && delegate.selectionEnabled;

  /// Handler for [EditorTextSelectionGestureDetector.onTripleTapDown].
  ///
  /// By default, it selects the paragraph.
  @protected
  void onTripleTapDown(TapDownDetails details) {
    renderEditor!.selectParagraphAt(
      details.globalPosition,
      SelectionChangedCause.tap,
    );
    _showToolbarAfterFrame();
  }

  // The center of the caret when its drag started.
  Offset? _caretDragOrigin;

  /// Handler for [EditorTextSelectionGestureDetector.canDragCaretFrom].
  @protected
  bool canDragCaretFrom(Offset globalPosition) {
    final editor = this.editor;
    if (editor == null) return false;
    final config = editor.widget.config;
    final selection = editor.widget.controller.selection;
    if (config.readOnly ||
        !config.showCursor ||
        !config.focusNode.hasFocus ||
        !selection.isValid ||
        !selection.isCollapsed) {
      return false;
    }
    // About the size of a fingertip around the caret.
    final caret = _globalCaretRect(selection.extent);
    return Rect.fromLTRB(
      caret.left - 18,
      caret.top - 6,
      caret.right + 18,
      caret.bottom + 6,
    ).contains(globalPosition);
  }

  Rect _globalCaretRect(TextPosition position) {
    final renderEditor = this.renderEditor!;
    final rect = renderEditor.getLocalRectForCaret(position);
    return renderEditor.localToGlobal(rect.topLeft) & rect.size;
  }

  /// Handler for [EditorTextSelectionGestureDetector.onCaretDragUpdate].
  ///
  /// By default, the caret follows the movement of the finger.
  @protected
  void onCaretDragUpdate(Offset movement, {required bool isStart}) {
    if (isStart) {
      editor!.hideToolbar();
      _caretDragOrigin = _globalCaretRect(
        editor!.widget.controller.selection.extent,
      ).center;
    }
    renderEditor!.selectPositionAt(
      from: _caretDragOrigin! + movement,
      cause: SelectionChangedCause.drag,
    );
  }

  /// Handler for [EditorTextSelectionGestureDetector.onWordDragUpdate].
  ///
  /// By default, it selects all words from [from] to [to].
  @protected
  void onWordDragUpdate(Offset from, Offset to) =>
      renderEditor!.selectWordsInRange(from, to, SelectionChangedCause.drag);

  /// Handler for [EditorTextSelectionGestureDetector.onWordDragEnd].
  @protected
  void onWordDragEnd() => _showToolbarAfterFrame();

  void _showToolbarAfterFrame() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (checkSelectionToolbarShouldShow(isAdditionalAction: false)) {
        editor?.showToolbar();
      }
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  bool _isOnSelection(Offset globalPosition) {
    final editor = this.editor;
    if (editor == null) return false;
    final selection = editor.widget.controller.selection;
    final offset = editor.renderEditor
        .getPositionForOffset(globalPosition)
        .offset;
    return selection.start <= offset && offset <= selection.end;
  }

  MagnifierInfo? _magnifierInfoFor(Offset globalPosition) {
    final editor = this.editor;
    if (editor == null) return null;
    final selection = editor.widget.controller.selection;
    if (!selection.isValid) return null;
    // The finger moves the end of the selection that is on its line.
    double distance(Rect caret) => (caret.center.dy - globalPosition.dy).abs();
    var caret = _globalCaretRect(selection.extent);
    if (!selection.isCollapsed) {
      final base = _globalCaretRect(selection.base);
      if (distance(base) < distance(caret)) caret = base;
    }
    final renderEditor = this.renderEditor!;
    final bounds = renderEditor.localToGlobal(Offset.zero) & renderEditor.size;
    return MagnifierInfo(
      globalGesturePosition: globalPosition,
      caretRect: caret,
      fieldBounds: bounds,
      currentLineBoundaries: Rect.fromLTRB(
        bounds.left,
        caret.top,
        bounds.right,
        caret.bottom,
      ),
    );
  }

  /// Returns a [EditorTextSelectionGestureDetector] configured with
  /// the handlers provided by this builder.
  ///
  /// The [child] or its subtree should contain [EditableText].
  Widget build({
    required HitTestBehavior behavior,
    required Widget child,
    Key? key,
    bool detectWordBoundary = true,
    ValueNotifier<Offset?>? dragOffsetNotifier,
    QuillMagnifierBuilder? quillMagnifierBuilder,
  }) {
    return EditorTextSelectionGestureDetector(
      key: key,
      onTapDown: onTapDown,
      onForcePressStart: delegate.forcePressEnabled ? onForcePressStart : null,
      onForcePressEnd: delegate.forcePressEnabled ? onForcePressEnd : null,
      onSingleTapUp: onSingleTapUp,
      onSingleTapCancel: onSingleTapCancel,
      onSingleLongTapStart: onSingleLongTapStart,
      onSingleLongTapMoveUpdate: onSingleLongTapMoveUpdate,
      onSingleLongTapEnd: onSingleLongTapEnd,
      onDoubleTapDown: onDoubleTapDown,
      onSecondarySingleTapUp: onSecondarySingleTapUp,
      onDragSelectionStart: onDragSelectionStart,
      onDragSelectionUpdate: onDragSelectionUpdate,
      onDragSelectionEnd: onDragSelectionEnd,
      behavior: behavior,
      detectWordBoundary: detectWordBoundary,
      dragOffsetNotifier: dragOffsetNotifier,
      quillMagnifierBuilder: quillMagnifierBuilder,
      onTripleTapDown: hasIosTouchSelection ? onTripleTapDown : null,
      canDragCaretFrom: hasIosTouchSelection ? canDragCaretFrom : null,
      onCaretDragUpdate: hasIosTouchSelection ? onCaretDragUpdate : null,
      onWordDragUpdate: hasIosTouchSelection ? onWordDragUpdate : null,
      onWordDragEnd: hasIosTouchSelection ? onWordDragEnd : null,
      isOnSelection: _isOnSelection,
      magnifierInfoFor: hasIosTouchSelection ? _magnifierInfoFor : null,
      magnifierColor: () => editor!.widget.config.cursorStyle.color,
      child: child,
    );
  }
}
