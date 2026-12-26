import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/device_profile.dart';
import '../../../core/ui/car_display_layout.dart';
import '../../../core/ui/discovery_focus.dart';
import '../../../core/ui/widgets/app_glass_surface.dart';
import '../../../core/ui/focusable_tap.dart';
import '../../../theme/app_motion.dart';
import '../player_controller.dart';
import 'playback_queue_sheet.dart';
import 'player_palette.dart';
import 'player_control_color.dart';
import 'player_layout.dart';
import 'player_slider_thumb_shape.dart';
import '../../../core/ui/app_corner.dart';
import '../../../theme/app_typography.dart';

class TransportBar extends ConsumerStatefulWidget {
  const TransportBar({super.key, this.progressBarKey});

  /// 平板横屏播放页用来测量进度条轨道上边界的位置锚点。
  final GlobalKey? progressBarKey;

  @override
  ConsumerState<TransportBar> createState() => _TransportBarState();
}

class _TransportBarState extends ConsumerState<TransportBar> {
  /// 拖动和遥控左右键调整时保留目标进度，完成前只显示目标值。
  double? _dragMs;
  Object? _interactionToken;
  String? _trackId;

  /// 连续按左右键时先累积本地目标值，短暂停顿后只提交最终一次 seek，
  /// 避免多次 seek 并发返回后把进度又拉回旧位置。
  Timer? _seekDebounce;
  double? _pendingSeekMs;

  Future<void> _commitProgress(PlayerController controller, double ms) async {
    final token = Object();
    setState(() {
      _interactionToken = token;
      _dragMs = ms;
    });
    try {
      await controller.seek(Duration(milliseconds: ms.round()));
    } finally {
      if (mounted && identical(_interactionToken, token)) {
        setState(() {
          _dragMs = null;
          _interactionToken = null;
        });
      }
    }
  }

  void _scheduleSeek(PlayerController controller, double ms) {
    _pendingSeekMs = ms;
    _seekDebounce?.cancel();
    _seekDebounce = Timer(const Duration(milliseconds: 220), () {
      final target = _pendingSeekMs;
      _pendingSeekMs = null;
      if (!mounted || target == null) return;
      unawaited(_commitProgress(controller, target));
    });
  }

