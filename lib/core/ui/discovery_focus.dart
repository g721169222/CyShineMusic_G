import 'package:flutter/material.dart';

/// 发现页遥控焦点链（仅电视情景生效，其余设备这些节点不参与遍历）：
///
/// 官方排行榜「查看全部」 → 下键 → 第一张榜单卡 → 下键 →
/// 精选歌单「查看全部」 → 下键 → 第一张歌单格子
///
/// 用库级共享节点而不是逐层传参，因为这条链横跨
/// spotlight、发现页内容、歌单网格三个组件。
final discoveryLeaderboardAllFocus = FocusNode(
  debugLabel: 'discovery-leaderboard-all',
);
final discoveryFirstLeaderboardFocus = FocusNode(
  debugLabel: 'discovery-first-leaderboard',
);

/// 横屏首排第二张榜单卡（热歌榜 / 飙升榜）。
final discoverySecondLeaderboardFocus = FocusNode(
  debugLabel: 'discovery-second-leaderboard',
);
final discoveryPlaylistAllFocus = FocusNode(
  debugLabel: 'discovery-playlist-all',
);
final discoveryFirstPlaylistFocus = FocusNode(
  debugLabel: 'discovery-first-playlist',
);

/// 横屏左侧竖向迷你播放器的焦点节点：专辑封面 / 进度条 / 上一首 / 播放暂停 / 下一首。
/// 上下键从播放按键依次向上：按键行 → 进度条 → 封面 → 顶部导航条对应页面按钮。
final railMiniCoverFocus = FocusNode(debugLabel: 'rail-mini-cover');
final railMiniProgressFocus = FocusNode(debugLabel: 'rail-mini-progress');
final railMiniPrevFocus = FocusNode(debugLabel: 'rail-mini-prev');
final railMiniPlayFocus = FocusNode(debugLabel: 'rail-mini-play');
final railMiniNextFocus = FocusNode(debugLabel: 'rail-mini-next');

/// 竖屏底部迷你播放器的上一首/播放暂停/下一首按钮节点。
/// 用于把「下键」留在按钮自身，避免焦点从迷你播放器控制区飞出去。
final portraitMiniPrevFocus = FocusNode(debugLabel: 'portrait-mini-prev');
final portraitMiniPlayFocus = FocusNode(debugLabel: 'portrait-mini-play');
final portraitMiniNextFocus = FocusNode(debugLabel: 'portrait-mini-next');

bool isRailMiniPlayerFocusNode(FocusNode? node) {
  if (node == null) return false;
  return identical(node, railMiniCoverFocus) ||
      identical(node, railMiniProgressFocus) ||
      identical(node, railMiniPrevFocus) ||
      identical(node, railMiniPlayFocus) ||
      identical(node, railMiniNextFocus);
}

/// 进入横屏左侧迷你播放器前停留的内容焦点；在迷你播放器内按右键时
/// 要原路返回到这个节点，而不是依赖几何寻焦（否则容易消失）。
FocusNode? _railMiniReturnFocus;

/// 判断一个焦点节点当前是否真的位于可见、可交互的页面上。
/// 被保留的非当前 tab（TickerMode=false）或旧路由里的节点虽然 context 还在，
/// 但把焦点请求过去只会让焦点高亮消失，因此必须先过滤掉。
bool isUsableContentFocusNode(FocusNode? node) {
  if (node == null || node is FocusScopeNode) return false;
  final context = node.context;
  if (context == null || !context.mounted || !node.canRequestFocus) {
    return false;
  }
  final renderObject = context.findRenderObject();
  if (renderObject is! RenderBox ||
      !renderObject.attached ||
      !renderObject.hasSize ||
      renderObject.size.width <= 0 ||
      renderObject.size.height <= 0) {
    return false;
  }
  var visible = true;
  context.visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is TickerMode && !widget.enabled) {
      visible = false;
      return false;
    }
    if (widget is Offstage && widget.offstage) {
      visible = false;
      return false;
    }
    return true;
  });
  if (!visible) return false;
  final route = ModalRoute.of(context);
  if (route != null && !route.isCurrent) return false;
  return true;
}

void rememberRailMiniPlayerReturnFocus(FocusNode node) {
  if (isRailMiniPlayerFocusNode(node)) return;
  if (!isUsableContentFocusNode(node)) return;
  _railMiniReturnFocus = node;
}

