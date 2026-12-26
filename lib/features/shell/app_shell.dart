import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/device/device_profile.dart';
import '../../core/services/screen_awake_service.dart';
import '../../core/ui/app_corner.dart';
import '../../core/ui/discovery_focus.dart';
import '../../core/ui/focusable_tap.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/storage/settings_store.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/widgets/app_glass_surface.dart';
import '../../core/ui/widgets/header_control_style.dart';
import '../../core/ui/cover_image_source.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_typography.dart';
import '../discovery/widgets/discovery_spotlight_mini_player.dart';
import '../player/player_page.dart';
import '../player/widgets/player_control_color.dart';
import '../player/widgets/spinning_cover_art.dart';
import '../player/player_controller.dart';
import '../player/widgets/playback_queue_sheet.dart';
import '../playlists/playlist_detail_toolbar_state.dart';
import '../playlists/widgets/playlist_detail_landscape_header.dart';
import '../search/search_controller.dart';
import '../songs/songs_toolbar_state.dart';
import '../settings/settings_section.dart';
import 'player_pull_scope.dart';
import 'player_transition.dart';
import 'shell_bottom_area.dart';
import 'adaptive_app_background.dart';
import 'shell_route_utils.dart';
import 'shell_toolbar_visibility.dart';
import 'tab_location_memory.dart';
import 'widgets/bottom_toolbar.dart';
import 'widgets/player_surface_clipper.dart';
import 'widgets/toolbar_metrics.dart';
import 'widgets/portrait_top_nav.dart';
import 'widgets/tab_swipe_area.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.child,
    required this.location,
    required this.routeLocation,
    required this.playerReturnLocation,
    required this.playlistBackLocation,
  });

  final Widget child;
  final String location;
  final String routeLocation;
  final String playerReturnLocation;
  final String playlistBackLocation;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  String _playerReturnLocation = '/songs';
  late final AnimationController _toolbarRevealController;

  /// Player reveal progress: 0 parks the player layer below the screen, 1
  /// seats it. This is the single source of truth for entering, leaving and
  /// dragging the player — the page itself never animates.
  late final AnimationController _pull;
  late final PlayerPullGestures _pullGestures;

  /// Mounted lazily on first pull and never torn down again, so the player
  /// layer's expensive first build only ever runs once.
  bool _playerLayerMounted = false;
  bool _pullActive = false;
  late final AnimationController _coverRotation;
  late final PlayerTransition _transition;
  int _pullGeneration = 0;
  double? _settleTarget;
  bool _settledExpanded = false;

  /// 兜底：关闭回落动画理应很快结束；若因任何原因停在接近 0 的进度上，
  /// 超时后强制归零并卸载播放层，避免盖住横屏左侧迷你播放器。
  Timer? _settleWatchdog;
  bool _closedCleanupScheduled = false;
  bool _stuckRouteEscapeScheduled = false;

  /// 进度不超过它且无拖动/展开归属时，视为「停在收起端」的异常残留：
  /// 白色播放表面不绘制，并触发收尾。
  static const double _stuckProgress = 0.002;

  /// 最近一次由展开流程发起的 /player push 所属的 generation：
  /// 若它落地时 generation 已经变化（被关闭/重新拖动取代），就是过期 push。
  int? _pendingOpenGeneration;
  bool _dragFromPlayer = false;
  double _dragStartProgress = 0;

  /// 返回键退出确认：居中横向两个胶囊按键（取消退出 / 确认退出）。
  bool _exitConfirmVisible = false;
  bool _exitConfirmSubmitting = false;
  FocusNode? _exitConfirmReturnFocus;
  final FocusNode _exitCancelFocus = FocusNode(debugLabel: 'exit-cancel');
  final FocusNode _exitConfirmFocus = FocusNode(debugLabel: 'exit-confirm');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);
    FocusManager.instance.addListener(_onGlobalFocusChange);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointerEvent);
    _toolbarRevealController = AnimationController(
      vsync: this,
      value: 1,
      duration: AppMotion.medium,
    );
    final startsOnPlayer = widget.location == '/player';
    _settledExpanded = startsOnPlayer;
    _pull = AnimationController(
      vsync: this,
      value: startsOnPlayer ? 1 : 0,
      duration: AppMotion.medium,
    );
    _pull.addStatusListener(_handlePullStatus);
    _playerLayerMounted = startsOnPlayer;
    _playerReturnLocation = normalizedPlayerReturnLocation(
      startsOnPlayer ? widget.playerReturnLocation : widget.routeLocation,
      '/songs',
    );
    _coverRotation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );
    _transition = PlayerTransition(progress: _pull, rotation: _coverRotation);
    _syncCoverRotation();
    // Built once: the tear-offs below are stable across builds, so dependents
    // of PlayerPullScope never rebuild.
    _pullGestures = PlayerPullGestures(
      onWarm: _handlePullWarm,
      onStart: _handlePullStart,
      onUpdate: _handlePullUpdate,
      onEnd: _handlePullEnd,
      onCancel: _handlePullCancel,
      onOpen: _handleOpenPlayer,
      onClose: _dismissPlayer,
    );
    _rememberTabLocation();
    if (startsOnPlayer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _requestPlayerDefaultFocus();
      });
    }
  }

  /// 电视端播放页打开后：默认焦点落在「播放/暂停」按钮上。
  void _requestPlayerDefaultFocus() {
    if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return;
    PlayerFocusRelay.focusWhenReady(playerPlayFocusKey);
  }

  void _syncCoverRotation() {
    final rotate =
        ref.read(playerControllerProvider).playing &&
        !ref.read(settingsProvider).squareAlbumCoverEnabled;
    if (rotate) {
      if (!_coverRotation.isAnimating) _coverRotation.repeat();
    } else {
      _coverRotation.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    if (_keepScreenAwake) {
      _keepScreenAwake = false;
      unawaited(ScreenAwakeService.setEnabled(false));
    }
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onHardwareKeyEvent);
    FocusManager.instance.removeListener(_onGlobalFocusChange);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _onGlobalPointerEvent,
    );
    _autoPlayerTimer?.cancel();
    _settleWatchdog?.cancel();
    _exitCancelFocus.dispose();
    _exitConfirmFocus.dispose();
    _toolbarRevealController.dispose();
    _transition.dispose();
    _coverRotation.dispose();
    _pull.dispose();
    super.dispose();
  }

  /// 电视端退到后台（回桌面/切到其它应用）：立刻暂停播放，避免后台继续响。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused) return;
    if (!mounted) return;
    if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return;
    final playing = ref.read(playerControllerProvider).playing;
    if (!playing) return;
    unawaited(ref.read(playerControllerProvider.notifier).pause());
  }

  /// 遥控器/键盘按键：任何按键都算「有操作」，重置自动进入播放器计时。
  bool _onHardwareKeyEvent(KeyEvent event) {
    _armAutoPlayerTimer();
    if (event is! KeyDownEvent) return false;
    if (!mounted) return false;
    if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) return false;
    final key = event.logicalKey;
    // 遥控器菜单键：任意界面都弹出「播放列表」弹窗。
    if (key == LogicalKeyboardKey.contextMenu) {
      unawaited(showPlaybackQueueSheet(context));
      return true;
    }
    // 部分遥控器把返回键作为按键事件上报：走统一的返回逻辑。
    if (key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.browserBack) {
      unawaited(_handleBackButton(fromHardwareKey: true));
      return true;
    }
    return false;
  }

  /// 进入输入框之前的焦点节点：输入框里按返回键时把焦点送回这里。
  FocusNode? _focusBeforeTextField;

  /// 横屏左侧迷你播放器：记录进入它之前的内容焦点，以及当前焦点是否
  /// 仍在迷你播放器内。右键返回时不依赖几何寻焦，优先回到这里记录的节点。
  FocusNode? _lastRailEntryContentFocus;
  bool _focusWasInRail = false;

  /// 返回键同一时间只允许处理一次：遥控器按键事件与系统返回回调重叠时，
  /// 避免一次物理返回被拆成多级页面连续退出。
  bool _backHandlerBusy = false;

  /// 部分电视遥控器一次物理返回会同时上报硬件按键事件和系统返回回调，
  /// 两者相隔可能超过一帧。记录上一次返回的来源与时间，跨来源且间隔很短
  /// 的第二次直接吞掉，避免刚把焦点送回导航条就立刻弹出退出确认抢走焦点。
  bool? _lastBackFromHardwareKey;
  DateTime? _lastBackAt;

  /// 焦点移动（遥控器方向键换焦点、点击等）：同样重置计时；
  /// 同时记录进入输入框前最后停留的普通控件焦点。
  void _onGlobalFocusChange() {
    _armAutoPlayerTimer();
    final node = FocusManager.instance.primaryFocus;
    if (node != null && node.context != null) {
      if (isRailMiniPlayerFocusNode(node)) {
        if (!_focusWasInRail) {
          final previous = _lastRailEntryContentFocus;
          if (previous != null) {
            rememberRailMiniPlayerReturnFocus(previous);
          }
        }
        _focusWasInRail = true;
      } else {
        _focusWasInRail = false;
        if (widget.location != '/player' &&
            !isPortraitNavFocusNode(node) &&
            node is! FocusScopeNode &&
            isUsableContentFocusNode(node)) {
          _lastRailEntryContentFocus = node;
        }
      }
    }
    if (node == null || node.context == null) return;
    if (_nodeInsideTextField(node)) return;
    _focusBeforeTextField = node;
  }

  bool _nodeInsideTextField(FocusNode node) {
    final focusContext = node.context;
    if (focusContext == null) return false;
    if (focusContext.widget is EditableText) return true;
    var found = false;
    focusContext.visitAncestorElements((element) {
      if (element.widget is EditableText) {
        found = true;
        return false;
      }
      return true;
    });
    return found;
  }

  /// 逐帧把焦点还给输入框之前的节点（等搜索界面收起/路由返回稳定）。
  void _restoreFocusBeforeTextField(FocusNode? target) {
    if (target == null) return;
    var tries = 0;
    void attempt() {
      if (!mounted) return;
      if (target.context == null) return;
      if (!target.hasFocus) target.requestFocus();
      if (target.hasFocus) return;
      tries++;
      if (tries < 30) {
        WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
        WidgetsBinding.instance.scheduleFrame();
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routeLocation != widget.routeLocation) {
      _rememberTabLocation();
      _armAutoPlayerTimer();
    }
    if (oldWidget.location != widget.location) {
      _clearExitConfirmState();
      _armAutoPlayerTimer();
      // 电视：从胶囊确认「设置」切到设置页的那一帧，强制把焦点固定到
      // 一级设置第一项，直到真正获得焦点为止（避免偶发丢回发现页）。
      if (widget.location == '/settings' &&
          settingsCapsuleFocusPending &&
          DeviceKindScope.maybeOf(context) == DeviceKind.tv) {
        settingsCapsuleFocusPending = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || widget.location != '/settings') return;
          PlayerFocusRelay.focusWhenReady(
            settingsFirstRowFocusKey,
            maxTries: 90,
          );
        });
      }
      // Keep the bottom controls fully revealed when the route shell changes.
      if (!_pullActive && _pull.value == 0) {
        _toolbarRevealController.value = 1;
      }
      if (widget.location == '/player') {
        _playerReturnLocation = normalizedPlayerReturnLocation(
          widget.playerReturnLocation,
          oldWidget.routeLocation,
        );
        final stalePush =
            _pendingOpenGeneration != null &&
            _pendingOpenGeneration != _pullGeneration;
        _pendingOpenGeneration = null;
        if (stalePush) {
          // 已被关闭/重新拖动取代的展开请求迟到落地：保持当前去向，把这条
          // 陈旧路由弹掉，不再重新展开。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted ||
                widget.location != '/player' ||
                _pullActive ||
                _settleTarget == 1) {
              return;
            }
            _leavePlayerRoute(null);
          });
        } else {
          _playerLayerMounted = true;
          if (_settleTarget == 0) {
            // 正在关闭时又出现了 /player 路由：保持关闭并弹掉这条路由。
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted ||
                  widget.location != '/player' ||
                  _settleTarget != 0 ||
                  _pullActive) {
                return;
              }
              _leavePlayerRoute(null);
            });
          } else if (_pull.value < 1 && _settleTarget != 1 && !_pullActive) {
            _commitPull();
          }
        }
      } else {
        if (oldWidget.location == '/player') {
          _settledExpanded = false;
          // Closing releases the route immediately. Its visual tail remains
          // in this shell and must not be snapped away by the route update.
          if (_settleTarget != 0) {
            final directClose = _settleTarget == null;
            _pullGeneration++;
            _settleTarget = null;
            _settleWatchdog?.cancel();
            _settleWatchdog = null;
            _pull.stop();
            _pull.value = 0;
            if (directClose) _playerLayerMounted = false;
            _animateToolbarTo(1);
          }
        } else if (_settleTarget != 0) {
          _playerReturnLocation = normalizedPlayerReturnLocation(
            widget.location,
            _playerReturnLocation,
          );
        }
      }
      if (widget.location == '/songs/search') {
        FocusManager.instance.primaryFocus?.unfocus();
      } else {
        _releaseRouteFocus();
      }
      if (widget.location == '/player') {
        _requestPlayerDefaultFocus();
      }
    }
  }

  double get _pullExtent => _transition.travel;

  String get _contentLocation => widget.location == '/player'
      ? Uri.parse(_playerReturnLocation).path
      : widget.location;

  void _handlePullWarm() {
    if (_settleTarget == 0) return;
    _transition.capture();
    if (!_playerLayerMounted) setState(() => _playerLayerMounted = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _transition.capture();
    });
  }

  void _handleOpenPlayer() {
    _releaseRouteFocus();
    _handlePullWarm();
    _pullActive = false;
    _commitPull();
  }

  void _handlePullStart({bool fromPlayer = false}) {
    // A released dismiss belongs to the underlying page. Only an explicit
    // new pull on the capsule may open the player again during its tail.
    if (fromPlayer && _settleTarget == 0) return;
    _pullGeneration++;
    _settleTarget = null;
    _pendingOpenGeneration = null;
    _settleWatchdog?.cancel();
    _settleWatchdog = null;
    _pull.stop();
    _handlePullWarm();
    _pullActive = true;
    _dragFromPlayer = fromPlayer;
    _dragStartProgress = _pull.value;
    _toolbarRevealController.stop();
    _releaseRouteFocus();
  }

  void _handlePullUpdate(double dy) {
    if (!_pullActive || dy == 0) return;
    _pull.value = (_pull.value - dy / _pullExtent).clamp(0.0, 1.0);
  }

  void _handlePullEnd(double velocityDy) {
    if (!_pullActive) return;
    _pullActive = false;
    final reveal = PlayerMotion.shouldExpand(
      progress: _pull.value,
      travel: _pullExtent,
      velocityY: velocityDy,
      wasExpanded: _settledExpanded,
      fromPlayer: _dragFromPlayer,
      startProgress: _dragStartProgress,
    );
    if (reveal) {
      _commitPull(velocityDy: velocityDy);
    } else {
      _settleClosed(velocityDy: velocityDy);
    }
  }

  void _handlePullCancel() {
    if (!_pullActive) return;
    _pullActive = false;
    if (_settledExpanded) {
      _commitPull();
    } else {
      _settleClosed();
    }
  }

  Future<void> _commitPull({double velocityDy = 0}) async {
    final generation = ++_pullGeneration;
    _settleTarget = 1;
    _settleWatchdog?.cancel();
    _settleWatchdog = null;
    if (!_playerLayerMounted) setState(() => _playerLayerMounted = true);
    // 展开兜底：动画若因任何异常没有推进，回到收起态而不是停在 0 进度。
    _settleWatchdog = Timer(const Duration(milliseconds: 1600), () {
      _settleWatchdog = null;
      if (!mounted || generation != _pullGeneration) return;
      if (_settleTarget != 1 || _pullActive) return;
      if (_settledExpanded || _pull.value > 0.999) return;
      if (_pull.isAnimating) return;
      _finishClosedPlayer();
    });
    try {
      // Lay out the real destination before the first visible shared-cover frame.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || generation != _pullGeneration) return;
      _transition.capture();
      // The transparent route keeps the origin alive. Activate the controls
      // immediately instead of waiting through the spring's subpixel tail.
      if (widget.location != '/player') {
        _playerReturnLocation = widget.routeLocation;
        _pendingOpenGeneration = generation;
        unawaited(context.push<void>('/player', extra: _playerReturnLocation));
      }
      await _animatePullTo(1, velocityDy: velocityDy).orCancel;
    } on TickerCanceled {
      return;
    } on Object {
      if (mounted && generation == _pullGeneration) _finishClosedPlayer();
      return;
    }
    if (!mounted || generation != _pullGeneration) return;
    _pull.value = 1;
    _settledExpanded = true;
    _settleTarget = null;
    _settleWatchdog?.cancel();
    _settleWatchdog = null;
  }

  Future<void> _dismissPlayer([String? target]) => _settleClosed(
    destination: target,
    velocityDy: -_pull.velocity * _pullExtent,
  );

  Future<void> _settleClosed({
    String? destination,
    double velocityDy = 0,
  }) async {
    final generation = ++_pullGeneration;
    _pullActive = false;
    _settleWatchdog?.cancel();
    if (!mounted) return;
    _applyClosingState();
    try {
      _transition.capture();
    } on Object {
      // 测量失败不应中断关闭流程。
    }
    // 兜底先行：先布防 watchdog 再碰路由，这样即使路由抛错，播放层也
    // 一定会在超时后归零并卸载，而不会停在 0 进度成一块白板。
    _settleWatchdog = Timer(const Duration(milliseconds: 1400), () {
      _settleWatchdog = null;
      if (!mounted || _pullActive || _settleTarget != 0) return;
      _finishClosedPlayer();
    });
    // Remove the transparent route and its modal barrier before animating,
    // so the next pointer can scroll/click the live page immediately.
    _leavePlayerRoute(destination);
    try {
      await _animatePullTo(0, velocityDy: velocityDy).orCancel;
    } on TickerCanceled {
      if (mounted && generation == _pullGeneration) _finishClosedPlayer();
      return;
    } on Object {
      if (mounted && generation == _pullGeneration) _finishClosedPlayer();
      return;
    }
    if (!mounted || generation != _pullGeneration) return;
    _finishClosedPlayer();
  }

  /// 进入「正在关闭」状态。构建阶段误触 setState 时字段已先写入，不让异常
  /// 打断关闭流程（否则 watchdog / 回落动画都不会启动）。
  void _applyClosingState() {
    _settleTarget = 0;
    _settledExpanded = false;
    try {
      setState(() {});
    } on Object {
      // ignore: 字段已更新，下一帧照常生效。
    }
  }

  /// 离开 /player 路由。pop 可能因导航器状态（转场中、被弹层占用等）抛错，
  /// 这里统一兜底为 go，并吞掉极端情况下的二次异常；后续 post-frame 校验
  /// 会循环重试直到路由真正离开 /player。
  void _leavePlayerRoute(String? destination) {
    if (!mounted) return;
    final router = GoRouter.maybeOf(context);
    final onPlayerRoute =
        widget.location == '/player' ||
        router?.routerDelegate.currentConfiguration.uri.path == '/player';
    if (!onPlayerRoute) return;
    _pendingOpenGeneration = null;
    final fallback = destination ?? _playerReturnLocation;
    try {
      if (destination == null && router != null && router.canPop()) {
        router.pop();
      } else {
        (router ?? GoRouter.of(context)).go(fallback);
      }
    } on Object {
      try {
        (router ?? GoRouter.of(context)).go(fallback);
      } on Object {
        // 路由暂时不可用：由 post-frame 校验重试。
      }
    }
  }

  /// 结束一次关闭回落：进度归零、卸载播放层、恢复工具栏。
  /// 可重复调用；只清理「正在关闭/已无归属」的状态，不打断新的展开或拖动。
  void _finishClosedPlayer() {
    _settleWatchdog?.cancel();
    _settleWatchdog = null;
    if (!mounted) return;
    if (_pullActive) return;
    _pull.value = 0;
    if (_settleTarget == null && !_playerLayerMounted && !_settledExpanded) {
      // 状态已收敛，但路由若仍停在 /player，也要补一次离开动作。
      if (widget.location == '/player') _scheduleStuckRouteEscape();
      return;
    }
    setState(() {
      _settleTarget = null;
      _settledExpanded = false;
      _playerLayerMounted = false;
    });
    _animateToolbarTo(1);
    // 路由若因异常没有离开 /player，补一次离开动作。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.location != '/player') return;
      if (_pullActive ||
          _settleTarget != null ||
          _playerLayerMounted ||
          _settledExpanded) {
        return;
      }
      _leavePlayerRoute(null);
    });
  }

  /// 播放层已卸载、状态已收敛，但 `widget.location` 仍是 `/player`：
  /// 说明路由离开失败。每帧最多补一次 pop/go，直到路由真正离开。
  void _scheduleStuckRouteEscape() {
    if (_stuckRouteEscapeScheduled) return;
    _stuckRouteEscapeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _stuckRouteEscapeScheduled = false;
      if (!mounted || widget.location != '/player') return;
      if (_pullActive ||
          _settleTarget == 1 ||
          _playerLayerMounted ||
          _settledExpanded) {
        return;
      }
      _leavePlayerRoute(null);
    });
  }

  /// 回落动画自然结束（或进度直接落到 0）时立即收尾，不依赖 await 的恢复时机。
  void _handlePullStatus(AnimationStatus status) {
    if (_pullActive || _settleTarget != 0) return;
    if (status != AnimationStatus.completed &&
        status != AnimationStatus.dismissed) {
      return;
    }
    if (_pull.value > 0.002) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pullActive || _settleTarget != 0) return;
      if (_pull.value > 0.002) return;
      _finishClosedPlayer();
    });
  }

  /// 兜底：既不在播放页、也没有拖动/展开/关闭归属，播放层却仍挂在非零进度上
  /// （或停在关闭动画末尾 / 停在播放路由但进度为 0），下一帧强制收尾，
  /// 避免白色表面盖住迷你播放器。
  void _scheduleClosedCleanup() {
    if (_closedCleanupScheduled) return;
    _closedCleanupScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _closedCleanupScheduled = false;
      if (!mounted || _pullActive) return;
      final p = _pull.value;
      final onPlayer = widget.location == '/player';
      final orphan = !onPlayer && _settleTarget == null && p > 0.0001;
      final staleClose = !onPlayer && _settleTarget == 0 && p <= 0.01;
      final stuckOnPlayer =
          onPlayer &&
          _settleTarget != 1 &&
          !_settledExpanded &&
          p <= _stuckProgress;
      if (!orphan && !staleClose && !stuckOnPlayer) return;
      _finishClosedPlayer();
    });
  }

  TickerFuture _animatePullTo(double target, {double velocityDy = 0}) {
    if ((_pull.value - target).abs() < 1e-9 ||
        MediaQuery.disableAnimationsOf(context)) {
      _pull.value = target;
      return TickerFuture.complete();
    }
    return _pull.animateWith(
      PlayerSpringSimulation(
        _pull.value,
        target,
        -velocityDy / _pullExtent,
        distanceTolerance:
            0.01 / (MediaQuery.devicePixelRatioOf(context) * _pullExtent),
      ),
    );
  }

  /// Records the current route (full URI including query) as the last visited
  /// location of its bottom-toolbar tab, so tab taps can restore it later.
  void _rememberTabLocation() {
    final location = widget.location;
    final routeLocation = widget.routeLocation;
    // 下载历史是设置页压入的临时页面，不写入任何标签的“上次位置”，
    // 否则之后点设置/歌曲标签会直接回到下载历史。
    if (location == '/player' ||
        location == '/downloads' ||
        location == '/settings/download-history') {
      return;
    }
    final index = toolbarIndexFor(location);
    if (index == 2) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final memory = ref.read(tabLocationMemoryProvider);
      if (memory[index] == routeLocation) return;
      ref.read(tabLocationMemoryProvider.notifier).state = {
        ...memory,
        index: routeLocation,
      };
    });
  }

  /// 播放页返回后等待迷你播放器落焦的请求代次；再次按返回即取消旧请求。
  int _miniPlayFocusGeneration = 0;

  void _clearExitConfirmState() {
    _exitConfirmVisible = false;
    _exitConfirmReturnFocus = null;
  }

  void _showExitConfirm() {
    if (_exitConfirmVisible) {
      if (DeviceKindScope.maybeOf(context) == DeviceKind.tv) {
        _exitCancelFocus.requestFocus();
      }
      return;
    }
    _exitConfirmReturnFocus = FocusManager.instance.primaryFocus;
    setState(() => _exitConfirmVisible = true);
    if (DeviceKindScope.maybeOf(context) == DeviceKind.tv) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_exitConfirmVisible) return;
        requestFocusUntilFocused(
          _exitCancelFocus,
          maxTries: 30,
          interval: const Duration(milliseconds: 60),
          abortOnUserMove: true,
          isCancelled: () => !mounted || !_exitConfirmVisible,
        );
      });
    }
  }

  void _cancelExitConfirm() {
    if (!_exitConfirmVisible) return;
    final returnNode = _exitConfirmReturnFocus;
    _exitConfirmReturnFocus = null;
    if (!mounted) {
      _exitConfirmVisible = false;
      return;
    }
    setState(() => _exitConfirmVisible = false);
    if (returnNode == null || returnNode.context == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      requestFocusUntilFocused(
        returnNode,
        maxTries: 30,
        interval: const Duration(milliseconds: 60),
        abortOnUserMove: true,
      );
    });
  }

  /// 确认退出：结束音频服务、移除任务并杀掉进程，不在后台继续运行。
  Future<void> _forceExitApp() async {
    if (_exitConfirmSubmitting) return;
    _exitConfirmSubmitting = true;
    if (mounted) {
      setState(() {
        _exitConfirmVisible = false;
        _exitConfirmReturnFocus = null;
      });
    }
    try {
      if (ref.read(playerControllerProvider).playing) {
        unawaited(ref.read(playerControllerProvider.notifier).pause());
      }
    } catch (_) {}
    try {
      await _appTaskChannel
          .invokeMethod<bool>('exitApp')
          .timeout(const Duration(milliseconds: 900));
    } catch (_) {}
    try {
      await SystemNavigator.pop().timeout(const Duration(milliseconds: 300));
    } catch (_) {}
    // 兜底：原生通道不可用时也直接结束 Dart 进程，避免残留后台播放。
    exit(0);
  }

  /// 焦点送到胶囊里与当前一级页对应的那一项。
  void _focusCapsuleForCurrentPage() {
    if (widget.location == '/player') {
      capsulePlayerFocus.requestFocus();
      return;
    }
    final searchActive = ref.read(searchControllerProvider).isSearchActive;
    portraitTabFocusNode(
      portraitTabFor(location: widget.location, searchActive: searchActive),
    ).requestFocus();
  }

  /// 焦点是否落在文本输入里（搜索框）。
  bool _focusInsideTextField() {
    final node = FocusManager.instance.primaryFocus;
    return node != null && _nodeInsideTextField(node);
  }

  /// 焦点在文本框里时尽力关掉当前页的搜索；返回是否已处理。
  bool _closeSearchIfAny() {
    if (isSongsLibraryLocation(widget.location)) {
      final toolbar = ref.read(songsToolbarStateProvider);
      if (toolbar.searchMode && toolbar.onCloseSearch != null) {
        toolbar.onCloseSearch!();
        return true;
      }
    }
    if (isPlaylistDetailLocation(widget.location)) {
      final toolbar = ref.read(playlistDetailToolbarStateProvider);
      if (toolbar.searchMode && toolbar.onToggleSearch != null) {
        toolbar.onToggleSearch!();
        return true;
      }
    }
    // 光标退出，交回系统返回行为。
    FocusManager.instance.primaryFocus?.unfocus();
    return false;
  }

  Future<bool> _handleBackButton({bool fromHardwareKey = false}) async {
    final now = DateTime.now();
    final lastAt = _lastBackAt;
    if (lastAt != null &&
        _lastBackFromHardwareKey != null &&
        _lastBackFromHardwareKey != fromHardwareKey &&
        now.difference(lastAt) < const Duration(milliseconds: 350)) {
      // 同一次物理返回的另一种上报通道：吞掉并清空，下一次真实按键正常处理。
      _lastBackAt = null;
      _lastBackFromHardwareKey = null;
      return true;
    }
    if (_backHandlerBusy) return true;
    _backHandlerBusy = true;
    _lastBackFromHardwareKey = fromHardwareKey;
    _lastBackAt = now;
    try {
      return await _handleBackButtonOnce();
    } finally {
      // 释放锁放到下一帧：同一物理返回若同时以按键事件和系统返回到达，
      // 第二次会在本帧内被忽略；不同次返回之间至少有帧间隔。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _backHandlerBusy = false;
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  Future<bool> _handleBackButtonOnce() async {
    // ── 返回键优先级 ────────────────────────────────────────────────
    // 除退出确认弹窗以外的弹窗/弹层
    //   > 播放页、设置页 3 级页面、艺人/歌单/榜单/专辑详情页
    //   > 设置 2 级页面、全部歌单/全部榜单格子
    //   > 设置页、搜索页、列表页、推荐页
    //   > 退出确认弹窗
    // 每一层只消费当前最高优先级的返回，不让低层级（尤其是退出弹窗）
    // 抢走焦点或跳过当前页面的返回。

    // 1) 除退出确认弹窗以外的弹窗/弹层：永远最先关闭，不触发页面返回或退出。
    if (isPlaybackQueueSheetOpen) {
      await closePlaybackQueueSheet(context);
      return true;
    }
    final popupNavigator = _topPopupNavigator();
    if (popupNavigator != null) {
      await popupNavigator.maybePop();
      return true;
    }
    // 退出确认弹窗已经在最上层显示时，返回只取消这个弹窗。
    if (_exitConfirmVisible) {
      _cancelExitConfirm();
      return true;
    }

    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    final location = widget.location;
    _miniPlayFocusGeneration++;

    // 2) 播放页：收起播放页并把焦点送回迷你播放器播放/暂停键。
    if (location == '/player') {
      _pullActive = false;
      unawaited(_dismissPlayer());
      if (isTv) {
        _focusMiniPlayerPlayAfterPlayerClosed(_miniPlayFocusGeneration);
      }
      return true;
    }

    // Mid-pull: put the player back where it came from instead of navigating.
    if (_pullActive ||
        _settleTarget == 1 ||
        (_pull.value > 0 && _settleTarget != 0 && location != '/player')) {
      _pullActive = false;
      unawaited(_settleClosed());
      return true;
    }

    // 焦点在输入框里按返回：先退出输入框/关闭搜索界面，再把焦点送回
    // 进入输入框之前停留的那个控件上（属于当前页面的内部返回）。
    if (_focusInsideTextField()) {
      final restoreTarget = _focusBeforeTextField;
      final closed = _closeSearchIfAny();
      if (closed || restoreTarget != null) {
        _restoreFocusBeforeTextField(restoreTarget);
        return true;
      }
    }
    // 搜索/批量模式是当前页面内部状态，先收起，不落到页面/退出逻辑。
    if (isSongsLibraryLocation(location)) {
      final songsToolbar = ref.read(songsToolbarStateProvider);
      if (songsToolbar.batchMode && songsToolbar.onToggleBatch != null) {
        songsToolbar.onToggleBatch!();
        return true;
      }
      if (songsToolbar.searchMode && songsToolbar.onCloseSearch != null) {
        songsToolbar.onCloseSearch!();
        return true;
      }
    }
    if (isPlaylistDetailLocation(location)) {
      final playlistToolbar = ref.read(playlistDetailToolbarStateProvider);
      if (playlistToolbar.batchMode && playlistToolbar.onToggleBatch != null) {
        playlistToolbar.onToggleBatch!();
        return true;
      }
      if (playlistToolbar.searchMode &&
          playlistToolbar.onToggleSearch != null) {
        playlistToolbar.onToggleSearch!();
        return true;
      }
    }

    // 2) 设置 3 级页面、艺人/歌单/榜单/专辑详情页：返回上一页。
    final isThirdLevelSettings = _isSettingsThirdLevelLocation(location);
    final isDetailPage =
        _isOnlineCollectionDetailPath(location) ||
        isPlaylistDetailLocation(location);
    if (isThirdLevelSettings || isDetailPage) {
      return _navigateBackFromSubpage(isTv: isTv);
    }

    // 3) 设置 2 级页面、全部歌单格子、全部榜单格子（以及列表页子界面）：
    //    返回上一级页面/格子，焦点由路由/上一页记忆恢复。
    final isSecondLevelSettings =
        SettingsSection.fromLocation(location) != null;
    final isCollectionGrid = _isAllCollectionGridPath(location);
    final isOtherSubpage =
        location == '/playlists' ||
        location == '/playlists/import' ||
        location == '/songs/search' ||
        location == '/downloads';
    if (isSecondLevelSettings || isCollectionGrid || isOtherSubpage) {
      return _navigateBackFromSubpage(isTv: isTv);
    }

    // 4) 设置页、搜索页、列表页、推荐页（一级页面）：
    //    电视端先把焦点送回导航条对应页面按钮；焦点已经在导航条 5 个按钮上
    //    时，才进入最后一级——退出确认弹窗。
    if (isTv && _isTopLevelMenuLocation(location)) {
      if (isPortraitNavFocusNode(FocusManager.instance.primaryFocus)) {
        _showExitConfirm();
      } else {
        final searchActive = ref.read(searchControllerProvider).isSearchActive;
        portraitTabFocusNode(
          portraitTabFor(location: location, searchActive: searchActive),
        ).requestFocus();
      }
      return true;
    }

    // 非电视端 / 其它路由兜底，保持原有行为。
    final navigator = Navigator.of(context, rootNavigator: true);
    if (navigator.canPop()) {
      await navigator.maybePop();
      return true;
    }
    _releaseRouteFocus();
    if (_isTopLevelMenuLocation(location)) {
      _showExitConfirm();
    } else if (location == '/downloads') {
      context.go(ref.read(downloadsBackLocationProvider));
    } else if (location == '/songs/search') {
      context.go('/songs');
    } else if (context.canPop()) {
      context.pop();
    } else if (isDiscoveryLocation(location) && location != '/') {
      context.go('/');
    } else if (isPlaylistLocation(location)) {
      context.go(widget.playlistBackLocation);
    } else if (!isTv) {
      _showExitConfirm();
    }
    return true;
  }

  /// 返回上一级页面：设置子页返回父设置页，详情页/全部歌单/全部榜单等
  /// 返回上一页并把焦点交回进入前的控件。
  Future<bool> _navigateBackFromSubpage({required bool isTv}) async {
    _releaseRouteFocus();
    final location = widget.location;
    final settingsParent = settingsParentLocation(location);
    if (settingsParent != null) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(settingsParent);
      }
      // 无论 pop 还是 go，都在电视端显式把焦点送回上一级页面对应的格子：
      // 下载历史 → 权限与下载页的「下载历史」格子；
      // 权限与下载等设置二级页 → 设置页对应的分类格子（如「权限与下载」）。
      final section = SettingsSection.fromLocation(location);
      final relayKey = switch (location) {
        '/settings/download-history' => 'settings-download-history-entry',
        '/settings/lan-import' => 'music-source-import-scan',
        _ when section != null =>
          section == SettingsSection.appearance
              ? settingsFirstRowFocusKey
              : 'settings-section-${section.name}',
        _ => null,
      };
      if (isTv && relayKey != null) {
        PlayerFocusRelay.focusWhenReadyUntil(
          relayKey,
          maxTries: 80,
          isCancelled: () => !mounted,
        );
      }
    } else if (location == '/downloads') {
      context.go(ref.read(downloadsBackLocationProvider));
    } else if (location == '/songs/search') {
      context.go('/songs');
    } else if (context.canPop()) {
      context.pop();
    } else if (isDiscoveryLocation(location) && location != '/') {
      context.go('/');
    } else if (isPlaylistLocation(location)) {
      context.go(widget.playlistBackLocation);
    }
    return true;
  }

  /// 顶层弹层导航：根 Navigator 或分支 Navigator 顶层是弹窗/PopupRoute 时返回它。
  NavigatorState? _topPopupNavigator() {
    final root = Navigator.of(context, rootNavigator: true);
    var rootHasPopup = false;
    root.popUntil((route) {
      rootHasPopup = route is PopupRoute || route.willHandlePopInternally;
      return true; // 只检查最顶层路由，不真正弹出。
    });
    if (rootHasPopup) return root;
    return _nestedPopupNavigator();
  }

  bool _isSettingsThirdLevelLocation(String path) {
    return path == '/settings/sources' ||
        path == '/settings/lan-import' ||
        path == '/settings/download-history' ||
        path == '/settings/equalizer' ||
        path == '/debug';
  }

  /// 在线详情页：/discover/{playlists|artists|albums|leaderboards}/:source/:id
  bool _isOnlineCollectionDetailPath(String path) {
    final segments = Uri.tryParse(path)?.pathSegments ?? const <String>[];
    if (segments.length != 4 || segments.first != 'discover') return false;
    return segments[1] == 'playlists' ||
        segments[1] == 'artists' ||
        segments[1] == 'albums' ||
        segments[1] == 'leaderboards';
  }

  /// 全部歌单 / 全部榜单格子页：/discover/{playlists|leaderboards}/:source
  bool _isAllCollectionGridPath(String path) {
    final segments = Uri.tryParse(path)?.pathSegments ?? const <String>[];
    if (segments.length != 3 || segments.first != 'discover') return false;
    return segments[1] == 'playlists' || segments[1] == 'leaderboards';
  }

  NavigatorState? _nestedPopupNavigator() {
    RouteMatchBase match = GoRouter.of(
      context,
    ).routerDelegate.currentConfiguration.matches.last;
    // Sheets and menus belong to the navigator that opened them, including
    // retained tab navigators. Inspect outer overlays before inner ones.
    while (match is ShellRouteMatch) {
      final navigator = match.navigatorKey.currentState;
      if (navigator == null ||
          ModalRoute.of(navigator.context)?.isCurrent == false) {
        break;
      }
      var hasPopup = false;
      navigator.popUntil((route) {
        hasPopup = route is PopupRoute || route.willHandlePopInternally;
        return true; // Inspect the top route without popping a page.
      });
      if (hasPopup) return navigator;
      match = match.matches.last;
    }
    return null;
  }

  void _releaseRouteFocus() {
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
    });
  }

  void _animateToolbarTo(double target) {
    if (_pullActive) return;
    if ((_toolbarRevealController.value - target).abs() < 0.001) {
      _toolbarRevealController.value = target;
      return;
    }
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _toolbarRevealController.value = target;
      return;
    }
    final remaining = (_toolbarRevealController.value - target).abs();
    _toolbarRevealController.animateTo(
      target,
      duration: Duration(milliseconds: (140 + 180 * remaining).round()),
      curve: AppMotion.emphasized,
    );
  }

  Timer? _autoPlayerTimer;
  bool _autoPlayerNavigationPending = false;
  bool _keepScreenAwake = false;

  void _syncKeepScreenAwake(bool enabled) {
    if (_keepScreenAwake == enabled) return;
    _keepScreenAwake = enabled;
    unawaited(ScreenAwakeService.setEnabled(enabled));
  }

  /// 全局指针事件：任何页面的点击都会重置自动进入播放器的计时。
  void _onGlobalPointerEvent(PointerEvent event) {
    if (event is PointerDownEvent ||
        event is PointerMoveEvent ||
        event is PointerUpEvent ||
        event is PointerCancelEvent ||
        event is PointerScrollEvent ||
        event is PointerPanZoomUpdateEvent) {
      _armAutoPlayerTimer();
    }
  }

  /// 任意页面无操作 N 秒后自动进入播放页（设置 → 搜索与播放）。
  void _armAutoPlayerTimer() {
    _autoPlayerTimer?.cancel();
    _autoPlayerTimer = null;
    final seconds = ref.read(settingsProvider).autoOpenPlayerSeconds;
    if (seconds <= 0) return;
    _autoPlayerTimer = Timer(
      Duration(seconds: seconds),
      () => unawaited(_enterPlayerIfIdle()),
    );
  }

  Future<void> _enterPlayerIfIdle() async {
    if (!mounted || _autoPlayerNavigationPending) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final location = router.routerDelegate.currentConfiguration.uri.path;
    if (location == '/player') {
      _armAutoPlayerTimer();
      return;
    }
    // 没有正在播放/暂停的歌曲时不跳，避免空白播放页。
    if (ref.read(playerControllerProvider).track == null) {
      _armAutoPlayerTimer();
      return;
    }
    _autoPlayerNavigationPending = true;
    try {
      // 不能直接 router.push('/player')：播放层是壳层懒挂载的，
      // 直接压路由会被 _scheduleStuckRouteEscape 当成残留路由立即弹回。
      // 走与点击/上拉一致的标准入口，先挂载播放层、展开动画并压栈。
      _handleOpenPlayer();
      for (var i = 0; i < 40 && mounted; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (widget.location == '/player') break;
      }
    } finally {
      _autoPlayerNavigationPending = false;
      if (mounted) _armAutoPlayerTimer();
    }
  }

  /// 播放页返回后把焦点送到左侧迷你播放器的播放/暂停按键。
  /// 若返回页没有左侧迷你播放器（如非横屏布局），退回顶部导航对应按钮。
  void _focusMiniPlayerPlayAfterPlayerClosed(int generation) {
    var tries = 0;
    var settledTries = 0;
    bool cancelled() => !mounted || generation != _miniPlayFocusGeneration;
    void attempt() {
      if (cancelled()) return;
      if (widget.location != '/player') {
        if (railMiniPlayFocus.context != null) {
          requestFocusUntilFocused(
            railMiniPlayFocus,
            maxTries: 60,
            interval: const Duration(milliseconds: 100),
            isCancelled: cancelled,
          );
          return;
        }
        settledTries += 1;
        if (settledTries >= 20) {
          _focusCapsuleForCurrentPage();
          return;
        }
      }
      tries += 1;
      if (tries < 80) {
        Future<void>.delayed(const Duration(milliseconds: 50), attempt);
      }
    }

    attempt();
  }

  /// 一级页面（推荐 / 列表 / 搜索 / 设置）当前对应的顶部导航项；
  /// 其它页面（详情/子页等）返回 null。
  PortraitTab? _levelOneTab() {
    final location = widget.location;
    if (location == '/') {
      final searchActive = ref.read(searchControllerProvider).isSearchActive;
      return searchActive ? PortraitTab.search : PortraitTab.discovery;
    }
    if (location == '/songs') return PortraitTab.songs;
    if (location == '/settings') return PortraitTab.settings;
    return null;
  }

  /// 壳层焦点拦截（仅电视端）：
  /// - 一级页面内容区按上键且无法继续向上走时，焦点回到导航条对应页面按钮；
  /// - 横屏启用左侧迷你播放器时，从右侧内容区按左键进入迷你播放器，
  ///   默认落在专辑图上（详情页「播放全部」先到同排返回键，再按左键到专辑图）。
  KeyEventResult _handleShellFocusKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      final tab = _levelOneTab();
      if (tab == null) return KeyEventResult.ignored;
      final before = FocusManager.instance.primaryFocus;
      if (before == null || isPortraitNavFocusNode(before)) {
        return KeyEventResult.ignored;
      }
      before.focusInDirection(TraversalDirection.up);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final now = FocusManager.instance.primaryFocus;
        final movedInContent =
            now != null &&
            !identical(now, before) &&
            !isPortraitNavFocusNode(now);
        if (!movedInContent) {
          portraitTabFocusNode(tab).requestFocus();
        }
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight &&
        _landscapeRailActiveFor(widget.location)) {
      final before = FocusManager.instance.primaryFocus;
      // 上一首/暂停两枚按钮的右键在按钮行内向右移动；
      // 下一首按钮与专辑封面一致，右键原路返回右侧内容区
      // （进度条右键用于快进，不会走到这里）。
      if (identical(before, railMiniPrevFocus)) {
        railMiniPlayFocus.requestFocus();
        return KeyEventResult.handled;
      }
      if (identical(before, railMiniPlayFocus)) {
        railMiniNextFocus.requestFocus();
        return KeyEventResult.handled;
      }
      if (isRailMiniPlayerFocusNode(before)) {
        returnToRailMiniPlayerReturnFocus(
          fallback: _lastRailEntryContentFocus,
          extraFallbacks: _railReturnFallbackFocuses(),
        );
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.arrowLeft &&
        _landscapeRailActiveFor(widget.location)) {
      final before = FocusManager.instance.primaryFocus;
      if (before != null &&
          before is! FocusScopeNode &&
          !isRailMiniPlayerFocusNode(before) &&
          !isPortraitNavFocusNode(before) &&
          isUsableContentFocusNode(before)) {
        final contentLeft = landscapeRailContentLeft(context);
        final beforeRect = _focusGlobalRect(before);
        // 右内容区最左列（首列格子、首列圆形按钮等）按左键直接进入
        // 迷你播放器专辑图，避免方向键遍历误跳到导航条或其它控件。
        // 阈值取半个网格列宽：即使内容被居中限宽，首列卡片也在阈值内，
        // 而第二列起始位置一定超过阈值。
        final firstColumnRightEdge =
            contentLeft + landscapeGridCellWidth(context) * 0.5;
        if (beforeRect != null && beforeRect.left <= firstColumnRightEdge) {
          // 详情页顶部行（圆形返回 + 播放全部 + 收藏）整体位于内容区最左侧：
          // 先按几何向左走一步，若落在同一行左侧的内容控件（如「播放全部」
          // 左边的圆形返回键）上就保留；只有左边确实没有内容控件时才进入
          // 左侧迷你播放器专辑图，避免返回键的焦点被迷你播放器截走。
          before.focusInDirection(TraversalDirection.left);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final now = FocusManager.instance.primaryFocus;
            final nowRect = _focusGlobalRect(now);
            final movedToSameRowContent =
                now != null &&
                !identical(now, before) &&
                !isRailMiniPlayerFocusNode(now) &&
                !isPortraitNavFocusNode(now) &&
                isUsableContentFocusNode(now) &&
                nowRect != null &&
                nowRect.left < beforeRect.left - 0.5 &&
                (nowRect.center.dy - beforeRect.center.dy).abs() <= 32;
            if (!movedToSameRowContent) {
              rememberRailMiniPlayerReturnFocus(before);
              railMiniCoverFocus.requestFocus();
            }
          });
          return KeyEventResult.handled;
        }
        before.focusInDirection(TraversalDirection.left);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final now = FocusManager.instance.primaryFocus;
          final nowRect = _focusGlobalRect(now);
          final leftContentArea =
              nowRect == null || nowRect.left < contentLeft - 2;
          if (now == null ||
              identical(now, before) ||
              isRailMiniPlayerFocusNode(now) ||
              isPortraitNavFocusNode(now) ||
              leftContentArea ||
              !isUsableContentFocusNode(now)) {
            rememberRailMiniPlayerReturnFocus(before);
            railMiniCoverFocus.requestFocus();
          }
        });
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Rect? _focusGlobalRect(FocusNode? node) {
    final renderObject = node?.context?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  /// 进入迷你播放器时没能记录到内容焦点（例如从播放页返回后直接落焦）时，
  /// 按当前一级页面给出稳定的可见内容兜底焦点。
  List<FocusNode?> _railReturnFallbackFocuses() {
    final location = widget.location;
    if (location == '/') {
      final searchActive = ref.read(searchControllerProvider).isSearchActive;
      if (searchActive) {
        return [
          PlayerFocusRelay.node(searchFieldFocusKey),
          discoverySearchFocus,
        ];
      }
      return [
        discoveryFirstLeaderboardFocus,
        discoveryLeaderboardAllFocus,
        discoveryPlaylistAllFocus,
        discoveryFirstPlaylistFocus,
      ];
    }
    if (location == '/songs' || location == '/songs/search') {
      return [songsPlaylistSwitchFocus, songsFirstRowPlayFocus];
    }
    if (location == '/settings') {
      return [
        PlayerFocusRelay.node(settingsFirstRowFocusKey),
        settingsFirstFocus,
      ];
    }
    return const <FocusNode?>[];
  }

  @override
  Widget build(BuildContext context) {
    // 设置里的“自动进入播放器时间”变化后立即按新秒数重新计时。
    ref.listen<int>(
      settingsProvider.select((settings) => settings.autoOpenPlayerSeconds),
      (previous, next) => _armAutoPlayerTimer(),
    );
    if (_autoPlayerTimer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _autoPlayerTimer == null) _armAutoPlayerTimer();
      });
    }
    // Keep artwork sampling tied to song selection, including before the
    // lazily mounted player is first opened. Listening also retains its result.
    ref.listen(playerArtworkColorsProvider, (_, _) {});
    final contentLocation = _contentLocation;
    final contentRoute = widget.location == '/player'
        ? _playerReturnLocation
        : widget.routeLocation;
    final viewport = MediaQuery.sizeOf(context);
    _transition.devicePixelRatio = View.of(context).devicePixelRatio;
    if (_transition.viewport != viewport) {
      _transition.viewport = viewport;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _transition.capture(refreshSource: true);
      });
    }
    _transition.bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    ref.listen(
      playerControllerProvider.select((s) => s.playing),
      (_, _) => _syncCoverRotation(),
    );
    // 电视端：只要有歌曲在播放就保持屏幕常亮，暂停/退出后恢复。
    final isTvDevice = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    final isPlayingNow = ref.watch(
      playerControllerProvider.select((s) => s.playing),
    );
    _syncKeepScreenAwake(isTvDevice && isPlayingNow);
    ref.listen(
      settingsProvider.select((s) => s.squareAlbumCoverEnabled),
      (_, _) => _syncCoverRotation(),
    );
    final pageBackground = Theme.of(context).scaffoldBackgroundColor;
    final isPlayer = widget.location == '/player';
    if (ref.read(adaptiveBackgroundObscuredProvider) != isPlayer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(adaptiveBackgroundObscuredProvider.notifier).state =
              isPlayer;
        }
      });
    }
    final toolbarTravelExtent = _bottomToolbarTravelExtent(context);
    final landscapeRailContent = _landscapeRailActiveFor(contentLocation);

    ref.listen<bool>(shellToolbarVisibleProvider, (previous, next) {
      if (next && previous == false) _animateToolbarTo(1);
    });
    ref.listen<SongsToolbarState>(songsToolbarStateProvider, (previous, next) {
      if (!isSongsLibraryLocation(contentLocation)) return;
      if (next.batchMode) {
        _toolbarRevealController.stop(canceled: false);
      } else if (previous?.batchMode == true) {
        _animateToolbarTo(1);
      }
    });
    ref.listen<PlaylistDetailToolbarState>(playlistDetailToolbarStateProvider, (
      previous,
      next,
    ) {
      if (!isPlaylistDetailLocation(contentLocation)) return;
      if (next.batchMode) {
        _toolbarRevealController.stop(canceled: false);
      } else if (previous?.batchMode == true) {
        _animateToolbarTo(1);
      }
    });

    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        _armAutoPlayerTimer();
        return false;
      },
      child: BackButtonListener(
        onBackButtonPressed: _handleBackButton,
        child: PlayerTransitionScope(
          transition: _transition,
          child: PlayerPullScope(
            gestures: _pullGestures,
            child: ShellBottomArea(
              child: LandscapeRailScope(
                active: landscapeRailContent,
                child: Scaffold(
                  extendBody: true,
                  resizeToAvoidBottomInset: true,
                  backgroundColor: pageBackground,
                  body: Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: _handleShellFocusKey,
                    child: Stack(
                      key: _transition.rootKey,
                      // Every child carries an explicit key so element matching never
                      // falls back to list position. The player layer slot below appears
                      // and disappears, and without keys that index shift would rebuild
                      // the toolbar subtree — killing any in-flight drag recognizer.
                      children: [
                        Positioned.fill(
                          key: const ValueKey('shell-content'),
                          child: ColoredBox(
                            color: pageBackground,
                            // Keep the outer navigator mounted across tab changes;
                            // its StatefulShellRoute owns the retained branch stacks.
                            child: RepaintBoundary(
                              child: ClipRect(
                                // 竖屏：四个主页面（搜索/推荐/列表/设置）支持
                                // 全屏左右滑动切换，新页面从对应方向推入。
                                child: TabSwipeArea(
                                  location: contentLocation,
                                  routeLocation: contentRoute,
                                  child: widget.child,
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 竖屏：导航条（平台 + 搜索/推荐/列表/设置）是悬浮在四个
                        // 主页面上方的固定容器，不随页面切换或滚动移动。
                        //
                        // 播放页打开时导航条仍然挂载在播放页图层下方：下滑退出时
                        // 播放页表面收缩，导航条随之上移显现，直到播放页完全打开
                        // 才被不透明表面完全盖住（此前在退出过程中会整块消失）。
                        if (topTextNavEnabled(context) &&
                            _showsPortraitTopNav(contentLocation))
                          Positioned(
                            key: const ValueKey('shell-top-nav'),
                            left: 0,
                            right: 0,
                            top: 0,
                            child: AnimatedBuilder(
                              animation: _pull,
                              child: PortraitTopNavBar(
                                location: contentLocation,
                                routeLocation: contentRoute,
                                backgroundColor: shellPageBackgroundForLocation(
                                  context,
                                  contentLocation,
                                ),
                              ),
                              builder: (context, child) {
                                final covered = isPlayer || _pull.value > 0.001;
                                return IgnorePointer(
                                  ignoring: covered,
                                  child: ExcludeFocus(
                                    excluding: covered,
                                    child: child!,
                                  ),
                                );
                              },
                            ),
                          ),
                        if (landscapeRailContent)
                          Positioned(
                            key: const ValueKey('shell-landscape-player'),
                            left: landscapeRailMargin,
                            top:
                                MediaQuery.viewPaddingOf(context).top +
                                portraitContentTopExtent,
                            bottom:
                                12 + MediaQuery.viewPaddingOf(context).bottom,
                            width: landscapeRailWidth(context),
                            // 与竖屏底部迷你播放器一致：上滑同样驱动播放页
                            // 展开/收起过渡，而不只能点击打开。
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onVerticalDragStart: (_) =>
                                  _pullGestures.onStart(),
                              onVerticalDragUpdate: (details) =>
                                  _pullGestures.onUpdate(details.delta.dy),
                              onVerticalDragEnd: (details) => _pullGestures
                                  .onEnd(details.velocity.pixelsPerSecond.dy),
                              onVerticalDragCancel: _pullGestures.onCancel,
                              child: const DiscoverySpotlightMiniPlayer(),
                            ),
                          ),
                        _buildPlayerLayer(isPlayer),
                        Positioned(
                          key: const ValueKey('shell-toolbar'),
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: AnimatedBuilder(
                            animation: _pull,
                            builder: (context, child) {
                              final blocked =
                                  _pull.value > 0 &&
                                  !(_settleTarget == 0 && _pull.value < 0.2);
                              return IgnorePointer(
                                ignoring: blocked,
                                child: ExcludeSemantics(
                                  excluding: blocked,
                                  child: child!,
                                ),
                              );
                            },
                            child: BottomToolbar(
                              location: contentLocation,
                              routeLocation: contentRoute,
                              reveal: _toolbarRevealController,
                              travelExtent: toolbarTravelExtent,
                            ),
                          ),
                        ),
                        _buildSharedCoverLayer(),
                        _buildExitConfirmOverlay(context),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 顶部导航条在四个主页面和全部设置子页面常驻显示；
  /// 横屏下全部歌单、全部榜单、歌单详情、榜单详情也与推荐页一致显示导航条。
  bool _showsPortraitTopNav(String location) {
    final path = Uri.tryParse(location)?.path ?? location;
    if (path == '/' ||
        path == '/songs' ||
        path == '/settings' ||
        isSettingsSubLocation(path)) {
      return true;
    }
    // 全部歌单、全部榜单、歌单/榜单/艺人/专辑详情页竖屏也常驻顶部导航条
    // （与横屏详情页同一方案）。
    if (path == '/discover/playlists' || path == '/discover/leaderboards') {
      return true;
    }
    return isLandscapeRailDiscoveryLocation(path);
  }

  /// 横屏推荐、列表、设置及设置下所有二级/三级页启用左侧固定竖向迷你播放器。
  bool _landscapeRailActiveFor(String location) {
    return MediaQuery.orientationOf(context) == Orientation.landscape &&
        isLandscapeRailLocation(location);
  }

  Widget _buildPlayerLayer(bool isPlayer) {
    if (!_playerLayerMounted) {
      // 播放层已卸载但路由仍停在 /player：持续尝试把路由带离，避免残留。
      if (isPlayer) _scheduleStuckRouteEscape();
      return const Positioned(
        key: ValueKey('shell-player'),
        left: 0,
        top: 0,
        width: 0,
        height: 0,
        child: SizedBox.shrink(),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Positioned(
      key: const ValueKey('shell-player'),
      left: 0,
      right: 0,
      top: 0,
      height: MediaQuery.sizeOf(context).height,
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: AnimatedBuilder(
          animation: _transition,
          child: PlayerPage(
            returnLocation: _playerReturnLocation,
            progress: _pull,
            active: isPlayer,
            onDismissRequested: _dismissPlayer,
          ),
          builder: (context, child) {
            final p = _pull.value;
            // 无拖动、未展开且进度停在收起端：不论路由在哪，都不允许把
            // 0 进度的白色表面画在迷你播放器上。
            final parked =
                !_pullActive && !_settledExpanded && p <= _stuckProgress;
            final orphan =
                !isPlayer &&
                !_pullActive &&
                _settleTarget == null &&
                p > 0.0001;
            final staleClose =
                !isPlayer && !_pullActive && _settleTarget == 0 && p <= 0.01;
            final stuckOnPlayer = isPlayer && parked && _settleTarget != 1;
            if (orphan || staleClose || stuckOnPlayer) {
              _scheduleClosedCleanup();
            }
            final visible =
                !parked &&
                (isPlayer || (p > _stuckProgress && !orphan && !staleClose));
            final interactive = visible && _settleTarget != 0;
            return IgnorePointer(
              ignoring: !interactive,
              child: ExcludeSemantics(
                excluding: !interactive,
                child: TickerMode(
                  enabled: visible,
                  child: Opacity(
                    opacity: visible ? 1 : 0,
                    child: PlayerPullHandle(
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.none,
                        children: [
                          ClipPath(
                            key: const ValueKey('player-surface-clip'),
                            clipBehavior: p == 1 ? Clip.none : Clip.antiAlias,
                            clipper: PlayerSurfaceClipper(
                              _transition.surface,
                              _transition.screenCorners.curve,
                              _transition.cornerBlend,
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                // 收起过程中表面已缩到迷你播放器尺寸时，不再盖白色底：
                                // 让下面的迷你播放器（歌名/歌手/歌词/按键）直接露出来，
                                // 否则会看到一块圆角白板。随 p 变大再淡入白底。
                                Opacity(
                                  opacity: PlayerMotion.interval(p, 0.02, 0.16),
                                  child: ColoredBox(
                                    color: scheme.brightness == Brightness.light
                                        ? scheme.surfaceBright
                                        : scheme.surfaceContainerHigh,
                                  ),
                                ),
                                Transform.translate(
                                  key: const ValueKey('player-exit-slide'),
                                  offset: Offset(0, (1 - p) * _pullExtent),
                                  child: child,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildExitConfirmOverlay(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dialogBackground =
        Theme.of(context).dialogTheme.backgroundColor ??
        scheme.surfaceContainerHigh;
    final visible = _exitConfirmVisible;
    return Positioned.fill(
      key: const ValueKey('shell-exit-confirm'),
      child: IgnorePointer(
        ignoring: !visible,
        child: ExcludeFocus(
          excluding: !visible,
          child: ExcludeSemantics(
            excluding: !visible,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: AppMotion.short,
              curve: AppMotion.emphasized,
              child: AnimatedScale(
                scale: visible ? 1 : 0.86,
                duration: AppMotion.short,
                curve: AppMotion.emphasized,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  child: Center(
                    child: Container(
                      // 两个按钮整体背后的圆角矩形底框：上下左右统一留 30dp。
                      padding: const EdgeInsets.all(30),
                      decoration: BoxDecoration(
                        color: dialogBackground,
                        borderRadius: BorderRadius.circular(appRectRadius),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ExitConfirmCapsule(
                            label: '取消退出',
                            focusNode: _exitCancelFocus,
                            otherFocusNode: _exitConfirmFocus,
                            backgroundColor: capsuleControlFill(context),
                            foregroundColor: scheme.onSurface,
                            border: miniPlayerSurfaceBorder(context),
                            onTap: _cancelExitConfirm,
                          ),
                          const SizedBox(width: 20),
                          _ExitConfirmCapsule(
                            label: '确认退出',
                            focusNode: _exitConfirmFocus,
                            otherFocusNode: _exitCancelFocus,
                            backgroundColor: scheme.error.withValues(
                              alpha: kAppControlSurfaceOpacity,
                            ),
                            foregroundColor: scheme.onError,
                            onTap: () => unawaited(_forceExitApp()),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSharedCoverLayer() {
    final square = ref.watch(
      settingsProvider.select((s) => s.squareAlbumCoverEnabled),
    );
    final track = ref.watch(playerControllerProvider.select((s) => s.track));
    final scheme = Theme.of(context).colorScheme;
    // Paint above the returning capsule background. This overlay never owns
    // input, even while the cover overlaps an interactive part of the page.
    return Positioned.fill(
      key: const ValueKey('shell-shared-cover'),
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _transition,
            child: RotationTransition(
              turns: square
                  ? const AlwaysStoppedAnimation<double>(0)
                  : _coverRotation,
              child: RepaintBoundary(
                child: PlayerArtworkImage(
                  url: CoverImageSource.normalizeUrl(
                    track?.coverUrl,
                    size: 700,
                  ),
                  bytes: track?.coverBytes,
                  placeholder: ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: const Center(child: Icon(Icons.album_rounded)),
                  ),
                ),
              ),
            ),
            builder: (context, child) {
              final flight = track == null ? null : _transition.coverRect;
              final destination = _transition.fullCover;
              final visible = flight != null && destination != null;
              final artworkRect = destination ?? Rect.zero;
              final scale = visible && artworkRect.width > 0
                  ? flight.width / artworkRect.width
                  : 1.0;
              // 飞行封面是按飞行矩形对满尺寸画面做等比缩放绘制，圆角要换算
              // 回满尺寸坐标系才能保证屏幕上始终等于 appRectRadius——与
              // 迷你播放器、全屏播放页的专辑图圆角完全一致，起止两端无跳变。
              final clipRadius = scale > 0 && artworkRect.width > 0
                  ? math.min(appRectRadius / scale, artworkRect.width / 2)
                  : 0.0;
              return Stack(
                children: [
                  // Keep this image subscribed between flights so it retains
                  // the same ready artwork as the mini and full player covers.
                  Positioned.fromRect(
                    rect: artworkRect,
                    child: Offstage(
                      offstage: !visible,
                      child: TickerMode(
                        enabled: true,
                        child: Transform.translate(
                          offset: visible
                              ? flight.topLeft - artworkRect.topLeft
                              : Offset.zero,
                          child: Transform.scale(
                            scale: visible
                                ? flight.width / artworkRect.width
                                : 1,
                            alignment: Alignment.topLeft,
                            child: RepaintBoundary(
                              key: const ValueKey('player-shared-cover'),
                              child: square
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        clipRadius,
                                      ),
                                      child: child,
                                    )
                                  : ClipOval(child: child),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// How far the single-capsule toolbar travels between its revealed and
/// retracted positions: its own height plus the safe-area bottom inset.
double _bottomToolbarTravelExtent(BuildContext context) {
  final toolbarHeight = toolbarHeightFor(context);
  final safeBottom = math.max(
    MediaQuery.paddingOf(context).bottom,
    toolbarMinimumBottomInset,
  );
  return toolbarHeight + safeBottom;
}

bool _isTopLevelMenuLocation(String location) {
  return location == '/' || location == '/songs' || location == '/settings';
}

const _appTaskChannel = MethodChannel('cy_shine_music/app_task');

/// 返回退出确认的胶囊按键：居中横向并排，遥控器左右切换焦点。
class _ExitConfirmCapsule extends StatelessWidget {
  const _ExitConfirmCapsule({
    required this.label,
    required this.focusNode,
    required this.otherFocusNode,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
    this.border,
  });

  final String label;
  final FocusNode focusNode;
  final FocusNode otherFocusNode;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;
  final BorderSide? border;

  @override
  Widget build(BuildContext context) {
    // 与详情页「播放全部」胶囊保持一致的尺寸；退出按钮文字固定 22 号。
    final width = PlaylistDetailLandscapeHeader.capsuleWidth(context);
    const height = PlaylistDetailLandscapeHeader.capsuleHeight;
    return FocusableTap(
      onTap: onTap,
      focusNode: focusNode,
      borderRadius: pillBorderRadius,
      borderPadding: 3,
      debugLabel: 'exit-$label',
      focusTargets: {
        LogicalKeyboardKey.arrowLeft: otherFocusNode,
        LogicalKeyboardKey.arrowRight: otherFocusNode,
        LogicalKeyboardKey.arrowUp: focusNode,
        LogicalKeyboardKey.arrowDown: focusNode,
      },
      child: Builder(
        builder: (context) {
          final glass = appLiquidGlassEnabled(context);
          final scheme = Theme.of(context).colorScheme;
          final resolvedForeground = glass
              ? (border == null ? scheme.error : scheme.onSurface)
              : foregroundColor;
          Widget capsule = Material(
            color: glass ? Colors.transparent : backgroundColor,
            elevation: glass
                ? 0
                : border != null
                ? 0
                : 6,
            shadowColor: border != null
                ? Colors.transparent
                : Colors.black.withValues(alpha: 0.26),
            shape: StadiumBorder(
              side: glass ? BorderSide.none : (border ?? BorderSide.none),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              canRequestFocus: false,
              onTap: onTap,
              borderRadius: pillBorderRadius,
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: resolvedForeground,
                    fontSize: AppFontSize.headline,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          );
          if (glass) {
            capsule = appLiveGlassSurface(
              context,
              borderRadius: pillBorderRadius,
              child: capsule,
            );
          }
          return SizedBox(width: width, height: height, child: capsule);
        },
      ),
    );
  }
}
