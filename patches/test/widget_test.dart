import 'package:flutter_test/flutter_test.dart';
import 'package:rafiqi/main.dart';

void main() {
  testWidgets('RAFIQI home screen shows accessible camera actions', (tester) async {
    await tester.pumpWidget(const RafiqiApp());
    await tester.pump();

    expect(find.text('رَفِيقي | RAFIQI'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('افتح الكاميرا الخلفية'),
      180,
    );
    expect(find.text('افتح الكاميرا الخلفية'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('افتح الكاميرا الأمامية'),
      180,
    );
    expect(find.text('افتح الكاميرا الأمامية'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('اختيار اللغة والصوت'),
      180,
    );
    expect(find.text('اختيار اللغة والصوت'), findsOneWidget);
  });
}
