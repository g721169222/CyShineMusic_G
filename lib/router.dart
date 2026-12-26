import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:heroine/heroine.dart';

import 'features/debug/debug_log_page.dart';
import 'features/discovery/featured_playlists_page.dart';
import 'features/discovery/leaderboards_page.dart';
import 'features/discovery/online_playlist_detail_page.dart';
import 'features/downloads/download_history_page.dart';
import 'features/equalizer/equalizer_page.dart';
import 'core/models/enums.dart';
import 'core/models/leaderboard_info.dart';
import 'core/models/online_collection_kind.dart';
import 'core/models/playlist_summary.dart';
import 'core/ui/container_transform.dart';
import 'core/ui/discovery_focus.dart';
import 'core/ui/skippable_exit_transition.dart';
import 'core/ui/widgets/settings_route_page.dart';
import 'features/playlists/online_playlist_import_page.dart';
import 'features/playlists/playlist_detail_page.dart';
import 'features/playlists/playlist_management_page.dart';
import 'features/search/search_page.dart';
import 'features/settings/settings_page.dart';
import 'features/settings/settings_section.dart';
import 'features/music_sources/music_source_page.dart';
import 'features/settings/lan_import_page.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/player_pull_scope.dart';
import 'features/shell/shell_navigation.dart';
import 'features/shell/shell_page_storage.dart';
import 'features/shell/shell_page_frame.dart';
import 'features/shell/adaptive_app_background.dart';
import 'features/shell/shell_route_utils.dart';
import 'features/songs/songs_page.dart';
import 'theme/app_motion.dart';

// Exposed so app-level overlays (e.g. the startup permission dialog) can find
// a stable BuildContext after the router mounts.
final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = createAppRouter(navigatorKey: rootNavigatorKey);

