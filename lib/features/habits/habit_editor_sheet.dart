import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HabitEditorSheet extends ConsumerStatefulWidget {
  final Habit? existingHabit;

  const HabitEditorSheet({super.key, this.existingHabit});

  @override
  ConsumerState<HabitEditorSheet> createState() => _HabitEditorSheetState();
}

class _HabitEditorSheetState extends ConsumerState<HabitEditorSheet> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _reminderTime = '08:30';
  String _repeatType = 'daily';
  Set<int> _customDays = {1, 2, 3, 4, 5, 6, 7};
  bool _reminderEnabled = true;
  int _snoozeMinutes = 10;
  int _colorHex = 0xFF4F8A6B;

  static const _palette = [
    0xFF4F8A6B,
    0xFFD97B59,
    0xFFD9A04C,
    0xFF5C85A6,
    0xFF8C7AA9,
    0xFF5A9A9A,
  ];

  @override
  void initState() {
    super.initState();
    final h = widget.existingHabit;
    if (h != null) {
      _nameCtrl.text = h.name;
      _descCtrl.text = h.description;
      _reminderTime = h.reminderTime;
      _repeatType = h.repeatType;
      _customDays = h.repeatDays
          .split(',')
          .map((e) => int.tryParse(e.trim()))
          .whereType<int>()
          .toSet();
      if (_customDays.isEmpty) _customDays = {1, 2, 3, 4, 5, 6, 7};
      _reminderEnabled = h.reminderEnabled;
      _snoozeMinutes = h.snoozeMinutes;
      _colorHex = h.colorHex;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final parts = _reminderTime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 8,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 30) : 30,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() {
        _reminderTime =
            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入习惯名称')),
      );
      return;
    }

    final db = ref.read(databaseProvider);
    final notifications = ref.read(notificationServiceProvider);
    final daysCsv = (_customDays.toList()..sort()).join(',');

    if (widget.existingHabit == null) {
      final all = await db.getAllHabits();
      final id = await db.insertHabit(
        HabitsCompanion.insert(
          name: name,
          description: drift.Value(_descCtrl.text.trim()),
          reminderTime: _reminderTime,
          repeatType: drift.Value(_repeatType),
          repeatDays: drift.Value(daysCsv.isEmpty ? '1,2,3,4,5,6,7' : daysCsv),
          reminderEnabled: drift.Value(_reminderEnabled),
          snoozeMinutes: drift.Value(_snoozeMinutes),
          colorHex: drift.Value(_colorHex),
          sortOrder: drift.Value(all.length),
        ),
      );
      final created = await (db.select(db.habits)..where((t) => t.id.equals(id))).getSingle();
      await notifications.scheduleHabitReminders(created);
    } else {
      final updated = widget.existingHabit!.copyWith(
        name: name,
        description: _descCtrl.text.trim(),
        reminderTime: _reminderTime,
        repeatType: _repeatType,
        repeatDays: daysCsv.isEmpty ? '1,2,3,4,5,6,7' : daysCsv,
        reminderEnabled: _reminderEnabled,
        snoozeMinutes: _snoozeMinutes,
        colorHex: _colorHex,
      );
      await db.updateHabit(updated);
      await notifications.scheduleHabitReminders(updated);
    }

    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              widget.existingHabit == null ? '新建固定习惯' : '编辑习惯',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              autofocus: widget.existingHabit == null,
              decoration: const InputDecoration(
                labelText: '习惯名称',
                hintText: '例如：晨间运动、阅读 30 分钟、睡前复盘',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              decoration: const InputDecoration(
                labelText: '习惯说明（可选）',
                hintText: '提醒自己为什么坚持这个习惯',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text('执行与提醒时间', style: theme.textTheme.labelLarge),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.alarm_rounded, size: 18),
                  label: Text(_reminderTime),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text('重复周期', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'daily', label: Text('每天')),
                ButtonSegment(value: 'weekdays', label: Text('工作日')),
                ButtonSegment(value: 'custom', label: Text('自定义')),
              ],
              selected: {_repeatType == 'weekly' ? 'custom' : _repeatType},
              onSelectionChanged: (v) => setState(() => _repeatType = v.first),
            ),
            if (_repeatType == 'custom' || _repeatType == 'weekly') ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: List.generate(7, (idx) {
                  final wd = idx + 1;
                  final selected = _customDays.contains(wd);
                  return FilterChip(
                    label: Text('周${DayFlowDateUtils.weekdayShortZh(wd)}'),
                    selected: selected,
                    onSelected: (v) {
                      setState(() {
                        if (v) {
                          _customDays.add(wd);
                        } else if (_customDays.length > 1) {
                          _customDays.remove(wd);
                        }
                      });
                    },
                  );
                }),
              ),
            ],
            const SizedBox(height: 14),
            Text('主题标识色', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Row(
              children: _palette.map((hex) {
                final selected = _colorHex == hex;
                return GestureDetector(
                  onTap: () => setState(() => _colorHex = hex),
                  child: Container(
                    width: 30,
                    height: 30,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      color: Color(hex),
                      shape: BoxShape.circle,
                      border: selected ? Border.all(color: theme.colorScheme.onSurface, width: 2.5) : null,
                    ),
                    child: selected ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('开启定时系统通知提醒'),
              subtitle: const Text('到点弹出手机通知，支持后台与重启恢复'),
              value: _reminderEnabled,
              onChanged: (v) => setState(() => _reminderEnabled = v),
            ),
            if (_reminderEnabled) ...[
              Row(
                children: [
                  Text('稍后提醒间隔（Snooze）', style: theme.textTheme.bodyMedium),
                  const Spacer(),
                  DropdownButton<int>(
                    value: _snoozeMinutes,
                    items: const [
                      DropdownMenuItem(value: 5, child: Text('5 分钟')),
                      DropdownMenuItem(value: 10, child: Text('10 分钟')),
                      DropdownMenuItem(value: 15, child: Text('15 分钟')),
                      DropdownMenuItem(value: 30, child: Text('30 分钟')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _snoozeMinutes = v);
                    },
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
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
                  widget.existingHabit == null ? '创建习惯并开启提醒' : '保存修改',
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
