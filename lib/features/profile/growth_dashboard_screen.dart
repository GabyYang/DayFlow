import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/data/services/achievement_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class GrowthDashboardScreen extends ConsumerWidget {
  const GrowthDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final todayKey = DayFlowDateUtils.toDateKey(now);
    final weekStart = DayFlowDateUtils.startOfWeek(now);
    final weekStartKey = DayFlowDateUtils.toDateKey(weekStart);
    final weekEndKey = DayFlowDateUtils.toDateKey(weekStart.add(const Duration(days: 6)));
    final ym = DayFlowDateUtils.toYearMonth(now);
    final yearPrefix = '${now.year}-';

    final allTasks = ref.watch(allTasksProvider).value ?? [];
    final allHabits = ref.watch(allHabitsProvider).value ?? [];
    final allCheckins = ref.watch(allCheckinsProvider).value ?? [];
    final allJournals = ref.watch(allJournalsProvider).value ?? [];

    double calcRate(Iterable<dynamic> list) {
      final active = list.where((t) => t.status != 2).toList();
      if (active.isEmpty) return 0;
      return active.where((t) => t.status == 1).length / active.length;
    }

    final todayRate = calcRate(allTasks.where((t) => t.dateKey == todayKey));
    final weekRate = calcRate(allTasks.where(
      (t) => t.dateKey.compareTo(weekStartKey) >= 0 && t.dateKey.compareTo(weekEndKey) <= 0,
    ));
    final monthRate = calcRate(allTasks.where((t) => t.dateKey.startsWith(ym)));
    final totalDoneTasks = allTasks.where((t) => t.status == 1).length;

    // 最佳连续打卡天数
    final checkinsByHabit = <int, Set<String>>{};
    for (final c in allCheckins) {
      checkinsByHabit.putIfAbsent(c.habitId, () => <String>{}).add(c.dateKey);
    }
    int bestStreak = 0;
    for (final h in allHabits) {
      final s = AchievementService.calculateHabitStreak(h, checkinsByHabit[h.id] ?? {});
      if (s > bestStreak) bestStreak = s;
    }

    // 近 6 个月完成趋势
    final monthlyBars = <(String label, int count)>[];
    int maxBar = 1;
    for (int i = 5; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i, 1);
      final key = DayFlowDateUtils.toYearMonth(m);
      final cnt = allTasks.where((t) => t.status == 1 && t.dateKey.startsWith(key)).length;
      if (cnt > maxBar) maxBar = cnt;
      monthlyBars.add(('${m.month}月', cnt));
    }

    // 近 84 天（12 周）每日完成热力图数据
    final doneByDay = <String, int>{};
    for (final t in allTasks) {
      if (t.status == 1) {
        doneByDay[t.dateKey] = (doneByDay[t.dateKey] ?? 0) + 1;
      }
    }
    for (final c in allCheckins) {
      doneByDay[c.dateKey] = (doneByDay[c.dateKey] ?? 0) + 1;
    }

    final yearTasksDone = allTasks.where((t) => t.status == 1 && t.dateKey.startsWith(yearPrefix)).length;
    final yearCheckins = allCheckins.where((c) => c.dateKey.startsWith(yearPrefix)).length;
    final yearJournals = allJournals.where((j) => j.dateKey.startsWith(yearPrefix)).length;

    return Scaffold(
      appBar: AppBar(title: const Text('个人成长数据中心')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // 1. 今日 / 本周 / 本月完成率三栏
          Row(
            children: [
              Expanded(child: _StatMiniCard(title: '今日完成率', value: '${(todayRate * 100).round()}%', color: AppColors.sageGreen)),
              const SizedBox(width: 8),
              Expanded(child: _StatMiniCard(title: '本周完成率', value: '${(weekRate * 100).round()}%', color: AppColors.terracotta)),
              const SizedBox(width: 8),
              Expanded(child: _StatMiniCard(title: '本月完成率', value: '${(monthRate * 100).round()}%', color: AppColors.warmAmber)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _StatMiniCard(title: '累计完成任务', value: '$totalDoneTasks', color: AppColors.softBlue)),
              const SizedBox(width: 8),
              Expanded(child: _StatMiniCard(title: '最长连续打卡', value: '$bestStreak 天', color: const Color(0xFFE06D44))),
              const SizedBox(width: 8),
              Expanded(child: _StatMiniCard(title: '手账日记篇数', value: '${allJournals.length}', color: AppColors.softLavender)),
            ],
          ),
          const SizedBox(height: 20),

          // 2. 每日行动热力图（近 12 周）
          Text('近 12 周行动热力图', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 112,
                    child: GridView.builder(
                      scrollDirection: Axis.horizontal,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 4,
                      ),
                      itemCount: 84,
                      itemBuilder: (_, idx) {
                        final dt = now.subtract(Duration(days: 83 - idx));
                        final dk = DayFlowDateUtils.toDateKey(dt);
                        final count = doneByDay[dk] ?? 0;
                        Color cellColor;
                        if (count == 0) {
                          cellColor = theme.dividerColor.withValues(alpha: 0.45);
                        } else if (count <= 2) {
                          cellColor = AppColors.sageGreen.withValues(alpha: 0.35);
                        } else if (count <= 5) {
                          cellColor = AppColors.sageGreen.withValues(alpha: 0.68);
                        } else {
                          cellColor = AppColors.sageGreen;
                        }
                        return Tooltip(
                          message: '$dk：完成 $count 项',
                          child: Container(
                            decoration: BoxDecoration(
                              color: cellColor,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text('少', style: theme.textTheme.labelSmall),
                      const SizedBox(width: 4),
                      for (final alpha in [0.15, 0.35, 0.68, 1.0])
                        Container(
                          width: 11,
                          height: 11,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: AppColors.sageGreen.withValues(alpha: alpha),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      const SizedBox(width: 4),
                      Text('多', style: theme.textTheme.labelSmall),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 3. 近 6 个月成长趋势柱状图
          Text('月度任务完成趋势', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
              child: SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: monthlyBars.map((item) {
                    final ratio = item.$2 / maxBar;
                    return Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${item.$2}',
                            style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            width: 24,
                            height: (90 * ratio).clamp(6.0, 90.0),
                            decoration: BoxDecoration(
                              color: AppColors.sageGreen.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(item.$1, style: theme.textTheme.labelSmall),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 4. 各习惯近 30 天完成率
          Text('各习惯近 30 天完成率', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: allHabits.isEmpty
                  ? const Text('暂无习惯统计数据')
                  : Column(
                      children: allHabits.map((h) {
                        final keys = checkinsByHabit[h.id] ?? {};
                        int dueDays = 0;
                        int checkedDays = 0;
                        for (int i = 0; i < 30; i++) {
                          final d = now.subtract(Duration(days: i));
                          if (DayFlowDateUtils.isHabitDueOnDate(h.repeatType, h.repeatDays, d)) {
                            dueDays++;
                            if (keys.contains(DayFlowDateUtils.toDateKey(d))) checkedDays++;
                          }
                        }
                        final rate = dueDays == 0 ? 0.0 : checkedDays / dueDays;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(h.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  ),
                                  Text(
                                    '$checkedDays/$dueDays (${(rate * 100).round()}%)',
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: rate,
                                  minHeight: 7,
                                  backgroundColor: Color(h.colorHex).withValues(alpha: 0.16),
                                  valueColor: AlwaysStoppedAnimation(Color(h.colorHex)),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
            ),
          ),
          const SizedBox(height: 20),

          // 5. 年度成长回顾
          Card(
            color: AppColors.warmAmber.withValues(alpha: 0.12),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded, color: AppColors.warmAmber),
                      const SizedBox(width: 8),
                      Text(
                        '${now.year} 年度成长回顾',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '在 ${now.year} 年里，你累计完成了 $yearTasksDone 项每日计划、坚持了 $yearCheckins 次习惯打卡，'
                    '并写下了 $yearJournals 篇生活手账。每一次微小的坚持，都在悄然塑造更好的你。',
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatMiniCard extends StatelessWidget {
  final String title;
  final String value;
  final Color color;

  const _StatMiniCard({required this.title, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
