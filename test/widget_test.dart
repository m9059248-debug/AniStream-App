import 'package:anistream_app/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.anistream.app/native'),
      (call) async => null,
    );
  });

  testWidgets('Renders native AniStream bottom navigation shell', (tester) async {
    await tester.pumpWidget(const AniStreamApp());
    await tester.pump();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Fan Dub'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });
}
