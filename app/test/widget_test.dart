import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nirman_nigrani/core/models.dart';
import 'package:nirman_nigrani/core/providers.dart';
import 'package:nirman_nigrani/core/storage.dart';
import 'package:nirman_nigrani/core/strings.dart';
import 'package:nirman_nigrani/features/onboarding/onboarding_screen.dart';
import 'package:nirman_nigrani/features/rti/rti_builder_screen.dart';
import 'package:nirman_nigrani/features/work_detail/work_detail_screen.dart';

// Synthetic TEST FIXTURE data only.
final fixture = DistrictData.fromBundle({
  'district': '1',
  'fetched_at': '2026-11-26T10:00:00Z',
  'works': [
    {
      'id': 'w1', 'source': 'eproc', 'source_url': 'https://example.invalid/t/1', 'title': 'Test CC road work',
      'status': 'In progress', 'stipulated_end_date': '2026-01-01', 'contractor_id': 'c1', 'contractor_name': 'Test Firm',
      'division_name': 'EE TEST',
    },
  ],
  'contractors': [
    {'id': 'c1', 'display_name': 'Test Firm', 'class': 'AA', 'debarred': false, 'source_url': 'https://example.invalid/c'},
  ],
  'flags': [
    {'id': 'f1', 'work_id': 'w1', 'code': 'DELAYED', 'severity': 'medium',
      'reason_en': 'Late. $disclaimerEn', 'reason_hi': 'देर। $disclaimerHi'},
  ],
});

Widget host(Widget child) => ProviderScope(
      overrides: [districtDataProvider.overrideWith((ref) async => fixture)],
      child: MaterialApp(home: child),
    );

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() async {
    Hive.init(Directory.systemTemp.createTempSync('nn_test').path);
    await Hive.openBox(Storage.settingsBox);
    await Hive.openBox(Storage.cacheBox);
    await Hive.openBox(Storage.rtiBox);
  });

  testWidgets('onboarding defaults to Hindi and shows the disclaimer', (tester) async {
    await tester.pumpWidget(host(const OnboardingScreen()));
    expect(find.text('राजस्थान निर्माण निगरानी'), findsOneWidget);
    expect(find.textContaining('यह सिर्फ एक संकेत है'), findsOneWidget);
  });

  testWidgets('work detail shows flag, disclaimer and Draft RTI', (tester) async {
    tall(tester);
    await tester.pumpWidget(host(const WorkDetailScreen(workId: 'w1')));
    await tester.pumpAndSettle();
    expect(find.text('Test CC road work'), findsOneWidget);
    expect(find.textContaining(disclaimerHi), findsWidgets);
    expect(find.textContaining('देरी'), findsWidgets);
    expect(find.text('RTI का मसौदा बनाएँ'), findsOneWidget);
  });

  testWidgets('RTI builder generates a draft from the question bank', (tester) async {
    tall(tester);
    await tester.pumpWidget(host(const RtiBuilderScreen(workId: 'w1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('मसौदा बनाएँ'));
    await tester.pumpAndSettle();
    final field = tester.widgetList<TextField>(find.byType(TextField)).last;
    expect(field.controller!.text, contains('धारा 6(1)'));
    expect(field.controller!.text, contains('EE TEST'));
  });
}
