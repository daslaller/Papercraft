import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:papercraft/papercraft.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OneTemplate extends SharedPrefsStorage {
  _OneTemplate(this.template);
  final Template template;

  @override
  Future<Template?> getById(String id) async => template;
}

void main() {
  testWidgets('section names stand beside the sheet, and not in Preview',
      (tester) async {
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
        for (final e in compileTemplate(
            col([
              col([text('Top', size: 20)]),
              rule(),
              row([text('Name', flex: 1), text('9 999,00')]),
            ]),
            idPrefix: 's'))
          e.toJson()
      ]),
      ownerId: 'o',
      createdDate: now,
      updatedDate: now,
    )));
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: PapercraftEditor(
          templateId: 't',
          dataSource: PapercraftDataSource(entityName: 'sale', fields: {}),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // An editor handed its data opens in Preview.
    expect(find.text('ROW'), findsNothing);
    expect(find.text('COL'), findsNothing);
    expect(find.text('9 999,00'), findsOneWidget);

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    final amount = tester.getRect(find.text('9 999,00'));
    final name = tester.getRect(find.text('ROW'));
    expect(name.left, greaterThan(amount.right));
    // On its own section's line, not on the one above.
    expect(name.overlaps(Rect.fromLTRB(0, amount.top, 1600, amount.bottom)),
        isTrue);
    // The ruled line between them is too low for a name of its own.
    expect(find.text('COL'), findsOneWidget);
  });
}
