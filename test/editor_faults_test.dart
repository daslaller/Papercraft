import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:papercraft/papercraft.dart';
import 'package:papercraft/widgets/editor/canvas_element_widget.dart';
import 'package:papercraft/widgets/editor/canvas_workspace.dart';
import 'package:papercraft/widgets/editor/page_settings_panel.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds one template in memory and records what the editor saves.
class _Memory extends SharedPrefsStorage {
  _Memory(this.template);
  Template template;
  final saves = <Template>[];
  Future<void> Function()? beforeSave;

  @override
  Future<Template?> getById(String id) async => template;

  @override
  Future<Template> save(Template t) async {
    await beforeSave?.call();
    saves.add(t);
    return template = t;
  }
}

const _text = TextElement(
    id: 'a', x: 100, y: 200, width: 120, height: 40, content: 'Hello');

Template _template(List<CanvasElement> elements) => Template(
      id: 't',
      name: 'Receipt',
      docType: 'receipt',
      canvasSize: 'Custom',
      canvasWidthMm: 80,
      canvasHeightMm: 120,
      elements: elementsToJson(elements),
      ownerId: 'o',
      createdDate: DateTime(2026),
      updatedDate: DateTime(2026),
    );

Future<(EditorState, _Memory)> _open(
  WidgetTester tester,
  List<CanvasElement> elements, {
  double zoom = 100,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(2000, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final storage = _Memory(_template(elements));
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: PapercraftEditor(templateId: 't', storage: storage)),
  ));
  await tester.pumpAndSettle();
  final state =
      tester.element(find.byType(CanvasWorkspace)).read<EditorState>();
  state.toggleSnap();
  state.setZoom(zoom);
  await tester.pumpAndSettle();
  return (state, storage);
}

Finder get _box => find.byType(CanvasElementWidget);

/// The one free element on the sheet, less the edge its handles are taken hold
/// of by.
Rect _rect(WidgetTester tester) => tester.getRect(_box).deflate(4);

CanvasElement _el(EditorState s, [String id = 'a']) =>
    findNodeInTree(s.elements, id)!;

/// The field under the label [label] in the side panel.
Finder _field(String label) => find
    .descendant(
      of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
      matching: find.byType(TextField),
    )
    .first;