  @override
  void dispose() {
    _seekDebounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = ref.watch(
      playerControllerProvider.select(
        (s) => (
          position: s.position,
          duration: s.duration,
          playing: s.playing,
          loading: s.loading,
          buffering: s.buffering,
          ended: s.processingState == PlayerProcessingState.completed,
          hasTrack: s.track != null,
          trackId: s.track?.id,
          playbackMode: s.playbackMode,
          queueCount: s.queue.isEmpty
              ? (s.track == null ? 0 : 1)
              : s.queue.length,
        ),
      ),
    );
    if (_trackId != vm.trackId) {
      _trackId = vm.trackId;
      _seekDebounce?.cancel();
      _pendingSeekMs = null;
      _dragMs = null;
      _interactionToken = null;
    }
    final controller = ref.read(playerControllerProvider.notifier);
    final maxMs = math.max(1, vm.duration.inMilliseconds);
    final shownMs = (_dragMs ?? vm.position.inMilliseconds.toDouble()).clamp(
      0.0,
      maxMs.toDouble(),
    );
    final canControl = vm.hasTrack && !vm.loading;
    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    final wide = CarDisplayLayout.wideOf(context);
    // 遥控器左右键：每次调整曲目时长的 5%（至少 1 秒）。
    final stepMs = math.max(1000.0, maxMs / 20);
    void adjustProgress(int direction) {
      if (!canControl) return;
      final base = _dragMs ?? vm.position.inMilliseconds.toDouble();
      final target = (base + direction * stepMs).clamp(0.0, maxMs.toDouble());
      if (target == base) return;
      setState(() => _dragMs = target);
      _scheduleSeek(controller, target);
    }

    return PlayerControlColor(
      builder: (context, ink) {
        final controlColor = canControl ? ink : ink.withValues(alpha: 0.22);
        final indicatorTextColor =
            ThemeData.estimateBrightnessForColor(ink) == Brightness.dark
            ? Colors.white
            : Colors.black;
        final progressSlider = SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            trackShape: const RoundedRectSliderTrackShape(),
            activeTrackColor: ink,
            inactiveTrackColor: ink.withValues(alpha: 0.22),
            thumbColor: ink,
            overlayColor: ink.withValues(alpha: 0.10),
            thumbShape: PlayerSliderThumbShape(
              disableAnimations: MediaQuery.disableAnimationsOf(context),
            ),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            showValueIndicator: ShowValueIndicator.onDrag,
            valueIndicatorShape: const RoundedRectSliderValueIndicatorShape(),
            valueIndicatorColor: ink,
            valueIndicatorTextStyle: TextStyle(
              color: indicatorTextColor,
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: SizedBox(
            height: playerProgressBarHeight,
            child: Slider(
              key: ValueKey(vm.trackId),
              padding: const EdgeInsets.symmetric(
                horizontal: playerProgressTrackInset,
              ),
              value: shownMs,
              max: maxMs.toDouble(),
              label: _formatDuration(Duration(milliseconds: shownMs.round())),
              semanticFormatterCallback: (value) =>
                  _formatDuration(Duration(milliseconds: value.round())),
              onChangeStart: canControl
                  ? (value) => setState(() {
                      _interactionToken = Object();
                      _dragMs = value;
                    })
                  : null,
              onChanged: canControl
                  ? (value) => setState(() => _dragMs = value)
                  : null,
              onChangeEnd: canControl
                  ? (value) => unawaited(_commitProgress(controller, value))
                  : null,
            ),
          ),
        );
        final modeButton = FocusableTap(
          borderRadius: BorderRadius.circular(appRectRadius),
          onTap: vm.hasTrack ? controller.cyclePlaybackMode : null,
          focusable: true,
          debugLabel: playerPlaybackModeFocusKey,
          relayKey: playerPlaybackModeFocusKey,
          keyActions: {
            // 左右键在五个播放控制按键之间首尾循环：
            // 循环模式 → 上一曲 → 播放/暂停 → 下一曲 → 播放列表。
            LogicalKeyboardKey.arrowLeft: () =>
                PlayerFocusRelay.focus(playerQueueFocusKey),
            LogicalKeyboardKey.arrowRight: () =>
                PlayerFocusRelay.focus(playerPreviousFocusKey),
            LogicalKeyboardKey.arrowUp: () =>
                PlayerFocusRelay.focus(playerProgressFocusKey),
            LogicalKeyboardKey.arrowDown: () {},
          },
          child: ExcludeFocus(
            child: _PlaybackModeButton(
              color: wide ? controlColor : ink,
              wide: wide,
              mode: vm.playbackMode,
              enabled: vm.hasTrack,
              onPressed: controller.cyclePlaybackMode,
            ),
          ),
        );
        final previousButton = FocusableTap(
          borderRadius: BorderRadius.circular(appRectRadius),
          onTap: canControl ? controller.playPrevious : null,
          focusable: true,
          debugLabel: playerPreviousFocusKey,
          relayKey: playerPreviousFocusKey,
          keyActions: {
            LogicalKeyboardKey.arrowLeft: () =>
                PlayerFocusRelay.focus(playerPlaybackModeFocusKey),
            LogicalKeyboardKey.arrowRight: () =>
                PlayerFocusRelay.focus(playerPlayFocusKey),
            LogicalKeyboardKey.arrowUp: () =>
                PlayerFocusRelay.focus(playerProgressFocusKey),
            LogicalKeyboardKey.arrowDown: () {},
          },
          child: ExcludeFocus(
            child: IconButton(
              tooltip: '上一首',
              onPressed: canControl ? controller.playPrevious : null,
              style: appFlatIconButtonStyle(wide ? _wideControlStyle : null),
              icon: Icon(
                Icons.skip_previous_rounded,
                color: controlColor,
                size: 38,
              ),
            ),
          ),
        );
        final playButton = _PlayButton(
          color: ink,
          wide: wide,
          playing: vm.playing,
          showSpinner: vm.loading || vm.buffering,
          ended: vm.ended,
          canControl: canControl,
          controller: controller,
          keyActions: {
            LogicalKeyboardKey.arrowLeft: () =>
                PlayerFocusRelay.focus(playerPreviousFocusKey),
            LogicalKeyboardKey.arrowRight: () =>
                PlayerFocusRelay.focus(playerNextFocusKey),
            LogicalKeyboardKey.arrowUp: () =>
                PlayerFocusRelay.focus(playerProgressFocusKey),
            LogicalKeyboardKey.arrowDown: () {},
          },
        );
        final nextButton = FocusableTap(
          borderRadius: BorderRadius.circular(appRectRadius),
          onTap: canControl ? controller.playNext : null,
          focusable: true,
          debugLabel: playerNextFocusKey,
          relayKey: playerNextFocusKey,
          keyActions: {
            LogicalKeyboardKey.arrowLeft: () =>
                PlayerFocusRelay.focus(playerPlayFocusKey),
            LogicalKeyboardKey.arrowRight: () =>
                PlayerFocusRelay.focus(playerQueueFocusKey),
            LogicalKeyboardKey.arrowUp: () =>
                PlayerFocusRelay.focus(playerProgressFocusKey),
            LogicalKeyboardKey.arrowDown: () {},
          },
          child: ExcludeFocus(
            child: IconButton(
              tooltip: '下一首',
              onPressed: canControl ? controller.playNext : null,
              style: appFlatIconButtonStyle(wide ? _wideControlStyle : null),
              icon: Icon(
                Icons.skip_next_rounded,
                color: controlColor,
                size: 38,
              ),
            ),
          ),
        );
        final queueButton = FocusableTap(
          borderRadius: BorderRadius.circular(appRectRadius),
          onTap: vm.hasTrack ? () => showPlaybackQueueSheet(context) : null,
          focusable: true,
          debugLabel: playerQueueFocusKey,
          relayKey: playerQueueFocusKey,
          keyActions: {
            LogicalKeyboardKey.arrowLeft: () =>
                PlayerFocusRelay.focus(playerNextFocusKey),
            LogicalKeyboardKey.arrowRight: () =>
                PlayerFocusRelay.focus(playerPlaybackModeFocusKey),
            LogicalKeyboardKey.arrowUp: () =>
                PlayerFocusRelay.focus(playerProgressFocusKey),
            LogicalKeyboardKey.arrowDown: () {},
          },
          child: ExcludeFocus(
            child: PlaybackQueueButton(
              color: wide ? controlColor : ink,
              wide: wide,
              count: vm.queueCount,
              enabled: vm.hasTrack,
              onPressed: () => showPlaybackQueueSheet(context),
            ),
          ),
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FocusableTap(
                key: widget.progressBarKey,
                // 遥控器：进度条只负责获得焦点/画边框；左右调进度、上下跳
                // 专辑图与播放键。Slider 自身不能被聚焦（ExcludeFocus），
                // 否则会和外层抢同一节点或吃掉上下键。
                focusable: true,
                enableActivate: false,
                onTap: null,
                debugLabel: playerProgressFocusKey,
                relayKey: playerProgressFocusKey,
                borderRadius: BorderRadius.circular(appRectRadius),
                keyActions: {
                  LogicalKeyboardKey.arrowLeft: () => adjustProgress(-1),
                  LogicalKeyboardKey.arrowRight: () => adjustProgress(1),
                  // 上键到右上角播放器设置弹窗按钮，下键回播放/暂停键。
                  LogicalKeyboardKey.arrowUp: () =>
                      PlayerFocusRelay.focus(playerCoverActionsFocusKey),
                  LogicalKeyboardKey.arrowDown: () =>
                      PlayerFocusRelay.focus(playerPlayFocusKey),
                },
                child: isTv
                    ? ExcludeFocus(child: progressSlider)
                    : progressSlider,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: playerProgressTrackInset,
                ),
                child: Row(
                  children: [
                    Text(
                      _formatDuration(Duration(milliseconds: shownMs.round())),
                      style: _timeStyle(context),
                    ),
                    const Spacer(),
                    Text(
                      _formatDuration(vm.duration),
                      style: _timeStyle(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (wide)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: playerProgressTrackInset,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final buttons = [
                        modeButton,
                        previousButton,
                        playButton,
                        nextButton,
                        queueButton,
                      ];
                      // 五键与上下曲按键同尺寸（54）：宽度够时按进度条宽度均匀
                      // 分开铺满一行；极窄横屏放不下时整行等比缩小不溢出。
                      const minRowWidth = 54.0 * 5;
                      if (constraints.maxWidth >= minRowWidth) {
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: buttons,
                        );
                      }
                      return FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: minRowWidth,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: buttons,
                          ),
                        ),
                      );
                    },
                  ),
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    modeButton,
                    previousButton,
                    playButton,
                    nextButton,
                    queueButton,
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  TextStyle _timeStyle(BuildContext context) {
    return TextStyle(
      color: playerMuted(context),
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w400,
    );
  }

  String _formatDuration(Duration value) {
    final safe = value.isNegative ? Duration.zero : value;
    final hours = safe.inHours;
    final minutes = safe.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = safe.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}

const _wideControlStyle = ButtonStyle(
  fixedSize: WidgetStatePropertyAll(Size.square(54)),
  minimumSize: WidgetStatePropertyAll(Size.square(54)),
  padding: WidgetStatePropertyAll(EdgeInsets.zero),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

class _PlaybackModeButton extends StatelessWidget {
  const _PlaybackModeButton({
    required this.color,
    required this.mode,
    required this.enabled,
    required this.onPressed,
    this.wide = false,
  });

  final PlayerPlaybackMode mode;
  final Color color;
  final bool enabled;
  final VoidCallback onPressed;

  /// 横屏：颜色走统一控制色，图标恢复原尺寸 25。
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final iconColor = wide ? color : (enabled ? color : playerMuted(context));
    return IconButton(
      tooltip: mode.label,
      onPressed: enabled ? onPressed : null,
      style: appFlatIconButtonStyle(
        wide
            ? IconButton.styleFrom(
                fixedSize: const Size.square(54),
                minimumSize: const Size.square(54),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              )
            : IconButton.styleFrom(fixedSize: const Size.square(48)),
      ),
      icon: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.medium,
        switchInCurve: AppMotion.emphasizedDecelerate,
        switchOutCurve: AppMotion.emphasizedAccelerate,
        transitionBuilder: (child, animation) {
          final turns = Tween<double>(begin: -0.08, end: 0).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.82, end: 1).animate(animation),
              child: RotationTransition(turns: turns, child: child),
            ),
          );
        },
        child: Icon(
          _playbackModeIcon(mode),
          key: ValueKey(mode),
          color: iconColor,
          size: 25,
        ),
      ),
    );
  }
}

