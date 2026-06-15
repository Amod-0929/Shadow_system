import 'package:flutter_test/flutter_test.dart';
import 'package:shadow_app/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ShadowSystemApp());
    expect(find.text('Daily Quests'), findsOneWidget);
  });
}