/// Somewhere on the workspace with neither sheet nor element.
Future<void> _clickAway(WidgetTester tester) async {
  await tester.tapAt(
    tester.getRect(find.byType(CanvasWorkspace)).centerRight -
        const Offset(120, 0),
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

/// Runs out the autosave, which would otherwise be a pending timer.
Future<void> _settle(WidgetTester tester) =>
    tester.pumpAndSettle(const Duration(seconds: 3));

void main() {
  group('moving and resizing', () {
    for (final zoom in [50.0, 100.0, 150.0]) {
      testWidgets('the first drag moves the element, at ${zoom.round()} %',
          (tester) async {
        final (state, _) = await _open(tester, [_text], zoom: zoom);
        await tester.dragFrom(
            _rect(tester).center, Offset(30, 24) * (zoom / 100),
            kind: PointerDeviceKind.mouse);
        await tester.pump();
        expect((_el(state).x, _el(state).y), (130, 224));
        expect(state.canUndo, isTrue);
        state.undo();
        expect((_el(state).x, _el(state).y), (100, 200));
        expect(state.canUndo, isFalse, reason: 'one drag is one step');
        await _settle(tester);
      });

      testWidgets('the first pull at a corner resizes, at ${zoom.round()} %',
          (tester) async {
        final (state, _) = await _open(tester, [_text], zoom: zoom);
        state.select('a');
        await tester.pump();
        final by = Offset(30, 24) * (zoom / 100);

        await tester.dragFrom(_rect(tester).bottomRight - const Offset(1, 1), by,
            kind: PointerDeviceKind.mouse);
        await tester.pump();
        var e = _el(state);
        expect((e.x, e.y, e.width, e.height), (100, 200, 150, 64));

        await tester.dragFrom(_rect(tester).topLeft + const Offset(1, 1), by,
            kind: PointerDeviceKind.mouse);
        await tester.pump();
        e = _el(state);
        expect((e.x, e.y, e.width, e.height), (130, 224, 120, 40));

        state.undo();
        state.undo();
        expect(state.canUndo, isFalse, reason: 'one pull is one step');
        await _settle(tester);
      });
    }

    testWidgets('a click selects and leaves nothing to undo', (tester) async {
      final (state, storage) = await _open(tester, [_text]);
      await tester.tapAt(_rect(tester).center, kind: PointerDeviceKind.mouse);
      await _settle(tester);
      expect(state.selectedId, 'a');
      expect(state.canUndo, isFalse);
      expect(storage.saves, isEmpty);
    });

    testWidgets('a thin line stays thin when it is made longer',
        (tester) async {
      final (state, _) = await _open(tester, const [
        ShapeElement(
            id: 'a', x: 50, y: 100, width: 100, height: 2, shape: 'line'),
      ]);
      state.select('a');
      await tester.pump();
      await tester.dragFrom(
          _rect(tester).centerRight - const Offset(1, 0), const Offset(40, 0),
          kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect((_el(state).width, _el(state).height), (140, 2));
      await _settle(tester);
    });

    testWidgets('snapping follows the grid that is shown', (tester) async {
      final (state, _) = await _open(tester, [_text]);
      state.toggleSnap();
      state.setGridPitch(25);
      await tester.pump();
      await tester.dragFrom(_rect(tester).center, const Offset(-39, -61),
          kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect((_el(state).x, _el(state).y), (50, 150));
      await _settle(tester);
    });
  });

  group('writing on the sheet', () {
    Future<void> edit(WidgetTester tester) async {
      final at = _rect(tester).center;
      await tester.tapAt(at, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(at, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }

    final field = find.descendant(of: _box, matching: find.byType(TextField));

    testWidgets('a click beside it keeps what was written', (tester) async {
      final (state, _) = await _open(tester, [_text]);
      await edit(tester);
      await tester.enterText(field, 'Thank you\nWelcome back');
      await _clickAway(tester);
      expect(field, findsNothing);
      expect((_el(state) as TextElement).content, 'Thank you\nWelcome back');
      await _settle(tester);
    });

    testWidgets('a click in the text moves the caret, and does not end it',
        (tester) async {
      await _open(tester, [_text]);
      await edit(tester);
      await tester.tapAt(_rect(tester).topLeft + const Offset(10, 10),
          kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(field, findsOneWidget);
      expect(tester.state<EditableTextState>(find.descendant(
          of: field, matching: find.byType(EditableText))).widget.focusNode
          .hasFocus, isTrue);
      await _clickAway(tester);
      await _settle(tester);
    });

    testWidgets('letters and Backspace belong to the text', (tester) async {
      final (state, _) = await _open(tester, [_text]);
      await edit(tester);
      final snap = state.snapEnabled;
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(state.gridEnabled, isFalse);
      expect(state.snapEnabled, snap);
      expect(state.elements, hasLength(1));
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      expect(state.elements, hasLength(1));
      await _clickAway(tester);
      await _settle(tester);
    });
  });

  group('the keyboard', () {
    testWidgets('Space pans only while it is held', (tester) async {
      final (state, _) = await _open(tester, [_text]);
      state.setPanMode(false);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      expect(state.panMode, isTrue);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(state.panMode, isFalse);

      state.setPanMode(true);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(state.panMode, isTrue, reason: 'the Pan button was already on');
    });

    testWidgets('Delete works again after a field in the panel was used',
        (tester) async {
      final (state, _) = await _open(tester, [_text]);
      state.select('a');
      await tester.pump();
      await tester.tap(_field('X'), kind: PointerDeviceKind.mouse);
      await tester.pump();
      await tester.tapAt(_rect(tester).center, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      expect(state.elements, isEmpty);
      await _settle(tester);
    });
  });

  group('the properties panel', () {
    Future<void> type(WidgetTester tester, String label, String value) async {
      await tester.tap(_field(label), kind: PointerDeviceKind.mouse);
      await tester.enterText(_field(label), value);
      await _clickAway(tester);
    }

    testWidgets('a number counts without Enter, and with a decimal comma',
        (tester) async {
      final (state, _) = await _open(tester, [_text]);
      state.select('a');
      await tester.pump();
      await type(tester, 'X', '64');
      expect(_el(state).x, 64);
      state.select('a');
      await tester.pump();
      await type(tester, 'Leading', '1,6');
      expect((_el(state) as TextElement).lineHeight, 1.6);
      await _settle(tester);
    });

    testWidgets('a number lands on the element it was typed for',
        (tester) async {
      final (state, _) = await _open(tester, [
        _text,
        const TextElement(id: 'b', x: 20, y: 300, width: 80, height: 30),
      ]);
      state.select('a');
      await tester.pump();
      await tester.tap(_field('X'), kind: PointerDeviceKind.mouse);
      await tester.enterText(_field('X'), '77');
      await tester.tapAt(tester.getCenter(_box.last),
          kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.selectedId, 'b');
      expect((_el(state).x, _el(state, 'b').x), (77, 20));
      await _settle(tester);
    });

    testWidgets('a number is kept when the same element is taken at once',
        (tester) async {
      final (state, _) = await _open(tester, [_text]);
      state.select('a');
      await tester.pump();
      await tester.tap(_field('W'), kind: PointerDeviceKind.mouse);
      await tester.enterText(_field('W'), '200');
      await tester.dragFrom(_rect(tester).center, const Offset(30, 24),
          kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect((_el(state).x, _el(state).y, _el(state).width), (130, 224, 200));

      await tester.tap(_field('H'), kind: PointerDeviceKind.mouse);
      await tester.enterText(_field('H'), '60');
      await tester.dragFrom(_rect(tester).centerLeft, const Offset(-20, 0),
          kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect((_el(state).width, _el(state).height), (220, 60));
      await _settle(tester);
    });

    testWidgets('looking at an element does not change it', (tester) async {
      // Smaller than the field would take.
      final (state, storage) =
          await _open(tester, [_text.copyWith(fontSize: 5)]);
      state.select('a');
      await tester.pump();
      await tester.tap(_field('Size'), kind: PointerDeviceKind.mouse);
      await _clickAway(tester);
      await _settle(tester);
      expect((_el(state) as TextElement).fontSize, 5);
      expect(state.canUndo, isFalse);
      expect(storage.saves, isEmpty);
    });

    testWidgets('something that is not a number is put back', (tester) async {
      final (state, _) = await _open(tester, [_text]);
      state.select('a');
      await tester.pump();
      await tester.tap(_field('X'), kind: PointerDeviceKind.mouse);
      await tester.enterText(_field('X'), 'abc');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(_el(state).x, 100);
      expect(find.text('abc'), findsNothing);
      expect(state.canUndo, isFalse);
    });

    testWidgets('a colour counts without Enter, short or without the #',
        (tester) async {
      final (state, _) = await _open(tester, [_text]);
      for (final (typed, kept) in [
        ('#f00', '#FF0000'),
        ('00aa11', '#00AA11'),
        ('nonsense', '#00AA11'),
      ]) {
        state.select('a');
        await tester.pump();
        final field = find.widgetWithText(
            TextField, (_el(state) as TextElement).color);
        await tester.tap(field, kind: PointerDeviceKind.mouse);
        await tester.enterText(field, typed);
        await _clickAway(tester);
        expect((_el(state) as TextElement).color, kept, reason: typed);
      }
      await _settle(tester);
    });

    testWidgets('a code keeps what was written in it', (tester) async {
      final (state, _) = await _open(tester, const [
        BarcodeElement(id: 'a', x: 20, y: 20, width: 200, height: 60),
      ]);
      state.select('a');
      await tester.pump();
      await type(tester, 'Value / Field', '{{ticket.number}}');
      expect((_el(state) as BarcodeElement).content, '{{ticket.number}}');
      await _settle(tester);
    });

    testWidgets('Auto takes the height off again', (tester) async {
      final (state, _) = await _open(tester, const [
        ContainerElement(id: 'r', type: 'row', isSection: true, children: [
          TextElement(id: 'a', height: 90, content: 'In a row'),
        ]),
      ]);
      state.selectChild('a');
      await tester.pump();
      await tester.tap(find.text('Auto'));
      await tester.pump();
      expect(_el(state).height, isNull);
      await _settle(tester);
    });

    testWidgets('a weight or font the list spells otherwise still opens',
        (tester) async {
      final (state, _) = await _open(tester, const [
        TextElement(
            id: 'a',
            x: 20,
            y: 20,
            width: 100,
            height: 30,
            fontWeight: '700',
            fontFamily: 'Roboto'),
      ]);
      state.select('a');
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Bold'), findsOneWidget);
      expect(find.text('Roboto'), findsOneWidget);
    });

    testWidgets('Forward and Back pass one element at a time', (tester) async {
      final (state, _) = await _open(tester, [
        for (final (id, z) in [('a', 1), ('b', 1), ('c', 9)])
          TextElement(
              id: id, x: 20, y: 20, width: 80, height: 30, zIndex: z),
      ]);
      List<String> order() => ([...state.elements]
            ..sort((a, b) => a.zIndex.compareTo(b.zIndex)))
          .map((e) => e.id)
          .toList();
      state.bringForward('a');
      expect(order(), ['b', 'a', 'c']);
      state.bringForward('a');
      expect(order(), ['b', 'c', 'a']);
      state.bringForward('a');
      expect(order(), ['b', 'c', 'a']);
      state.sendBack('a');
      state.sendBack('a');
      expect(order(), ['a', 'b', 'c']);
      await _settle(tester);
    });

    testWidgets('a table column takes a decimal width', (tester) async {
      final (state, _) = await _open(tester, const [
        TableElement(
            id: 'a',
            x: 20,
            y: 20,
            width: 200,
            height: 200,
            columns: [TableColumn(key: 'k', label: 'L', flex: 4)]),
      ]);
      state.select('a');
      await tester.pump();
      final flex = find.widgetWithText(TextField, '4').first;
      await tester.tap(flex, kind: PointerDeviceKind.mouse);
      await tester.enterText(flex, '1.');
      await tester.pump();
      expect(find.widgetWithText(TextField, '1.'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, '1.'), '1.5');
      await _clickAway(tester);
      expect((_el(state) as TableElement).columns.single.flex, 1.5);
      await _settle(tester);
    });

    testWidgets('Elevation is offered only where a shadow is drawn',
        (tester) async {
      final (state, _) = await _open(tester, [
        _text,
        const ShapeElement(id: 's', x: 10, y: 10, width: 50, height: 50),
      ]);
      state.select('a');
      await tester.pump();
      expect(find.text('ELEVATION'), findsNothing);
      expect(find.text('Elevation'), findsNothing);
    });
  });

  group('the sheet', () {
    testWidgets('opacity is taken once', (tester) async {
      await _open(tester, const [
        TextElement(
            id: 'a', x: 20, y: 20, width: 100, height: 30, opacity: 0.5),
      ]);
      final shown = tester
          .widgetList<Opacity>(
              find.descendant(of: _box, matching: find.byType(Opacity)))
          .fold(1.0, (v, o) => v * o.opacity);
      expect(shown, 0.5);
    });

    testWidgets('a table may be a section of its own', (tester) async {
      final (state, _) = await _open(tester, const [
        TableElement(
            id: 'a',
            isSection: true,
            rowSource: 'lines',
            columns: [TableColumn(key: 'k', label: 'Item')]),
      ]);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Item'), warnIfMissed: false);
      expect(state.selectedId, 'a');
    });

    testWidgets('a line added to a row or column is a line', (tester) async {
      expect(ShapeElement.createChild('line').height, lessThanOrEqualTo(2));
    });

    testWidgets('a page size can be typed digit by digit', (tester) async {
      final storage = _Memory(_template([_text]));
      final state = EditorState(storage: storage)
        ..loadFromTemplate(storage.template);
      addTearDown(state.dispose);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider.value(
              value: state, child: const PageSettingsPanel()),
        ),
      ));
      await tester.tap(find.textContaining('Page ·'));
      await tester.pump();
      final width = find.byType(TextField).first;
      await tester.showKeyboard(width);
      for (final typed in ['5', '57', '57.', '57.5']) {
        tester.testTextInput.updateEditingValue(TextEditingValue(
            text: typed,
            selection: TextSelection.collapsed(offset: typed.length)));
        await tester.pump();
        final c = tester.widget<TextField>(width).controller!;
        expect((c.text, c.selection.baseOffset), (typed, typed.length));
      }
      await tester.tap(find.text('Apply & rescale elements'));
      await tester.pumpAndSettle();
      expect(state.template!.canvasWidthMm, 57.5);
    });

    test('a new page size takes tables with it, and can be undone', () async {
      final storage = _Memory(_template(const [
        TableElement(id: 'a', x: 0, y: 100, width: 302, height: 80),
      ]));
      final state = EditorState(storage: storage)
        ..loadFromTemplate(storage.template);
      await state.applyCanvasResize(58, 100);
      expect(_el(state).width, closeTo(mmToPx(58), 1));
      state.undo();
      expect((state.template!.canvasWidthMm, state.template!.canvasHeightMm),
          (80, 120));
      expect(_el(state).width, 302);
      state.redo();
      expect((state.template!.canvasWidthMm, state.template!.canvasHeightMm),
          (58, 100));
      state.dispose();
    });
  });

  group('saving', () {
    testWidgets('leaving in the middle of writing keeps it', (tester) async {
      final (_, storage) = await _open(tester, [_text]);
      final at = _rect(tester).center;
      await tester.tapAt(at, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(at, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.enterText(
          find.descendant(of: _box, matching: find.byType(TextField)), 'Late');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(storage.template.elements, contains('Late'));
    });

    testWidgets('leaving in the middle of a number keeps it', (tester) async {
      final (state, storage) = await _open(tester, [_text]);
      state.select('a');
      await tester.pump();
      await tester.tap(_field('X'), kind: PointerDeviceKind.mouse);
      await tester.enterText(_field('X'), '77');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(elementsFromJson(storage.template.elements).single.x, 77);
    });

    test('leaving at once keeps the last change', () async {
      final storage = _Memory(_template([_text]));
      final state = EditorState(storage: storage)
        ..loadFromTemplate(storage.template);
      state.commitUpdate('a', _text.copyWith(content: 'Last word'));
      state.dispose();
      await pumpEventQueue();
      expect(storage.saves, hasLength(1));
      expect(storage.template.elements, contains('Last word'));
    });

    test('leaving with nothing changed saves nothing', () async {
      final storage = _Memory(_template([_text]));
      EditorState(storage: storage)
        ..loadFromTemplate(storage.template)
        ..dispose();
      await pumpEventQueue();
      expect(storage.saves, isEmpty);
    });

    test('what is changed while a save is under way is kept', () async {
      final storage = _Memory(_template([_text]));
      final gate = Completer<void>();
      storage.beforeSave = () => gate.future;
      final state = EditorState(storage: storage)
        ..loadFromTemplate(storage.template);
      final saving = state.save();
      state.updateBackgroundColor('#123456');
      gate.complete();
      await saving;
      expect(state.template!.backgroundColor, '#123456');
      state.dispose();
      await pumpEventQueue();
      expect(storage.template.backgroundColor, '#123456');
    });

    testWidgets('a save that fails says so, and can be tried again',
        (tester) async {
      final (state, storage) = await _open(tester, [_text]);
      storage.beforeSave = () async => throw StateError('offline');
      state.commitUpdate('a', _text.copyWith(content: 'New'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Not saved. Try again'), findsOneWidget);
      storage.beforeSave = null;
      await tester.tap(find.text('Not saved. Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);
      expect(jsonDecode(storage.template.elements).first['content'], 'New');
    });

    test('opening another template starts its own history', () {
      final state = EditorState(storage: _Memory(_template([])))
        ..loadFromTemplate(_template([_text]))
        ..loadFromTemplate(_template([]));
      expect(state.canUndo, isFalse);
      state.dispose();
    });
  });
}