IconData _playbackModeIcon(PlayerPlaybackMode mode) {
  return switch (mode) {
    PlayerPlaybackMode.sequence => Icons.format_list_numbered_rounded,
    PlayerPlaybackMode.shuffle => Icons.shuffle_rounded,
    PlayerPlaybackMode.repeatOne => Icons.repeat_one_rounded,
  };
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.color,
    required this.playing,
    required this.showSpinner,
    required this.ended,
    required this.canControl,
    required this.controller,
    this.keyActions,
    this.wide = false,
  });

  final bool playing;
  final Color color;
  final bool showSpinner;
  final bool ended;
  final bool canControl;
  final PlayerController controller;
  final Map<LogicalKeyboardKey, VoidCallback>? keyActions;

  /// 横屏：控件与其它按键同为 54，图标保持原尺寸 56 略大。
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return FocusableTap(
      // 遥控器：大播放键可聚焦，确认键播放/暂停。
      borderRadius: BorderRadius.all(Radius.circular(kPillCornerRadius)),
      onTap: canControl
          ? (ended ? controller.replay : controller.toggle)
          : null,
      focusable: true,
      debugLabel: playerPlayFocusKey,
      relayKey: playerPlayFocusKey,
      keyActions: keyActions,
      child: ExcludeFocus(
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: canControl
                ? (ended ? controller.replay : controller.toggle)
                : null,
            child: SizedBox(
              width: wide ? 54 : 72,
              height: wide ? 54 : 72,
              child: Center(
                child: showSpinner
                    ? SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: color,
                        ),
                      )
                    : Icon(
                        ended
                            ? Icons.replay_rounded
                            : playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 56,
                        color: canControl
                            ? color
                            : color.withValues(alpha: 0.22),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
