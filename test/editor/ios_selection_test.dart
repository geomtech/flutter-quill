import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

/// Touch selection on iOS follows the system text views.
void main() {
  const caretColor = Color(0xFF123456);
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  final loupe = find.byType(CupertinoMagnifier);

  // Offsets: "one two three four" is 0..18, "five six seven" is 19..33.
  Future<QuillController> pumpEditor(
    WidgetTester tester, {
    bool readOnly = false,
    int lines = 1,
    ScrollController? scroll,
    TextSelection selection = const TextSelection.collapsed(offset: 6),
    bool Function(LongPressStartDetails, TextPosition Function(Offset))?
    onLongPress,
  }) async {
    final controller = QuillController(
      document: Document.fromJson([
        {'insert': 'one two three four\nfive six seven\n' * lines},
      ]),
      selection: const TextSelection.collapsed(offset: 0),
      readOnly: readOnly,
    );
    addTearDown(controller.dispose);
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    final scrollController = scroll ?? ScrollController();
    addTearDown(scrollController.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(40, 150, 40, 0),
            child: QuillEditor(
              controller: controller,
              focusNode: focusNode,
              scrollController: scrollController,
              config: QuillEditorConfig(
                expands: true,
                onSingleLongTapStart: onLongPress,
                textSelectionThemeData: const TextSelectionThemeData(
                  cursorColor: caretColor,
                ),
                contextMenuBuilder: (context, state) => const Align(
                  alignment: Alignment.topLeft,
                  child: Text('menu'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    focusNode.requestFocus();
    await tester.pump();
    controller.updateSelection(selection, ChangeSource.local);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return controller;
  }

  RenderEditor editorOf(WidgetTester tester) => tester
      .state<QuillRawEditorState>(find.byType(QuillRawEditor))
      .renderEditor;

  Offset at(WidgetTester tester, int offset) {
    final editor = editorOf(tester);
    return editor.localToGlobal(
      editor.getLocalRectForCaret(TextPosition(offset: offset)).center,
    );
  }

  Future<void> frames(WidgetTester tester, [int count = 4]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Ends the timers of the caret and of the taps.
  Future<void> settle(WidgetTester tester) => frames(tester, 10);

  group('magnifier', () {
    testWidgets('shows above the line while a handle is dragged', (
      tester,
    ) async {
      final controller = await pumpEditor(
        tester,
        selection: const TextSelection(baseOffset: 4, extentOffset: 7),
      );
      expect(loupe, findsNothing);
      final gesture = await tester.startGesture(
        at(tester, 7) + const Offset(0, 14),
      );
      await gesture.moveBy(const Offset(5, 0));
      await gesture.moveTo(at(tester, 13) + const Offset(0, 14));
      await frames(tester);
      expect(controller.selection.end, 13);
      expect(loupe, findsOneWidget);
      final rect = tester.getRect(loupe);
      expect(rect.bottom, lessThan(at(tester, 13).dy));
      expect(rect.center.dx, closeTo(at(tester, 13).dx, 1));
      final magnifier = tester.widget<CupertinoMagnifier>(loupe);
      expect(magnifier.borderSide.color, caretColor);
      expect(magnifier.magnificationScale, greaterThan(1));

      await gesture.up();
      await settle(tester);
      expect(loupe, findsNothing);
    }, variant: ios);

    testWidgets('leaves once the finger no longer covers the line', (
      tester,
    ) async {
      await pumpEditor(
        tester,
        selection: const TextSelection(baseOffset: 19, extentOffset: 23),
      );
      final start = at(tester, 23) + const Offset(0, 14);
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(5, 0));
      await frames(tester);
      double opacity() =>
          tester.widget<CupertinoMagnifier>(loupe).inOutAnimation!.value;
      expect(opacity(), 1);
      await gesture.moveBy(const Offset(0, 120));
      await frames(tester);
      expect(opacity(), 0);
      await gesture.moveBy(const Offset(0, -120));
      await frames(tester);
      expect(opacity(), 1);
      await gesture.up();
      await settle(tester);
      expect(loupe, findsNothing);
    }, variant: ios);

    testWidgets('shows for a long press that moves the caret', (tester) async {
      final controller = await pumpEditor(tester);
      final gesture = await tester.startGesture(at(tester, 14));
      await tester.pump(const Duration(milliseconds: 600));
      await frames(tester);
      expect(controller.selection.extentOffset, 14);
      expect(loupe, findsOneWidget);
      expect(find.text('menu'), findsNothing);
      await gesture.up();
      await settle(tester);
      expect(loupe, findsNothing);
      expect(find.text('menu'), findsOneWidget);
    }, variant: ios);

    testWidgets('stays away from a long press that selects nothing', (
      tester,
    ) async {
      await pumpEditor(tester, onLongPress: (_, _) => true);
      final gesture = await tester.startGesture(at(tester, 14));
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveBy(const Offset(10, 0));
      await frames(tester);
      expect(loupe, findsNothing);
      await gesture.up();
      await settle(tester);
    }, variant: ios);

    testWidgets('goes away with the editor', (tester) async {
      await pumpEditor(tester);
      final gesture = await tester.startGesture(at(tester, 14));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 200));
      expect(loupe, findsOneWidget);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump();
      expect(loupe, findsNothing);
      await gesture.up();
      await settle(tester);
    }, variant: ios);

    testWidgets('does not show on Android', (tester) async {
      await pumpEditor(tester);
      final gesture = await tester.startGesture(at(tester, 14));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(RawMagnifier), findsNothing);
      await gesture.up();
      await settle(tester);
    }, variant: android);
  });

  testWidgets('handles have the color of the caret', (tester) async {
    await pumpEditor(
      tester,
      selection: const TextSelection(baseOffset: 4, extentOffset: 7),
    );
    final handles = find.byWidgetPredicate(
      (widget) =>
          widget is CompositedTransformFollower &&
          widget.child is FadeTransition,
    );
    expect(handles, findsNWidgets(2));
    for (final handle in handles.evaluate()) {
      expect(CupertinoTheme.of(handle).selectionHandleColor, caretColor);
    }
  }, variant: ios);

  testWidgets('the caret can be dragged', (tester) async {
    final controller = await pumpEditor(tester);
    final gesture = await tester.startGesture(at(tester, 6));
    await gesture.moveBy(const Offset(10, 0));
    await gesture.moveTo(at(tester, 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.selection, const TextSelection.collapsed(offset: 12));
    expect(loupe, findsOneWidget);
    await gesture.moveTo(at(tester, 25));
    await tester.pump();
    expect(controller.selection, const TextSelection.collapsed(offset: 25));
    await gesture.up();
    await settle(tester);
    expect(loupe, findsNothing);
    expect(controller.selection, const TextSelection.collapsed(offset: 25));
  }, variant: ios);

  testWidgets('a drag away from the caret still scrolls', (tester) async {
    final scroll = ScrollController();
    final controller = await pumpEditor(tester, lines: 40, scroll: scroll);
    await tester.dragFrom(at(tester, 60), const Offset(0, -80));
    await settle(tester);
    expect(scroll.offset, greaterThan(20));
    expect(controller.selection, const TextSelection.collapsed(offset: 6));
  }, variant: ios);

  testWidgets('a drag does not move a caret that is not shown', (tester) async {
    final controller = await pumpEditor(tester, readOnly: true);
    await tester.dragFrom(at(tester, 6), const Offset(60, 0));
    await settle(tester);
    expect(controller.selection, const TextSelection.collapsed(offset: 6));
  }, variant: ios);

  testWidgets('a third tap selects the paragraph', (tester) async {
    final controller = await pumpEditor(tester);
    final position = at(tester, 25);
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      controller.selection,
      const TextSelection(baseOffset: 24, extentOffset: 27),
    );
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      controller.selection,
      const TextSelection(baseOffset: 19, extentOffset: 33),
    );
    await settle(tester);
    // The next tap starts over.
    await tester.tapAt(at(tester, 2));
    await settle(tester);
    expect(controller.selection.isCollapsed, isTrue);
  }, variant: ios);

  for (final pause in const [
    Duration(milliseconds: 20),
    Duration(milliseconds: 150),
    Duration(milliseconds: 600),
  ]) {
    testWidgets('a drag after a double tap selects words '
        '(held ${pause.inMilliseconds} ms)', (tester) async {
      final controller = await pumpEditor(tester);
      final position = at(tester, 10);
      await tester.tapAt(position);
      await tester.pump(const Duration(milliseconds: 60));
      final gesture = await tester.startGesture(position);
      await tester.pump(pause);
      await gesture.moveBy(const Offset(10, 0));
      await gesture.moveTo(at(tester, 16));
      await frames(tester);
      expect(
        controller.selection,
        const TextSelection(baseOffset: 8, extentOffset: 18),
      );
      expect(loupe, findsOneWidget);
      // Going back over the first word keeps it.
      await gesture.moveTo(at(tester, 1));
      await tester.pump();
      expect(
        controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 13),
      );
      await gesture.up();
      await settle(tester);
      expect(loupe, findsNothing);
      expect(find.text('menu'), findsOneWidget);
      // A tap is a tap again.
      await tester.tapAt(at(tester, 25));
      await settle(tester);
      expect(controller.selection.isCollapsed, isTrue);
    }, variant: ios);
  }
}
