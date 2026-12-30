import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'models.dart';
import 'native_bridge.dart';
import 'notification_service.dart';
import 'screens/anime_details_screen.dart';
import 'screens/catalog_screen.dart';
import 'screens/fan_dub_screen.dart';
import 'screens/home_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/search_screen.dart';
import 'supabase_service.dart';
import 'widgets/glass_widgets.dart';
import 'widgets/startup_splash.dart';
import 'update_service.dart';
import 'widgets/update_dialog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Color(AppConfig.bgDark),
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(AppConfig.bgDark),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const AniStreamApp());
}

class AniStreamApp extends StatefulWidget {
  const AniStreamApp({super.key, this.showSplash = true});
  final bool showSplash;

  @override
  State<AniStreamApp> createState() => _AniStreamAppState();
}

class _AniStreamAppState extends State<AniStreamApp> {
  final SupabaseService _supabase = SupabaseService();
  bool _isLightMode = false;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final light = await _supabase.loadIsLightMode();
    if (!mounted) return;
    setState(() => _isLightMode = light);
    _applyOverlayStyle(light);
  }

  void _toggleTheme() {
    final next = !_isLightMode;
    setState(() => _isLightMode = next);
    _supabase.saveIsLightMode(next);
    _applyOverlayStyle(next);
  }

  void _applyOverlayStyle(bool light) {
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Color(light ? AppConfig.surfaceLight : AppConfig.bgDark),
        statusBarIconBrightness: light ? Brightness.dark : Brightness.light,
        statusBarBrightness: light ? Brightness.light : Brightness.dark,
        systemNavigationBarColor:
            Color(light ? AppConfig.bgLight : AppConfig.bgDark),
        systemNavigationBarIconBrightness:
            light ? Brightness.dark : Brightness.light,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      themeMode: _isLightMode ? ThemeMode.light : ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'PlusJakartaSans',
        scaffoldBackgroundColor: const Color(AppConfig.bgDark),
        colorScheme: const ColorScheme.dark(
          primary: Color(AppConfig.accent),
          secondary: Color(AppConfig.accent2),
          surface: Color(AppConfig.surfaceDark),
        ),
        useMaterial3: true,
      ),
      theme: ThemeData(
        brightness: Brightness.light,
        fontFamily: 'PlusJakartaSans',
        scaffoldBackgroundColor: const Color(AppConfig.bgLight),
        colorScheme: const ColorScheme.light(
          primary: Color(AppConfig.accent),
          secondary: Color(AppConfig.accent2),
          surface: Color(AppConfig.surfaceLight),
        ),
        useMaterial3: true,
      ),
      home: AniStreamShell(
        supabase: _supabase,
        isLightMode: _isLightMode,
        onToggleTheme: _toggleTheme,
        showSplash: widget.showSplash,
      ),
    );
  }
}

class AniStreamShell extends StatefulWidget {
  const AniStreamShell({
    super.key,
    required this.supabase,
    required this.isLightMode,
    required this.onToggleTheme,
    this.showSplash = true,
  });

  final SupabaseService supabase;
  final bool isLightMode;
  final VoidCallback onToggleTheme;
  final bool showSplash;

  @override
  State<AniStreamShell> createState() => _AniStreamShellState();
}