GoRouter createAppRouter({
  String initialLocation = '/',
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  GoRouter.optionURLReflectsImperativeAPIs = true;
  final tabShellKey = GlobalKey<StatefulNavigationShellState>();
  // 发现页/详情页/设置子页都 push 在分支 Navigator 里，
  // 根 observer 收不到它们的 didPush/didPop，每个 Navigator 各挂一份
  // （一个 observer 实例只能属于一个 Navigator）。
  return GoRouter(
    navigatorKey: navigatorKey,
    observers: [FocusRestoringObserver()],
    initialLocation: initialLocation,
    routes: [
      ShellRoute(
        builder: (context, state, child) {
          return ShellTabNavigationScope(
            navigationKey: tabShellKey,
            child: AppShell(
              location: state.uri.path,
              routeLocation: state.uri.toString(),
              playerReturnLocation: _playerReturnLocationFromExtra(state.extra),
              playlistBackLocation: _playlistBackLocationFromUri(state.uri),
              child: child,
            ),
          );
        },
        routes: [
          StatefulShellRoute(
            key: tabShellKey,
            builder: (context, state, navigationShell) => navigationShell,
            navigatorContainerBuilder: (context, navigationShell, children) =>
                _PrismBranchContainer(
                  currentIndex: navigationShell.currentIndex,
                  children: children,
                ),
            branches: [
              StatefulShellBranch(
                initialLocation: '/',
                observers: [HeroineController(), FocusRestoringObserver()],
                routes: [
                  GoRoute(
                    path: '/',
                    pageBuilder: (context, state) => NoTransitionPage(
                      child: _shellPageContent(
                        state,
                        child: const SearchPage(),
                      ),
                    ),
                  ),
                  GoRoute(
                    path: '/discover/playlists/:source/:id',
                    pageBuilder: (context, state) {
                      final source = MusicSource.tryFromCode(
                        state.pathParameters['source'] ?? '',
                      );
                      final id = state.pathParameters['id'] ?? '';
                      return _containerTransformPage(
                        context,
                        key: state.pageKey,
                        extra: state.extra,
                        child: _shellPageContent(
                          state,
                          child: OnlinePlaylistDetailPage(
                            source: source == null || source == MusicSource.all
                                ? MusicSource.kw
                                : source,
                            playlistId: id,
                            summary: _routePayload<PlaylistSummary>(
                              state.extra,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  for (final kind in [
                    OnlineCollectionKind.artist,
                    OnlineCollectionKind.album,
                  ])
                    GoRoute(
                      path:
                          '/discover/${kind == OnlineCollectionKind.artist ? 'artists' : 'albums'}/:source/:id',
                      pageBuilder: (context, state) => _containerTransformPage(
                        context,
                        key: state.pageKey,
                        extra: state.extra,
                        child: _shellPageContent(
                          state,
                          child: OnlinePlaylistDetailPage(
                            source: MusicSource.fromCode(
                              state.pathParameters['source'] ?? '',
                            ),
                            playlistId: state.pathParameters['id'] ?? '',
                            kind: kind,
                            summary: _routePayload<PlaylistSummary>(
                              state.extra,
                            ),
                          ),
                        ),
                      ),
                    ),
                  GoRoute(
                    path: '/discover/playlists/:source',
                    pageBuilder: (context, state) {
                      final source = MusicSource.tryFromCode(
                        state.pathParameters['source'] ?? '',
                      );
                      return _fadeThroughPage(
                        context,
                        key: state.pageKey,
                        extra: state.extra,
                        child: _shellPageContent(
                          state,
                          child: FeaturedPlaylistsPage(
                            source: source == null || source == MusicSource.all
                                ? MusicSource.kw
                                : source,
                          ),
                        ),
                      );
                    },
                  ),
                  GoRoute(
                    path: '/discover/leaderboards/:source',
                    pageBuilder: (context, state) {
                      final source = MusicSource.tryFromCode(
                        state.pathParameters['source'] ?? '',
                      );
                      return _fadeThroughPage(
                        context,
                        key: state.pageKey,
                        extra: state.extra,
                        child: _shellPageContent(
                          state,
                          child: LeaderboardsPage(
                            source: source == null || source == MusicSource.all
                                ? MusicSource.kw
                                : source,
                          ),
                        ),
                      );
                    },
                  ),
                  GoRoute(
                    path: '/discover/leaderboards/:source/:id',
                    pageBuilder: (context, state) {
                      final source = MusicSource.tryFromCode(
                        state.pathParameters['source'] ?? '',
                      );
                      final resolvedSource =
                          source == null || source == MusicSource.all
                          ? MusicSource.kw
                          : source;
                      final id = state.pathParameters['id'] ?? '';
                      final board = _routePayload<LeaderboardSummary>(
                        state.extra,
                      );
                      return _containerTransformPage(
                        context,
                        key: state.pageKey,
                        extra: state.extra,
                        child: _shellPageContent(
                          state,
                          child: OnlinePlaylistDetailPage(
                            source: resolvedSource,
                            playlistId: id,
                            kind: OnlineCollectionKind.leaderboard,
                            summary: board == null
                                ? null
                                : PlaylistSummary(
                                    id: board.boardId,
                                    name: board.name,
                                    source: board.source,
                                    coverUrl: board.coverUrl,
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
              StatefulShellBranch(
                initialLocation: '/songs',
                observers: [FocusRestoringObserver()],
                routes: [
                  // 下载历史已并入设置页：三级页 `/settings/download-history`。
                  GoRoute(
                    path: '/history',
                    redirect: (_, _) => '/settings/download-history',
                  ),
                  GoRoute(
                    path: '/downloads',
                    redirect: (_, _) => '/settings/download-history',
                  ),
                  GoRoute(
                    path: '/songs',
                    pageBuilder: (context, state) => NoTransitionPage(
                      child: _shellPageContent(state, child: const SongsPage()),
                    ),
                  ),
                  GoRoute(
                    path: '/songs/search',
                    pageBuilder: (context, state) => NoTransitionPage(
                      child: _shellPageContent(
                        state,
                        child: const SongsPage(searchMode: true),
                      ),
                    ),
                  ),
                  GoRoute(
                    path: '/playlists',
                    pageBuilder: (context, state) => NoTransitionPage(
                      child: _shellPageContent(
                        state,
                        child: const PlaylistManagementPage(),
                      ),
                    ),
                  ),
                  GoRoute(
                    path: '/playlists/import',
                    pageBuilder: (context, state) => NoTransitionPage(
                      child: _shellPageContent(
                        state,
                        child: const OnlinePlaylistImportPage(),
                      ),
                    ),
                  ),
                  GoRoute(
                    path: '/playlists/:id',
                    pageBuilder: (context, state) => NoTransitionPage(
                      child: _shellPageContent(
                        state,
                        child: PlaylistDetailPage(
                          playlistId: state.pathParameters['id'] ?? '',
                          returnLocation: state.uri.toString(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                initialLocation: '/settings',
                observers: [FocusRestoringObserver()],
                routes: [
                  GoRoute(
                    path: '/settings',
                    pageBuilder: (context, state) => SettingsRoutePage(
                      key: state.pageKey,
                      origin: state.extra is SettingsContainerOrigin
                          ? state.extra as SettingsContainerOrigin
                          : null,
                      isRoot: true,
                      child: _shellPageContent(
                        state,
                        child: const SettingsPage(),
                      ),
                    ),
                    routes: [
                      for (final section in SettingsSection.values)
                        GoRoute(
                          path: section.name,
                          pageBuilder: (context, state) => SettingsRoutePage(
                            key: state.pageKey,
                            origin: state.extra is SettingsContainerOrigin
                                ? state.extra as SettingsContainerOrigin
                                : null,
                            child: _shellPageContent(
                              state,
                              child: SettingsPage(section: section),
                            ),
                          ),
                        ),
                      GoRoute(
                        path: 'localMusic',
                        redirect: (_, _) => SettingsSection.downloads.location,
                      ),
                      GoRoute(
                        path: 'sources',
                        pageBuilder: (context, state) => SettingsRoutePage(
                          key: state.pageKey,
                          origin: state.extra is SettingsContainerOrigin
                              ? state.extra as SettingsContainerOrigin
                              : null,
                          child: _shellPageContent(
                            state,
                            child: const MusicSourcePage(),
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'lan-import',
                        pageBuilder: (context, state) => SettingsRoutePage(
                          key: state.pageKey,
                          origin: state.extra is SettingsContainerOrigin
                              ? state.extra as SettingsContainerOrigin
                              : null,
                          child: _shellPageContent(
                            state,
                            child: const LanImportPage(),
                          ),
                        ),
                      ),
                      // 下载历史：设置在「权限与下载」下的三级页面。
                      GoRoute(
                        path: 'download-history',
                        pageBuilder: (context, state) => SettingsRoutePage(
                          key: state.pageKey,
                          origin: state.extra is SettingsContainerOrigin
                              ? state.extra as SettingsContainerOrigin
                              : null,
                          child: _shellPageContent(
                            state,
                            child: const DownloadHistoryPage(),
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'equalizer',
                        pageBuilder: (context, state) => SettingsRoutePage(
                          key: state.pageKey,
                          origin: state.extra is SettingsContainerOrigin
                              ? state.extra as SettingsContainerOrigin
                              : null,
                          child: _shellPageContent(
                            state,
                            child: const EqualizerPage(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: '/debug',
                    pageBuilder: (context, state) => SettingsRoutePage(
                      key: state.pageKey,
                      origin: state.extra is SettingsContainerOrigin
                          ? state.extra as SettingsContainerOrigin
                          : null,
                      child: _shellPageContent(
                        state,
                        child: const DebugLogPage(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/player',
            // The player overlays all three retained tab navigators.
            pageBuilder: (context, state) => CustomTransitionPage<void>(
              name: '/player',
              opaque: false,
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              transitionsBuilder: (_, animation, secondaryAnimation, child) =>
                  child,
              child: const _PlayerRouteBackdrop(),
            ),
          ),
        ],
      ),
    ],
  );
}

Widget _shellPageContent(GoRouterState state, {required Widget child}) {
  return ShellPageFrame(
    location: state.matchedLocation,
    playlistBackLocation: _playlistBackLocationFromUri(state.uri),
    child: ShellPageStorage(child: child),
  );
}

/// Keeps branch navigators alive while giving bottom-tab changes Prism UI's
/// restrained fade and scale handoff. Scroll positions, nested routes and
/// editor state therefore survive a tab switch.
/// 遥控器焦点记忆：push 当帧记住当时的焦点，pop 后一帧还回去。
/// 从发现页点进榜单/歌单详情再返回，焦点回到进入前的那张卡。
class FocusRestoringObserver extends NavigatorObserver {
  final _remembered = <Route<dynamic>, FocusNode?>{};

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // 播放页返回有专门的焦点规则（回到迷你播放器播放/暂停键），
    // 不能按普通详情页恢复成进入播放页前的那个控件。
    if (route.settings.name == '/player') return;
    _remembered[route] = FocusManager.instance.primaryFocus;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _restore(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _remembered.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _remembered.remove(oldRoute);
    if (newRoute != null) {
      _remembered[newRoute] = FocusManager.instance.primaryFocus;
    }
  }

  void _restore(Route<dynamic> route) {
    final node = _remembered.remove(route);
    if (node == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 节点可能随旧页面销毁；还挂载时用带确认的重试，跨过返回转场，
      // 直到焦点真正稳定回到该节点（只试两帧在长转场页面会丢焦点）。
      if (node.context == null) return;
      requestFocusUntilFocused(
        node,
        maxTries: 60,
        interval: const Duration(milliseconds: 100),
      );
    });
  }
}

class _PrismBranchContainer extends StatelessWidget {
  const _PrismBranchContainer({
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    // 左右滑动切页期间由 TabSwipeArea 的整页位移负责过渡：这里必须瞬时
    // 到位，否则被推入的页面是半透明的，回弹时来源页也还在淡入。
    return ValueListenableBuilder<bool>(
      valueListenable: tabSwipeMotionOverride,
      builder: (context, swipeDriving, _) {
        final duration = reduceMotion || swipeDriving
            ? Duration.zero
            : AppMotion.medium;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var index = 0; index < children.length; index++)
              AnimatedOpacity(
                opacity: index == currentIndex ? 1 : 0,
                duration: duration,
                curve: AppMotion.emphasized,
                child: AnimatedScale(
                  scale: index == currentIndex ? 1 : 0.985,
                  duration: duration,
                  curve: AppMotion.emphasized,
                  child: IgnorePointer(
                    ignoring: index != currentIndex,
                    child: TickerMode(
                      enabled: index == currentIndex,
                      child: children[index],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PlayerRouteBackdrop extends StatelessWidget {
  const _PlayerRouteBackdrop();
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) PlayerPullScope.maybeOf(context)?.onClose();
    },
    child: const SizedBox.shrink(),
  );
}

/// 发现详情：Heroine 的单层封面弹簧飞行，页面只做淡入/淡出。
/// 起点继续用于识别卡片入口、重置首次滚动；切回 tab 时不触发飞行。
CustomTransitionPage<void> _containerTransformPage(
  BuildContext context, {
  required LocalKey key,
  required Object? extra,
  required Widget child,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final origin = extra is ContainerTransformExtra ? extra.origin : null;
  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: reduceMotion || extra is ShellTabSwitch
        ? Duration.zero
        : AppMotion.containerTransformDuration,
    reverseTransitionDuration: reduceMotion
        ? Duration.zero
        : AppMotion.containerTransformDuration,
    transitionsBuilder: (_, animation, _, child) => SkippableExitTransition(
      animation: animation,
      skipExit: _leavesDiscovery,
      child: ContainerTransformTransition(
        animation: animation,
        origin: origin,
        springHero: true,
        enableFlight: !reduceMotion && extra is! ShellTabSwitch,
        child: child,
      ),
    ),
    child: AdaptivePageBackdrop(child: child),
  );
}

/// 发现页「查看全部」→ 排行榜列表：整页淡入并轻微上浮，返回时淡出；从别的
/// tab 切回（[ShellTabSwitch]）时直接出现。
/// AppShell 对发现区各路由之间不做切换动画，这里的过渡是唯一的。
CustomTransitionPage<void> _fadeThroughPage(
  BuildContext context, {
  required LocalKey key,
  required Object? extra,
  required Widget child,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: reduceMotion || extra is ShellTabSwitch
        ? Duration.zero
        : AppMotion.medium,
    reverseTransitionDuration: reduceMotion ? Duration.zero : AppMotion.short,
    transitionsBuilder: (_, animation, _, child) {
      final eased = animation.drive(CurveTween(curve: AppMotion.emphasized));
      return SkippableExitTransition(
        animation: animation,
        skipExit: _leavesDiscovery,
        child: FadeTransition(
          opacity: eased,
          child: SlideTransition(
            position: eased.drive(
              Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero),
            ),
            child: child,
          ),
        ),
      );
    },
    child: AdaptivePageBackdrop(child: child),
  );
}

/// 发现区页面退场时，新位置已不在发现区（切到了别的 tab）：这是整体替换
/// 而不是返回，直接隐藏，不播放收回动画——新 tab 由 AppShell 自己过渡。
/// 系统返回键 pop 时 GoRouter 尚未更新位置，仍在发现区，照常收回。
bool _leavesDiscovery(BuildContext context) {
  final location = GoRouter.of(context).routerDelegate.currentConfiguration;
  return !isDiscoveryLocation(location.uri.path);
}

/// 路由 extra 既可能是裸的业务对象，也可能包在 [ContainerTransformExtra] 里。
T? _routePayload<T extends Object>(Object? extra) {
  return switch (extra) {
    T payload => payload,
    ContainerTransformExtra(payload: T payload) => payload,
    _ => null,
  };
}

String _playerReturnLocationFromExtra(Object? extra) {
  if (extra is String && isPlayerReturnLocation(extra)) return extra;
  return '/songs';
}

String _playlistBackLocationFromUri(Uri uri) {
  // 歌单管理已改为列表页上的悬浮窗口，不再是独立路由页面；
  // 从管理入口进入的详情/导入页返回时直接回列表页。
  if (uri.path == '/playlists/import') return '/songs';
  if (uri.path.startsWith('/playlists/') &&
      uri.queryParameters['from'] == 'manage') {
    return '/songs';
  }
  return '/songs';
}
