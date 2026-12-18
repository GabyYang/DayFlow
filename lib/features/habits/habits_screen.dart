import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/core/widgets/empty_state.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/data/services/achievement_service.dart';
import 'package:dayflow/features/habits/habit_calendar_sheet.dart';
import 'package:dayflow/features/habits/habit_editor_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  bool _notificationsGranted = true;
  bool _exactAlarmGranted = true;

  @override
  void initState() {
    super.initState();
    _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    final perms = await ref.read(notificationServiceProvider).checkPermissions();
    if (mounted) {
      setState(() {
        _notificationsGranted = perms.notificationsGranted;
        _exactAlarmGranted = perms.exactAlarmGranted;
      });
    }
  }

  String _repeatLabel(Habit h) {
    switch (h.repeatType) {
      case 'daily':
        return '每天';
      case 'weekdays':
        return '工作日';
      default:
        final days = h.repeatDays
            .split(',')
            .map((e) => int.tryParse(e.trim()))
            .whereType<int>()
            .map((d) => '周${DayFlowDateUtils.weekdayShortZh(d)}')
            .join('、');
        return days.isEmpty ? '自定义' : days;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = DateTime.now();
    final todayKey = DayFlowDateUtils.toDateKey(today);

    final habits = ref.watch(allHabitsProvider).value ?? [];
    final allCheckins = ref.watch(allCheckinsProvider).value ?? [];

    final checkinsByHabit = <int, Set<String>>{};
    final todayCheckinMap = <int, HabitCheckin>{};
    for (final c in allCheckins) {
      checkinsByHabit.putIfAbsent(c.habitId, () => <String>{}).add(c.dateKey);
      if (c.dateKey == todayKey) {
        todayCheckinMap[c.habitId] = c;
      }
    }

    final activeHabits = habits.where((h) => !h.isPaused).toList();
    final pausedHabits = habits.where((h) => h.isPaused).toList();
    final dueToday = activeHabits
        .where((h) => DayFlowDateUtils.isHabitDueOnDate(h.repeatType, h.repeatDays, today))
        .toList();
    final doneToday = dueToday.where((h) => todayCheckinMap.containsKey(h.id)).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('习惯打卡与提醒'),
        actions: [
          IconButton(
            tooltip: '同步所有闹钟提醒',
            onPressed: () async {
              await ref.read(notificationServiceProvider).syncAllHabitReminders(habits);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已刷新全部活跃习惯的系统定时提醒')),
                );
              }
            },
            icon: const Icon(Icons.notifications_active_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => const HabitEditorSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('新建习惯'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // 权限提示卡片（若通知或精确闹钟权限未授予）
          if (!_notificationsGranted || !_exactAlarmGranted) ...[
            Card(
              color: AppColors.terracotta.withValues(alpha: 0.14),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_off_rounded, color: AppColors.terracotta),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            !_notificationsGranted ? '系统通知权限未开启' : '精确闹钟权限未开启',
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '开启后可确保 APP 在后台或手机重启后依然按时弹出打卡提醒。',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        await ref.read(notificationServiceProvider).requestPermissions();
                        await _refreshPermissions();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.terracotta,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('开启'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 今日打卡总览
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '今日习惯打卡',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '已完成 $doneToday / ${dueToday.length} 项 · 坚持让每一天更有掌控感',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    dueToday.isEmpty ? '0%' : '${((doneToday / dueToday.length) * 100).round()}%',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.sageGreen,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          if (habits.isEmpty)
            EmptyStateCard(
              icon: Icons.repeat_rounded,
              title: '还没有固定习惯',
              subtitle: '建立起床、运动、阅读、睡前复盘等长期习惯，系统会按时提醒你。',
              actionLabel: '新建第一个习惯',
              onAction: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => const HabitEditorSheet(),
              ),
            )
          else ...[
            Text(
              '进行中的习惯（${activeHabits.length}）',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            ...activeHabits.map((h) => _buildHabitCard(
                  context,
                  h,
                  todayKey,
                  todayCheckinMap[h.id],
                  AchievementService.calculateHabitStreak(h, checkinsByHabit[h.id] ?? {}),
                )),
            if (pausedHabits.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                '已暂停的习惯（${pausedHabits.length}）',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              ...pausedHabits.map((h) => _buildHabitCard(
                    context,
                    h,
                    todayKey,
                    todayCheckinMap[h.id],
                    AchievementService.calculateHabitStreak(h, checkinsByHabit[h.id] ?? {}),
                  )),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildHabitCard(
    BuildContext context,
    Habit habit,
    String todayKey,
    HabitCheckin? todayCheckin,
    int streak,
  ) {
    final theme = Theme.of(context);
    final isDone = todayCheckin != null;
    final accent = Color(habit.colorHex);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: habit.isPaused ? 0.6 : 1.0,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: habit.isPaused
                          ? null
                          : () => ref.read(dayFlowControllerProvider).toggleHabitCheckin(habit, todayKey),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDone ? AppColors.sageGreen : accent.withValues(alpha: 0.14),
                          border: Border.all(
                            color: isDone ? AppColors.sageGreen : accent,
                            width: 2,
                          ),
                        ),
                        child: Icon(
                          isDone ? Icons.check_rounded : Icons.bolt_rounded,
                          size: 16,
                          color: isDone ? Colors.white : accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            habit.name,
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${habit.reminderTime} · ${_repeatLabel(habit)}${habit.reminderEnabled ? ' · 已设提醒' : ' · 静音'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.terracotta.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.local_fire_department_rounded,
                              size: 14, color: AppColors.terracotta),
                          const SizedBox(width: 3),
                          Text(
                            '$streak 天',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.terracotta,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (habit.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    habit.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (isDone) ...[
                  const SizedBox(height: 6),
                  Text(
                    '今日已打卡 · 实际时间 ${DayFlowDateUtils.formatTime(todayCheckin.checkedAt)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.sageGreen,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.calendar_month_rounded, size: 15),
                      label: const Text('打卡日历'),
                      onPressed: () => showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        builder: (_) => HabitCalendarSheet(habit: habit),
                      ),
                    ),
                    if (!habit.isPaused && !isDone)
                      ActionChip(
                        avatar: const Icon(Icons.snooze_rounded, size: 15),
                        label: Text('稍后 ${habit.snoozeMinutes} 分'),
                        onPressed: () async {
                          await ref.read(notificationServiceProvider).scheduleSnooze(
                                id: habit.id,
                                title: '习惯提醒 · ${habit.name}',
                                body: habit.description.isNotEmpty
                                    ? habit.description
                                    : '别忘了完成「${habit.name}」哦！',
                                minutes: habit.snoozeMinutes,
                                payload: 'habit:${habit.id}',
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('将在 ${habit.snoozeMinutes} 分钟后再次提醒「${habit.name}」')),
                            );
                          }
                        },
                      ),
                    ActionChip(
                      avatar: Icon(habit.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 15),
                      label: Text(habit.isPaused ? '恢复' : '暂停'),
                      onPressed: () async {
                        final updated = habit.copyWith(isPaused: !habit.isPaused);
                        await ref.read(databaseProvider).updateHabit(updated);
                        await ref.read(notificationServiceProvider).scheduleHabitReminders(updated);
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('编辑'),
                      onPressed: () => showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        builder: (_) => HabitEditorSheet(existingHabit: habit),
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.delete_outline_rounded, size: 15, color: AppColors.priorityHigh),
                      label: const Text('删除', style: TextStyle(color: AppColors.priorityHigh)),
                      onPressed: () => _confirmDeleteHabit(context, habit),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteHabit(BuildContext context, Habit habit) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除习惯'),
        content: Text('确定删除习惯「${habit.name}」及其所有历史打卡记录吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.priorityHigh),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(notificationServiceProvider).cancelHabitReminders(habit.id);
      await ref.read(databaseProvider).deleteHabitById(habit.id);
    }
  }
}