void returnToRailMiniPlayerReturnFocus({
  FocusNode? fallback,
  Iterable<FocusNode?> extraFallbacks = const <FocusNode?>[],
}) {
  final candidates = <FocusNode?>[
    _railMiniReturnFocus,
    fallback,
    ...extraFallbacks,
  ];
  final tried = <FocusNode>[];
  for (final candidate in candidates) {
    if (candidate == null || tried.contains(candidate)) continue;
    tried.add(candidate);
    if (!isUsableContentFocusNode(candidate)) continue;
    candidate.requestFocus();
    if (candidate.hasFocus) return;
    requestFocusUntilFocused(
      candidate,
      maxTries: 16,
      interval: const Duration(milliseconds: 40),
    );
    return;
  }
  // 原内容节点已卸载（如列表刷新）且没有可用兜底：先按几何右方向退回内容区，
  // 仍找不到可见目标时保持当前焦点不主动 unfocus，避免焦点凭空消失。
  final current = FocusManager.instance.primaryFocus;
  if (current != null && current.context != null) {
    current.focusInDirection(TraversalDirection.right);
  }
}

/// 胶囊导航各项的焦点节点：返回键第 1 下把焦点送到当前页对应的那一项，
/// 左右键在各项间首尾循环（FocusableTap 的 focusTargets 指定端点回绕）。
final capsuleDiscoverFocus = FocusNode(debugLabel: 'capsule-discover');
final capsuleSongsFocus = FocusNode(debugLabel: 'capsule-songs');
final capsulePlayerFocus = FocusNode(debugLabel: 'capsule-player');
final capsuleSearchFocus = FocusNode(debugLabel: 'capsule-search');
final capsuleSettingsFocus = FocusNode(debugLabel: 'capsule-settings');

/// 发现页顶部：搜索框与平台切换按钮的焦点节点（焦点链的起点）。
final discoverySearchFocus = FocusNode(debugLabel: 'discovery-search');
final discoveryPlatformFocus = FocusNode(debugLabel: 'discovery-platform');

/// 进入页面时的默认落点（电视上导航确认后自动聚焦）。
final leaderboardsFirstFocus = FocusNode(debugLabel: 'leaderboards-first-card');
final featuredPlaylistsFirstFocus = FocusNode(
  debugLabel: 'featured-playlists-first-tile',
);
final detailPlayAllFocus = FocusNode(debugLabel: 'detail-play-all');
final settingsFirstFocus = FocusNode(debugLabel: 'settings-first-row');

/// 胶囊「设置」确认后置位，设置页首个 frame 消费：
/// 第一行「主题外观」用内部自建节点自动抢焦点，随后清零。
/// 不能改回"外部 FocusNode 传进 FocusableActionDetector"的写法：
/// 外部节点在 branch 切换的 didChangeDependencies 重挂时会触发框架
/// “Loops are not allowed” 焦点环断言，电视端表现为按确认键卡死。
bool settingsFirstRowRequested = false;

/// 一级设置项确认后置位，二级设置页首个 frame 消费：
/// 二级页第一个可聚焦行自动抢焦点，随后清零。
bool settingsSecondPageFocusRequested = false;

/// 二级设置项确认进入三级设置页（音源管理 / 均衡器 / 日志控制台）
/// 前置位，由三级页首个 frame 消费：第一个可聚焦控件自动抢焦点，随后清零。
bool settingsThirdPageFocusRequested = false;

/// 胶囊「发现」确认或电视启动进入发现页后置位：
/// 发现页内容挂载后焦点直接落到第一张榜单卡（spotlight），
/// 由 LeaderboardSpotlight 带重试地消费，随后清零。
bool discoveryFirstLeaderboardRequested = false;

/// 电视启动进入歌曲页后置位：由歌曲页决定默认焦点并清零——
/// 播放器里有正在播放的歌且当前列表能找到时落到那一行，
/// 否则落到左上角歌单切换按钮。
bool songsStartupFocusRequested = false;

/// 歌曲页左上角「歌单切换」按钮的焦点节点（电视启动进入歌曲页且
/// 播放器没有正在播放的歌时，默认焦点落在这里）。
final songsPlaylistSwitchFocus = FocusNode(debugLabel: 'songs-playlist-switch');

/// 列表页第一个歌曲行行尾「播放」圆形按钮的焦点节点：
/// 「启动后显示页」设为列表时，电视默认焦点落在这里。
final songsFirstRowPlayFocus = FocusNode(debugLabel: 'songs-first-row-play');

