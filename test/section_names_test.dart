import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:papercraft/papercraft.dart';
import 'package:papercraft/widgets/editor/canvas_element_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OneTemplate extends SharedPrefsStorage {
  _OneTemplate(this.template);
  final Template template;

  @override
  Future<Template?> getById(String id) async => template;
}

const _free = 'Free text';
final _box = find.byType(CanvasElementWidget);

final _receipt = col([
  col([text('Top', size: 20)]),
  rule(),
  row([text('Name', flex: 1), text('9 999,00')]),
]);

/// [sections] and one free-standing text at (180, 200), opened in Edit.
Future<PapercraftController> _open(
  WidgetTester tester, {
  Map<String, dynamic>? sections,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final now = DateTime(2026);
  StorageRegistry.register(_OneTemplate(Template(
    id: 't',
    name: 'Receipt',
    docType: 'receipt',
    canvasSize: 'Custom',
    canvasWidthMm: 80,
    canvasHeightMm: 120,
    elements: jsonEncode([
      for (final e in compileTemplate(sections ?? _receipt, idPrefix: 's'))
        e.toJson(),
      {
        ...const TextElement(id: 'free', content: _free).toJson(),
        'x': 180,
        'y': 200,
        'width': 120,
        'height': 24,
      },
    ]),
    ownerId: 'o',
    createdDate: now,
    updatedDate: now,
  )));
  final controller = PapercraftController();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: PapercraftEditor(
        templateId: 't',
        showPropertiesPanel: false,
        controller: controller,
        dataSource: const PapercraftDataSource(entityName: 'sale', fields: {}),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  // An editor handed its data opens in Preview.
  await _togglePreview(tester);
  return controller;
}

Future<void> _togglePreview(WidgetTester tester) async {
  await tester.tap(find.text('Preview'));
  await tester.pumpAndSettle();
}

Rect _sheet(WidgetTester tester) => tester.getRect(find.byWidgetPredicate((w) {
      final d = w is Container ? w.decoration : null;
      return d is BoxDecoration && d.boxShadow == AppColors.shadowCanvas;
    }));

void main() {
  for (final zoom in [50.0, 100.0, 150.0, 200.0]) {
    testWidgets('at ${zoom.round()} %: one sheet, its names beside it',
        (tester) async {
      final controller = await _open(tester);
      controller.setZoom(zoom);
      await tester.pumpAndSettle();
      final sheet = _sheet(tester);
      expect(sheet.width, moreOrLessEquals(mmToPx(80) * zoom / 100));

      final amount = tester.getRect(find.text('9 999,00'));
      final name = tester.getRect(find.text('ROW'));
      expect(name.left, greaterThan(sheet.right));
      // Nothing cuts it off.
      final margin = tester.getRect(find
          .ancestor(of: find.text('ROW'), matching: find.byType(ClipRect))
          .first);
      expect(margin.contains(name.topLeft), isTrue);
      expect(margin.contains(name.bottomRight), isTrue);
      // On its own section's line, not on the one above.
      expect(name.top, lessThan(amount.bottom));
      expect(name.bottom, greaterThan(amount.top));
      // The ruled line between them is too low for a name of its own.
      expect(find.text('COL'), findsOneWidget);

      await _togglePreview(tester);
      expect(_sheet(tester), sheet);
      expect(find.text('ROW'), findsNothing);
      expect(find.text('COL'), findsNothing);
      expect(find.text('9 999,00'), findsOneWidget);
    });

    testWidgets('at ${zoom.round()} %: a click lands on what is under it',
        (tester) async {
      final controller = await _open(tester);
      controller.setZoom(zoom);
      await tester.pumpAndSettle();
      // Less the edge its handles are taken hold of by.
      final text = tester.getRect(_box).deflate(4);
      expect(text.size, const Size(120, 24) * (zoom / 100));
      expect(text.topLeft - _sheet(tester).topLeft,
          offsetMoreOrLessEquals(const Offset(180, 200) * (zoom / 100)));
      // Its far corner, near the edge of the sheet.
      await tester.tapAt(text.bottomRight - const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(tester.widget<CanvasElementWidget>(_box).selected, isTrue);
    });
  }

  testWidgets('removing a section leaves the others their names',
      (tester) async {
    final empty = {...col([]), 'minHeight': 60};
    await _open(tester, sections: col([empty, empty, empty, empty]));
    expect(find.text('COL'), findsNWidgets(4));

    await tester.tapAt(_sheet(tester).topLeft + const Offset(30, 30));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.text('COL'), findsNWidgets(3));
    final tops = [
      for (final e in find.text('COL').evaluate())
        tester.getRect(find.byWidget(e.widget)).top - _sheet(tester).top
    ];
    expect(tops[1] - tops[0], greaterThanOrEqualTo(60));
    expect(tops[2] - tops[1], tops[1] - tops[0]);
  });

  testWidgets('a text being typed survives Preview', (tester) async {
    await _open(tester);
    final at = tester.getCenter(find.text(_free));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, _free), 'Typed');
    await _togglePreview(tester);
    await _togglePreview(tester);
    expect(find.text('Typed'), findsOneWidget);
  });
}
