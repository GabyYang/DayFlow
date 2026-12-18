import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TaskEditorSheet extends ConsumerStatefulWidget {
  final String dateKey;
  final DailyTask? existingTask;
  final int? presetWeeklyPlanId;
  final int? presetMonthlyPlanId;

  const TaskEditorSheet({
    super.key,
    required this.dateKey,
    this.existingTask,
    this.presetWeeklyPlanId,
    this.presetMonthlyPlanId,
  });

  @override
  ConsumerState<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<TaskEditorSheet> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  late String _dateKey;
  String? _scheduledTime;
  int _priority = 1;
  bool _isAdHoc = false;
  int? _weeklyPlanId;
  int? _monthlyPlanId;

  @override
  void initState() {
    super.initState();
    final t = widget.existingTask;
    _dateKey = t?.dateKey ?? widget.dateKey;
    if (t != null) {
      _titleController.text = t.title;
      _descController.text = t.description;
      _scheduledTime = t.scheduledTime;
      _priority = t.priority;
      _isAdHoc = t.isAdHoc;
      _weeklyPlanId = t.weeklyPlanId;
      _monthlyPlanId = t.monthlyPlanId;
    } else {
      _weeklyPlanId = widget.presetWeeklyPlanId;
      _monthlyPlanId = widget.presetMonthlyPlanId;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    TimeOfDay initial = TimeOfDay.now();
    if (_scheduledTime != null && _scheduledTime!.contains(':')) {
      final parts = _scheduledTime!.split(':');
      initial = TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 9,
        minute: int.tryParse(parts[1]) ?? 0,
      );
    }
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() {
        _scheduledTime =
            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _pickDate() async {
    final current = DayFlowDateUtils.fromDateKey(_dateKey);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _dateKey = DayFlowDateUtils.toDateKey(picked));
    }
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入任务名称')),
      );
      return;
    }

    final db = ref.read(databaseProvider);
    final notifications = ref.read(notificationServiceProvider);

    if (widget.existingTask == null) {
      final existingTasks = await db.getTasksForDate(_dateKey);
      final id = await db.insertTask(
        DailyTasksCompanion.insert(
          dateKey: _dateKey,
          title: title,
          description: drift.Value(_descController.text.trim()),
          scheduledTime: drift.Value(_scheduledTime),
          priority: drift.Value(_priority),
          sortOrder: drift.Value(existingTasks.length),
          isAdHoc: drift.Value(_isAdHoc),
          weeklyPlanId: drift.Value(_weeklyPlanId),
          monthlyPlanId: drift.Value(_monthlyPlanId),
        ),
      );
      final created = await (db.select(db.dailyTasks)..where((t) => t.id.equals(id))).getSingle();
      await notifications.scheduleTaskReminder(created);
    } else {
      final updated = widget.existingTask!.copyWith(
        dateKey: _dateKey,
        title: title,
        description: _descController.text.trim(),
        scheduledTime: drift.Value(_scheduledTime),
        priority: _priority,
        isAdHoc: _isAdHoc,
        weeklyPlanId: drift.Value(_weeklyPlanId),
        monthlyPlanId: drift.Value(_monthlyPlanId),
      );
      await db.updateTask(updated);
      await notifications.scheduleTaskReminder(updated);
    }

    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dt = DayFlowDateUtils.fromDateKey(_dateKey);
    final weekStart = DayFlowDateUtils.weekStartKey(dt);
    final ym = DayFlowDateUtils.toYearMonth(dt);
    final weeklyPlans = ref.watch(weeklyPlansProvider(weekStart)).value ?? [];
    final monthlyPlans = ref.watch(monthlyPlansProvider(ym)).value ?? [];

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.existingTask == null ? '新建每日任务' : '编辑任务',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              autofocus: widget.existingTask == null,
              decoration: const InputDecoration(
                labelText: '任务名称',
                hintText: '例如：完成周报、背 30 个单词...',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '任务描述（可选）',
                hintText: '补充具体步骤或备注',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(_dateKey),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickTime,
                    icon: const Icon(Icons.schedule_rounded, size: 16),
                    label: Text(_scheduledTime ?? '全天 / 灵活'),
                  ),
                ),
                if (_scheduledTime != null)
                  IconButton(
                    tooltip: '清除时间（改为灵活任务）',
                    onPressed: () => setState(() => _scheduledTime = null),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('优先级', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('低优先')),
                ButtonSegment(value: 1, label: Text('中优先')),
                ButtonSegment(value: 2, label: Text('高优先')),
              ],
              selected: {_priority},
              onSelectionChanged: (v) => setState(() => _priority = v.first),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('标记为临时新增任务'),
              subtitle: const Text('不属于原计划的临时待办'),
              value: _isAdHoc,
              onChanged: (v) => setState(() => _isAdHoc = v),
            ),
            if (weeklyPlans.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<int?>(
                initialValue: weeklyPlans.any((w) => w.id == _weeklyPlanId) ? _weeklyPlanId : null,
                decoration: const InputDecoration(labelText: '关联本周目标（可选）'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('不关联周目标')),
                  ...weeklyPlans.map((w) => DropdownMenuItem<int?>(
                        value: w.id,
                        child: Text(w.title, overflow: TextOverflow.ellipsis),
                      )),
                ],
                onChanged: (v) => setState(() => _weeklyPlanId = v),
              ),
            ],
            if (monthlyPlans.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                initialValue: monthlyPlans.any((m) => m.id == _monthlyPlanId) ? _monthlyPlanId : null,
                decoration: const InputDecoration(labelText: '关联本月目标（可选）'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('不关联月目标')),
                  ...monthlyPlans.map((m) => DropdownMenuItem<int?>(
                        value: m.id,
                        child: Text(m.title, overflow: TextOverflow.ellipsis),
                      )),
                ],
                onChanged: (v) => setState(() => _monthlyPlanId = v),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.sageGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  widget.existingTask == null ? '添加到今日计划' : '保存修改',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
