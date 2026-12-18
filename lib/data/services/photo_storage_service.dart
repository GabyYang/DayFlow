import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// 管理应用私有目录中的照片文件：按 YYYY/MM/DD/<uuid>.<ext> 分类保存，支持孤立文件清理
class PhotoStorageService {
  static const _uuid = Uuid();

  Future<Directory> getBaseDir() async {
    return getApplicationDocumentsDirectory();
  }

  /// 将外部选择的图片复制到应用私有目录，返回相对路径（如 photos/2026/12/18/<uuid>.jpg）
  Future<String> savePhoto(String sourcePath, String dateKey) async {
    final baseDir = await getBaseDir();
    final parts = dateKey.split('-');
    final year = parts[0];
    final month = parts[1];
    final day = parts[2];

    final ext = p.extension(sourcePath).toLowerCase();
    final safeExt = (ext.isEmpty || ext.length > 6) ? '.jpg' : ext;
    final fileName = '${_uuid.v4()}$safeExt';
    final relPath = p.join('photos', year, month, day, fileName);

    final targetFile = File(p.join(baseDir.path, relPath));
    await targetFile.parent.create(recursive: true);
    await File(sourcePath).copy(targetFile.path);
    return relPath.replaceAll('\\', '/');
  }

  /// 根据相对路径解析真实 File 对象
  Future<File> resolveFile(String relativePath) async {
    final baseDir = await getBaseDir();
    return File(p.join(baseDir.path, relativePath));
  }

  /// 同步删除磁盘上的单张照片
  Future<void> deletePhotoFile(String relativePath) async {
    try {
      final file = await resolveFile(relativePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // 忽略已缺失的文件
    }
  }

  /// 清理不在数据库引用列表中的孤立照片文件
  Future<int> cleanupOrphanPhotos(Set<String> activeRelativePaths) async {
    final baseDir = await getBaseDir();
    final photosDir = Directory(p.join(baseDir.path, 'photos'));
    if (!await photosDir.exists()) return 0;

    int removed = 0;
    await for (final entity in photosDir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        final rel = p.relative(entity.path, from: baseDir.path).replaceAll('\\', '/');
        if (!activeRelativePaths.contains(rel)) {
          try {
            await entity.delete();
            removed++;
          } catch (_) {}
        }
      }
    }
    return removed;
  }
}
