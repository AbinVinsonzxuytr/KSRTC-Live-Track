import 'package:flutter_test/flutter_test.dart';
import 'package:ksrtc_bus_tracker/app.dart';

void main() {
  testWidgets('KSRTC app loads splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const KsrtcApp());

    expect(find.text('KSRTC Smart Tracker'), findsOneWidget);
  });
}
