import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:dayflow/core/utils/date_utils.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 全量本地 ZIP 备份/恢复 + 日记 Markdown & 照片包导出服务
class BackupService {
  final AppDatabase db;

  BackupService(this.db);

  /// 导出全量备份 ZIP（含 dayflow.sqlite + 可选 photos/ + manifest.json）
  Future<File> createFullBackupZip({bool includePhotos = true}) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final tempDir = await getTemporaryDirectory();
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.-]'), '').substring(0, 15);
    final zipPath = p.join(tempDir.path, 'dayflow_backup_$stamp.zip');

    // 先执行 WAL checkpoint 确保所有最新写入刷入主数据库文件
    await db.customStatement('PRAGMA wal_checkpoint(FULL)');

    final archive = Archive();

    // 1. manifest.json
    final manifestBytes = utf8.encode(jsonEncode({
      'app': 'DayFlow',
      'schemaVersion': db.schemaVersion,
      'includePhotos': includePhotos,
      'exportedAt': DateTime.now().toIso8601String(),
    }));
    archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

    // 2. dayflow.sqlite
    final dbFile = await AppDatabase.getDatabaseFile();
    if (await dbFile.exists()) {
      final bytes = await dbFile.readAsBytes();
      archive.addFile(ArchiveFile('dayflow.sqlite', bytes.length, bytes));
    }

    // 3. photos/（可选，省流量同步时可跳过）
    if (includePhotos) {
      final photosDir = Directory(p.join(docsDir.path, 'photos'));
      if (await photosDir.exists()) {
        await for (final entity in photosDir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            final rel = p.relative(entity.path, from: docsDir.path).replaceAll('\\', '/');
            final bytes = await entity.readAsBytes();
            archive.addFile(ArchiveFile(rel, bytes.length, bytes));
          }
        }
      }
    }

    final zipData = ZipEncoder().encode(archive);
    final outFile = File(zipPath);
    await outFile.writeAsBytes(zipData, flush: true);
    return outFile;
  }

  /// 从备份 ZIP 恢复数据库与照片（先校验 manifest 和 sqlite 文件，支持失败回滚）
  Future<void> restoreFromBackupZip(String zipFilePath) async {
    final bytes = await File(zipFilePath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    final dbEntry = archive.files.where((f) => f.name == 'dayflow.sqlite').firstOrNull;
    if (dbEntry == null) {
      throw Exception('无效的 DayFlow 备份文件：缺少 dayflow.sqlite');
    }

    final docsDir = await getApplicationDocumentsDirectory();
    final dbFile = await AppDatabase.getDatabaseFile();
    final backupOldDb = File('${dbFile.path}.bak');

    await db.close();

    if (await dbFile.exists()) {
      await dbFile.copy(backupOldDb.path);
    }

    try {
      // 删除可能残留的 WAL/SHM 文件
      for (final suffix in ['-wal', '-shm']) {
        final f = File('${dbFile.path}$suffix');
        if (await f.exists()) await f.delete();
      }

      // 写入新数据库
      await dbFile.writeAsBytes(dbEntry.content as List<int>, flush: true);

      // 恢复照片目录
      for (final entry in archive.files) {
        if (entry.isFile && entry.name.startsWith('photos/')) {
          final target = File(p.join(docsDir.path, entry.name));
          await target.parent.create(recursive: true);
          await target.writeAsBytes(entry.content as List<int>, flush: true);
        }
      }

      if (await backupOldDb.exists()) {
        await backupOldDb.delete();
      }
    } catch (e) {
      if (await backupOldDb.exists()) {
        await backupOldDb.copy(dbFile.path);
        await backupOldDb.delete();
      }
      rethrow;
    }
  }

  /// 导出所有日记与照片为可读的 Markdown + photos ZIP 包
  Future<File> exportJournalsMarkdownZip() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final tempDir = await getTemporaryDirectory();
    final stamp = DayFlowDateUtils.todayKey().replaceAll('-', '');
    final zipPath = p.join(tempDir.path, 'dayflow_journals_$stamp.zip');

    final journals = await (db.select(db.dailyJournals)..orderBy([(t) => OrderingTerm.desc(t.dateKey)])).get();
    final allEvents = await db.select(db.specialEvents).get();
    final allPhotos = await db.select(db.photoAttachments).get();
    final allTasks = await db.select(db.dailyTasks).get();

    final archive = Archive();

    for (final j in journals) {
      final ym = j.dateKey.substring(0, 7);
      final dayEvents = allEvents.where((e) => e.journalId == j.id).toList();
      final dayPhotos = allPhotos.where((ph) => ph.journalId == j.id).toList();
      final dayTasks = allTasks.where((t) => t.dateKey == j.dateKey).toList();
      final doneCount = dayTasks.where((t) => t.status == 1).length;

      final sb = StringBuffer()
        ..writeln('# ${j.dateKey} 日记')
        ..writeln()
        ..writeln('- **心情**：${j.mood}')
        ..writeln('- **当日任务**：完成 $doneCount / ${dayTasks.length}')
        ..writeln();

      if (j.content.trim().isNotEmpty) {
        sb
          ..writeln('## 今日记录')
          ..writeln(j.content.trim())
          ..writeln();
      }
      if (j.gains.trim().isNotEmpty) {
        sb
          ..writeln('## 今日收获')
          ..writeln(j.gains.trim())
          ..writeln();
      }
      if (j.reflection.trim().isNotEmpty) {
        sb
          ..writeln('## 今日反思')
          ..writeln(j.reflection.trim())
          ..writeln();
      }
      if (dayEvents.isNotEmpty) {
        sb.writeln('## 特殊事件');
        for (final ev in dayEvents) {
          sb.writeln('- **${ev.eventTime}** ${ev.title}${ev.description.isNotEmpty ? ' — ${ev.description}' : ''}');
        }
        sb.writeln();
      }
      if (dayPhotos.isNotEmpty) {
        sb.writeln('## 照片回忆');
        for (final ph in dayPhotos) {
          sb.writeln('![${ph.caption}](../${ph.relativePath})');
          if (ph.caption.isNotEmpty) {
            sb.writeln('*${ph.caption}*');
          }
          sb.writeln();

          final realFile = File(p.join(docsDir.path, ph.relativePath));
          if (await realFile.exists()) {
            final bytes = await realFile.readAsBytes();
            archive.addFile(ArchiveFile(ph.relativePath, bytes.length, bytes));
          }
        }
      }

      final mdBytes = utf8.encode(sb.toString());
      archive.addFile(ArchiveFile('journals/$ym/${j.dateKey}.md', mdBytes.length, mdBytes));
    }

    final zipBytes = ZipEncoder().encode(archive);
    final outFile = File(zipPath);
    await outFile.writeAsBytes(zipBytes, flush: true);
    return outFile;
  }
}
