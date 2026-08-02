import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fittrack_ai/models/macro_entry.dart';
import 'package:fittrack_ai/screens/macros/macro_confirm_screen.dart';

MacroEntry _entry({String level = 'confident'}) => MacroEntry(
      id: 'm1',
      mealType: 'lunch',
      items: [const MacroItem(name: 'pizza', calories: 100, protein: 4, carbs: 12, fat: 3)],
      totals: const Totals(calories: 200, protein: 10, carbs: 24, fat: 8),
      confidence: EstimateConfidence(level: level, reason: 'deep bowl'),
    );

Future<void> _pump(WidgetTester tester, MacroEntry entry) async {
  await tester.pumpWidget(MaterialApp(home: MacroConfirmScreen(entry: entry)));
  await tester.pump();
}

void main() {
  testWidgets('shows uncertainty notice for uncertain_portion', (tester) async {
    await _pump(tester, _entry(level: 'uncertain_portion'));
    expect(find.textContaining('portion size'), findsWidgets);
  });

  testWidgets('no uncertainty notice for confident estimates', (tester) async {
    await _pump(tester, _entry());
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
  });

  testWidgets('serving-size chips scale totals and reset on 1x', (tester) async {
    await _pump(tester, _entry());

    await tester.tap(find.text('0.5x'));
    await tester.pump();
    expect(find.text('100'), findsOneWidget);

    await tester.tap(find.text('2x'));
    await tester.pump();
    expect(find.text('400'), findsOneWidget);

    await tester.tap(find.text('1x'));
    await tester.pump();
    expect(find.text('200'), findsOneWidget);
  });

  testWidgets('manual field edit switches to custom serving size', (tester) async {
    await _pump(tester, _entry());

    await tester.tap(find.text('2x'));
    await tester.pump();
    ChoiceChip chip(String label) =>
        tester.widget<ChoiceChip>(find.ancestor(of: find.text(label), matching: find.byType(ChoiceChip)));
    expect(chip('2x').selected, isTrue);

    await tester.enterText(find.byType(TextField).first, '999');
    await tester.pump();
    expect(find.text('999'), findsOneWidget);
    expect(chip('custom').selected, isTrue);
    expect(chip('2x').selected, isFalse);
  });
}
