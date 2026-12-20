import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_route_utils.dart';
import 'widgets/portrait_top_nav.dart';
import 'widgets/shell_header.dart';
import 'widgets/scrolling_page_header.dart';

/// Each retained route owns its header, so changing tabs cannot resize another
/// tab's scroll viewport and clamp its saved position.
class ShellPageFrame extends ConsumerWidget {
  const ShellPageFrame({
    super.key,
    required this.location,
    required this.playlistBackLocation,
    required this.child,
  });

  final String location;
  final String playlistBackLocation;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidesHeader =
        isDiscoveryLocation(location) ||
        isImmersivePlaylistDetailLocation(location);
    if (hidesHeader) return child;
    if (isSettingsSubLocation(location) && topTextNavEnabled(context)) {
      return _SettingsSubpageFrame(location: location, child: child);
    }
    return ScrollingPageHeader(
      key: ValueKey(location),
      topInset:
          MediaQuery.viewPaddingOf(context).top +
          (isSongsLibraryLocation(location)
              ? (topTextNavEnabled(context)
                    ? portraitTopNavExtent + 52
                    : kSectionHeaderExtent)
              : (topTextNavEnabled(context) ? portraitContentTopExtent : 72)),
      headerBuilder: (context, offset) => ShellHeader(
        location: location,
        playlistBackLocation: playlistBackLocation,
        scrollOffset: offset,
        floating: true,
      ),
      child: child,
    );
  }
}

/// 设置二级及以下页面：不再有返回键与标题行，正文与一级页一样整页滚动，
/// 顶部只留出导航条区域，内容滑到导航条后面时由导航条的渐隐遮罩淡出。
class _SettingsSubpageFrame extends ConsumerWidget {
  const _SettingsSubpageFrame({required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final top = MediaQuery.viewPaddingOf(context).top;
    final background = Theme.of(context).scaffoldBackgroundColor;
    return ColoredBox(
      color: background,
      child: ScrollHeaderInset(
        extent: top + portraitContentTopExtent,
        child: child,
      ),
    );
  }
}
