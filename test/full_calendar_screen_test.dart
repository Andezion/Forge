import 'package:dyplom/l10n/generated/app_localizations.dart';
import 'package:dyplom/screens/full_calendar_screen.dart';
import 'package:dyplom/services/data_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';

void main() {
  for (final code in ['en', 'ru', 'pl']) {
    testWidgets('calendar opens and switches month ($code)', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<DataManager>.value(
          value: DataManager(),
          child: MaterialApp(
            locale: Locale(code),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) =>
                // ignore: deprecated_member_use
                MaterialUiCompatibilityBridge(child: child!),
            home: const FullCalendarScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      DateTime focusedDay() => tester
          .widget<TableCalendar>(find.byWidgetPredicate((w) => w is TableCalendar))
          .focusedDay;
      final before = focusedDay();

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final after = focusedDay();
      expect(
        before.year * 12 + before.month - (after.year * 12 + after.month),
        1,
      );
    });
  }
}
