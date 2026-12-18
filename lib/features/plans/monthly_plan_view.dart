import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/core/widgets/empty_state.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/features/daily_plan/task_editor_sheet.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MonthlyPlanView extends ConsumerStatefulWidget {
  const MonthlyPlanView({super.key});

  @override
  ConsumerState<MonthlyPlanView> createState() => _MonthlyPlanViewState();
}

class _MonthlyPlanViewState extends ConsumerState<MonthlyPlanView> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ym = DayFlowDateUtils.toYearMonth(_month);
    final daysCount = DayFlowDateUtils.daysInMonth(_month.year, _month.month);
    final firstWeekday = _month.weekday; // 1=Mon .. 7=Sun

    final monthlyPlans = ref.watch(monthlyPlansProvider(ym)).value ?? [];
    final allWeekly = ref.watch(allWeeklyPlansProvider).value ?? [];
    final allTasks = ref.watch(allTasksProvider).value ?? [];

    final monthTasks = allTasks.where((t) => t.dateKey.startsWith(ym)).toList();
    final activeMonthTasks = monthTasks.where((t) => t.status != 2).toList();
    final doneMonthTasks = activeMonthTasks.where((t) => t.status == 1).length;
    final monthRate = activeMonthTasks.isEmpty ? 0.0 : doneMonthTasks / activeMonthTasks.length;

    final tasksByDate = <String, List<DailyTask>>{};
    for (final t in monthTasks) {
      tasksByDate.putIfAbsent(t.dateKey, () => []).add(t);
    }

    final completedGoals = monthlyPlans.where((g) => g.isCompleted).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        // 1. 月份切换栏
        Row(
          children: [
            IconButton(
              onPressed: () => _shiftMonth(-1),
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: '上个月',
            ),
            Expanded(
              child: Text(
                '${_month.year}年 ${_month.month}月',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              onPressed: () => _shiftMonth(1),
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: '下个月',
            ),
          ],
        ),
        const SizedBox(height: 8),

        // 2. 月历任务分布网格
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: List.generate(
                    7,
                    (i) => Expanded(
                      child: Center(
                        child: Text(
                          DayFlowDateUtils.weekdayShortZh(i + 1),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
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
                    crossAxisSpacing: 4,
                    childAspectRatio: 1.0,
                  ),
                  itemCount: (firstWeekday - 1) + daysCount,
                  itemBuilder: (context, index) {
                    if (index < firstWeekday - 1) return const SizedBox.shrink();
                    final day = index - (firstWeekday - 1) + 1;
                    final dt = DateTime(_month.year, _month.month, day);
                    final key = DayFlowDateUtils.toDateKey(dt);
                    final dayTasks = tasksByDate[key] ?? [];
                    final allDone = dayTasks.isNotEmpty && dayTasks.every((t) => t.status == 1);
                    final isToday = DayFlowDateUtils.isSameDay(dt, DateTime.now());

                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        ref.read(selectedDateProvider.notifier).setDate(dt);
                        ref.read(currentTabProvider.notifier).setTab(0);
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: isToday
                              ? AppColors.sageGreen.withValues(alpha: 0.16)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: isToday ? Border.all(color: AppColors.sageGreen, width: 1.2) : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$day',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 3),
                            if (dayTasks.isNotEmpty)
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: allDone ? AppColors.sageGreen : AppColors.terracotta,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 3. 本月整体进度
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '本月整体完成进度',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    Text(
                      '${(monthRate * 100).round()}%',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.sageGreen,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: monthRate,
                    minHeight: 8,
                    backgroundColor: AppColors.sageGreen.withValues(alpha: 0.15),
                    valueColor: const AlwaysStoppedAnimation(AppColors.sageGreen),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '月内任务完成 $doneMonthTasks/${activeMonthTasks.length} · 月度核心目标达成 $completedGoals/${monthlyPlans.length}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // 4. 月度核心目标列表
        Row(
          children: [
            Expanded(
              child: Text(
                '本月核心目标',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _openMonthlyGoalDialog(context, ym),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('新增月目标'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (monthlyPlans.isEmpty)
          EmptyStateCard(
            icon: Icons.track_changes_rounded,
            title: '还没有设定本月核心目标',
            subtitle: '先确立本月最重要的 1~3 个长期目标，再拆分为周目标与每日任务。',
            actionLabel: '创建月度目标',
            onAction: () => _openMonthlyGoalDialog(context, ym),
          )
        else
          ...monthlyPlans.map((goal) {
            final childWeeklyIds = allWeekly
                .where((w) => w.monthlyPlanId == goal.id)
                .map((w) => w.id)
                .toSet();
            // 去重统计：直接挂在月目标下的任务 + 挂在子周目标下的任务
            final uniqueTasks = allTasks.where((t) {
              return t.monthlyPlanId == goal.id ||
                  (t.weeklyPlanId != null && childWeeklyIds.contains(t.weeklyPlanId));
            }).toList();
            final active = uniqueTasks.where((t) => t.status != 2).toList();
            final done = active.where((t) => t.status == 1).length;
            final progress = active.isEmpty ? (goal.isCompleted ? 1.0 : 0.0) : done / active.length;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: active.isEmpty
                                ? () => ref.read(dayFlowControllerProvider).toggleMonthlyPlanManual(goal)
                                : null,
                            child: Icon(
                              goal.isCompleted
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: goal.isCompleted ? AppColors.sageGreen : Color(goal.colorHex),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  goal.title,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    decoration: goal.isCompleted ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                                if (goal.deadline != null)
                                  Text(
                                    '截止日期：${goal.deadline}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: AppColors.terracotta,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '删除月目标',
                            onPressed: () => _confirmDeleteMonthlyGoal(context, goal),
                            icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          ),
                        ],
                      ),
                      if (goal.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          goal.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 6,
                                backgroundColor: Color(goal.colorHex).withValues(alpha: 0.16),
                                valueColor: AlwaysStoppedAnimation(Color(goal.colorHex)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            active.isEmpty
                                ? (goal.isCompleted ? '已完成' : '待拆分')
                                : '$done/${active.length} 项',
                            style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.view_week_rounded, size: 15),
                            label: const Text('拆分为周目标'),
                            onPressed: () => _decomposeToWeeklyGoal(context, goal),
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.add_task_rounded, size: 15),
                            label: const Text('拆分为每日任务'),
                            onPressed: () => showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              builder: (_) => TaskEditorSheet(
                                dateKey: DayFlowDateUtils.todayKey(),
                                presetMonthlyPlanId: goal.id,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),

        const SizedBox(height: 14),

        // 5. 月度自动总结
        Card(
          color: AppColors.warmAmber.withValues(alpha: 0.12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_graph_rounded, size: 18, color: AppColors.warmAmber),
                    const SizedBox(width: 8),
                    Text(
                      '$ym 月度总结',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '本月累计完成 $doneMonthTasks 项任务（完成率 ${(monthRate * 100).round()}%），'
                  '达成 $completedGoals/${monthlyPlans.length} 个核心月目标。点击上方月历任意日期可直达该日时间轴。',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openMonthlyGoalDialog(BuildContext context, String ym) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String? deadline;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('新增月度核心目标'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: '目标名称', hintText: '例如：读完 2 本专业书籍'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: '目标描述（可选）'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: DateTime(_month.year, _month.month,
                              DayFlowDateUtils.daysInMonth(_month.year, _month.month)),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setDialogState(() => deadline = DayFlowDateUtils.toDateKey(picked));
                        }
                      },
                      icon: const Icon(Icons.event_rounded, size: 16),
                      label: Text(deadline == null ? '设置截止日期（可选）' : '截止：$deadline'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await ref.read(databaseProvider).insertMonthlyPlan(
                      MonthlyPlansCompanion.insert(
                        yearMonth: ym,
                        title: titleCtrl.text.trim(),
                        description: drift.Value(descCtrl.text.trim()),
                        deadline: drift.Value(deadline),
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _decomposeToWeeklyGoal(BuildContext context, MonthlyPlan monthlyGoal) async {
    final titleCtrl = TextEditingController();
    final weekStart = DayFlowDateUtils.weekStartKey(DateTime.now());
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('为「${monthlyGoal.title}」拆分周目标'),
        content: TextField(
          controller: titleCtrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: '本周子目标名称',
            hintText: '将添加到本周（$weekStart 所在周）',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              await ref.read(databaseProvider).insertWeeklyPlan(
                    WeeklyPlansCompanion.insert(
                      weekStartDate: weekStart,
                      title: titleCtrl.text.trim(),
                      monthlyPlanId: drift.Value(monthlyGoal.id),
                    ),
                  );
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已拆分为本周目标，可在「周计划」中查看')),
                );
              }
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteMonthlyGoal(BuildContext context, MonthlyPlan goal) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除月度目标'),
        content: Text('确定删除「${goal.title}」吗？（关联的周目标和每日任务会保留）'),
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
      await ref.read(databaseProvider).deleteMonthlyPlanById(goal.id);
    }
  }
}
