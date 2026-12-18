import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/features/profile/achievement_wall_screen.dart';
import 'package:dayflow/features/profile/growth_dashboard_screen.dart';
import 'package:dayflow/features/security/privacy_lock_settings_screen.dart';
import 'package:dayflow/features/sync/cloud_sync_screen.dart';
import 'package:drift/drift.dart' as drift;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(userSettingsProvider).value;
    final achievements = ref.watch(allAchievementsProvider).value ?? [];
    final allTasks = ref.watch(allTasksProvider).value ?? [];
    final allJournals = ref.watch(allJournalsProvider).value ?? [];

    final doneCount = allTasks.where((t) => t.status == 1).length;

    return Scaffold(
      appBar: AppBar(title: const Text('我的与成长')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // 个人概览头卡
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.sageGreen.withValues(alpha: 0.16),
                    child: const Icon(Icons.spa_rounded, size: 30, color: AppColors.sageGreen),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          settings?.userName ?? 'DayFlow 用户',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '已完成 $doneCount 项任务 · ${allJournals.length} 篇日记 · ${achievements.length} 枚徽章',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 核心入口：成长数据中心 & 成就墙
          Row(
            children: [
              Expanded(
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const GrowthDashboardScreen()),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.insights_rounded, color: AppColors.sageGreen, size: 28),
                          const SizedBox(height: 10),
                          Text('成长统计中心',
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text('热力图 · 趋势 · 年度回顾', style: theme.textTheme.labelSmall),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AchievementWallScreen()),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.emoji_events_rounded, color: AppColors.warmAmber, size: 28),
                          const SizedBox(height: 10),
                          Text('个人成就墙',
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text('已解锁 ${achievements.length} 枚徽章', style: theme.textTheme.labelSmall),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 外观与提醒设置
          Text('外观与体验设置', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('主题模式'),
                  trailing: DropdownButton<String>(
                    underline: const SizedBox.shrink(),
                    value: settings?.themeMode ?? 'system',
                    items: const [
                      DropdownMenuItem(value: 'system', child: Text('跟随系统')),
                      DropdownMenuItem(value: 'light', child: Text('暖米白浅色')),
                      DropdownMenuItem(value: 'dark', child: Text('深色模式')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(databaseProvider).updateSettings(
                              UserSettingsCompanion(themeMode: drift.Value(v)),
                            );
                      }
                    },
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.celebration_outlined),
                  title: const Text('开启成就庆祝动画'),
                  subtitle: const Text('完成目标或里程碑时播放轻量彩带动画'),
                  value: settings?.animationsEnabled ?? true,
                  onChanged: (v) => ref.read(databaseProvider).updateSettings(
                        UserSettingsCompanion(animationsEnabled: drift.Value(v)),
                      ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.do_not_disturb_on_outlined),
                  title: const Text('安静模式'),
                  subtitle: const Text('开启后不弹出成就庆祝弹窗，避免打扰专注'),
                  value: settings?.quietMode ?? false,
                  onChanged: (v) => ref.read(databaseProvider).updateSettings(
                        UserSettingsCompanion(quietMode: drift.Value(v)),
                      ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded, color: AppColors.sageGreen),
                  title: const Text('隐私锁（指纹 / 面容 / PIN 码）'),
                  subtitle: Text(
                    ref.watch(privacyLockProvider).config.enabled
                        ? (ref.watch(privacyLockProvider).config.scope == 'diary'
                            ? '已开启 · 仅锁日记（含后台防偷窥）'
                            : '已开启 · 锁定整个 APP')
                        : '保护私密日记与生活照片，支持生物识别',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PrivacyLockSettingsScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('检查通知与精确闹钟权限'),
                  subtitle: const Text('确保后台提醒与手机重启后闹钟恢复正常'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final perms = await ref.read(notificationServiceProvider).requestPermissions();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            perms.notificationsGranted && perms.exactAlarmGranted
                                ? '通知与精确闹钟权限已全部就绪'
                                : '请在系统设置中允许 DayFlow 发送通知及精确闹钟',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Local-First 数据安全与备份导出
          Text('本地数据安全与备份', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.cloud_sync_outlined, color: AppColors.sageGreen),
                  title: const Text('WebDAV 一键云同步（坚果云 / NAS）'),
                  subtitle: const Text('私密直连个人网盘，支持一键上传、换机拉取与历史留档'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CloudSyncScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_outlined, color: AppColors.sageGreen),
                  title: const Text('全量备份数据（ZIP）'),
                  subtitle: const Text('打包本地 SQLite 数据库与全部照片，可存至网盘或换机'),
                  onTap: () => _handleBackup(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_outlined, color: AppColors.softBlue),
                  title: const Text('从备份文件恢复（ZIP）'),
                  subtitle: const Text('选择历史导出的 dayflow_backup_*.zip 恢复数据'),
                  onTap: () => _handleRestore(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.file_download_outlined, color: AppColors.terracotta),
                  title: const Text('导出日记与照片包（Markdown + ZIP）'),
                  subtitle: const Text('按年月生成可读 Markdown 手账与原图文件夹'),
                  onTap: () => _handleExportJournals(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.cleaning_services_outlined),
                  title: const Text('清理孤立照片缓存'),
                  subtitle: const Text('扫描并移除已无日记引用的残留图片文件'),
                  onTap: () => _handleCleanupOrphans(context, ref),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleBackup(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ref.read(backupServiceProvider).createFullBackupZip();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'DayFlow 全量本地备份',
          text: 'DayFlow 备份包（含数据库与照片）',
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('备份失败：$e')));
    }
  }

  Future<void> _handleRestore(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (picked.isEmpty || picked.first.path == null) return;

    if (!context.mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认恢复备份'),
        content: const Text('恢复备份将覆盖当前的本地计划、习惯与日记数据，建议先做一次当前备份。确定继续吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.terracotta),
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(backupServiceProvider).restoreFromBackupZip(picked.first.path!);
      ref.invalidate(databaseProvider);
      messenger.showSnackBar(
        const SnackBar(content: Text('备份已恢复！如界面未刷新，重启 APP 即可加载全部历史数据')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('恢复失败：$e')));
    }
  }

  Future<void> _handleExportJournals(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ref.read(backupServiceProvider).exportJournalsMarkdownZip();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'DayFlow 日记与照片导出',
          text: 'DayFlow 电子手账导出包（Markdown + 照片）',
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  Future<void> _handleCleanupOrphans(BuildContext context, WidgetRef ref) async {
    final photos = await ref.read(databaseProvider).select(ref.read(databaseProvider).photoAttachments).get();
    final activePaths = photos.map((p) => p.relativePath).toSet();
    final removed = await ref.read(photoStorageServiceProvider).cleanupOrphanPhotos(activePaths);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(removed > 0 ? '已清理 $removed 个孤立照片文件' : '没有发现孤立照片文件，存储很干净')),
      );
    }
  }
}
