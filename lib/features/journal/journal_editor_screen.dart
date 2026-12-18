import 'dart:io';

import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

class JournalMood {
  final String key;
  final String label;
  final String emoji;
  final Color color;

  const JournalMood(this.key, this.label, this.emoji, this.color);

  static const List<JournalMood> all = [
    JournalMood('happy', '开心', '😊', Color(0xFFD9A04C)),
    JournalMood('calm', '平静', '🌿', Color(0xFF4F8A6B)),
    JournalMood('fulfilled', '充实', '✨', Color(0xFFD97B59)),
    JournalMood('excited', '兴奋', '🎉', Color(0xFFE06D44)),
    JournalMood('tired', '疲惫', '🌙', Color(0xFF5C85A6)),
    JournalMood('anxious', '焦虑', '🌧️', Color(0xFF8C7AA9)),
  ];

  static JournalMood fromKey(String key) {
    return all.firstWhere((m) => m.key == key, orElse: () => all[1]);
  }
}

class JournalEditorScreen extends ConsumerStatefulWidget {
  final String dateKey;

  const JournalEditorScreen({super.key, required this.dateKey});

  @override
  ConsumerState<JournalEditorScreen> createState() => _JournalEditorScreenState();
}

class _JournalEditorScreenState extends ConsumerState<JournalEditorScreen> {
  final _contentCtrl = TextEditingController();
  final _gainsCtrl = TextEditingController();
  final _reflectionCtrl = TextEditingController();
  final _picker = ImagePicker();

