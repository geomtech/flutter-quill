import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late QuillController controller;

  setUp(() {
    controller = QuillController.basic();
    controller.document.insert(0, 'Hello wonderful world');
  });

  tearDown(() => controller.dispose());

  Future<QuillRawEditorState> pumpEditor(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuillEditor.basic(
            controller: controller,
            config: const QuillEditorConfig(autoFocus: true),
          ),
        ),
      ),
    );
    await tester.pump();
    controller.updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 5),
      ChangeSource.local,
    );
    await tester.pump();
    tester.testTextInput.log.clear();
    return tester.state<QuillRawEditorState>(find.byType(QuillRawEditor));
  }

  List<int> sentExtents(WidgetTester tester) => [
    for (final call in tester.testTextInput.log)
      if (call.method == 'TextInput.setEditingState')
        (call.arguments as Map)['selectionExtent'] as int,
  ];

  Future<void> drag(
    WidgetTester tester,
    QuillRawEditorState state, {
    SelectionChangedCause cause = SelectionChangedCause.drag,
  }) async {
    for (var extent = 6; extent <= 15; extent++) {
      state.renderEditor.onSelectionChanged(
        TextSelection(baseOffset: 0, extentOffset: extent),
        cause,
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  for (final cause in [
    SelectionChangedCause.drag,
    SelectionChangedCause.longPress,
  ]) {
    testWidgets('a $cause selection is sent once it rests', (tester) async {
      final state = await pumpEditor(tester);
      await drag(tester, state, cause: cause);

      expect(controller.selection.extentOffset, 15);
      expect(sentExtents(tester), isEmpty);

      await tester.pump(const Duration(milliseconds: 100));
      expect(sentExtents(tester), [15]);
    });
  }

  testWidgets('releasing the pointer sends the selection at once', (
    tester,
  ) async {
    final state = await pumpEditor(tester);
    final gesture = await tester.startGesture(const Offset(400, 500));
    await drag(tester, state);
    expect(sentExtents(tester), isEmpty);

    await gesture.up();
    expect(sentExtents(tester), [15]);
    await tester.pump(const Duration(seconds: 1));
    expect(sentExtents(tester), [15]);
  });

  testWidgets('an edit during a drag is sent at once', (tester) async {
    final state = await pumpEditor(tester);
    await drag(tester, state);

    controller.replaceText(
      0,
      15,
      'Bye',
      const TextSelection.collapsed(offset: 3),
    );
    expect(sentExtents(tester), [3]);
    await tester.pump(const Duration(milliseconds: 100));
    expect(sentExtents(tester), [3]);
  });

  testWidgets('removing the editor drops the pending update', (tester) async {
    final state = await pumpEditor(tester);
    await drag(tester, state);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
    expect(sentExtents(tester), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a selected range does not blink the cursor', (tester) async {
    await pumpEditor(tester);
    // Let the handles fade in, then cover a full blink.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
