import 'package:anistream_app/main.dart';
import 'package:anistream_app/models.dart';
import 'package:anistream_app/widgets/glass_widgets.dart';
import 'package:anistream_app/widgets/recommended_section.dart';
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

  test('buildRecommendedAnime excludes current, ranks genre match, caps at 12', () {
    AnimeItem item(String id, String genre, String season, {String lang = 'Hindi'}) {
      return AnimeItem(
        animeId: id,
        title: 'Anime $id',
        thumbnailUrl: '',
        bannerUrl: '',
        description: '',
        genre: genre,
        season: season,
        language: lang,
        status: 'Ongoing',
        createdAt: '2026-12-01',
      );
    }

    final current = item('cur', 'Action, Fantasy', 'Fall 2026');
    final all = <AnimeItem>[
      current,
      item('best', 'Action, Fantasy', 'Fall 2026'),
      item('partial', 'Action, Comedy', 'Fall 2026'),
      item('movie', 'Romance', 'Anime Movie', lang: 'Japanese'),
      for (int i = 1; i <= 15; i++) item('other$i', 'Drama', 'Summer 2026'),
    ];

    final recs = buildRecommendedAnime(
      current: current,
      allAnime: all,
      likeCounts: {'other1': 99},
      limit: 12,
    );

    expect(recs.length, 12);
    expect(recs.any((a) => a.animeId == 'cur'), isFalse);
    expect(recs.first.animeId, 'best');
    expect(recs[1].animeId, 'partial');
  });
}
