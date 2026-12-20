import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/app_motion.dart';
import '../../search/search_controller.dart';
import '../shell_route_utils.dart';
import 'portrait_top_nav.dart';

/// 竖屏主页面（搜索 / 推荐 / 列表 / 设置）的全屏左右滑动切换。
///
/// 手指拖动时整页跟随手指平移：当前页被「推走」，目标页从对侧同步推入，
/// 松手后按位移/速度决定完成切换还是回弹。播放页不在此范围内。
class TabSwipeArea extends ConsumerStatefulWidget {
  const TabSwipeArea({
    super.key,
    required this.location,
    required this.routeLocation,
    required this.child,
  });

  final String location;
  final String routeLocation;
  final Widget child;

  @override
  ConsumerState<TabSwipeArea> createState() => _TabSwipeAreaState();
}

class _TabSwipeAreaState extends ConsumerState<TabSwipeArea>
    with SingleTickerProviderStateMixin {
  static const double _slop = 14;
  static const double _axisRatio = 1.2;
  static const double _commitFraction = 0.22;
  static const double _flingVelocity = 700;

  final GlobalKey _contentKey = GlobalKey(debugLabel: 'tab-swipe-content');

  late final AnimationController _settle;
  ui.Image? _snapshot;
  Offset? _start;
  Duration _lastSampleAt = Duration.zero;
  double _lastDx = 0;
  double _latestDx = 0;
  double _velocity = 0;
  int? _activePointer;
  bool _tracking = false;
  bool _capturing = false;
  bool _committed = false;
  bool _releasedDuringCapture = false;
  bool _cancelledDuringCapture = false;
  double _dx = 0;
  double _width = 0;
  int _step = 0;
  PortraitTab _sourceTab = PortraitTab.discovery;
  double _settleFrom = 0;
  double _settleTo = 0;

  /// 回弹收尾时等待页面真正切回来源页：期间截图一直盖在整屏上方，
  /// 避免在分支切换生效前的那一两帧露出目标页（闪一下目标页）。
  String _sourceLocation = '';
  bool _awaitingReturn = false;
  Timer? _returnFallback;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(vsync: this);
    _settle.addListener(() {
      // 缓入缓出，回弹时按推动方向平滑退回。
      final t = AppMotion.emphasized.transform(_settle.value.clamp(0.0, 1.0));
      setState(() {
        _dx = _settleFrom + (_settleTo - _settleFrom) * t;
      });
    });
    _settle.addStatusListener(_handleSettleStatus);
  }

  @override
  void didUpdateWidget(covariant TabSwipeArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_awaitingReturn && widget.location == _sourceLocation) {
      // 本帧已用来源页内容重建（截图还盖在上面）：帧末再撤掉截图，
      // 下一帧显示的就是来源页本身，不会露出目标页。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _awaitingReturn) _completeReturn();
      });
    }
  }

  @override
  void dispose() {
    if (_committed || _awaitingReturn) tabSwipeMotionOverride.value = false;
    _returnFallback?.cancel();
    _settle.dispose();
    _snapshot?.dispose();
    super.dispose();
  }

  bool get _enabled {
    if (!topTextNavEnabled(context)) return false;
    final location = widget.location;
    // 设置二级及以下页面禁止左右滑动切换：只能通过「返回上级」格子回一级页。
    return isDiscoveryLocation(location) ||
        isSongsLibraryLocation(location) ||
        (location.startsWith('/settings') && !isSettingsSubLocation(location));
  }

  PortraitTab get _currentTab => portraitTabFor(
    location: widget.location,
    searchActive: ref.read(searchControllerProvider).isSearchActive,
  );

  void _resetDragFlags() {
    _activePointer = null;
    _tracking = false;
    _releasedDuringCapture = false;
    _cancelledDuringCapture = false;
  }

  void _onDown(PointerDownEvent event) {
    if (!_enabled ||
        _committed ||
        _awaitingReturn ||
        _capturing ||
        _tracking ||
        _activePointer != null ||
        _settle.isAnimating) {
      return;
    }
    _activePointer = event.pointer;
    _tracking = true;
    _start = event.position;
    _lastDx = 0;
    _latestDx = 0;
    _velocity = 0;
    _lastSampleAt = event.timeStamp;
    _releasedDuringCapture = false;
    _cancelledDuringCapture = false;
  }

  void _onMove(PointerMoveEvent event) {
    if (!_tracking || event.pointer != _activePointer) return;
    final start = _start;
    if (start == null) return;
    final dx = event.position.dx - start.dx;
    final dy = event.position.dy - start.dy;
    final elapsed = event.timeStamp - _lastSampleAt;
    if (elapsed.inMilliseconds > 0) {
      _velocity =
          (dx - _lastDx) /
          (elapsed.inMicroseconds / Duration.microsecondsPerSecond);
      _lastDx = dx;
      _lastSampleAt = event.timeStamp;
    }
    _latestDx = dx;
    if (!_committed && !_capturing) {
      if (dx.abs() < _slop) return;
      if (dx.abs() < dy.abs() * _axisRatio) {
        // 竖向手势：交还给页面滚动。
        _resetDragFlags();
        return;
      }
      final step = dx < 0 ? 1 : -1;
      final index = _currentTab.index + step;
      if (index < 0 || index >= PortraitTab.values.length) {
        _resetDragFlags();
        return;
      }
      _capturing = true;
      _beginDrag(step);
      return;
    }
    if (_committed) {
      setState(() => _dx = dx);
    }
  }

  Future<void> _beginDrag(int step) async {
    final tab = _currentTab;
    final sourceLocation = widget.location;
    final target = PortraitTab.values[tab.index + step];
    final width = MediaQuery.sizeOf(context).width;
    final image = await _capturePage();
    if (!mounted) {
      image?.dispose();
      return;
    }
    _capturing = false;
    final released = _releasedDuringCapture;
    final cancelled = _cancelledDuringCapture;
    _releasedDuringCapture = false;
    _cancelledDuringCapture = false;
    // 截图期间手指已抬起/取消：放弃这次拖动，绝不留下卡住的半程状态。
    if (image == null || cancelled || (!_tracking && !released)) {
      image?.dispose();
      _resetDragFlags();
      return;
    }
    _snapshot?.dispose();
    _snapshot = image;
    _sourceTab = tab;
    _sourceLocation = sourceLocation;
    _step = step;
    _width = width;
    _committed = true;
    // 分支切换的淡入/缩放让位给这里的整页位移（见 tabSwipeMotionOverride）。
    tabSwipeMotionOverride.value = true;
    setState(() => _dx = _latestDx);
    goPortraitTab(
      context,
      ref,
      target,
      location: widget.location,
      routeLocation: widget.routeLocation,
    );
    if (released) {
      // 手指在截图完成前已抬起：按抬起时的位移/速度正常收尾。
      _finishDrag();
    }
  }

  Future<ui.Image?> _capturePage() async {
    final object = _contentKey.currentContext?.findRenderObject();
    if (object is! RenderRepaintBoundary) return null;
    // 手势刚开始时可能还有一帧没画完，等它画完再截图。
    if (object.debugNeedsPaint) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted) return null;
    }
    try {
      final ratio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
      return await object.toImage(pixelRatio: ratio);
    } on Object {
      return null;
    }
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    if (!_tracking) return;
    _tracking = false;
    if (!_committed) {
      if (_capturing) _releasedDuringCapture = true;
      return;
    }
    _finishDrag();
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    if (!_tracking) return;
    _tracking = false;
    if (!_committed) {
      if (_capturing) _cancelledDuringCapture = true;
      return;
    }
    _animateTo(_dx, 0);
  }

  void _finishDrag() {
    final dx = _dx;
    final forward = _step > 0;
    final commit =
        dx.abs() > _width * _commitFraction ||
        (forward ? _velocity < -_flingVelocity : _velocity > _flingVelocity);
    _animateTo(dx, commit ? -_step * _width : 0);
  }

  void _animateTo(double from, double to) {
    _settleFrom = from;
    _settleTo = to;
    final extent = _width == 0 ? 1.0 : _width;
    // 放弃切换时按拖动的位移连续推回原位，不再瞬时跳回。
    _settle.duration = Duration(
      milliseconds: (170 + 210 * ((to - from).abs() / extent)).round(),
    );
    _settle.forward(from: 0);
  }

  void _handleSettleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_settleTo != 0) {
      // 正常完成切换：目标页已经是当前分支，撤掉截图即可。
      _step = 0;
      _dropSnapshot();
      return;
    }
    // 回弹：先把页面切回来源页；截图保持盖满整屏（_dx = 0），等
    // widget.location 真正回到来源页后再撤掉，避免在分支切换生效前
    // 的那一两帧露出目标页（闪一下列表页）。
    _awaitingReturn = true;
    setState(() => _dx = 0);
    _resetDragFlags();
    goPortraitTab(
      context,
      ref,
      _sourceTab,
      location: widget.location,
      routeLocation: widget.routeLocation,
    );
    _returnFallback?.cancel();
    _returnFallback = Timer(const Duration(milliseconds: 500), () {
      _returnFallback = null;
      if (mounted && _awaitingReturn) _completeReturn();
    });
  }

  void _dropSnapshot() {
    final image = _snapshot;
    setState(() {
      _dx = 0;
      _committed = false;
      _snapshot = null;
    });
    _resetDragFlags();
    // 等这一帧不再引用截图后再释放，并交还过渡权。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      image?.dispose();
      if (mounted) tabSwipeMotionOverride.value = false;
    });
  }

  void _completeReturn() {
    _returnFallback?.cancel();
    _returnFallback = null;
    if (!_awaitingReturn) return;
    _awaitingReturn = false;
    _step = 0;
    if (!mounted) return;
    _dropSnapshot();
  }

  @override
  Widget build(BuildContext context) {
    final content = RepaintBoundary(key: _contentKey, child: widget.child);
    final image = _snapshot;
    final dragging = _committed && image != null;
    final incomingOffset = dragging
        ? (_step > 0 ? _width + _dx : -_width + _dx)
        : 0.0;
    return Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onCancel,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(
              offset: Offset(incomingOffset, 0),
              child: content,
            ),
            if (dragging)
              Transform.translate(
                offset: Offset(_dx, 0),
                child: RawImage(
                  image: image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.low,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