  DailyJournal? _journal;
  String _mood = 'calm';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initJournal();
  }

  Future<void> _initJournal() async {
    final db = ref.read(databaseProvider);
    final j = await db.getOrCreateJournal(widget.dateKey);
    if (!mounted) return;
    setState(() {
      _journal = j;
      _mood = j.mood;
      _contentCtrl.text = j.content;
      _gainsCtrl.text = j.gains;
      _reflectionCtrl.text = j.reflection;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    _gainsCtrl.dispose();
    _reflectionCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({bool showToast = true}) async {
    final j = _journal;
    if (j == null) return;
    await ref.read(databaseProvider).updateJournal(
          DailyJournalsCompanion(
            mood: drift.Value(_mood),
            content: drift.Value(_contentCtrl.text.trim()),
            gains: drift.Value(_gainsCtrl.text.trim()),
            reflection: drift.Value(_reflectionCtrl.text.trim()),
          ),
          j.id,
        );
    if (showToast && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('日记已保存到本地')),
      );
    }
  }

  Future<void> _pickPhotos({bool fromCamera = false}) async {
    final j = _journal;
    if (j == null) return;
    await _save(showToast: false);

    final storage = ref.read(photoStorageServiceProvider);
    final db = ref.read(databaseProvider);

    final files = <XFile>[];
    if (fromCamera) {
      final f = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
      if (f != null) files.add(f);
    } else {
      final picked = await _picker.pickMultiImage(imageQuality: 85);
      files.addAll(picked);
    }

    for (final f in files) {
      final relPath = await storage.savePhoto(f.path, widget.dateKey);
      await db.insertPhotoAttachment(
        PhotoAttachmentsCompanion.insert(
          journalId: j.id,
          dateKey: widget.dateKey,
          relativePath: relPath,
        ),
      );
    }
  }

  Future<void> _addSpecialEvent() async {
    final j = _journal;
    if (j == null) return;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String timeStr = DayFlowDateUtils.formatTime(DateTime.now());

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('记录特殊事件'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Text('发生时间'),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.now(),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          timeStr =
                              '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                        });
                      }
                    },
                    icon: const Icon(Icons.schedule_rounded, size: 16),
                    label: Text(timeStr),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: '事件标题', hintText: '例如：和老朋友喝咖啡、收到好消息'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: '事件详情（可选）'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await ref.read(databaseProvider).insertSpecialEvent(
                      SpecialEventsCompanion.insert(
                        journalId: j.id,
                        dateKey: widget.dateKey,
                        eventTime: timeStr,
                        title: titleCtrl.text.trim(),
                        description: drift.Value(descCtrl.text.trim()),
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('添加'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editCaption(PhotoAttachment photo) async {
    final ctrl = TextEditingController(text: photo.caption);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑照片说明'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 2,
          decoration: const InputDecoration(hintText: '写下这一刻的故事...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              await ref.read(databaseProvider).updatePhotoCaption(photo.id, ctrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  Future<void> _deletePhoto(PhotoAttachment photo) async {
    await ref.read(photoStorageServiceProvider).deletePhotoFile(photo.relativePath);
    await ref.read(databaseProvider).deletePhotoAttachmentById(photo.id);
  }

  Future<void> _confirmDeleteJournal() async {
    final j = _journal;
    if (j == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除日记'),
        content: Text('确定删除 ${widget.dateKey} 的整篇日记、特殊事件及关联照片吗？'),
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
      final db = ref.read(databaseProvider);
      final storage = ref.read(photoStorageServiceProvider);
      final photos = await db.getPhotosForJournal(j.id);
      for (final p in photos) {
        await storage.deletePhotoFile(p.relativePath);
      }
      await db.deleteJournalById(j.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dt = DayFlowDateUtils.fromDateKey(widget.dateKey);
    final tasks = ref.watch(tasksForDateProvider(widget.dateKey)).value ?? [];
    final doneTasks = tasks.where((t) => t.status == 1).length;
    final events = ref.watch(eventsForDateProvider(widget.dateKey)).value ?? [];
    final photos = ref.watch(photosForDateProvider(widget.dateKey)).value ?? [];

    return Scaffold(
      appBar: AppBar(
        title: Text(DayFlowDateUtils.formatMonthDayZh(dt)),
        actions: [
          IconButton(
            tooltip: '删除本篇日记',
            onPressed: _confirmDeleteJournal,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
          TextButton.icon(
            onPressed: () async {
              await _save();
              if (context.mounted) Navigator.of(context).pop();
            },
            icon: const Icon(Icons.check_rounded),
            label: const Text('保存'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
              children: [
                // 自动关联当日任务摘要
                Card(
                  color: AppColors.sageGreen.withValues(alpha: 0.09),
                  child: ListTile(
                    leading: const Icon(Icons.task_alt_rounded, color: AppColors.sageGreen),
                    title: Text('当日计划完成：$doneTasks / ${tasks.length} 项'),
                    subtitle: tasks.isEmpty
                        ? const Text('这一天没有记录计划任务')
                        : Text(
                            tasks
                                .where((t) => t.status == 1)
                                .take(3)
                                .map((t) => '✓ ${t.title}')
                                .join('  '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                ),
                const SizedBox(height: 16),

                // 心情标签选择
                Text('今日心情', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: JournalMood.all.map((m) {
                    final selected = _mood == m.key;
                    return ChoiceChip(
                      label: Text('${m.emoji} ${m.label}'),
                      selected: selected,
                      selectedColor: m.color.withValues(alpha: 0.22),
                      onSelected: (_) => setState(() => _mood = m.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),

                // 日记正文
                Text('今日手账', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  controller: _contentCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: '今天发生了什么值得记录的事？随手写下此刻的想法...',
                  ),
                ),
                const SizedBox(height: 16),

                // 今日收获 & 反思
                Text('今日收获', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  controller: _gainsCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: '今天学到了什么、完成了什么小突破？',
                  ),
                ),
                const SizedBox(height: 14),
                Text('今日反思', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  controller: _reflectionCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: '明天有什么可以做得更好的地方？',
                  ),
                ),
                const SizedBox(height: 20),

                // 特殊事件
                Row(
                  children: [
                    Text('特殊事件', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _addSpecialEvent,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('添加事件'),
                    ),
                  ],
                ),
                if (events.isEmpty)
                  Text(
                    '暂无特殊事件记录',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  )
                else
                  ...events.map((ev) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            leading: Chip(
                              label: Text(ev.eventTime, style: const TextStyle(fontSize: 12)),
                              visualDensity: VisualDensity.compact,
                            ),
                            title: Text(ev.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: ev.description.isNotEmpty ? Text(ev.description) : null,
                            trailing: IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => ref.read(databaseProvider).deleteSpecialEventById(ev.id),
                            ),
                          ),
                        ),
                      )),
                const SizedBox(height: 20),

                // 多图照片回忆
                Row(
                  children: [
                    Text('照片回忆', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _pickPhotos(fromCamera: true),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: const Text('拍照'),
                    ),
                    TextButton.icon(
                      onPressed: () => _pickPhotos(fromCamera: false),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('选照片'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (photos.isEmpty)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.add_a_photo_outlined),
                      title: const Text('上传今天的生活照片'),
                      subtitle: const Text('自动按年/月/日分类归档到手机本地私有空间'),
                      onTap: () => _pickPhotos(fromCamera: false),
                    ),
                  )
                else
                  ...photos.map((ph) => _JournalPhotoCard(
                        photo: ph,
                        onEditCaption: () => _editCaption(ph),
                        onDelete: () => _deletePhoto(ph),
                      )),
              ],
            ),
    );
  }
}

class _JournalPhotoCard extends ConsumerWidget {
  final PhotoAttachment photo;
  final VoidCallback onEditCaption;
  final VoidCallback onDelete;

  const _JournalPhotoCard({
    required this.photo,
    required this.onEditCaption,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = ref.watch(photoStorageServiceProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FutureBuilder<File>(
              future: storage.resolveFile(photo.relativePath),
              builder: (context, snap) {
                if (!snap.hasData || !snap.data!.existsSync()) {
                  return Container(
                    height: 160,
                    color: Colors.black12,
                    alignment: Alignment.center,
                    child: const Icon(Icons.broken_image_outlined),
                  );
                }
                return Image.file(
                  snap.data!,
                  width: double.infinity,
                  height: 220,
                  fit: BoxFit.cover,
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: onEditCaption,
                      child: Text(
                        photo.caption.isEmpty ? '点击添加照片说明...' : photo.caption,
                        style: TextStyle(
                          fontSize: 13,
                          color: photo.caption.isEmpty
                              ? Theme.of(context).colorScheme.onSurfaceVariant
                              : null,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '编辑说明',
                    onPressed: onEditCaption,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                  IconButton(
                    tooltip: '删除照片',
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded,
                        size: 18, color: AppColors.priorityHigh),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
