import 'package:anistream_app/download_service.dart';
import 'package:anistream_app/main.dart';
import 'package:anistream_app/models.dart';
import 'package:anistream_app/notification_service.dart';
import 'package:anistream_app/screens/notifications_screen.dart';
import 'package:anistream_app/supabase_service.dart';
import 'package:anistream_app/update_service.dart';
import 'package:anistream_app/widgets/glass_widgets.dart';
import 'package:anistream_app/widgets/owner_dashboard.dart';
import 'package:anistream_app/widgets/player_view.dart';
import 'package:anistream_app/widgets/recommended_section.dart';
import 'package:anistream_app/widgets/startup_splash.dart';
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
    await tester.pumpWidget(const AniStreamApp(showSplash: false));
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

  test('mergeEpisodeRows deduplicates season mismatch and mirror URLs', () {
    final merged = SupabaseService.mergeEpisodeRows(
      langRows: [
        {
          'season_number': 19,
          'episode_number': 1,
          'language': 'Hindi',
          'episode_title': '394',
          'stream_url': 'https://player.abyssplayer.com/t1KWHu_Dz',
        },
        {
          'season_number': 19,
          'episode_number': 12,
          'language': 'Hindi',
          'episode_title': '405',
          'stream_url': 'https://player.abyssplayer.com/-pRmUc53_',
        },
      ],
      linkRows: [
        {
          'episode_number': 1,
          'quality': '720p',
          'language': 'Hindi',
          'stream_url': 'https://player.mobomark2021.com/t1KWHu_Dz/',
          'download_url': 'https://dl.example.com/ep1.mp4',
        },
        {
          'episode_number': 2,
          'quality': '720p',
          'language': 'Hindi',
          'stream_url': 'https://player.abyssplayer.com/6DwSm72-e',
          'download_url': '',
        },
      ],
      episodesRows: [
        {
          'episode_number': 12,
          'episode_title': '405',
          'video_url': 'https://player.abyssplayer.com/-pRmUc53_',
        },
      ],
    );

    expect(merged.map((e) => e.episodeNumber).toList(), [1, 2, 12]);
    expect(merged.every((e) => e.seasonNumber == 19), isTrue);
    expect(merged.first.sources.length, 1);
    expect(merged.first.sources.first.downloadUrl, 'https://dl.example.com/ep1.mp4');
  });

  testWidgets('Profile screen shows Porcelain auth UI, support email, and removes Abyss/Google', (tester) async {
    await tester.pumpWidget(const AniStreamApp(showSplash: false));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.person_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('AbyssPlayer Embed'), findsNothing);
    expect(find.text('ANISTREAM'), findsOneWidget);
    expect(find.text('Welcome back.'), findsOneWidget);
    expect(find.text('Forgot?'), findsOneWidget);
    expect(find.text('Keep me signed in'), findsOneWidget);

    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('Create your key.'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
    expect(find.text('Create Account'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('anistrem0975@gmail.com'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('anistrem0975@gmail.com'), findsOneWidget);
    expect(find.text('Support & Contact'), findsOneWidget);
    expect(find.text('AbyssPlayer Embed'), findsNothing);
  });

  test('parseDisplayLanguages normalizes typos, splits tokens, and merges episode langs', () {
    expect(
      parseDisplayLanguages(
        'Hindi-Tamil- Telglu-English-Japenese #fandub',
        ['Hindi', 'Japanese'],
      ),
      ['Hindi', 'Japanese', 'Tamil', 'Telugu', 'English'],
    );
    expect(
      parseDisplayLanguages('Hindi', ['English', 'Multi Language']),
      ['English', 'Multi Audio', 'Hindi'],
    );
  });

  test('CommentItem.canDelete verifies ownership and rejects unsafe avatar schemes', () {
    final c = CommentItem.fromJson(
      {
        'id': '55',
        'anime_id': 'one-piece',
        'user_id': 'owner-1',
        'user_name': 'Rohan',
        'comment_text': 'Nice ep!',
        'created_at': '2026-12-27T01:00:00Z',
        'user_avatar_url': 'javascript:alert(1)',
      },
      'https://example.supabase.co',
    );
    expect(c.canDelete('owner-1'), isTrue);
    expect(c.canDelete('other-2'), isFalse);
    expect(c.canDelete(null), isFalse);
    expect(c.avatarUrl, isNull);
  });

  testWidgets('RecommendedAnimeSection renders horizontal poster strip', (tester) async {
    final sample = List.generate(
      6,
      (i) => AnimeItem(
        animeId: 'a$i',
        title: 'Anime $i',
        thumbnailUrl: '',
        bannerUrl: '',
        description: '',
        genre: 'Action',
        season: 'Fall 2026',
        language: 'Hindi, English',
        status: 'Ongoing',
        createdAt: '2026-12-01',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecommendedAnimeSection(
            items: sample,
            likeCounts: const {},
            likedIds: const {},
            onOpenAnime: (_) {},
          ),
        ),
      ),
    );
    final listView = tester.widget<ListView>(find.byType(ListView));
    expect(listView.scrollDirection, Axis.horizontal);
  });

  testWidgets('StartupSplashOverlay shows countdown and Security Check and finishes', (tester) async {
    bool finished = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StartupSplashOverlay(
          dataReady: true,
          usedCache: true,
          countdownSeconds: 5,
          onFinished: () => finished = true,
        ),
      ),
    );
    expect(find.text('Security Check'), findsOneWidget);
    expect(find.text('5s'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 400));
    expect(finished, isTrue);
  });

  test('PlayerTrack.fromMap parses multi-audio track metadata cleanly', () {
    final track = PlayerTrack.fromMap({
      'groupIndex': 1,
      'trackIndex': 2,
      'label': 'Hindi · Stereo',
      'language': 'hin',
      'selected': true,
    });
    expect(track.groupIndex, 1);
    expect(track.trackIndex, 2);
    expect(track.label, 'Hindi · Stereo');
    expect(track.language, 'hin');
    expect(track.selected, isTrue);
  });

  test('AuthSession.isOwner matches only the configured owner email', () {
    const owner = AuthSession(
      accessToken: 'tok',
      refreshToken: 'ref',
      expiresAt: 9999999999,
      userId: 'u1',
      email: 'K99171561@gmail.com',
      displayName: 'Mohit',
    );
    const fan = AuthSession(
      accessToken: 'tok',
      refreshToken: 'ref',
      expiresAt: 9999999999,
      userId: 'u2',
      email: 'fan@example.com',
      displayName: 'Fan',
    );
    expect(owner.isOwner, isTrue);
    expect(fan.isOwner, isFalse);
  });

  testWidgets('OwnerDashboardCard renders live metrics and comments report', (tester) async {
    final report = OwnerReport(
      generatedAt: DateTime(2026, 12, 27, 8, 15),
      totalDownloads: 28,
      latestReleaseTag: 'v3.4.0',
      latestReleaseDownloads: 4,
      releaseBreakdown: const [(tag: 'v3.4.0', downloads: 4)],
      totalAnime: 142,
      totalEpisodes: 1555,
      totalLangEpisodes: 291,
      totalEpisodeLinks: 1719,
      totalFanDubAnime: 2,
      totalFanDubEpisodes: 26,
      totalLikes: 1085,
      uniqueLikers: 210,
      totalComments: 2,
      recentComments: const [
        CommentItem(
          id: '1',
          animeId: 'naruto',
          userName: 'Rohan',
          commentText: 'Mast episode!',
          createdAt: '2026-12-27T02:00:00Z',
        ),
      ],
      totalEpisodeWatches: 0,
      uniqueWatchers: 0,
      totalRegisteredUsers: 0,
      topLikedAnime: const [(animeId: 'naruto', likes: 120)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OwnerDashboardCard(
              report: report,
              loading: false,
              error: null,
              allAnime: const [],
              onRefresh: () {},
              onOpenAnime: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Owner App Report'), findsOneWidget);
    expect(find.text('28'), findsOneWidget);
    expect(find.text('1085'), findsOneWidget);
    expect(find.text('Mast episode!'), findsOneWidget);
    expect(find.text('Copy Owner RLS SQL'), findsOneWidget);
  });

  test('OwnerReport serializes and restores cached snapshot cleanly', () {
    final original = OwnerReport(
      generatedAt: DateTime(2026, 12, 27, 9, 30, 45),
      totalDownloads: 32,
      latestReleaseTag: 'v3.5.0',
      latestReleaseDownloads: 2,
      releaseBreakdown: const [
        (tag: 'v3.5.0', downloads: 2),
        (tag: 'v3.4.0', downloads: 2),
      ],
      totalAnime: 142,
      totalEpisodes: 1555,
      totalLangEpisodes: 291,
      totalEpisodeLinks: 1719,
      totalFanDubAnime: 2,
      totalFanDubEpisodes: 26,
      totalLikes: 1098,
      uniqueLikers: 215,
      totalComments: 3,
      recentComments: const [],
      totalEpisodeWatches: 0,
      uniqueWatchers: 0,
      totalRegisteredUsers: 0,
      topLikedAnime: const [(animeId: 'naruto', likes: 130)],
    );

    final restored = OwnerReport.fromJson(
      original.toJson(),
      'https://example.supabase.co',
      usedCache: true,
    );
    expect(restored, isNotNull);
    expect(restored!.totalDownloads, 32);
    expect(restored.latestReleaseTag, 'v3.5.0');
    expect(restored.totalLikes, 1098);
    expect(restored.totalComments, 3);
    expect(restored.usedCache, isTrue);
    expect(restored.downloadsStatus, 'cached');
  });

  test('DownloadedEpisode and DownloadService direct URL validation', () {
    final ep = DownloadedEpisode.fromJson(const DownloadedEpisode(
      id: 'naruto_s2_ep5',
      animeId: 'naruto',
      title: 'Naruto',
      thumbnailUrl: '',
      episodeNumber: 5,
      seasonNumber: 2,
      episodeTitle: 'Title',
      language: 'Hindi',
      quality: '720p',
      fileName: 'naruto_s2_ep5.mkv',
      filePath: '/data/user/0/com.anistream.app/files/private_downloads/naruto_s2_ep5.mkv',
      sizeBytes: 52428800,
      downloadedAt: '2026-12-27T06:00:00Z',
    ).toJson());
    expect(ep.seasonEpisodeLabel, 'S2 E5');
    expect(ep.formattedSize, '50.0 MB');

    expect(
      DownloadService.isSupportedDirectUrl(
        'https://tight-band-11f0.animemia533.workers.dev/ep1.mkv',
      ),
      isTrue,
    );
    expect(
      DownloadService.isSupportedDirectUrl(
        'https://player.abyssplayer.com/t1KWHu_Dz',
      ),
      isFalse,
    );
    expect(
      DownloadService.isSupportedDirectUrl('https://cdn.example.com/playlist.m3u8'),
      isFalse,
    );
  });

  testWidgets('OwnerDashboardCard shows CACHED badge and rate-limit notice', (tester) async {
    final report = OwnerReport(
      generatedAt: DateTime(2026, 12, 27, 8, 15, 30),
      totalDownloads: 32,
      latestReleaseTag: 'v3.5.0',
      latestReleaseDownloads: 2,
      releaseBreakdown: const [],
      totalAnime: 142,
      totalEpisodes: 1555,
      totalLangEpisodes: 291,
      totalEpisodeLinks: 1719,
      totalFanDubAnime: 2,
      totalFanDubEpisodes: 26,
      totalLikes: 1098,
      uniqueLikers: 215,
      totalComments: 3,
      recentComments: const [],
      totalEpisodeWatches: 0,
      uniqueWatchers: 0,
      totalRegisteredUsers: 0,
      topLikedAnime: const [],
      downloadsStatus: 'cached',
      downloadsError: 'GitHub API rate limit reached on this network.',
      usedCache: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OwnerDashboardCard(
              report: report,
              loading: false,
              error: null,
              allAnime: const [],
              onRefresh: () {},
              onOpenAnime: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('CACHED'), findsOneWidget);
    expect(find.textContaining('rate limit'), findsOneWidget);
  });

  testWidgets('ProfileScreen displays Private Downloads section', (tester) async {
    await tester.pumpWidget(const AniStreamApp(showSplash: false));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.person_rounded));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Downloads (0)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Downloads (0)'), findsOneWidget);
    expect(find.textContaining('Private (app-only)'), findsOneWidget);
  });

  test('NotificationSettings and AppNotificationItem serialize cleanly', () {
    const settings = NotificationSettings(
      enabled: true,
      newAnime: true,
      newEpisodes: true,
      commentReplies: true,
      appUpdates: false,
    );
    final restoredSettings = NotificationSettings.fromJson(settings.toJson());
    expect(restoredSettings.enabled, isTrue);
    expect(restoredSettings.newAnime, isTrue);
    expect(restoredSettings.commentReplies, isTrue);
    expect(restoredSettings.appUpdates, isFalse);

    final item = AppNotificationItem.fromJson(const AppNotificationItem(
      id: 'ep_naruto_ep1',
      type: 'new_episode',
      title: 'New Episode Available',
      body: 'Naruto — Episode 1 is now live!',
      animeId: 'naruto',
      createdAt: '2026-12-27T14:00:00Z',
    ).toJson());
    expect(item.type, 'new_episode');
    expect(item.animeId, 'naruto');
    expect(item.read, isFalse);
  });

  testWidgets('Top bar renders Notifications bell icon and opens NotificationsScreen', (tester) async {
    await tester.pumpWidget(const AniStreamApp(showSplash: false));
    await tester.pump();

    expect(find.byTooltip('Notifications'), findsOneWidget);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
  });
}
