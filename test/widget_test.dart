import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:de_schutter/app_controller.dart';
import 'package:de_schutter/data/scorecard_store.dart';
import 'package:de_schutter/domain/scorecard.dart';
import 'package:de_schutter/features/photo/photo_service.dart';
import 'package:de_schutter/ui/scorecard_app.dart';

void main() {
  for (final scenario in ['empty', 'invalid', 'cancel', 'valid', 'duplicate']) {
    testWidgets('focused scorecard import closes safely: $scenario', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(2064, 2752);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final store = _MemoryStore();
      final controller = AppController(store);
      final card = Scorecard.create(
        shooter: 'Sam',
        endCount: 2,
      ).setArrow(0, 0, Score.parse('X'));
      if (scenario == 'duplicate') await controller.add(card);
      await tester.pumpWidget(
        ScorecardApp(
          controller: controller,
          photos: PhotoService(Directory.systemTemp),
        ),
      );
      await tester.tap(find.byTooltip('Scorekaart importeren'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      final input = tester.widget<TextField>(field);
      expect(input.autocorrect, isFalse);
      expect(input.enableSuggestions, isFalse);
      expect(input.smartQuotesType, SmartQuotesType.disabled);
      expect(input.smartDashesType, SmartDashesType.disabled);
      await tester.enterText(field, switch (scenario) {
        'empty' => '',
        'invalid' => '{',
        _ => card.exportJson(),
      });
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(
        find.text(scenario == 'cancel' ? 'Annuleren' : 'Importeren'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(field, findsNothing);
      if (scenario == 'valid' || scenario == 'duplicate') {
        expect(store.saved.single.total, 10);
        expect(controller.cards.single.id, card.id);
        if (scenario == 'duplicate') {
          expect(find.textContaining('Deze kaart bestaat al'), findsOneWidget);
        }
      } else {
        expect(store.saved, isEmpty);
        expect(controller.cards, isEmpty);
        if (scenario != 'cancel') {
          expect(
            find.textContaining('geen geldige scorekaart'),
            findsOneWidget,
          );
        }
      }
    });
  }

  testWidgets(
    'new card prefills remembered shooter and club and allows editing',
    (tester) async {
      final controller = AppController(_MemoryStore());
      await controller.add(
        Scorecard.create(shooter: 'Bas', club: 'Mijn vereniging'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NewCardDialog(
              initialShooter: controller.shooterDefaults.shooter,
              initialClub: controller.shooterDefaults.club,
            ),
          ),
        ),
      );
      expect(find.text('Bas'), findsOneWidget);
      expect(find.text('Mijn vereniging'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Andere naam');
      expect(find.text('Andere naam'), findsOneWidget);
      expect(controller.cards.single.shooter, 'Bas');
    },
  );

  testWidgets('desktop edits scores and views photos without camera action', (
    tester,
  ) async {
    final store = _MemoryStore();
    final controller = AppController(store);
    final card = Scorecard.create(shooter: 'Bas', endCount: 2);
    await controller.add(card);
    await tester.pumpWidget(
      ScorecardApp(
        controller: controller,
        photos: PhotoService(Directory.systemTemp),
      ),
    );
    expect(find.byIcon(Icons.add_a_photo_outlined), findsNothing);
    expect(find.byIcon(Icons.photo_outlined), findsNWidgets(2));
    expect(find.byTooltip('Bestaande foto openen'), findsNWidgets(2));
    await tester.tap(find.text('—').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'X'));
    await tester.pumpAndSettle();
    expect(store.saved.single.total, 10);
    expect(controller.cards.single.xs, 1);
  });
}

// Filesystem persistence is covered by store_test; widget tests use a fake clock.
class _MemoryStore extends ScorecardStore {
  _MemoryStore() : super(Directory.systemTemp);
  List<Scorecard> saved = [];

  @override
  Future<void> save(List<Scorecard> cards) async {
    saved = List.of(cards);
  }
}
