import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemosyne_mobile/app/theme.dart';
import 'package:mnemosyne_mobile/features/home/home_data.dart';
import 'package:mnemosyne_mobile/features/home/home_screen.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';

Widget _wrap(HomeData data, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: buildTheme(brightness),
      home: Scaffold(
        body: HomeView(data: data, onStartReview: () {}, onOpenSettings: () {}),
      ),
    );

HomeData _data({MemoryScore? score, int open = 38}) => HomeData(
  now: DateTime(2026, 11, 2, 9),
  score: score,
  streak: 12,
  newCount: open == 0 ? 0 : 10,
  learningCount: open == 0 ? 0 : 6,
  dueCount: open == 0 ? 0 : open - 16,
  doneToday: 14,
);

const _score = MemoryScore(
  value: 82,
  memory: 0.91,
  punctuality: 0.87,
  activeDays: 11,
  windowDays: 14,
  weeklyChange: 4,
);

void main() {
  testWidgets('greets the user and shows the score', (tester) async {
    await tester.pumpWidget(_wrap(_data(score: _score)));
    await tester.pumpAndSettle();

    expect(find.text('Montag, 2. November'), findsOneWidget);
    expect(find.text('Guten Morgen'), findsOneWidget);
    expect(find.text('82'), findsOneWidget);
    expect(find.text('Gut in Form'), findsOneWidget);
    expect(find.text('+4 diese Woche'), findsOneWidget);
    expect(find.text('91 %'), findsOneWidget);
    expect(find.text('87 %'), findsOneWidget);
    expect(find.text('Lernen starten'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explains the missing score before the first review', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_data(open: 0), brightness: Brightness.dark));
    await tester.pumpAndSettle();

    expect(find.text('Noch kein Score'), findsOneWidget);
    expect(find.text('Alles erledigt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
