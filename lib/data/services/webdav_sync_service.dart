import 'dart:convert';
import 'dart:io';

import 'package:dayflow/data/services/backup_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class WebDavConfig {
  final String serverUrl;
  final String username;
  final String password;
  final String remoteFolder;
  final bool includePhotos;
  final String? lastSyncIso;

  const WebDavConfig({
    this.serverUrl = 'https://dav.jianguoyun.com/dav/',
    this.username = '',
    this.password = '',
    this.remoteFolder = 'DayFlow',
    this.includePhotos = true,
    this.lastSyncIso,
  });

  bool get isConfigured =>
      serverUrl.trim().isNotEmpty && username.trim().isNotEmpty && password.isNotEmpty;

  WebDavConfig copyWith({
    String? serverUrl,
    String? username,
    String? password,
    String? remoteFolder,
    bool? includePhotos,
    String? lastSyncIso,
  }) {
    return WebDavConfig(
      serverUrl: serverUrl ?? this.serverUrl,
      username: username ?? this.username,
      password: password ?? this.password,
      remoteFolder: remoteFolder ?? this.remoteFolder,
      includePhotos: includePhotos ?? this.includePhotos,
      lastSyncIso: lastSyncIso ?? this.lastSyncIso,
    );
  }
}

class RemoteSyncMeta {
  final DateTime updatedAt;
  final int sizeBytes;
  final bool includePhotos;
  final int schemaVersion;

  const RemoteSyncMeta({
    required this.updatedAt,
    required this.sizeBytes,
    required this.includePhotos,
    required this.schemaVersion,
  });

  factory RemoteSyncMeta.fromJson(Map<String, dynamic> json) {
    return RemoteSyncMeta(
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      includePhotos: json['includePhotos'] as bool? ?? true,
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
    );
  }
}

/// WebDAV 一键云同步服务（兼容坚果云、群晖/威联通 NAS、AList、Nextcloud）
class WebDavSyncService {
  static const _storage = FlutterSecureStorage();
  static const _kUrl = 'dayflow_webdav_url';
  static const _kUser = 'dayflow_webdav_user';
  static const _kPass = 'dayflow_webdav_pass';
  static const _kFolder = 'dayflow_webdav_folder';
  static const _kPhotos = 'dayflow_webdav_photos';
  static const _kLastSync = 'dayflow_webdav_last_sync';

  static const String latestZipName = 'dayflow_sync_latest.zip';
  static const String previousZipName = 'dayflow_sync_previous.zip';
  static const String metaFileName = 'sync_meta.json';

  final BackupService backupService;

  WebDavSyncService(this.backupService);

  Future<WebDavConfig> loadConfig() async {
    try {
      return WebDavConfig(
        serverUrl: (await _storage.read(key: _kUrl)) ?? 'https://dav.jianguoyun.com/dav/',
        username: (await _storage.read(key: _kUser)) ?? '',
        password: (await _storage.read(key: _kPass)) ?? '',
        remoteFolder: (await _storage.read(key: _kFolder)) ?? 'DayFlow',
        includePhotos: (await _storage.read(key: _kPhotos)) != 'false',
        lastSyncIso: await _storage.read(key: _kLastSync),
      );
    } catch (_) {
      return const WebDavConfig();
    }
  }

  Future<void> saveConfig(WebDavConfig cfg) async {
    await _storage.write(key: _kUrl, value: cfg.serverUrl.trim());
    await _storage.write(key: _kUser, value: cfg.username.trim());
    await _storage.write(key: _kPass, value: cfg.password);
    await _storage.write(key: _kFolder, value: cfg.remoteFolder.trim().isEmpty ? 'DayFlow' : cfg.remoteFolder.trim());
    await _storage.write(key: _kPhotos, value: cfg.includePhotos.toString());
    if (cfg.lastSyncIso != null) {
      await _storage.write(key: _kLastSync, value: cfg.lastSyncIso);
    }
  }

  static String normalizeFolderUrl(String serverUrl, String remoteFolder) {
    final base = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final folder = remoteFolder.trim().replaceAll(RegExp(r'^/+|/+$'), '');
    if (folder.isEmpty) return '$base/';
    return '$base/$folder/';
  }

  Map<String, String> _authHeaders(WebDavConfig cfg) {
    final token = base64Encode(utf8.encode('${cfg.username.trim()}:${cfg.password}'));
    return {
      'Authorization': 'Basic $token',
      'User-Agent': 'DayFlow-Android/1.0',
    };
  }

  /// 测试 WebDAV 连接并自动确保目标目录存在
  Future<({bool ok, String message})> testConnection(WebDavConfig cfg) async {
    if (!cfg.isConfigured) {
      return (ok: false, message: '请先填写服务器地址、账号和应用密码');
    }
    final client = http.Client();
    try {
      final baseUri = Uri.parse(cfg.serverUrl.trim().endsWith('/') ? cfg.serverUrl.trim() : '${cfg.serverUrl.trim()}/');
      final req = http.Request('PROPFIND', baseUri)
        ..headers.addAll(_authHeaders(cfg))
        ..headers['Depth'] = '0';
      final resp = await client.send(req).timeout(const Duration(seconds: 15));

      if (resp.statusCode == 401 || resp.statusCode == 403) {
        return (ok: false, message: '认证失败（${resp.statusCode}）：请检查账号是否为坚果云邮箱，密码是否为「应用专用密码」');
      }
      if (resp.statusCode >= 200 && resp.statusCode < 400) {
        await _ensureRemoteFolder(client, cfg);
        return (ok: true, message: '连接成功！已就绪云端目录 /${cfg.remoteFolder.trim()}/');
      }
      return (ok: false, message: '服务器返回异常状态码：${resp.statusCode}');
    } catch (e) {
      return (ok: false, message: '连接失败：$e');
    } finally {
      client.close();
    }
  }

