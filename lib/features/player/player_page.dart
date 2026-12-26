import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/device/device_profile.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/discovery_focus.dart';
import '../../theme/app_motion.dart';
import '../shell/player_pull_scope.dart';
import '../shell/player_transition.dart';
import 'player_controller.dart';
import 'widgets/album_cluster.dart';
import 'widgets/immersive_background.dart';
import 'widgets/lyrics_panel.dart';
import 'widgets/player_layout.dart';
import 'widgets/player_track_heading.dart';
import 'widgets/top_chrome_row.dart';
import 'widgets/transport_bar.dart';
import '../../theme/app_typography.dart';

class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({
    super.key,
    required this.returnLocation,
    required this.progress,
    required this.active,
    required this.onDismissRequested,
  });

  final String returnLocation;

  /// Shell-owned reveal progress: 0 is the capsule, 1 is the full player.
  /// Background and controls follow separate phases of this same progress.
  final Animation<double> progress;

  /// True only while `/player` is the active route. The page stays mounted
  /// below that (during a pull, or parked at progress 0), so anything with
  /// side effects outside the page — error toasts, hit testing — must be
  /// gated on this.
  final bool active;

  /// Asks the shell to slide the page away and navigate to [target], or to
  /// the remembered return location when omitted.
  final void Function([String? target]) onDismissRequested;

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  @override
  Widget build(BuildContext context) {
    // Watch only what decides the page skeleton. `position` ticks every few
    // frames while playing; keeping it out of this watch stops the cover,
    // title and background from rebuilding on every tick.
    final showEmpty = ref.watch(
      playerControllerProvider.select((s) => s.track == null && !s.loading),
    );

    ref.listen<PlayerState>(playerControllerProvider, (prev, next) {
      // The page outlives the route, so without this guard a playback error
      // would raise a snack bar over whatever page the user is actually on.
      if (!widget.active) return;
      final error = next.error;
      if (error != null && error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error), duration: const Duration(seconds: 3)),
        );
      }
    });

    // Back handling and pop scoping live in AppShell: this subtree is a
    // sibling of the route content rather than the route itself, so a
    // PopScope here would register against the shell's own ModalRoute.
    // 横屏宽屏布局已在内容上左右各留 40（与发现页一致）；
    // 不再叠加横屏刘海/挖孔的安全区横向内边距，避免左边距变成「安全区 + 40」。
    final wideLayout = CarDisplayLayout.wideOf(context);
    final chrome = _PlayerFocusAutoHide(
      active: widget.active,
      child: SafeArea(
        key: const ValueKey('player-chrome'),
        left: !wideLayout,
        right: !wideLayout,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                if (!wideLayout) const TopChromeRow(),
                Expanded(
                  child: showEmpty
                      ? const _EmptyPlayer()
                      : const _NowPlayingBody(),
                ),
              ],
            ),
            // 横屏：设置按钮回到屏幕右上角（旧版位置与样式），不挤占正文高度。
            if (wideLayout)
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: TopChromeRow(wideOverlay: true),
              ),
          ],
        ),
      ),
    );
    final page = IgnorePointer(
      ignoring: !widget.active,
      child: Scaffold(
        key: PlayerTransitionScope.maybeOf(context)?.pageKey,
        backgroundColor: Colors.transparent,
        // The layer is pinned to the full screen height; the keyboard must
        // never resize the player surface.
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              key: const ValueKey('player-backdrop'),
              child: FadeTransition(
                opacity: widget.progress.drive(const PlayerPhase(0, 0.12)),
                child: RepaintBoundary(
                  child: ImmersiveBackground(revealProgress: widget.progress),
                ),
              ),
            ),
            FadeTransition(
              opacity: widget.progress.drive(const PlayerPhase(0.33, 0.86)),
              child: chrome,
            ),
          ],
        ),
      ),
    );
    return page;
  }
}

class _NowPlayingBody extends ConsumerStatefulWidget {
  const _NowPlayingBody();

  @override
  ConsumerState<_NowPlayingBody> createState() => _NowPlayingBodyState();
}

class _NowPlayingBodyState extends ConsumerState<_NowPlayingBody> {
  late final PageController _pageController;
  int? _compactPagerPointer;
  Offset _compactPagerPointerDelta = Offset.zero;
  bool _compactPagerHorizontalDrag = false;
  bool _compactPagerScrolling = false;

  bool get _compactPagerMoving =>
      _compactPagerHorizontalDrag || _compactPagerScrolling;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _openLyricsPage() {
    if (!_pageController.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(1);
      return;
    }
    _pageController.animateToPage(
      1,
      duration: AppMotion.long,
      curve: AppMotion.emphasized,
    );
  }

