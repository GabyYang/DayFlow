import 'dart:io';

import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/core/widgets/empty_state.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/features/journal/journal_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key});

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  int _tab = 0; // 0=手账列表, 1=照片时间线
  String _searchQuery = '';
  String? _monthFilter; // null=全部月份, 否则 'YYYY-MM'

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final todayKey = DayFlowDateUtils.todayKey();
    final journals = ref.watch(allJournalsProvider).value ?? [];
    final allPhotos = ref.watch(allPhotosProvider).value ?? [];
    final allTasks = ref.watch(allTasksProvider).value ?? [];

    final months = journals.map((j) => j.dateKey.substring(0, 7)).toSet().toList()..sort((a, b) => b.compareTo(a));

    final filtered = journals.where((j) {
      if (_monthFilter != null && !j.dateKey.startsWith(_monthFilter!)) return false;
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        return j.content.toLowerCase().contains(q) ||
            j.gains.toLowerCase().contains(q) ||
            j.reflection.toLowerCase().contains(q) ||
            j.dateKey.contains(q);
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('每日手账日记'),
        actions: [
          IconButton(
            tooltip: '按日期写/查日记',
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.now(),
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null && context.mounted) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => JournalEditorScreen(
                      dateKey: DayFlowDateUtils.toDateKey(picked),
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.calendar_today_rounded, size: 20),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, icon: Icon(Icons.menu_book_rounded, size: 17), label: Text('电子手账')),
                  ButtonSegment(value: 1, icon: Icon(Icons.photo_library_rounded, size: 17), label: Text('照片时间线')),
                ],
                selected: {_tab},
                onSelectionChanged: (v) => setState(() => _tab = v.first),
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => JournalEditorScreen(dateKey: todayKey)),
        ),
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('写今日日记'),
      ),
      body: _tab == 0
          ? _buildJournalList(context, theme, filtered, months, allPhotos, allTasks)
          : _buildPhotoTimeline(context, theme, allPhotos),
    );
  }

  Widget _buildJournalList(
    BuildContext context,
    ThemeData theme,
    List<DailyJournal> journals,
    List<String> months,
    List<PhotoAttachment> allPhotos,
    List<DailyTask> allTasks,
  ) {
    final storage = ref.watch(photoStorageServiceProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        // 搜索框
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: '搜索日记内容、收获、反思或日期...',
          ),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        if (months.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('全部月份'),
                    selected: _monthFilter == null,
                    onSelected: (_) => setState(() => _monthFilter = null),
                  ),
                ),
                ...months.map((m) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(m),
                        selected: _monthFilter == m,
                        onSelected: (_) => setState(() => _monthFilter = m),
                      ),
                    )),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (journals.isEmpty)
          EmptyStateCard(
            icon: Icons.auto_stories_rounded,
            title: '开启你的第一篇手账日记',
            subtitle: '记录每天的文字、照片、特殊事件与心情，系统会自动关联当天的任务完成情况。',
            actionLabel: '记录今天',
            onAction: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => JournalEditorScreen(dateKey: DayFlowDateUtils.todayKey()),
              ),
            ),
          )
        else
          ...journals.map((j) {
            final mood = JournalMood.fromKey(j.mood);
            final dayPhotos = allPhotos.where((p) => p.journalId == j.id).toList();
            final dayTasks = allTasks.where((t) => t.dateKey == j.dateKey).toList();
            final doneCount = dayTasks.where((t) => t.status == 1).length;
            final dt = DayFlowDateUtils.fromDateKey(j.dateKey);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => JournalEditorScreen(dateKey: j.dateKey)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: mood.color.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${mood.emoji} ${mood.label}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: mood.color,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                DayFlowDateUtils.formatFullDateZh(dt),
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (dayTasks.isNotEmpty)
                              Text(
                                '✓ $doneCount/${dayTasks.length}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.sageGreen,
                                ),
                              ),
                          ],
                        ),
                        if (j.content.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            j.content,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                          ),
                        ],
                        if (j.gains.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            '收获：${j.gains}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.sageGreen,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        if (dayPhotos.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 76,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: dayPhotos.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 8),
                              itemBuilder: (_, idx) => FutureBuilder<File>(
                                future: storage.resolveFile(dayPhotos[idx].relativePath),
                                builder: (_, snap) {
                                  if (!snap.hasData || !snap.data!.existsSync()) {
                                    return Container(
                                      width: 76,
                                      height: 76,
                                      decoration: BoxDecoration(
                                        color: Colors.black12,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(Icons.image_not_supported_outlined, size: 20),
                                    );
                                  }
                                  return ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.file(
                                      snap.data!,
                                      width: 76,
                                      height: 76,
                                      fit: BoxFit.cover,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildPhotoTimeline(
    BuildContext context,
    ThemeData theme,
    List<PhotoAttachment> allPhotos,
  ) {
    final storage = ref.watch(photoStorageServiceProvider);
    if (allPhotos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyStateCard(
          icon: Icons.photo_camera_back_rounded,
          title: '照片时间线还是空的',
          subtitle: '在每日日记中上传生活照片后，所有瞬间都会按时间顺序汇聚成你的专属回忆墙。',
          actionLabel: '去写今日日记',
          onAction: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => JournalEditorScreen(dateKey: DayFlowDateUtils.todayKey()),
            ),
          ),
        ),
      );
    }

    // 按日期分组
    final grouped = <String, List<PhotoAttachment>>{};
    for (final p in allPhotos) {
      grouped.putIfAbsent(p.dateKey, () => []).add(p);
    }
    final dateKeys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: dateKeys.length,
      itemBuilder: (context, index) {
        final dk = dateKeys[index];
        final list = grouped[dk]!;
        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    dk,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => JournalEditorScreen(dateKey: dk)),
                    ),
                    child: const Text('查看当日日记'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                ),
                itemCount: list.length,
                itemBuilder: (_, i) => FutureBuilder<File>(
                  future: storage.resolveFile(list[i].relativePath),
                  builder: (_, snap) {
                    if (!snap.hasData || !snap.data!.existsSync()) {
                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.black12,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.broken_image_outlined),
                      );
                    }
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(snap.data!, fit: BoxFit.cover),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
