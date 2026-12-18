import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/data/services/achievement_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HabitCalendarSheet extends ConsumerStatefulWidget {
  final Habit habit;

  const HabitCalendarSheet({super.key, required this.habit});

  @override
  ConsumerState<HabitCalendarSheet> createState() => _HabitCalendarSheetState();
}

class _HabitCalendarSheetState extends ConsumerState<HabitCalendarSheet> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allCheckins = ref.watch(allCheckinsProvider).value ?? [];
    final habitCheckins = allCheckins.where((c) => c.habitId == widget.habit.id).toList();
    final checkedKeys = habitCheckins.map((c) => c.dateKey).toSet();
    final streak = AchievementService.calculateHabitStreak(widget.habit, checkedKeys);

    final daysCount = DayFlowDateUtils.daysInMonth(_month.year, _month.month);
    final firstWeekday = _month.weekday;
    final accent = Color(widget.habit.colorHex);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.dividerColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.habit.name} · 打卡日历',
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '连续打卡 $streak 天 · 累计打卡 ${checkedKeys.length} 次（点击日期可补签/取消）',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1, 1)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '${_month.year}年 ${_month.month}月',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1, 1)),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: List.generate(
              7,
              (i) => Expanded(
                child: Center(
                  child: Text(
                    DayFlowDateUtils.weekdayShortZh(i + 1),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemCount: (firstWeekday - 1) + daysCount,
            itemBuilder: (context, index) {
              if (index < firstWeekday - 1) return const SizedBox.shrink();
              final day = index - (firstWeekday - 1) + 1;
              final dt = DateTime(_month.year, _month.month, day);
              final key = DayFlowDateUtils.toDateKey(dt);
              final isChecked = checkedKeys.contains(key);
              final isFuture = dt.isAfter(DateTime.now());

              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: isFuture
                    ? null
                    : () => ref.read(dayFlowControllerProvider).toggleHabitCheckin(widget.habit, key),
                child: Container(
                  decoration: BoxDecoration(
                    color: isChecked ? accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isChecked ? accent : theme.dividerColor,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isChecked
                          ? Colors.white
                          : (isFuture ? theme.disabledColor : null),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(Icons.circle, size: 10, color: accent),
              const SizedBox(width: 4),
              const Text('已打卡', style: TextStyle(fontSize: 12)),
              const SizedBox(width: 12),
              const Icon(Icons.local_fire_department_rounded, size: 14, color: AppColors.terracotta),
              const SizedBox(width: 4),
              Text('当前连签 $streak 天', style: const TextStyle(fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}