/// 把焦点送到发现页第一张榜单卡：榜单数据异步到达，节点挂载后立即聚焦；
/// 成功聚焦后把 [discoveryFirstLeaderboardRequested] 清零。逐帧重试，
/// 避免路由切换动画期间一次 requestFocus 抢不过焦点作用域。
void requestDiscoveryFirstLeaderboardFocus({int maxFrames = 150}) {
  var frames = 0;
  void attempt() {
    final node = discoveryFirstLeaderboardFocus;
    if (node.context != null) {
      if (!node.hasFocus) node.requestFocus();
      if (node.hasFocus) {
        discoveryFirstLeaderboardRequested = false;
        return;
      }
    }
    frames += 1;
    if (frames < maxFrames) {
      WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
}

/// 带重试的「等节点挂载后抢焦点」：目标页内容多为异步加载，
/// 立即 postFrame 拿不到 context，用短周期重试直到挂载或超次放弃。
void requestFocusWhenAttached(
  FocusNode node, {
  int maxTries = 12,
  Duration interval = const Duration(milliseconds: 200),
}) {
  var tries = 0;
  void attempt() {
    if (node.context != null) {
      node.requestFocus();
      return;
    }
    tries += 1;
    if (tries < maxTries) {
      Future.delayed(interval, attempt);
    }
  }

  WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
}

/// 时间驱动重试版寻焦：节点异步挂载（数据加载完成）或路由切换后请求焦点
/// 可能没生效时，按短周期持续重试，直到真正拿到焦点或超次放弃。
/// [abortOnUserMove] 为 true 时，若等待期间用户把焦点移到了别的控件则放弃，
/// 避免加载完成后抢走用户已经移走的焦点；[isCancelled] 可由页面传入
/// `() => !mounted` 在页面销毁后立刻停止重试。
void requestFocusUntilFocused(
  FocusNode node, {
  int maxTries = 90,
  Duration interval = const Duration(milliseconds: 200),
  bool abortOnUserMove = false,
  bool Function()? isCancelled,
}) {
  final origin = FocusManager.instance.primaryFocus;
  var tries = 0;
  // 第一次拿到焦点后还要再等一个周期确认没有在转场结束时被外壳的
  // route-focus 清理/导航重置夺走；否则会出现“按一次丢焦点、按第二次才行”。
  var confirmed = false;
  void attempt() {
    if (isCancelled?.call() ?? false) return;
    final current = FocusManager.instance.primaryFocus;
    // 只把落在真实控件上的新焦点视为用户移动；路由切换瞬间的 null /
    // FocusScopeNode 属于系统转场，不应中止原本的落焦请求。
    if (abortOnUserMove &&
        current != null &&
        current is! FocusScopeNode &&
        !identical(current, origin) &&
        !identical(current, node)) {
      return;
    }
    if (node.context != null) {
      if (!node.hasFocus) {
        confirmed = false;
        node.requestFocus();
      } else if (!confirmed) {
        confirmed = true;
      } else {
        return;
      }
    } else {
      confirmed = false;
    }
    tries += 1;
    if (tries < maxTries) {
      Future.delayed(interval, attempt);
    }
  }

  WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
}

/// 歌曲列表里「当前播放」那一行的焦点节点：
/// 播放页按返回第 1 下把焦点送回这行。
final currentPlayingSongFocus = FocusNode(
  debugLabel: 'current-playing-song-row',
);

/// 播放页遥控焦点位名称（跨控件跳转用，见 [PlayerFocusRelay]）。
const playerLocalSongsFocusKey = 'player-local-songs';
const playerCoverActionsFocusKey = 'player-cover-actions';
const playerAlbumCoverFocusKey = 'player-album-cover';
const playerProgressFocusKey = 'player-progress';
const playerPlaybackModeFocusKey = 'player-playback-mode';
const playerPreviousFocusKey = 'player-previous';
const playerPlayFocusKey = 'player-play';
const playerNextFocusKey = 'player-next';
const playerQueueFocusKey = 'player-queue';

/// 设置一级页面第一行（主题外观）的焦点位名称。
const settingsFirstRowFocusKey = 'settings-first-row';

/// 电视：胶囊选中「设置」确认后置位；AppShell 等路由真正切到 /settings
/// 的那一帧再消费并强制把焦点送到第一行（解决偶发失焦）。
bool settingsCapsuleFocusPending = false;

/// 搜索页搜索框的焦点位名称（电视：胶囊「搜索」确认、搜索页挂载后落焦这里）。
const searchFieldFocusKey = 'search-field';

/// 电视：胶囊选中「搜索」确认后置位；搜索页切到搜索态并挂载搜索框的那一帧
/// 消费，再把焦点送到搜索框（与设置胶囊同一套双保险）。
bool searchCapsuleFocusPending = false;

/// 平台「精选歌单」页：顶部返回键 / 第一枚筛选按钮 / 歌单网格第一格。
const featuredTopBackFocusKey = 'featured-top-back';
const featuredFilterFirstFocusKey = 'featured-filter-first';
const featuredGridFirstFocusKey = 'featured-grid-first';

/// 平台「排行榜」全部页：顶栏返回键 / 榜单网格第一格。
const leaderboardsTopBackFocusKey = 'leaderboards-top-back';
const leaderboardsGridFirstFocusKey = 'leaderboards-grid-first';

/// 播放页遥控焦点中转站。
///
/// 每个控件只持有自己的内部 FocusNode（FocusableTap 自建节点），跨控件
/// 跳转按名称请求目标抢焦点。不能把同一个外部 FocusNode 同时传给外层
/// FocusableTap 和内层控件（如进度条 Slider）：节点既当父又当子会形成
/// 焦点环，debug 下触发 “Loops are not allowed” 断言，release 下焦点树
/// 死循环——电视上表现为播放页打不开/卡死。
class PlayerFocusRelay {
  PlayerFocusRelay._();

  static final Map<String, FocusNode> _nodes = <String, FocusNode>{};

  static void bind(String key, FocusNode node) {
    _nodes[key] = node;
  }

  static void unbind(String key, FocusNode node) {
    if (identical(_nodes[key], node)) _nodes.remove(key);
  }

  static FocusNode? node(String key) => _nodes[key];

  /// 目标已挂载才请求焦点；未挂载时忽略（不抛异常）。
  static void focus(String key) {
    final target = _nodes[key];
    if (target == null || target.context == null) return;
    target.requestFocus();
  }

  /// 等节点挂载并真正拿到焦点：用于页面 pop 后焦点作用域尚未恢复、
  /// 需要跨转场持续重试的场景（如设置二级页返回一级页对应设置项）。
  static void focusWhenReadyUntil(
    String key, {
    int maxTries = 80,
    Duration interval = const Duration(milliseconds: 100),
    bool Function()? isCancelled,
  }) {
    var tries = 0;
    var confirmed = false;
    void attempt() {
      if (isCancelled?.call() ?? false) return;
      final target = _nodes[key];
      if (target != null && target.context != null) {
        if (!target.hasFocus) {
          confirmed = false;
          target.requestFocus();
        } else if (!confirmed) {
          // 第一次拿到焦点后再等一个周期，确认没有被路由转场结束时的
          // Navigator 焦点重置夺走；真正拿稳后才停止重试。
          confirmed = true;
        } else {
          return;
        }
      } else {
        confirmed = false;
      }
      tries += 1;
      if (tries < maxTries) {
        Future<void>.delayed(interval, attempt);
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
  }

  /// 等节点挂载后抢焦点：播放页从胶囊展开时控件在后续帧才挂载。
  /// 用逐帧重试而不是 Timer，避免测试环境留下未完成定时器。
  static void focusWhenReady(String key, {int maxTries = 30}) {
    var tries = 0;
    // 连续两帧确认仍在焦点上：路由切换时外壳会在同一帧的 postFrame
    // 里再次 unfocus，若只检查一次会提前停止，表现为需要再按一次键。
    var confirmed = false;
    void attempt() {
      final target = _nodes[key];
      if (target != null && target.context != null) {
        if (!target.hasFocus) {
          confirmed = false;
          target.requestFocus();
        } else if (!confirmed) {
          confirmed = true;
        } else {
          return;
        }
        // 请求可能因焦点作用域还没就绪而没生效：没真正拿到焦点就继续重试。
      } else {
        confirmed = false;
      }
      tries += 1;
      if (tries < maxTries) {
        WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
        WidgetsBinding.instance.scheduleFrame();
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
  }

  /// 把焦点送回指定的已绑定节点（用于弹窗关闭后回到呼出前的控件）。
  /// 同样连续两帧确认，避免路由退场时的焦点作用域清理把刚恢复的焦点抢走。
  static void focusNodeWhenReady(FocusNode target, {int maxTries = 30}) {
    var tries = 0;
    var confirmed = false;
    void attempt() {
      if (target.context != null) {
        if (!target.hasFocus) {
          confirmed = false;
          target.requestFocus();
        } else if (!confirmed) {
          confirmed = true;
        } else {
          return;
        }
      } else {
        confirmed = false;
      }
      tries += 1;
      if (tries < maxTries) {
        WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
        WidgetsBinding.instance.scheduleFrame();
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
  }
}
