import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../shell/shell_bottom_area.dart';
import '../playlist_management_page.dart';
import '../../../theme/app_typography.dart';

class EmptyPlaylistDetail extends StatelessWidget {
  const EmptyPlaylistDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        28,
        24,
        28,
        ShellBottomArea.contentPadding(context, 108),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.playlist_add_rounded,
            color: scheme.onSurfaceVariant,
            size: 52,
          ),
          const SizedBox(height: 14),
          Text(
            '歌单还是空的',
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: AppFontSize.title,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '在列表页进入批量管理，即可把本地歌曲加入这里。',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AppFontSize.body,
            ),
          ),
        ],
      ),
    );
  }
}

class MissingPlaylist extends StatelessWidget {
  const MissingPlaylist({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FilledButton.tonalIcon(
        onPressed: () async {
          final destination = await showPlaylistManagementWindow(context);
          if (!context.mounted || destination == null) return;
          context.go(destination);
        },
        icon: const Icon(Icons.queue_music_rounded),
        label: const Text('前往歌单管理'),
      ),
    );
  }
}