class _AniStreamShellState extends State<AniStreamShell>
    with WidgetsBindingObserver {
  // Exact 5 website floating dock tabs:
  // 0 = Home, 1 = Ongoing, 2 = Series, 3 = Movies, 4 = Fan Dub
  int _dockIndex = 0;
  bool _loading = true;
  bool _loadingFanDub = true;
  bool _initialDataReady = false;
  late bool _splashVisible;
  String? _error;

  List<AnimeItem> _animeList = const [];
  List<FanDubAnime> _fanDubList = const [];
  Map<String, int> _likeCounts = {};
  Set<String> _likedIds = {};
  List<WatchHistoryItem> _watchHistory = const [];
  AuthSession? _session;
  final ValueNotifier<AuthSession?> _sessionNotifier =
      ValueNotifier<AuthSession?>(null);
  final UpdateService _updateService = UpdateService();
  String _currentVersion = AppConfig.appVersion;
  AppUpdateInfo? _availableUpdate;
  bool _updateDialogShown = false;
  Map<String, dynamic>? _pendingNotifTap;

  static const List<DockNavItem> _dockItems = [
    DockNavItem(icon: Icons.home_rounded, label: 'Home'),
    DockNavItem(icon: Icons.bolt_rounded, label: 'Ongoing'),
    DockNavItem(icon: Icons.tv_rounded, label: 'Series'),
    DockNavItem(icon: Icons.movie_rounded, label: 'Movies'),
    DockNavItem(icon: Icons.mic_rounded, label: 'Fan Dub'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _splashVisible = widget.showSplash;
    NotificationService.instance.init();
    NativeBridge.addNotificationTapListener(_onNotificationTapped);
    _loadAll();
    if (!widget.showSplash) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkForUpdate(manual: false);
        _initNotificationsAfterLoad();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationService.instance.reloadInboxFromDisk();
    }
  }

  Future<void> _initNotificationsAfterLoad() async {
    final pending = await NativeBridge.consumePendingNotification();
    if (pending != null) {
      _onNotificationTapped(pending);
    }
    if (widget.showSplash && NotificationService.instance.settings.enabled) {
      await NotificationService.instance.requestPermissionIfNeeded();
    }
    await NotificationService.instance.checkForUpdates(
      session: _session,
      currentVersion: _currentVersion,
      showSystemAlerts: widget.showSplash,
    );
  }

  void _onNotificationTapped(Map<String, dynamic> payload) {
    if (!mounted) return;
    if (_animeList.isEmpty && _fanDubList.isEmpty && _loading) {
      _pendingNotifTap = payload;
      return;
    }
    final type = (payload['type'] ?? '').toString();
    final animeId = (payload['animeId'] ?? '').toString();
    final isFanDub = payload['isFanDub'] == true;
    if (type == 'app_update') {
      _checkForUpdate(manual: true);
      return;
    }
    if (animeId.isNotEmpty) {
      _openAnimeById(animeId, isFanDub: isFanDub);
    } else {
      _openNotificationsPage();
    }
  }

  void _openAnimeById(String animeId, {bool isFanDub = false}) {
    if (isFanDub) {
      for (final fd in _fanDubList) {
        if (fd.id == animeId) {
          _openAnime(fd.toAnimeItem(), isFanDub: true);
          return;
        }
      }
    }
    for (final a in _animeList) {
      if (a.animeId == animeId) {
        _openAnime(a);
        return;
      }
    }
    _openNotificationsPage();
  }

  void _onSplashFinished() {
    if (!mounted) return;
    setState(() => _splashVisible = false);
    _checkForUpdate(manual: false);
    _initNotificationsAfterLoad();
    final pending = _pendingNotifTap;
    if (pending != null) {
      _pendingNotifTap = null;
      _onNotificationTapped(pending);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NativeBridge.removeNotificationTapListener(_onNotificationTapped);
    _sessionNotifier.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdate({
    required bool manual,
    BuildContext? dialogContext,
  }) async {
    final targetCtx = dialogContext ?? context;
    try {
      final installed = await _updateService.getInstalledVersion();
      final info = await _updateService.checkForUpdate();
      if (!mounted) return;
      setState(() {
        _currentVersion = installed;
        _availableUpdate = info;
      });
      if (info != null) {
        if (manual || !_updateDialogShown) {
          _updateDialogShown = true;
          if (targetCtx.mounted) {
            await showAppUpdateDialog(targetCtx, info);
          }
        }
      } else if (manual && targetCtx.mounted) {
        ScaffoldMessenger.of(targetCtx).showSnackBar(
          SnackBar(
            content: Text('You are on the latest version (v$installed).'),
          ),
        );
      }
    } catch (_) {
      if (manual && targetCtx.mounted) {
        ScaffoldMessenger.of(targetCtx).showSnackBar(
          const SnackBar(
            content: Text('Could not check for updates. Please check your internet connection.'),
          ),
        );
      }
    }
  }

  Future<void> _loadAll({bool forceRefresh = false}) async {
    if (_animeList.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else if (forceRefresh) {
      setState(() => _error = null);
    }

    Future<List<AnimeItem>?> loadAnime() async {
      try {
        return await widget.supabase.fetchAnimeList(forceRefresh: forceRefresh);
      } catch (e) {
        if (!forceRefresh && _animeList.isEmpty) {
          _error = e.toString();
        }
        return null;
      }
    }

    Future<LikeSnapshot?> loadLikes() async {
      try {
        return await widget.supabase.fetchLikes(forceRefresh: forceRefresh);
      } catch (_) {
        return null;
      }
    }

    Future<List<FanDubAnime>?> loadFanDub() async {
      try {
        return await widget.supabase.fetchFanDubList(forceRefresh: forceRefresh);
      } catch (_) {
        return null;
      }
    }

    Future<List<WatchHistoryItem>?> loadHistory() async {
      try {
        return await widget.supabase.loadWatchHistory();
      } catch (_) {
        return null;
      }
    }

    Future<AuthSession?> loadSession() async {
      try {
        return await widget.supabase.getSession();
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait<dynamic>([
      loadAnime(),
      loadLikes(),
      loadFanDub(),
      loadHistory(),
      loadSession(),
    ]);
    if (!mounted) return;

    final anime = results[0] as List<AnimeItem>?;
    final likes = results[1] as LikeSnapshot?;
    final fanDub = results[2] as List<FanDubAnime>?;
    final history = results[3] as List<WatchHistoryItem>?;
    final session = results[4] as AuthSession?;

    setState(() {
      if (anime != null) {
        _animeList = anime;
        _error = null;
      }
      if (likes != null) {
        _likeCounts = likes.counts;
        _likedIds = likes.likedIds;
      }
      if (fanDub != null) {
        _fanDubList = fanDub;
      }
      if (history != null) {
        _watchHistory = history;
      }
      _session = session;
      _sessionNotifier.value = _session;
      _loading = false;
      _loadingFanDub = false;
      _initialDataReady = true;
    });

    if (!_splashVisible && _pendingNotifTap != null) {
      final pending = _pendingNotifTap!;
      _pendingNotifTap = null;
      _onNotificationTapped(pending);
    }

    // If initial open used cached data or returned empty, automatically fetch fresh data
    // in the background so users never have to pull-to-refresh manually on startup.
    if (!forceRefresh && (widget.supabase.lastLoadUsedCache || _animeList.isEmpty)) {
      Future<void>.microtask(() {
        if (mounted) _loadAll(forceRefresh: true);
      });
    }
  }

  void _openNotificationsPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(
          onCheckNow: () => NotificationService.instance.checkForUpdates(
            session: _session,
            currentVersion: _currentVersion,
            showSystemAlerts: false,
          ),
          onOpenNotification: (item) {
            if (item.type == 'app_update') {
              _checkForUpdate(manual: true);
              return;
            }
            if (item.animeId.isNotEmpty) {
              _openAnimeById(item.animeId, isFanDub: item.isFanDub);
            }
          },
        ),
      ),
    );
  }

  Future<void> _refreshHistory() async {
    final h = await widget.supabase.loadWatchHistory();
    if (mounted) setState(() => _watchHistory = h);
  }

  Future<void> _refreshAuth() async {
    final s = await widget.supabase.getSession();
    final likes = await widget.supabase.fetchLikes();
    if (!mounted) return;
    setState(() {
      _session = s;
      _sessionNotifier.value = s;
      _likeCounts = likes.counts;
      _likedIds = likes.likedIds;
    });
  }

  Future<bool> _toggleLike(AnimeItem anime) async {
    final wasLiked = _likedIds.contains(anime.animeId);
    final nowLiked = await widget.supabase.toggleLike(anime.animeId, wasLiked);
    if (mounted) {
      setState(() {
        if (nowLiked) {
          _likedIds.add(anime.animeId);
          _likeCounts[anime.animeId] = (_likeCounts[anime.animeId] ?? 0) + 1;
        } else {
          _likedIds.remove(anime.animeId);
          _likeCounts[anime.animeId] =
              ((_likeCounts[anime.animeId] ?? 1) - 1).clamp(0, 999999);
        }
      });
    }
    return nowLiked;
  }

  void _openAnime(AnimeItem anime, {bool isFanDub = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailsScreen(
          anime: anime,
          supabase: widget.supabase,
          isLiked: _likedIds.contains(anime.animeId),
          likeCount: _likeCounts[anime.animeId] ?? 0,
          onToggleLike: () => _toggleLike(anime),
          onHistoryUpdated: _refreshHistory,
          isFanDub: isFanDub,
          allAnime: _animeList,
          likeCounts: _likeCounts,
          likedIds: _likedIds,
          onToggleLikeForAnime: _toggleLike,
        ),
      ),
    );
  }

  void _openSearchPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ModalTabScaffold(
          title: 'Search Anime',
          isLightMode: widget.isLightMode,
          child: SearchScreen(
            animeList: _animeList,
            likeCounts: _likeCounts,
            likedIds: _likedIds,
            onOpenAnime: (a) => _openAnime(a),
          ),
        ),
      ),
    );
  }

  void _openProfilePage() {
    final likedAnime =
        _animeList.where((a) => _likedIds.contains(a.animeId)).toList();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ValueListenableBuilder<AuthSession?>(
          valueListenable: _sessionNotifier,
          builder: (_, liveSession, _) => _ModalTabScaffold(
            title: liveSession != null ? 'Profile' : 'Account & Settings',
            isLightMode: widget.isLightMode,
            usePorcelainBg: true,
            child: ProfileScreen(
              supabase: widget.supabase,
              session: liveSession,
              watchHistory: _watchHistory,
              likedAnime: likedAnime,
              isLightMode: widget.isLightMode,
              onToggleTheme: widget.onToggleTheme,
              onAuthChanged: _refreshAuth,
              onOpenAnime: (a) => _openAnime(a),
              allAnime: _animeList,
              currentVersion: _currentVersion,
              availableUpdate: _availableUpdate,
              onCheckForUpdate: (ctx) =>
                  _checkForUpdate(manual: true, dialogContext: ctx),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    final ongoingList = _animeList.where((a) => a.isOngoing).toList();
    final seriesList = _animeList.where((a) => !a.isMovie).toList();
    final moviesList = _animeList.where((a) => a.isMovie).toList();

    return Scaffold(
      backgroundColor: Color(isDark ? 0xFF05060B : AppConfig.bgLight),
      body: AniStreamAmbientBackground(
        child: SafeArea(
          top: true,
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  // Frosted Glass Top App Bar (never overlaps charging/time!)
                  ClipRect(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF080910).withValues(alpha: 0.62)
                              : Colors.white.withValues(alpha: 0.72),
                          border: Border(
                            bottom: BorderSide(
                              color: isDark
                                  ? const Color(AppConfig.accent)
                                      .withValues(alpha: 0.24)
                                  : line,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: Image.asset(
                                'assets/icon.png',
                                width: 32,
                                height: 32,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 9),
                            RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'Ani',
                                    style: TextStyle(color: textColor),
                                  ),
                                  const TextSpan(
                                    text: 'Stream',
                                    style: TextStyle(
                                      color: Color(AppConfig.accent),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            GlassIconButton(
                              icon: Icons.search_rounded,
                              tooltip: 'Search',
                              size: 36,
                              iconSize: 18,
                              onPressed: _openSearchPage,
                            ),
                            const SizedBox(width: 7),
                            ListenableBuilder(
                              listenable: NotificationService.instance,
                              builder: (context, _) {
                                final unread =
                                    NotificationService.instance.unreadCount;
                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    GlassIconButton(
                                      icon: unread > 0
                                          ? Icons.notifications_active_rounded
                                          : Icons.notifications_rounded,
                                      tooltip: 'Notifications',
                                      size: 36,
                                      iconSize: 18,
                                      active: unread > 0,
                                      onPressed: _openNotificationsPage,
                                    ),
                                    if (unread > 0)
                                      Positioned(
                                        right: -2,
                                        top: -2,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4.5,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(AppConfig.accent),
                                            borderRadius: BorderRadius.circular(99),
                                            border: Border.all(
                                              color: isDark
                                                  ? const Color(AppConfig.bgDark)
                                                  : Colors.white,
                                              width: 1.2,
                                            ),
                                          ),
                                          child: Text(
                                            unread > 9 ? '9+' : '$unread',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(width: 7),
                            GlassIconButton(
                              icon: widget.isLightMode
                                  ? Icons.dark_mode_rounded
                                  : Icons.light_mode_rounded,
                              tooltip: 'Toggle Theme',
                              size: 36,
                              iconSize: 17,
                              onPressed: widget.onToggleTheme,
                            ),
                            const SizedBox(width: 7),
                            GlassIconButton(
                              icon: Icons.person_rounded,
                              iconColor: isDark ? Colors.white : textColor,
                              tooltip: _session != null ? 'Profile' : 'Profile / Login',
                              size: 36,
                              iconSize: 19,
                              active: _session != null,
                              onPressed: _openProfilePage,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  if (_availableUpdate != null)
                    UpdateAvailableBanner(
                      info: _availableUpdate!,
                      onTap: () => showAppUpdateDialog(context, _availableUpdate!),
                    ),

                  // 5 Website-matching tab views
                  Expanded(
                    child: IndexedStack(
                      index: _dockIndex,
                      children: [
                        HomeScreen(
                          animeList: _animeList,
                          likeCounts: _likeCounts,
                          likedIds: _likedIds,
                          watchHistory: _watchHistory,
                          loading: _loading,
                          error: _error,
                          onRefresh: () => _loadAll(forceRefresh: true),
                          onOpenAnime: (a) => _openAnime(a),
                          onToggleLike: (a) {
                            _toggleLike(a).catchError((Object e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(e.toString())),
                                );
                              }
                              return _likedIds.contains(a.animeId);
                            });
                          },
                          onOpenSearch: _openSearchPage,
                        ),
                        CatalogScreen(
                          title: 'Ongoing Series',
                          subtitle: 'Currently running weekly episodes',
                          icon: Icons.bolt_rounded,
                          emptyText: 'No ongoing series available right now.',
                          items: ongoingList,
                          likeCounts: _likeCounts,
                          likedIds: _likedIds,
                          loading: _loading,
                          onRefresh: () => _loadAll(forceRefresh: true),
                          onOpenAnime: (a) => _openAnime(a),
                          badgeBuilder: (_) => 'ONGOING',
                        ),
                        CatalogScreen(
                          title: 'Anime Series',
                          subtitle: 'Complete seasons and episodic series',
                          icon: Icons.tv_rounded,
                          emptyText: 'No anime series found.',
                          items: seriesList,
                          likeCounts: _likeCounts,
                          likedIds: _likedIds,
                          loading: _loading,
                          onRefresh: () => _loadAll(forceRefresh: true),
                          onOpenAnime: (a) => _openAnime(a),
                        ),
                        CatalogScreen(
                          title: 'Anime Movies',
                          subtitle: 'Standalone movies & theatrical releases',
                          icon: Icons.movie_rounded,
                          emptyText: 'No anime movies found.',
                          items: moviesList,
                          likeCounts: _likeCounts,
                          likedIds: _likedIds,
                          loading: _loading,
                          onRefresh: () => _loadAll(forceRefresh: true),
                          onOpenAnime: (a) => _openAnime(a),
                          badgeBuilder: (_) => 'MOVIE',
                        ),
                        FanDubScreen(
                          items: _fanDubList,
                          loading: _loadingFanDub,
                          onRefresh: () => _loadAll(forceRefresh: true),
                          onOpenFanDub: (fd) =>
                              _openAnime(fd.toAnimeItem(), isFanDub: true),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Floating Expo / Liquid Glass 5-icon website dock
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Center(
                      child: FloatingGlassDock(
                        items: _dockItems,
                        selectedIndex: _dockIndex,
                        onSelected: (i) => setState(() => _dockIndex = i),
                      ),
                    ),
                  ),
                ),
              ),

              if (_splashVisible)
                Positioned.fill(
                  child: StartupSplashOverlay(
                    dataReady: _initialDataReady,
                    usedCache: widget.supabase.lastLoadUsedCache,
                    onFinished: _onSplashFinished,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModalTabScaffold extends StatelessWidget {
  const _ModalTabScaffold({
    required this.title,
    required this.isLightMode,
    required this.child,
    this.usePorcelainBg = false,
  });

  final String title;
  final bool isLightMode;
  final Widget child;
  final bool usePorcelainBg;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    return Scaffold(
      backgroundColor: Color(isDark ? AppConfig.bgDark : AppConfig.bgLight),
      body: usePorcelainBg
          ? ColoredBox(
              color: Color(isDark ? 0xFF121418 : AppConfig.bgLight),
              child: _buildBody(context, isDark, textColor, line),
            )
          : AniStreamAmbientBackground(
              child: _buildBody(context, isDark, textColor, line),
            ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    bool isDark,
    Color textColor,
    Color line,
  ) {
    return SafeArea(
      child: Column(
        children: [
          ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: usePorcelainBg
                      ? Color(isDark ? 0xE614171D : 0xEBEDECE6)
                      : (isDark
                          ? const Color(0xFF080910).withValues(alpha: 0.62)
                          : Colors.white.withValues(alpha: 0.72)),
                  border: Border(bottom: BorderSide(color: line)),
                ),
                child: Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.arrow_back_rounded,
                      size: 36,
                      iconSize: 18,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      title,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}
