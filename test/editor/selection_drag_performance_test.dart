import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/src/editor/widgets/text/text_line.dart';
import 'package:flutter_test/flutter_test.dart';

/// Skipping the lines that a selection change does not affect must not be
/// visible, except in the time it takes.
void main() {
  List<Map<String, Object>> content({bool numbered = true}) => [
    for (var i = 0; i < 25; i++) ...[
      {'insert': 'Title $i'},
      {
        'insert': '\n',
        'attributes': {'header': 2},
      },
      {'insert': 'A paragraph that is long enough to wrap on two lines\n\n'},
      for (var item = 0; item < 3; item++) ...[
        {'insert': 'Item $item'},
        {
          'insert': '\n',
          'attributes': {'list': numbered && i.isEven ? 'ordered' : 'bullet'},
        },
      ],
    ],
  ];

  Future<QuillController> pumpEditor(
    WidgetTester tester, {
    required List<Map<String, Object>> delta,
    TextSelection selection = const TextSelection.collapsed(offset: 0),
    double scrollOffset = 0,
    Key? key,
  }) async {
    final controller = QuillController(
      document: Document.fromJson(delta),
      selection: selection,
      readOnly: true,
    );
    addTearDown(controller.dispose);
    final scrollController = ScrollController(
      initialScrollOffset: scrollOffset,
    );
    addTearDown(scrollController.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RepaintBoundary(
            key: const ValueKey('editor'),
            child: SizedBox(
              width: 400,
              height: 500,
              child: QuillEditor(
                key: key,
                controller: controller,
                focusNode: FocusNode(),
                scrollController: scrollController,
                config: const QuillEditorConfig(
                  showCursor: false,
                  expands: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  Future<Uint8List> pixels(WidgetTester tester) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('editor')),
    );
    return (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;
  }

  double scrollOffsetOf(WidgetTester tester) => tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .pixels;

  for (final numbered in [true, false]) {
    testWidgets('moving selections and scrolling render like a new editor '
        '(numbered: $numbered)', (tester) async {
      final delta = content(numbered: numbered);
      final random = Random(7);
      final steps = <({TextSelection selection, double scroll})>[];
      final renders = <Uint8List>[];

      final controller = await pumpEditor(
        tester,
        delta: delta,
        key: const ValueKey('reused'),
      );
      final length = controller.document.length;
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      for (var i = 0; i < 12; i++) {
        position.jumpTo(random.nextDouble() * position.maxScrollExtent);
        final start = random.nextInt(length - 1);
        controller.updateSelection(
          TextSelection(
            baseOffset: start,
            extentOffset: start + random.nextInt(length - start),
          ),
          ChangeSource.local,
        );
        await tester.pumpAndSettle();
        steps.add((
          selection: controller.selection,
          scroll: scrollOffsetOf(tester),
        ));
        renders.add(await pixels(tester));
      }

      for (final (i, step) in steps.indexed) {
        await pumpEditor(
          tester,
          delta: delta,
          selection: step.selection,
          scrollOffset: step.scroll,
          key: ValueKey(i),
        );
        // Give it the same focus as the editor whose selection moved.
        tester
            .widget<QuillEditor>(find.byType(QuillEditor))
            .focusNode
            .requestFocus();
        await tester.pumpAndSettle();
        expect(scrollOffsetOf(tester), step.scroll);
        expect(
          listEqualsBytes(await pixels(tester), renders[i]),
          isTrue,
          reason: 'step $i, $step',
        );
      }
    });
  }

  testWidgets('an edit above moves the selection highlight with its text', (
    tester,
  ) async {
    final controller = await pumpEditor(tester, delta: content());
    controller
      ..updateSelection(
        const TextSelection(baseOffset: 9, extentOffset: 20),
        ChangeSource.local,
      )
      ..document.insert(0, 'More text\n')
      ..updateSelection(
        const TextSelection(baseOffset: 19, extentOffset: 30),
        ChangeSource.local,
      );
    await tester.pumpAndSettle();
    final edited = await pixels(tester);

    final fresh = await pumpEditor(
      tester,
      delta: [
        for (final op in controller.document.toDelta().toJson())
          Map<String, Object>.from(op as Map),
      ],
      key: const ValueKey('fresh'),
    );
    fresh.updateSelection(
      const TextSelection(baseOffset: 19, extentOffset: 30),
      ChangeSource.local,
    );
    await tester.pumpAndSettle();
    expect(listEqualsBytes(await pixels(tester), edited), isTrue);
  });

  testWidgets('lines out of view are not painted', (tester) async {
    await pumpEditor(tester, delta: content());
    final editor = find.byType(QuillRawEditor);
    final all = find.descendant(
      of: editor,
      matching: find.byType(EditableTextLine),
    );
    final painted = <RenderObject>[];
    debugOnProfilePaint = painted.add;
    addTearDown(() => debugOnProfilePaint = null);
    tester.state<QuillRawEditorState>(editor).renderEditor.markNeedsPaint();
    await tester.pump();
    debugOnProfilePaint = null;

    final lines = painted.whereType<RenderEditableTextLine>().length;
    expect(lines, greaterThan(5));
    expect(lines, lessThan(all.evaluate().length / 3));
  });

  group('selection handles', () {
    final iOS = TargetPlatformVariant.only(TargetPlatform.iOS);

    Future<(QuillController, RenderEditor)> pumpSelected(
      WidgetTester tester,
    ) async {
      final controller = await pumpEditor(tester, delta: content());
      // The handles only show in a focused editor.
      tester
          .widget<QuillEditor>(find.byType(QuillEditor))
          .focusNode
          .requestFocus();
      await tester.pump();
      controller.updateSelection(
        const TextSelection(baseOffset: 10, extentOffset: 30),
        ChangeSource.local,
      );
      await tester.pumpAndSettle();
      final editor = tester
          .state<QuillRawEditorState>(find.byType(QuillRawEditor))
          .renderEditor;
      return (controller, editor);
    }

    Offset endpoint(RenderEditor editor, TextSelection selection, int index) =>
        editor.localToGlobal(
          editor.getEndpointsForSelection(selection)[index].point,
        );

    testWidgets('the end handle follows a small movement', (tester) async {
      final (controller, editor) = await pumpSelected(tester);
      final gesture = await tester.startGesture(
        endpoint(editor, controller.selection, 1) + const Offset(0, 4),
      );
      await gesture.moveBy(const Offset(3, 0));
      await tester.pump();
      // Accepting the gesture must not move the selection by itself.
      expect(
        controller.selection,
        const TextSelection(baseOffset: 10, extentOffset: 30),
      );
      await gesture.moveBy(const Offset(14, 0));
      await tester.pump();
      expect(controller.selection.baseOffset, 10);
      expect(controller.selection.extentOffset, 31);
      await gesture.up();
      await tester.pumpAndSettle();
    }, variant: iOS);

    testWidgets('the start handle stays on its line', (tester) async {
      final (controller, editor) = await pumpSelected(tester);
      final lineHeight = editor.preferredLineHeight(
        const TextPosition(offset: 10),
      );
      // The knob of the start handle is above the line.
      final gesture = await tester.startGesture(
        endpoint(editor, controller.selection, 0) - Offset(0, lineHeight + 4),
      );
      await gesture.moveBy(const Offset(3, 0));
      await gesture.moveBy(const Offset(28, 0));
      await tester.pump();
      expect(controller.selection.baseOffset, 12);
      expect(controller.selection.extentOffset, 30);
      await gesture.up();
      await tester.pumpAndSettle();
    }, variant: iOS);

    testWidgets('moves inside a character do not notify', (tester) async {
      final (controller, editor) = await pumpSelected(tester);
      var notifications = 0;
      controller.addListener(() => notifications++);
      final gesture = await tester.startGesture(
        endpoint(editor, controller.selection, 1) + const Offset(0, 4),
      );
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(const Offset(1, 0));
      }
      await tester.pump();
      expect(notifications, 0);
      await gesture.up();
      await tester.pumpAndSettle();
    }, variant: iOS);
  });
}

bool listEqualsBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
