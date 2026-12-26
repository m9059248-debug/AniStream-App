import 'package:anistream_app/main.dart';
import 'package:anistream_app/models.dart';
import 'package:anistream_app/update_service.dart';
import 'package:anistream_app/widgets/glass_widgets.dart';
import 'package:anistream_app/widgets/recommended_section.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(find.byIcon(Icons.login_rounded), findsNothing);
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

  test('compareSemanticVersions handles v-prefix, build suffix, and multi-digit', () {
    expect(compareSemanticVersions('v2.10.0', '2.9.0+4'), greaterThan(0));
    expect(compareSemanticVersions('2.4.0', 'v2.4.0'), 0);
    expect(compareSemanticVersions('2.3.0', 'v2.4.0'), lessThan(0));
  });

  test('AppUpdateInfo parses newer GitHub release APK and ignores same/older', () {
    final json = <String, dynamic>{
      'tag_name': 'v2.5.0',
      'name': 'AniStream v2.5.0',
      'body': 'Bug fixes & faster player',
      'html_url': 'https://github.com/m9059248-debug/AniStream-App/releases/tag/v2.5.0',
      'assets': [
        {
          'name': 'AniStream-v2.5.0.apk',
          'size': 52428800,
          'browser_download_url':
              'https://github.com/m9059248-debug/AniStream-App/releases/download/v2.5.0/AniStream-v2.5.0.apk',
        }
      ],
    };

    final info = AppUpdateInfo.fromReleaseJson(json: json, currentVersion: '2.4.0');
    expect(info, isNotNull);
    expect(info!.latestVersion, '2.5.0');
    expect(info.hasDirectApk, isTrue);
    expect(info.formattedSize, '50.0 MB');

    final same = AppUpdateInfo.fromReleaseJson(json: json, currentVersion: '2.5.0');
    expect(same, isNull);
  });

  test('CommentItem formats and parses threaded reply prefix cleanly', () {
    final encoded = CommentItem.formatReplyText(
      parentId: '22',
      replyToName: 'Mohit K',
      text: 'Bilkul mast episode tha!',
    );
    expect(encoded, '[reply:22:@Mohit K] Bilkul mast episode tha!');

    final item = CommentItem.fromJson(
      {
        'id': '23',
        'anime_id': 'naruto',
        'user_name': 'Rohan',
        'comment_text': encoded,
        'created_at': '2026-12-26T16:00:00Z',
        'user_avatar_url': 'https://api.dicebear.com/7.x/bottts/svg?seed=Gojo',
      },
      'https://example.supabase.co',
    );
    expect(item.isReply, isTrue);
    expect(item.parentId, '22');
    expect(item.replyToName, 'Mohit K');
    expect(item.body, 'Bilkul mast episode tha!');
    expect(
      item.avatarUrl,
      'https://api.dicebear.com/7.x/bottts/png?seed=Gojo&size=256',
    );
  });

  test('normalizeAvatarDisplayUrl converts DiceBear svg URLs to png', () {
    expect(
      normalizeAvatarDisplayUrl(
        'https://api.dicebear.com/7.x/bottts/svg?seed=Luffy',
      ),
      'https://api.dicebear.com/7.x/bottts/png?seed=Luffy&size=256',
    );
    expect(
      normalizeAvatarDisplayUrl('https://cdn.example.com/photo.jpg'),
      'https://cdn.example.com/photo.jpg',
    );
  });

  test('AuthSession.copyWith updates nickname, username, bio, and media', () {
    const base = AuthSession(
      accessToken: 'tok',
      refreshToken: 'ref',
      expiresAt: 9999999999,
      userId: 'u1',
      email: 'test@example.com',
      displayName: 'Old Name',
    );
    final updated = base.copyWith(
      displayName: 'Rohan',
      username: 'otaku_rohan',
      bio: 'One Piece fan',
      coverUrl: 'preset:crimson',
    );
    expect(updated.displayName, 'Rohan');
    expect(updated.username, 'otaku_rohan');
    expect(updated.bio, 'One Piece fan');
    expect(updated.coverUrl, 'preset:crimson');
    expect(updated.email, 'test@example.com');
  });

  testWidgets('Profile screen removes Google login and keeps email/password auth', (tester) async {
    await tester.pumpWidget(const AniStreamApp());
    await tester.pump();
    await tester.tap(find.byIcon(Icons.person_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('Log in'), findsWidgets);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
  });
}
