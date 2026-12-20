import 'package:flutter/material.dart';

enum SettingsSection {
  appearance(
    title: '主题外观',
    subtitle: '主题模式、主题色彩与动态取色',
    icon: Icons.palette_outlined,
  ),
  network(
    title: '音源管理',
    subtitle: '音源管理与音源内置文件选择器',
    icon: Icons.cloud_outlined,
  ),
  playback(
    title: '搜索与播放',
    subtitle: '平台按钮、搜索源、播放音质、启动与蓝牙歌词',
    icon: Icons.play_circle_outline_rounded,
  ),
  equalizerSection(
    title: '均衡器',
    subtitle: '均衡器音效调节',
    icon: Icons.graphic_eq_rounded,
  ),
  downloads(
    title: '权限与下载',
    subtitle: '存储授权、下载音质、文件命名、下载位置与音乐扫描文件夹',
    icon: Icons.folder_shared_outlined,
  ),
  debug(title: '数据管理', subtitle: '网络适配器、配置备份与调试', icon: Icons.tune_rounded);

  const SettingsSection({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  String get location => '/settings/$name';

  static SettingsSection? fromLocation(String location) {
    for (final section in values) {
      if (section.location == location) return section;
    }
    return null;
  }
}

String? settingsParentLocation(String location) {
  if (SettingsSection.fromLocation(location) != null) return '/settings';
  return switch (location) {
    '/settings/sources' => SettingsSection.network.location,
    '/settings/lan-import' => SettingsSection.network.location,
    '/settings/download-history' => SettingsSection.downloads.location,
    '/settings/equalizer' => SettingsSection.equalizerSection.location,
    '/debug' => SettingsSection.debug.location,
    _ => null,
  };
}

String settingsPageTitle(String location) {
  final section = SettingsSection.fromLocation(location);
  if (section != null) return section.title;
  return switch (location) {
    '/settings/sources' => '音源管理',
    '/settings/lan-import' => '扫码导入',
    '/settings/equalizer' => '均衡器',
    '/settings/download-history' => '下载历史',
    '/downloads' => '下载',
    '/debug' => '调试日志',
    _ => '设置',
  };
}
