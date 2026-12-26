# BiblyNotes patches on flutter_quill v11.6.0

Base: upstream tag `v11.6.0` (commit `e880534f`), branch `biblynotes`.
Remotes: `upstream` = singerdmx/flutter-quill, `origin` = geomtech/flutter-quill (fork).
Code follows upstream rules (CONTRIBUTING.md) so each fix can be proposed as a
separate upstream PR. This file is local only: do NOT include it in a PR.

| Id | File(s) | Problem | Fix |
|----|---------|---------|-----|
| caret-rect-dx | `lib/src/editor/editor.dart` (`getLocalRectForCaret`) | Caret rect was only shifted by the child's dy, so the iOS floating cursor / IME caret rect was off horizontally in indented/blocks (see upstream PR #2768). | Shift by the full `boxParentData.offset`. |
| floating-cursor | `lib/src/editor/editor.dart` (`setFloatingCursor`), `lib/src/editor/raw_editor/raw_editor_state_text_input_client_mixin.dart` (`updateFloatingCursor`, `onFloatingCursorResetTick`) | Spacebar trackpad on iPad: start used a stale position, updates called `onSelectionChanged` every frame, no auto-scroll, a press without move left the cursor stuck (upstream issue #1169), reset tick could crash on null state. | Use `startLocation`, null guards, no per-update selection commit, `bringIntoView`, explicit End when no update, commit the final collapsed selection once at the end of the reset animation (keeps two-finger selections). |
| perf-rules-delta | `lib/src/document/document.dart` (`deltaView`), `lib/src/rules/{insert,delete,format}.dart` | Each heuristic rule called `document.toDelta()`, which copies the full operation list: several O(document) copies per keystroke on long notes. | Rules read a non-copying `deltaView` (`_delta` is never mutated in place; `compose` replaces it). |
| link-recognizers | `lib/src/editor/widgets/text/text_line.dart` | `_linkRecognizers` was never pruned when leaves were removed or reformatted: leaks and possibly stale link recognizers on edited links. | Track the style each recognizer was built for and prune (dispose post-frame) entries whose node left the line or whose style changed. |
| text-line-cache | `lib/src/editor/raw_editor/raw_editor_state.dart` (`_textLineCache`, `_CachedTextLine`), `lib/src/editor/widgets/text/text_block.dart` (`textLineFor`) | Every editor rebuild (caret move, selection handle drag, keystroke, keyboard inset) recreated the `TextLine` of every line, re-running `textSpanBuilder` for the whole document. | Cache `TextLine` per `Line`; reuse while only the selection changes; after a document change, reuse a line when its style, leaves, leaf values and leaf styles are identical. Invalidate on config fields used by lines, styles, visible composing range or text direction. |
| line-keys | `raw_editor_state.dart` (`_buildChildren`), `text_block.dart` | Unkeyed children: inserting/removing a line matched every following line against a shifted element and rebuilt it. | Key line children by `ObjectKey(line)` and blocks by their first line (editing a list replaces the `Block` but keeps its lines). |
| styles-merge | `raw_editor_state.dart` (`didChangeDependencies`, `didUpdateWidget`) | `DefaultStyles` were re-merged on every widget update, giving new style identities. | Re-resolve only when theme/default text style/parent styles or `customStyles` identity change. |
| drag-reveal | `raw_editor_state.dart` (`userUpdateTextEditingValue`, `_handleSelectionChanged`, `_showCaretOnScreen`), `raw_editor_state_selection_delegate_mixin.dart` | While dragging a selection handle, `bringIntoView` jumped to the dragged end and the post-frame caret reveal animated towards the extent, fighting each other; selection-only updates still ran `getDiff` on the whole text. | Skip the animated caret reveal for drag-caused selection changes; short-circuit identical text to a selection update. |
| drag-remote-value | `raw_editor_state_text_input_client_mixin.dart` (`deferRemoteValueUpdate`), `raw_editor_state.dart` (`_syncRemoteValue`, `_onChangeTextEditingValue`) | With the keyboard open, every step of a selection drag sent the whole document text to the platform and restarted the cursor blink animation, although a selected range has no cursor. | Send the value once the drag rests for 100 ms or the pointer is released; only blink for a collapsed selection. |
| visible-paint | `editor.dart` (`visiblePaintRect`, `paintVisibleChildren`), `text_block.dart` | Every selection change and scroll step painted every line of the document, in view or not. | Paint only the lines in the editor's own viewport, plus a margin. Editors without their own scroll view still paint everything. |
| node-widget-cache | `raw_editor_state.dart` (`_nodeWidgetCache`) | Every selection change rebuilt the widgets of every line. | Reuse the widgets of nodes that stay unselected or entirely selected. Blocks are not reused in documents with numbered lists or code blocks, which share counters. |
| handle-drag | `text_selection.dart` (`_TextSelectionHandleOverlayState`) | A handle only moved after 18 to 36 px, jumped to where the finger was, and rebuilt the editor for moves inside the same character. | Start after 2 px, follow the movement from the line of the handle, ignore moves that select the same text. |
| ios-loupe | `selection_magnifier.dart`, `glass_loupe.dart`, `shaders/glass_loupe.frag`, `text_selection.dart`, `delegate.dart` (`_magnifierInfoFor`) | No magnifier unless the app built one, and that one was not placed like the system one. A mouse drag never cleared the drag offset. | On iOS, show a glass loupe (a shader with Impeller, plain magnification without) above the selected line while a handle, the caret or a long press moves the selection. |
| ios-gestures | `text_selection.dart` (`_TouchDragGestureRecognizer`), `delegate.dart`, `editor.dart` (`selectParagraphAt`, `selectWordsInRange`) | The caret could not be dragged, a third tap acted as a single tap, a drag after a double tap scrolled, and selecting words backwards lost both end words. | Drag the caret from around it, select the paragraph with a third tap, extend by words after a double tap. |
| ios-handle-color | `text_selection.dart` (`handleColor`), `raw_editor_state.dart` | iOS handles took the color of the app's overlay, and stayed hidden when a selection was set by code in a focused editor. | Use the color of the caret; update `handlesVisible` with the overlay. |

Tests: `test/editor/floating_cursor_test.dart`, `test/editor/editor_test.dart`
(removing a link drops its cached recognizer), `test/document/document_test.dart`
(`deltaView`), `test/editor/text_line_reuse_test.dart` (line cache and keys).
`test/editor/selection_drag_sync_test.dart` (deferred platform updates),
`test/editor/selection_drag_performance_test.dart` (skipped lines, compared pixel by pixel
with a new editor, and handles).
`test/editor/ios_selection_test.dart` (magnifier, handle color and touch gestures of iOS).
Verified they fail without the fixes.

## Upstream PR checklist (singerdmx/flutter-quill)

- One PR per fix, target `master`; fill `.github/PULL_REQUEST_TEMPLATE.md`.
- Do not bump the version in `pubspec.yaml`.
- Add entries under `## [Unreleased]` in `CHANGELOG.md` (Keep a Changelog; CI checks it is modified and runs `cider list`).
- `flutter analyze`, `dart format --set-exit-if-changed .` (CI pins Flutter 3.44.1: re-check formatting with that version), `dart fix --dry-run`, `flutter test`.
- Public API must have doc comments; internal helpers use `@internal`.
