import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/data/services/webdav_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class CloudSyncScreen extends ConsumerStatefulWidget {
  const CloudSyncScreen({super.key});

  @override
  ConsumerState<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends ConsumerState<CloudSyncScreen> {
  final _urlCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _folderCtrl = TextEditingController();

  bool _loading = true;
  bool _busy = false;
  bool _obscurePass = true;
  bool _includePhotos = true;
  String? _lastSyncIso;
  RemoteSyncMeta? _remoteMeta;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _folderCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final svc = ref.read(webDavSyncServiceProvider);
    final cfg = await svc.loadConfig();
    if (!mounted) return;
    setState(() {
      _urlCtrl.text = cfg.serverUrl;
      _userCtrl.text = cfg.username;
      _passCtrl.text = cfg.password;
      _folderCtrl.text = cfg.remoteFolder;
      _includePhotos = cfg.includePhotos;
      _lastSyncIso = cfg.lastSyncIso;
      _loading = false;
    });
    if (cfg.isConfigured) {
      _refreshRemoteMeta(silent: true);
    }
  }

  WebDavConfig _currentFormConfig() => WebDavConfig(
        serverUrl: _urlCtrl.text.trim(),
        username: _userCtrl.text.trim(),
        password: _passCtrl.text,
        remoteFolder: _folderCtrl.text.trim().isEmpty ? 'DayFlow' : _folderCtrl.text.trim(),
        includePhotos: _includePhotos,
        lastSyncIso: _lastSyncIso,
      );

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '尚未同步';
    return DateFormat('yyyy-MM-dd HH:mm').format(dt.toLocal());
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _saveAndTest() async {
    final cfg = _currentFormConfig();
    final svc = ref.read(webDavSyncServiceProvider);
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    await svc.saveConfig(cfg);
    final res = await svc.testConnection(cfg);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusMessage = res.message;
      _statusIsError = !res.ok;
    });
    if (res.ok) {
      await _refreshRemoteMeta(silent: true);
    }
  }

  Future<void> _refreshRemoteMeta({bool silent = false}) async {
    final cfg = _currentFormConfig();
    if (!cfg.isConfigured) return;
    if (!silent) setState(() => _busy = true);
    try {
      final meta = await ref.read(webDavSyncServiceProvider).fetchRemoteMeta(cfg);
      if (mounted) {
        setState(() {
          _remoteMeta = meta;
          if (!silent) {
            _statusMessage = meta == null ? '云端暂无历史同步包' : '已获取最新云端状态';
            _statusIsError = false;
          }
        });
      }
    } catch (e) {
      if (mounted && !silent) {
        setState(() {
          _statusMessage = '$e';
          _statusIsError = true;
        });
      }
    } finally {
      if (mounted && !silent) setState(() => _busy = false);
    }
  }

  Future<void> _handleUpload() async {
    final cfg = _currentFormConfig();
    if (!cfg.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先填写并保存 WebDAV 账号信息')),
      );
      return;
    }

    setState(() => _busy = true);
    final svc = ref.read(webDavSyncServiceProvider);
    await svc.saveConfig(cfg);

    try {
      // 冲突比对：检查云端是否比本机上次同步时间更新
      final remote = await svc.fetchRemoteMeta(cfg);
      final localLast = _lastSyncIso != null ? DateTime.tryParse(_lastSyncIso!) : null;
      if (remote != null && (localLast == null || remote.updatedAt.isAfter(localLast.add(const Duration(seconds: 5))))) {
        if (!mounted) return;
        setState(() => _busy = false);
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('检测到云端有更新的备份'),
            content: Text(
              '云端最新备份时间：${_formatDateTime(remote.updatedAt)}（${_formatSize(remote.sizeBytes)}）。\n\n'
              '继续上传将用本机数据覆盖云端最新包（原云端包会自动留档为上一版本以防误操作）。确定继续上传吗？',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(backgroundColor: AppColors.terracotta),
                child: const Text('确认覆盖上传'),
              ),
            ],
          ),
        );
        if (proceed != true) return;
        setState(() => _busy = true);
      }

      final newMeta = await svc.uploadSnapshot(cfg);
      if (!mounted) return;
      setState(() {
        _remoteMeta = newMeta;
        _lastSyncIso = newMeta.updatedAt.toIso8601String();
        _statusMessage = '上传成功！（${_formatSize(newMeta.sizeBytes)}，旧版已自动云端留档）';
        _statusIsError = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = '上传失败：$e';
          _statusIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleDownload({bool usePrevious = false}) async {
    final cfg = _currentFormConfig();
    if (!cfg.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先填写并保存 WebDAV 账号信息')),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(usePrevious ? '恢复云端上一份历史快照' : '从云端拉取并恢复'),
        content: Text(
          usePrevious
              ? '将从云端拉取上一次留档备份（dayflow_sync_previous.zip）并覆盖本机当前数据，确定继续吗？'
              : '将从云端拉取最新备份${_remoteMeta != null ? '（${_formatDateTime(_remoteMeta!.updatedAt)}，${_formatSize(_remoteMeta!.sizeBytes)}）' : ''}并覆盖本机当前数据，恢复前会自动保留本地回滚副本。确定继续吗？',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.softBlue),
            child: const Text('确认拉取恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    final svc = ref.read(webDavSyncServiceProvider);
    await svc.saveConfig(cfg);
    try {
      await svc.downloadAndRestore(cfg, usePrevious: usePrevious);
      ref.invalidate(databaseProvider);
      await ref.read(widgetSyncServiceProvider).refreshWidgets();
      if (!mounted) return;
      setState(() {
        _lastSyncIso = DateTime.now().toIso8601String();
        _statusMessage = '云端数据已成功恢复到本机！';
        _statusIsError = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = '拉取失败：$e';
          _statusIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localLastDt = _lastSyncIso != null ? DateTime.tryParse(_lastSyncIso!) : null;
    final isJianguoyun = _urlCtrl.text.contains('jianguoyun.com');

    return Scaffold(
      appBar: AppBar(
        title: const Text('WebDAV 一键云同步'),
        actions: [
          IconButton(
            tooltip: '刷新云端状态',
            onPressed: _busy ? null : () => _refreshRemoteMeta(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
              children: [
                // 同步状态与一键操作卡
                Card(
                  color: AppColors.sageGreen.withValues(alpha: 0.08),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.cloud_done_outlined, color: AppColors.sageGreen),
                            const SizedBox(width: 8),
                            Text('云端同步状态',
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text('本机上次同步：${_formatDateTime(localLastDt)}', style: theme.textTheme.bodySmall),
                        const SizedBox(height: 4),
                        Text(
                          _remoteMeta == null
                              ? '云端最新快照：暂未检测到'
                              : '云端最新快照：${_formatDateTime(_remoteMeta!.updatedAt)}（${_formatSize(_remoteMeta!.sizeBytes)}，${_remoteMeta!.includePhotos ? '含照片' : '仅数据'}）',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (_statusMessage != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _statusMessage!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _statusIsError ? AppColors.priorityHigh : AppColors.sageGreen,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _busy ? null : _handleUpload,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.sageGreen,
                                  foregroundColor: Colors.white,
                                ),
                                icon: _busy
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.cloud_upload_outlined, size: 18),
                                label: const Text('一键上传'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.tonalIcon(
                                onPressed: _busy ? null : () => _handleDownload(usePrevious: false),
                                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                                label: const Text('从云端拉取'),
                              ),
                            ),
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _busy ? null : () => _handleDownload(usePrevious: true),
                            child: const Text('误上传了？恢复云端上一份历史快照', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // WebDAV 服务器配置
                Text('WebDAV 账号配置', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('坚果云（推荐）')),
                    ButtonSegment(value: false, label: Text('自定义 WebDAV / NAS')),
                  ],
                  selected: {isJianguoyun},
                  onSelectionChanged: (v) {
                    setState(() {
                      if (v.first) {
                        _urlCtrl.text = 'https://dav.jianguoyun.com/dav/';
                      } else if (_urlCtrl.text.contains('jianguoyun.com')) {
                        _urlCtrl.text = 'https://';
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        TextField(
                          controller: _urlCtrl,
                          decoration: const InputDecoration(
                            labelText: 'WebDAV 服务器地址',
                            hintText: 'https://dav.jianguoyun.com/dav/',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _userCtrl,
                          decoration: const InputDecoration(
                            labelText: '账号（坚果云注册邮箱）',
                            hintText: 'example@qq.com',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _passCtrl,
                          obscureText: _obscurePass,
                          decoration: InputDecoration(
                            labelText: '应用专用密码（加密存储于本机）',
                            suffixIcon: IconButton(
                              icon: Icon(_obscurePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                              onPressed: () => setState(() => _obscurePass = !_obscurePass),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _folderCtrl,
                          decoration: const InputDecoration(
                            labelText: '云端同步目录名',
                            hintText: 'DayFlow',
                          ),
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('同步日记照片'),
                          subtitle: const Text('关闭后仅同步计划/习惯/文字日记，更省流量'),
                          value: _includePhotos,
                          onChanged: (v) => setState(() => _includePhotos = v),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _saveAndTest,
                            icon: const Icon(Icons.wifi_tethering_rounded, size: 18),
                            label: const Text('保存配置并测试连接'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // 坚果云 3 步获取应用密码指引
                Card(
                  color: AppColors.warmAmber.withValues(alpha: 0.11),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.help_outline_rounded, size: 18, color: AppColors.warmAmber),
                            const SizedBox(width: 8),
                            Text(
                              '坚果云 3 步快速配置指引（免费）',
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '1. 登录坚果云网页版（jianguoyun.com），点击右上角头像进入「账户信息」→「安全选项」；\n'
                          '2. 在「第三方应用管理」中点击「添加应用」，名称填 DayFlow，点击「生成密码」；\n'
                          '3. 将你的坚果云邮箱和刚生成的「应用密码」（注意不是登录密码）填入上方，点击「保存配置并测试连接」即可！',
                          style: theme.textTheme.bodySmall?.copyWith(height: 1.6),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