  Future<void> _ensureRemoteFolder(http.Client client, WebDavConfig cfg) async {
    final folderUri = Uri.parse(normalizeFolderUrl(cfg.serverUrl, cfg.remoteFolder));
    final req = http.Request('MKCOL', folderUri)..headers.addAll(_authHeaders(cfg));
    final resp = await client.send(req).timeout(const Duration(seconds: 12));
    await resp.stream.drain<void>();
    // 201=已创建, 405/200/204=目录已存在，均视为成功
  }

  /// 获取云端最新备份元信息（用于冲突检测与时间展示）
  Future<RemoteSyncMeta?> fetchRemoteMeta(WebDavConfig cfg) async {
    if (!cfg.isConfigured) return null;
    final folderUrl = normalizeFolderUrl(cfg.serverUrl, cfg.remoteFolder);
    final resp = await http
        .get(Uri.parse('$folderUrl$metaFileName'), headers: _authHeaders(cfg))
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode == 404) return null;
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final map = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      return RemoteSyncMeta.fromJson(map);
    }
    throw Exception('读取云端同步状态失败（HTTP ${resp.statusCode}）');
  }

  /// 一键上传到云端（自动将旧版 latest 复制留档为 previous 防误覆盖）
  Future<RemoteSyncMeta> uploadSnapshot(WebDavConfig cfg) async {
    final client = http.Client();
    File? tempZip;
    try {
      await _ensureRemoteFolder(client, cfg);
      final folderUrl = normalizeFolderUrl(cfg.serverUrl, cfg.remoteFolder);

      // 1. 将云端现有的 latest 复制留档为 previous（忽略首次不存在的 404）
      try {
        final copyReq = http.Request('COPY', Uri.parse('$folderUrl$latestZipName'))
          ..headers.addAll(_authHeaders(cfg))
          ..headers['Destination'] = '$folderUrl$previousZipName'
          ..headers['Overwrite'] = 'T';
        final copyResp = await client.send(copyReq).timeout(const Duration(seconds: 15));
        await copyResp.stream.drain<void>();
      } catch (_) {
        // 部分轻量化 WebDAV 不支持 COPY 时不阻塞主上传
      }

      // 2. 生成本地快照 ZIP
      tempZip = await backupService.createFullBackupZip(includePhotos: cfg.includePhotos);
      final zipBytes = await tempZip.readAsBytes();

      // 3. PUT 上传主数据包
      final putResp = await client
          .put(
            Uri.parse('$folderUrl$latestZipName'),
            headers: {
              ..._authHeaders(cfg),
              'Content-Type': 'application/zip',
            },
            body: zipBytes,
          )
          .timeout(const Duration(minutes: 3));

      if (putResp.statusCode < 200 || putResp.statusCode >= 300) {
        throw Exception('上传数据包失败（HTTP ${putResp.statusCode}）');
      }

      // 4. PUT 更新 sync_meta.json
      final now = DateTime.now();
      final metaJson = {
        'updatedAt': now.toIso8601String(),
        'sizeBytes': zipBytes.length,
        'includePhotos': cfg.includePhotos,
        'schemaVersion': backupService.db.schemaVersion,
      };
      final metaResp = await client
          .put(
            Uri.parse('$folderUrl$metaFileName'),
            headers: {
              ..._authHeaders(cfg),
              'Content-Type': 'application/json; charset=utf-8',
            },
            body: utf8.encode(jsonEncode(metaJson)),
          )
          .timeout(const Duration(seconds: 20));

      if (metaResp.statusCode < 200 || metaResp.statusCode >= 300) {
        throw Exception('更新云端元数据失败（HTTP ${metaResp.statusCode}）');
      }

      await saveConfig(cfg.copyWith(lastSyncIso: now.toIso8601String()));
      return RemoteSyncMeta.fromJson(metaJson);
    } finally {
      client.close();
      if (tempZip != null && await tempZip.exists()) {
        try {
          await tempZip.delete();
        } catch (_) {}
      }
    }
  }

  /// 一键从云端拉取并恢复（usePrevious=true 时拉取上一份历史快照）
  Future<void> downloadAndRestore(WebDavConfig cfg, {bool usePrevious = false}) async {
    final folderUrl = normalizeFolderUrl(cfg.serverUrl, cfg.remoteFolder);
    final fileName = usePrevious ? previousZipName : latestZipName;

    final resp = await http
        .get(Uri.parse('$folderUrl$fileName'), headers: _authHeaders(cfg))
        .timeout(const Duration(minutes: 3));

    if (resp.statusCode == 404) {
      throw Exception(usePrevious ? '云端暂无上一份历史快照' : '云端尚未找到备份文件，请先在一台设备上点击「上传到云端」');
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('下载云端备份失败（HTTP ${resp.statusCode}）');
    }

    final tempDir = await getTemporaryDirectory();
    final tempFile = File(p.join(tempDir.path, 'dayflow_cloud_restore.zip'));
    await tempFile.writeAsBytes(resp.bodyBytes, flush: true);

    try {
      await backupService.restoreFromBackupZip(tempFile.path);
      await saveConfig(cfg.copyWith(lastSyncIso: DateTime.now().toIso8601String()));
    } finally {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }
}
