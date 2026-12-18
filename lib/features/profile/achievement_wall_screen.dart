import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AchievementWallScreen extends ConsumerWidget {
  const AchievementWallScreen({super.key});

  static const _milestoneCatalog = [
    ('streak_7', '七日坚持 · 习惯初成', '连续 7 天完成习惯打卡', Icons.local_fire_department_rounded, Color(0xFFE06D44)),
    ('streak_30', '三十日徽章 · 长期主义者', '连续 30 天完成习惯打卡', Icons.military_tech_rounded, AppColors.warmAmber),
    ('tasks_10', '初露锋芒 · 10 项任务', '累计完成 10 项每日任务', Icons.verified_rounded, AppColors.sageGreen),
    ('tasks_50', '步履不停 · 50 项任务', '累计完成 50 项每日任务', Icons.verified_rounded, AppColors.softBlue),
    ('tasks_100', '百战成章 · 100 项任务', '累计完成 100 项每日任务', Icons.workspace_premium_rounded, AppColors.terracotta),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final unlocked = ref.watch(allAchievementsProvider).value ?? [];
    final unlockedCodes = {for (final a in unlocked) a.code: a};

    return Scaffold(
      appBar: AppBar(title: const Text('个人成就墙')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Card(
            color: AppColors.warmAmber.withValues(alpha: 0.14),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const Icon(Icons.emoji_events_rounded, size: 42, color: AppColors.warmAmber),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '已点亮 ${unlocked.length} 枚成长徽章',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '完成每日计划、周/月目标与连续打卡，持续收集属于你的勋章。',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          Text('里程碑徽章', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.12,
            ),
            itemCount: _milestoneCatalog.length,
            itemBuilder: (_, idx) {
              final item = _milestoneCatalog[idx];
              final record = unlockedCodes[item.$1];
              final isUnlocked = record != null;

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: (isUnlocked ? item.$5 : Colors.grey).withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          item.$4,
                          size: 26,
                          color: isUnlocked ? item.$5 : Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        item.$2,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isUnlocked ? null : theme.disabledColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isUnlocked
                            ? '解锁于 ${DayFlowDateUtils.toDateKey(record.unlockedAt)}'
                            : item.$3,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),

          Text('历史获得记录', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (unlocked.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.stars_outlined),
                title: Text('还没有解锁任何成就'),
                subtitle: Text('去首页完成今天的所有计划，点亮第一枚 Daily Achievement 吧！'),
              ),
            )
          else
            ...unlocked.map((a) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.sageGreen.withValues(alpha: 0.15),
                        child: const Icon(Icons.emoji_events_rounded, color: AppColors.sageGreen),
                      ),
                      title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(a.description),
                      trailing: Text(
                        DayFlowDateUtils.toDateKey(a.unlockedAt),
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  ),
                )),
        ],
      ),
    );
  }
}
