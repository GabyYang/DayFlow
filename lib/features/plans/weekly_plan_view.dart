import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/core/widgets/empty_state.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/features/daily_plan/task_editor_sheet.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class WeeklyPlanView extends ConsumerStatefulWidget {
  const WeeklyPlanView({super.key});

  @override
  ConsumerState<WeeklyPlanView> createState() => _WeeklyPlanViewState();
}

class _WeeklyPlanViewState extends ConsumerState<WeeklyPlanView> {
  late DateTime _weekStart;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDay = DateTime(now.year, now.month, now.day);
    _weekStart = DayFlowDateUtils.startOfWeek(_selectedDay);
  }

  void _shiftWeek(int weeks) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: weeks * 7));
      _selectedDay = _weekStart;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = DayFlowDateUtils.daysInWeek(_weekStart);
    final weekStartKey = DayFlowDateUtils.toDateKey(_weekStart);
    final weekEndKey = DayFlowDateUtils.toDateKey(days.last);
    final selectedKey = DayFlowDateUtils.toDateKey(_selectedDay);

    final weeklyPlans = ref.watch(weeklyPlansProvider(weekStartKey)).value ?? [];
    final allTasks = ref.watch(allTasksProvider).value ?? [];

    final weekTasks = allTasks
        .where((t) => t.dateKey.compareTo(weekStartKey) >= 0 && t.dateKey.compareTo(weekEndKey) <= 0)
        .toList();
    final activeWeekTasks = weekTasks.where((t) => t.status != 2).toList();
    final doneWeekTasks = activeWeekTasks.where((t) => t.status == 1).length;
    final weekRate = activeWeekTasks.isEmpty ? 0.0 : doneWeekTasks / activeWeekTasks.length;

    final selectedDayTasks = weekTasks.where((t) => t.dateKey == selectedKey).toList();

    final completedGoals = weeklyPlans.where((g) => g.isCompleted).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        // 1. 周切换栏
        Row(
          children: [
            IconButton(
              onPressed: () => _shiftWeek(-1),
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: '上一周',
            ),
            Expanded(
              child: Text(
                '${_weekStart.month}月${_weekStart.day}日 - ${days.last.month}月${days.last.day}日',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              onPressed: () => _shiftWeek(1),
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: '下一周',
            ),
          ],
        ),
        const SizedBox(height: 8),

        // 2. 周一至周日排期条
        Row(
          children: days.map((d) {
            final k = DayFlowDateUtils.toDateKey(d);
            final isSelected = k == selectedKey;
            final isToday = DayFlowDateUtils.isSameDay(d, DateTime.now());
            final dayCount = weekTasks.where((t) => t.dateKey == k).length;
            final dayDone = weekTasks.where((t) => t.dateKey == k && t.status == 1).length;

            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _selectedDay = d),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.sageGreen
                        : (isToday
                            ? AppColors.sageGreen.withValues(alpha: 0.12)
                            : theme.cardTheme.color),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected ? AppColors.sageGreen : theme.dividerColor,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        DayFlowDateUtils.weekdayShortZh(d.weekday),
                        style: TextStyle(
                          fontSize: 11,
                          color: isSelected ? Colors.white70 : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${d.day}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? Colors.white : null,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dayCount == 0 ? '·' : '$dayDone/$dayCount',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : AppColors.sageGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // 3. 本周进度与顺延操作卡片
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '本周任务完成率 ${(weekRate * 100).round()}%',
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '任务 $doneWeekTasks/${activeWeekTasks.length} · 周目标 $completedGoals/${weeklyPlans.length}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final moved = await ref
                            .read(dayFlowControllerProvider)
                            .rolloverUnfinishedWeekTasks(_weekStart);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                moved > 0 ? '已将 $moved 项未完成任务顺延至下周' : '本周没有待顺延的未完成任务',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.fast_forward_rounded, size: 16),
                      label: const Text('未完成顺延'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: weekRate,
                    minHeight: 8,
                    backgroundColor: AppColors.sageGreen.withValues(alpha: 0.14),
                    valueColor: const AlwaysStoppedAnimation(AppColors.sageGreen),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // 4. 本周核心目标区
        Row(
          children: [
            Expanded(
              child: Text(
                '本周核心目标',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _openWeeklyGoalDialog(context, weekStartKey),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('新增周目标'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (weeklyPlans.isEmpty)
          EmptyStateCard(
            icon: Icons.flag_rounded,
            title: '还没有设定本周目标',
            subtitle: '先定下 1~3 个本周最重要的核心目标，再拆分成具体日期的每日任务。',
            actionLabel: '制定本周目标',
            onAction: () => _openWeeklyGoalDialog(context, weekStartKey),
          )
        else
          ...weeklyPlans.map((goal) {
            final linkedTasks = allTasks.where((t) => t.weeklyPlanId == goal.id).toList();
            final active = linkedTasks.where((t) => t.status != 2).toList();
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
                                ? () => ref.read(dayFlowControllerProvider).toggleWeeklyPlanManual(goal)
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
                            child: Text(
                              goal.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                decoration: goal.isCompleted ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              builder: (_) => TaskEditorSheet(
                                dateKey: selectedKey,
                                presetWeeklyPlanId: goal.id,
                                presetMonthlyPlanId: goal.monthlyPlanId,
                              ),
                            ),
                            icon: const Icon(Icons.subdirectory_arrow_right_rounded, size: 16),
                            label: const Text('拆任务'),
                          ),
                          IconButton(
                            tooltip: '删除周目标',
                            onPressed: () => _confirmDeleteWeeklyGoal(context, goal),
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
                                ? (goal.isCompleted ? '已手动完成' : '暂无子任务')
                                : '$done / ${active.length} 项',
                            style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),

        const SizedBox(height: 18),

        // 5. 选中日期的任务列表
        Row(
          children: [
            Expanded(
              child: Text(
                '${DayFlowDateUtils.formatMonthDayZh(_selectedDay)} 安排',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            TextButton.icon(
              onPressed: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => TaskEditorSheet(dateKey: selectedKey),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('添加到该日'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (selectedDayTasks.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.event_available_rounded),
              title: Text('这一天暂无排期任务'),
              subtitle: Text('点击右上角「添加到该日」或从周目标拆分任务'),
            ),
          )
        else
          ...selectedDayTasks.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: IconButton(
                      icon: Icon(
                        t.status == 1
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: t.status == 1 ? AppColors.sageGreen : AppColors.priorityColor(t.priority),
                      ),
                      onPressed: () => ref.read(dayFlowControllerProvider).toggleTaskCompleted(t),
                    ),
                    title: Text(
                      t.title,
                      style: TextStyle(
                        decoration: t.status == 1 ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: Text(t.scheduledTime ?? '全天 / 灵活任务'),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                    onTap: () => showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => TaskEditorSheet(dateKey: t.dateKey, existingTask: t),
                    ),
                  ),
                ),
              )),

        const SizedBox(height: 16),

        // 6. 自动周总结
        Card(
          color: AppColors.terracotta.withValues(alpha: 0.09),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.summarize_rounded, size: 18, color: AppColors.terracotta),
                    const SizedBox(width: 8),
                    Text(
                      '本周自动总结',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '本周共规划 ${activeWeekTasks.length} 项任务，已完成 $doneWeekTasks 项（完成率 ${(weekRate * 100).round()}%）；'
                  '核心目标达成 $completedGoals/${weeklyPlans.length} 个。',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openWeeklyGoalDialog(BuildContext context, String weekStartKey) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ym = weekStartKey.substring(0, 7);
    final monthlyPlans = ref.read(monthlyPlansProvider(ym)).value ?? [];
    int? selectedMonthlyId;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('新增本周核心目标'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: '目标标题', hintText: '例如：完成英语阅读 5 篇'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: '说明（可选）'),
              ),
              if (monthlyPlans.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: selectedMonthlyId,
                  decoration: const InputDecoration(labelText: '归属本月目标（可选）'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('不关联月目标')),
                    ...monthlyPlans.map((m) => DropdownMenuItem<int?>(
                          value: m.id,
                          child: Text(m.title, overflow: TextOverflow.ellipsis),
                        )),
                  ],
                  onChanged: (v) => setDialogState(() => selectedMonthlyId = v),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await ref.read(databaseProvider).insertWeeklyPlan(
                      WeeklyPlansCompanion.insert(
                        weekStartDate: weekStartKey,
                        title: titleCtrl.text.trim(),
                        description: drift.Value(descCtrl.text.trim()),
                        monthlyPlanId: drift.Value(selectedMonthlyId),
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

  Future<void> _confirmDeleteWeeklyGoal(BuildContext context, WeeklyPlan goal) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除周目标'),
        content: Text('确定删除周目标「${goal.title}」吗？（已拆分的每日任务会保留）'),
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
      await ref.read(databaseProvider).deleteWeeklyPlanById(goal.id);
    }
  }
}
