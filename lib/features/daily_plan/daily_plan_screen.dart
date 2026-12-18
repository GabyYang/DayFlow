import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/core/widgets/empty_state.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/features/daily_plan/task_editor_sheet.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DailyPlanScreen extends ConsumerWidget {
  const DailyPlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(selectedDateProvider);
    final dateKey = DayFlowDateUtils.toDateKey(selectedDate);
    final isToday = DayFlowDateUtils.isSameDay(selectedDate, DateTime.now());

    final tasksAsync = ref.watch(tasksForDateProvider(dateKey));
    final habitsAsync = ref.watch(allHabitsProvider);
    final checkinsAsync = ref.watch(checkinsForDateProvider(dateKey));

    final tasks = tasksAsync.value ?? [];
    final allHabits = habitsAsync.value ?? [];
    final checkins = checkinsAsync.value ?? [];
    final checkinMap = {for (final c in checkins) c.habitId: c};

    final dueHabits = allHabits
        .where((h) => !h.isPaused && DayFlowDateUtils.isHabitDueOnDate(h.repeatType, h.repeatDays, selectedDate))
        .toList();

    // 分区：顶部「灵活/全天任务」与下方「时间轴」
    final flexibleTasks = tasks.where((t) => t.scheduledTime == null).toList();
    final timedTasks = tasks.where((t) => t.scheduledTime != null).toList();

    // 统一时间轴条目（定时任务 + 今日到期习惯），按时间先后排序
    final timelineItems = <_TimelineEntry>[
      ...timedTasks.map((t) => _TimelineEntry.task(t)),
      ...dueHabits.map((h) => _TimelineEntry.habit(h, checkinMap[h.id])),
    ]..sort((a, b) {
        final cmp = a.sortMinutes.compareTo(b.sortMinutes);
        if (cmp != 0) return cmp;
        return a.tieOrder.compareTo(b.tieOrder);
      });

    // 分开统计：任务完成率 & 习惯打卡率
    final activeTasks = tasks.where((t) => t.status != 2).toList();
    final doneTasks = activeTasks.where((t) => t.status == 1).length;
    final taskPct = activeTasks.isEmpty ? 0.0 : doneTasks / activeTasks.length;

    final doneHabits = dueHabits.where((h) => checkinMap.containsKey(h.id)).length;
    final habitPct = dueHabits.isEmpty ? 0.0 : doneHabits / dueHabits.length;

    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('DayFlow'),
            Text(
              DayFlowDateUtils.formatFullDateZh(selectedDate),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (!isToday)
            TextButton(
              onPressed: () => ref.read(selectedDateProvider.notifier).goToday(),
              child: const Text('今天'),
            ),
          IconButton(
            tooltip: '前一天',
            onPressed: () => ref.read(selectedDateProvider.notifier).shiftDays(-1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: '选择日期',
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: selectedDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null) {
                ref.read(selectedDateProvider.notifier).setDate(picked);
              }
            },
            icon: const Icon(Icons.calendar_month_rounded, size: 20),
          ),
          IconButton(
            tooltip: '后一天',
            onPressed: () => ref.read(selectedDateProvider.notifier).shiftDays(1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openTaskEditor(context, dateKey),
        icon: const Icon(Icons.add_rounded),
        label: const Text('添加任务'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // 1. 双轨进度总览卡片（任务 & 习惯分开统计）
          _DailyOverviewCard(
            doneTasks: doneTasks,
            totalTasks: activeTasks.length,
            taskPct: taskPct,
            doneHabits: doneHabits,
            totalHabits: dueHabits.length,
            habitPct: habitPct,
          ),
          const SizedBox(height: 18),

          // 2. 灵活 / 全天任务区（支持自由拖动排序）
          Row(
            children: [
              Text(
                '全天 / 灵活任务',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              Text(
                '${flexibleTasks.length} 项 · 长按可拖动排序',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (flexibleTasks.isEmpty)
            Card(
              child: ListTile(
                leading: Icon(Icons.wb_incandescent_outlined, color: theme.colorScheme.primary),
                title: const Text('暂无未定时间的灵活任务'),
                subtitle: const Text('点击右下角添加临时待办，随时自由排序'),
                onTap: () => _openTaskEditor(context, dateKey),
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: flexibleTasks.length,
              onReorder: (oldIndex, newIndex) async {
                if (newIndex > oldIndex) newIndex--;
                final reordered = [...flexibleTasks];
                final item = reordered.removeAt(oldIndex);
                reordered.insert(newIndex, item);
                await ref.read(databaseProvider).updateTaskSortOrders(reordered);
              },
              itemBuilder: (context, index) {
                final task = flexibleTasks[index];
                return Padding(
                  key: ValueKey('flex_${task.id}'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _TaskCard(
                    task: task,
                    showDragHandle: true,
                    onToggle: () => ref.read(dayFlowControllerProvider).toggleTaskCompleted(task),
                    onEdit: () => _openTaskEditor(context, dateKey, existing: task),
                    onAction: (action) => _handleTaskAction(context, ref, task, action),
                  ),
                );
              },
            ),

          const SizedBox(height: 20),

          // 3. 统一时间轴区（定时任务 + 今日到期习惯）
          Row(
            children: [
              Text(
                '今日时间轴',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              Text(
                '定时任务与固定习惯统一排程',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (timelineItems.isEmpty)
            EmptyStateCard(
              icon: Icons.timeline_rounded,
              title: '今天的时间轴还空着',
              subtitle: '为任务设定一个具体时间，或在「打卡」页开启习惯，它们会清晰地排列在这里。',
              actionLabel: '新建定时任务',
              onAction: () => _openTaskEditor(context, dateKey),
            )
          else
            ...timelineItems.asMap().entries.map((entry) {
              final idx = entry.key;
              final item = entry.value;
              final isLast = idx == timelineItems.length - 1;
              return _TimelineRow(
                timeLabel: item.timeLabel,
                isHabit: item.habit != null,
                isDone: item.isDone,
                isLast: isLast,
                child: item.task != null
                    ? _TaskCard(
                        task: item.task!,
                        showDragHandle: false,
                        onToggle: () =>
                            ref.read(dayFlowControllerProvider).toggleTaskCompleted(item.task!),
                        onEdit: () => _openTaskEditor(context, dateKey, existing: item.task!),
                        onAction: (action) => _handleTaskAction(context, ref, item.task!, action),
                      )
                    : _HabitTimelineCard(
                        habit: item.habit!,
                        checkin: item.checkin,
                        onToggle: () => ref
                            .read(dayFlowControllerProvider)
                            .toggleHabitCheckin(item.habit!, dateKey),
                      ),
              );
            }),

          const SizedBox(height: 20),

          // 4. 每日自动完成总结卡片
          _DailySummaryCard(
            dateKey: dateKey,
            doneTasks: doneTasks,
            totalTasks: activeTasks.length,
            skippedTasks: tasks.where((t) => t.status == 2).length,
            doneHabits: doneHabits,
            totalHabits: dueHabits.length,
            onWriteJournal: () => ref.read(currentTabProvider.notifier).setTab(3),
          ),
        ],
      ),
    );
  }

  Future<void> _openTaskEditor(BuildContext context, String dateKey, {DailyTask? existing}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TaskEditorSheet(dateKey: dateKey, existingTask: existing),
    );
  }

  Future<void> _handleTaskAction(
    BuildContext context,
    WidgetRef ref,
    DailyTask task,
    String action,
  ) async {
    final db = ref.read(databaseProvider);
    final messenger = ScaffoldMessenger.of(context);

    switch (action) {
      case 'postpone':
        final nextDay = DayFlowDateUtils.fromDateKey(task.dateKey).add(const Duration(days: 1));
        final nextKey = DayFlowDateUtils.toDateKey(nextDay);
        final oldKey = task.dateKey;
        await db.postponeTask(task.id, nextKey);
        messenger.showSnackBar(
          SnackBar(
            content: Text('已将「${task.title}」延期至 $nextKey'),
            action: SnackBarAction(
              label: '撤销',
              onPressed: () => db.postponeTask(task.id, oldKey),
            ),
          ),
        );
        break;
      case 'skip':
        final prevStatus = task.status;
        await db.setTaskStatus(task.id, 2);
        messenger.showSnackBar(
          SnackBar(
            content: Text('已跳过「${task.title}」'),
            action: SnackBarAction(
              label: '撤销',
              onPressed: () => db.setTaskStatus(task.id, prevStatus),
            ),
          ),
        );
        break;
      case 'pending':
        await db.setTaskStatus(task.id, 0);
        break;
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('删除任务'),
            content: Text('确定要删除任务「${task.title}」吗？'),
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
        if (confirmed == true) {
          await ref.read(notificationServiceProvider).cancelTaskReminder(task.id);
          await db.deleteTaskById(task.id);
          messenger.showSnackBar(
            SnackBar(
              content: Text('已删除「${task.title}」'),
              action: SnackBarAction(
                label: '撤销',
                onPressed: () => db.insertTask(
                  DailyTasksCompanion.insert(
                    dateKey: task.dateKey,
                    title: task.title,
                    description: drift.Value(task.description),
                    scheduledTime: drift.Value(task.scheduledTime),
                    priority: drift.Value(task.priority),
                    status: drift.Value(task.status),
                    sortOrder: drift.Value(task.sortOrder),
                    isAdHoc: drift.Value(task.isAdHoc),
                    weeklyPlanId: drift.Value(task.weeklyPlanId),
                    monthlyPlanId: drift.Value(task.monthlyPlanId),
                  ),
                ),
              ),
            ),
          );
        }
        break;
    }
  }
}

class _TimelineEntry {
  final DailyTask? task;
  final Habit? habit;
  final HabitCheckin? checkin;

  _TimelineEntry.task(this.task)
      : habit = null,
        checkin = null;

  _TimelineEntry.habit(this.habit, this.checkin) : task = null;

  String get timeLabel => task?.scheduledTime ?? habit!.reminderTime;
  int get sortMinutes => DayFlowDateUtils.timeToMinutes(timeLabel);
  int get tieOrder => task != null ? task!.sortOrder : (1000 + habit!.sortOrder);
  bool get isDone => task != null ? task!.status == 1 : checkin != null;
}

class _DailyOverviewCard extends StatelessWidget {
  final int doneTasks;
  final int totalTasks;
  final double taskPct;
  final int doneHabits;
  final int totalHabits;
  final double habitPct;

  const _DailyOverviewCard({
    required this.doneTasks,
    required this.totalTasks,
    required this.taskPct,
    required this.doneHabits,
    required this.totalHabits,
    required this.habitPct,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Expanded(
              child: _ProgressRingTile(
                label: '今日任务',
                valueText: '$doneTasks / $totalTasks',
                pct: taskPct,
                color: AppColors.sageGreen,
              ),
            ),
            Container(
              width: 1,
              height: 54,
              color: theme.dividerColor,
            ),
            Expanded(
              child: _ProgressRingTile(
                label: '习惯打卡',
                valueText: '$doneHabits / $totalHabits',
                pct: habitPct,
                color: AppColors.terracotta,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressRingTile extends StatelessWidget {
  final String label;
  final String valueText;
  final double pct;
  final Color color;

  const _ProgressRingTile({
    required this.label,
    required this.valueText,
    required this.pct,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: pct,
                strokeWidth: 5,
                backgroundColor: color.withValues(alpha: 0.16),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
              Text(
                '${(pct * 100).round()}%',
                style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              valueText,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  final String timeLabel;
  final bool isHabit;
  final bool isDone;
  final bool isLast;
  final Widget child;

  const _TimelineRow({
    required this.timeLabel,
    required this.isHabit,
    required this.isDone,
    required this.isLast,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dotColor = isDone
        ? AppColors.sageGreen
        : (isHabit ? AppColors.terracotta : AppColors.warmAmber);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 50,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                timeLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 22,
            child: Column(
              children: [
                const SizedBox(height: 16),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: theme.dividerColor,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final DailyTask task;
  final bool showDragHandle;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final ValueChanged<String> onAction;

  const _TaskCard({
    required this.task,
    required this.showDragHandle,
    required this.onToggle,
    required this.onEdit,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDone = task.status == 1;
    final isSkipped = task.status == 2;
    final pColor = AppColors.priorityColor(task.priority);

    return Card(
      color: isDone
          ? theme.colorScheme.surface.withValues(alpha: 0.72)
          : theme.cardTheme.color,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // 圆形打卡勾选动画按钮
              GestureDetector(
                onTap: onToggle,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDone ? AppColors.sageGreen : Colors.transparent,
                    border: Border.all(
                      color: isDone ? AppColors.sageGreen : pColor,
                      width: 2,
                    ),
                  ),
                  child: isDone
                      ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            task.title,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              decoration:
                                  (isDone || isSkipped) ? TextDecoration.lineThrough : null,
                              color: (isDone || isSkipped)
                                  ? theme.colorScheme.onSurfaceVariant
                                  : null,
                            ),
                          ),
                        ),
                        if (task.isAdHoc)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.softBlue.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              '临时',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.softBlue,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (task.description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        task.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _MiniTag(
                          label: AppColors.priorityLabel(task.priority),
                          color: pColor,
                        ),
                        if (isDone && task.completedAt != null)
                          _MiniTag(
                            label: '完成于 ${DayFlowDateUtils.formatTime(task.completedAt!)}',
                            color: AppColors.sageGreen,
                          ),
                        if (isSkipped)
                          const _MiniTag(label: '已跳过', color: Colors.grey),
                      ],
                    ),
                  ],
                ),
              ),
              if (showDragHandle)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(Icons.drag_indicator_rounded, size: 18, color: Colors.grey),
                ),
              PopupMenuButton<String>(
                onSelected: onAction,
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'postpone', child: Text('顺延至明天')),
                  if (!isSkipped) const PopupMenuItem(value: 'skip', child: Text('跳过此任务')),
                  if (isDone || isSkipped)
                    const PopupMenuItem(value: 'pending', child: Text('标记为未完成')),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('删除', style: TextStyle(color: AppColors.priorityHigh)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitTimelineCard extends StatelessWidget {
  final Habit habit;
  final HabitCheckin? checkin;
  final VoidCallback onToggle;

  const _HabitTimelineCard({
    required this.habit,
    required this.checkin,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDone = checkin != null;
    final accent = Color(habit.colorHex);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDone ? AppColors.sageGreen : accent.withValues(alpha: 0.14),
                  border: Border.all(
                    color: isDone ? AppColors.sageGreen : accent,
                    width: 1.8,
                  ),
                ),
                child: Icon(
                  isDone ? Icons.check_rounded : Icons.repeat_rounded,
                  size: 15,
                  color: isDone ? Colors.white : accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            habit.name,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              decoration: isDone ? TextDecoration.lineThrough : null,
                              color: isDone ? theme.colorScheme.onSurfaceVariant : null,
                            ),
                          ),
                        ),
                        _MiniTag(label: '习惯', color: accent),
                      ],
                    ),
                    if (habit.description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        habit.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (isDone) ...[
                      const SizedBox(height: 4),
                      Text(
                        '已打卡 · ${DayFlowDateUtils.formatTime(checkin!.checkedAt)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.sageGreen,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailySummaryCard extends StatelessWidget {
  final String dateKey;
  final int doneTasks;
  final int totalTasks;
  final int skippedTasks;
  final int doneHabits;
  final int totalHabits;
  final VoidCallback onWriteJournal;

  const _DailySummaryCard({
    required this.dateKey,
    required this.doneTasks,
    required this.totalTasks,
    required this.skippedTasks,
    required this.doneHabits,
    required this.totalHabits,
    required this.onWriteJournal,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allDone = (totalTasks + totalHabits) > 0 &&
        doneTasks == totalTasks &&
        doneHabits == totalHabits;

    final message = allDone
        ? '太棒了！今日所有计划与习惯均已达成，值得在日记里记下这份成就感。'
        : '今日已完成 $doneTasks/$totalTasks 项任务、$doneHabits/$totalHabits 项习惯${skippedTasks > 0 ? '（跳过 $skippedTasks 项）' : ''}，稳步推进就是最好的成长。';

    return Card(
      color: theme.colorScheme.primary.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  '每日完成总结 · $dateKey',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: onWriteJournal,
                icon: const Icon(Icons.menu_book_rounded, size: 16),
                label: const Text('记录今日手账日记'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}
