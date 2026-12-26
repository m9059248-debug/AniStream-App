import 'package:anistream_app/main.dart';
import 'package:anistream_app/widgets/glass_widgets.dart';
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

  testWidgets('Renders AniStream floating glass dock matching website', (tester) async {
    await tester.pumpWidget(const AniStreamApp());
    await tester.pump();

    expect(find.byType(FloatingGlassDock), findsOneWidget);
    expect(find.byTooltip('Search'), findsOneWidget);
    expect(find.byTooltip('Toggle Theme'), findsOneWidget);
  });
}