  bool _handleCompactPagerScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      // Shared artwork lives above the pager, so return it before scrolling
      // to let the page's movement and clipping apply immediately.
      PlayerTransitionScope.maybeOf(context)?.cancelCoverFlight();
      if (notification.dragDetails == null) {
        _setCompactPagerScrolling(true);
      }
    } else if (notification is ScrollEndNotification) {
      _setCompactPagerScrolling(false);
    }
    return false;
  }

  void _handleCompactPagerPointerDown(PointerDownEvent event) {
    if (_compactPagerPointer != null) return;
    _compactPagerPointer = event.pointer;
    _compactPagerPointerDelta = Offset.zero;
  }

  void _handleCompactPagerPointerMove(PointerMoveEvent event) {
    if (_compactPagerPointer != event.pointer || _compactPagerHorizontalDrag) {
      return;
    }
    _compactPagerPointerDelta += event.delta;
    if (_compactPagerPointerDelta.dx.abs() >= 4 &&
        _compactPagerPointerDelta.dx.abs() >
            _compactPagerPointerDelta.dy.abs()) {
      _setCompactPagerHorizontalDrag(true);
    }
  }

  void _handleCompactPagerPointerEnd(PointerEvent event) {
    if (_compactPagerPointer != event.pointer) return;
    _compactPagerPointer = null;
    _compactPagerPointerDelta = Offset.zero;
    if (_compactPagerHorizontalDrag && _pageController.hasClients) {
      final page = _pageController.page;
      _compactPagerScrolling =
          page != null && (page - page.roundToDouble()).abs() > 0.001;
    }
    _setCompactPagerHorizontalDrag(false);
  }

  void _setCompactPagerHorizontalDrag(bool value) {
    if (_compactPagerHorizontalDrag == value) return;
    if (value) PlayerTransitionScope.maybeOf(context)?.cancelCoverFlight();
    final wasMoving = _compactPagerMoving;
    _compactPagerHorizontalDrag = value;
    if (wasMoving != _compactPagerMoving) setState(() {});
  }

  void _setCompactPagerScrolling(bool value) {
    if (_compactPagerScrolling == value) return;
    final wasMoving = _compactPagerMoving;
    _compactPagerScrolling = value;
    if (wasMoving != _compactPagerMoving) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // 横屏（手机/平板/车机/电视一律）使用宽屏（原车机/Pad）播放样式。
    final carPadModeEnabled = CarDisplayLayout.wideOf(context);
    if (carPadModeEnabled) {
      // 所有设备横屏统一沿用手机横屏方案：歌名/歌手与专辑图在
      // 「页面顶部 → 进度条上方」的可用高度里自适应分配：
      // 标题块下方不再贴死顶部（按屏高留出安全呼吸区），专辑图在标题与
      // 控制栏之间的剩余空间垂直居中，电视大屏上不会出现歌名顶到屏幕
      // 上沿、专辑图却沉在底部的失衡布局。
      return Padding(
        key: const ValueKey('player-wide-layout'),
        padding: const EdgeInsets.fromLTRB(
          playerWideOuterInset,
          8,
          playerWideOuterInset,
          6,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final headingTopGap = (constraints.maxHeight * 0.08)
                .clamp(24.0, 96.0)
                .toDouble();
            return Stack(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 10,
                      child: Column(
                        children: [
                          SizedBox(height: headingTopGap),
                          // 横屏：歌名/歌手与专辑图中心点居中对齐放在专辑图正上方。
                          const PlayerPullHandle(
                            child: PlayerTrackHeading(wide: true),
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: const KeyedSubtree(
                              key: ValueKey('player-wide-album'),
                              child: AlbumPage(wide: true),
                            ),
                          ),
                          const SizedBox(height: 14),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: playerWideTransportMaxWidth,
                            ),
                            child: const TransportBar(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: playerWideColumnGap),
                    const Expanded(
                      flex: 11,
                      child: KeyedSubtree(
                        key: ValueKey('player-wide-lyrics'),
                        child: LyricsPanel(),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      );
    }

    // Keep the lyrics' horizontal inset inside each row so text starts at the
    // same position as the progress track, including the slider's own inset.
    // Keep all text and controls aligned to the same insets.
    const outerInset = playerCompactOuterInset;
    final contentInset =
        playerCompactOuterInset + playerContentInset - outerInset;
    return Padding(
      padding: EdgeInsets.fromLTRB(outerInset, 4, outerInset, 14),
      child: Column(
        children: [
          Expanded(
            child: NotificationListener<OverscrollIndicatorNotification>(
              key: const ValueKey('player-compact-pager-edge-guard'),
              onNotification: (notification) {
                if (notification.depth == 0) {
                  notification.disallowIndicator();
                }
                return false;
              },
              child: Listener(
                key: const ValueKey('player-compact-pager-pointer-guard'),
                behavior: HitTestBehavior.translucent,
                onPointerDown: _handleCompactPagerPointerDown,
                onPointerMove: _handleCompactPagerPointerMove,
                onPointerUp: _handleCompactPagerPointerEnd,
                onPointerCancel: _handleCompactPagerPointerEnd,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _handleCompactPagerScroll,
                  child: PageView(
                    key: const ValueKey('player-compact-pager'),
                    controller: _pageController,
                    clipBehavior: Clip.hardEdge,
                    children: [
                      ClipRect(
                        key: const ValueKey('player-compact-album-clip'),
                        clipBehavior: Clip.hardEdge,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: playerContentInset,
                          ),
                          child: AlbumPage(onOpenLyrics: _openLyricsPage),
                        ),
                      ),
                      ClipRect(
                        key: const ValueKey('player-compact-lyrics-clip'),
                        clipBehavior: Clip.hardEdge,
                        child: LyricsPanel(
                          edgeFadeEnabled: !_compactPagerMoving,
                          horizontalPadding:
                              contentInset + playerProgressTrackInset,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: contentInset),
            child: const TransportBar(),
          ),
        ],
      ),
    );
  }
}

class _EmptyPlayer extends StatelessWidget {
  const _EmptyPlayer();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.music_note_rounded,
              size: 56,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Text(
              '没有正在播放的歌曲哦',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 电视播放页：焦点在播放器控件上 5 秒没有变化就自动失焦（焦点框消失）；
/// 隐藏后按方向键或确认键，焦点重新落到「下一曲」按钮上。
class _PlayerFocusAutoHide extends StatefulWidget {
  const _PlayerFocusAutoHide({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_PlayerFocusAutoHide> createState() => _PlayerFocusAutoHideState();
}

class _PlayerFocusAutoHideState extends State<_PlayerFocusAutoHide> {
  static const Duration _hideDelay = Duration(seconds: 5);

  /// 播放器页面内所有可聚焦控件的焦点位名称（进度条 / 底部一行按钮 /
  /// 竖屏顶栏按钮与专辑图）。焦点不在这些节点上时不启动自动隐藏。
  static const List<String> _playerControlKeys = [
    playerProgressFocusKey,
    playerAlbumCoverFocusKey,
    playerCoverActionsFocusKey,
    playerPlaybackModeFocusKey,
    playerPreviousFocusKey,
    playerPlayFocusKey,
    playerNextFocusKey,
    playerQueueFocusKey,
  ];

  Timer? _hideTimer;
  bool _hidden = false;
  bool _isTv = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_handleFocusChanged);
    FocusManager.instance.addEarlyKeyEventHandler(_handleEarlyKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
  }

  @override
  void didUpdateWidget(_PlayerFocusAutoHide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    _hidden = false;
    if (widget.active) {
      _restartForCurrentFocus();
    } else {
      _cancelTimer();
    }
  }

  @override
  void dispose() {
    _cancelTimer();
    FocusManager.instance.removeListener(_handleFocusChanged);
    FocusManager.instance.removeEarlyKeyEventHandler(_handleEarlyKey);
    super.dispose();
  }

  void _cancelTimer() {
    _hideTimer?.cancel();
    _hideTimer = null;
  }

  bool _isPlayerControl(FocusNode? node) {
    if (node == null) return false;
    for (final key in _playerControlKeys) {
      final bound = PlayerFocusRelay.node(key);
      if (bound != null && identical(bound, node)) return true;
    }
    return false;
  }

  void _restartForCurrentFocus() {
    _cancelTimer();
    if (!_isTv || !widget.active) return;
    if (!_isPlayerControl(FocusManager.instance.primaryFocus)) return;
    _hidden = false;
    _hideTimer = Timer(_hideDelay, _hideFocus);
  }

  void _handleFocusChanged() {
    if (!mounted) return;
    if (!_isTv || !widget.active) {
      _cancelTimer();
      return;
    }
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus is FocusScopeNode) {
      // 焦点已从控件上消失（自动隐藏、转场清理、页面重建等）：
      // 停下隐藏计时并进入待恢复状态，下一次方向键固定回到播放/暂停键。
      _cancelTimer();
      _hidden = true;
      return;
    }
    if (!_isPlayerControl(focus)) {
      // 焦点进到弹层/其它页面（如歌曲选项、播放列表弹层）：不自动隐藏。
      _cancelTimer();
      _hidden = false;
      return;
    }
    _restartForCurrentFocus();
  }

  void _hideFocus() {
    _hideTimer = null;
    if (!mounted || !_isTv || !widget.active) return;
    final focus = FocusManager.instance.primaryFocus;
    if (!_isPlayerControl(focus)) return;
    focus!.unfocus();
    // unfocus 会同步触发焦点变化回调，因此在之后才标记「已隐藏」。
    _hidden = true;
  }

  KeyEventResult _handleEarlyKey(KeyEvent event) {
    if (!_isTv || !widget.active) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final isNavKey =
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    if (!isNavKey) return KeyEventResult.ignored;
    // 除了自动隐藏计时触发的失焦，还要兜住任何原因导致的「当前没有任何
    // 真实控件持有焦点」（primaryFocus 为空或只剩 FocusScopeNode）。
    // 此时点击/长按遥控方向键不交给默认寻焦，固定把焦点送回播放/暂停键。
    final focus = FocusManager.instance.primaryFocus;
    final focusLost = _hidden || focus == null || focus is FocusScopeNode;
    if (!focusLost) return KeyEventResult.ignored;
    _hidden = false;
    PlayerFocusRelay.focusWhenReady(playerPlayFocusKey, maxTries: 30);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
