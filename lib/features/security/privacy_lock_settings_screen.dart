import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/data/providers/app_providers.dart';
import 'package:dayflow/features/security/pin_lock_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PrivacyLockSettingsScreen extends ConsumerStatefulWidget {
  const PrivacyLockSettingsScreen({super.key});

  @override
  ConsumerState<PrivacyLockSettingsScreen> createState() => _PrivacyLockSettingsScreenState();
}

class _PrivacyLockSettingsScreenState extends ConsumerState<PrivacyLockSettingsScreen> {
  bool _biometricHardwareAvailable = false;

  @override
  void initState() {
    super.initState();
    _checkBiometric();
  }

  Future<void> _checkBiometric() async {
    final ok = await ref.read(privacyLockServiceProvider).isBiometricAvailable();
    if (mounted) setState(() => _biometricHardwareAvailable = ok);
  }

  Future<bool> _openPinSetup() async {
    final service = ref.read(privacyLockServiceProvider);
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('设置 4 位隐私 PIN 码')),
          body: PinLockView(
            title: '设置隐私 PIN 码',
            subtitle: '请输入 4 位数字作为备用解锁密码',
            isSetupMode: true,
            allowBiometric: false,
            service: service,
            onPinCreated: (pin) async {
              await service.setPin(pin);
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
          ),
        ),
      ),
    );
    return result == true;
  }

  Future<bool> _verifyBeforeChange() async {
    final service = ref.read(privacyLockServiceProvider);
    final config = ref.read(privacyLockProvider).config;
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('验证当前隐私锁')),
          body: PinLockView(
            title: '安全验证',
            subtitle: '请先验证指纹/面容或当前 PIN 码',
            allowBiometric: config.biometricEnabled,
            service: service,
            onUnlocked: () => Navigator.of(ctx).pop(true),
          ),
        ),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lockState = ref.watch(privacyLockProvider);
    final config = lockState.config;
    final notifier = ref.read(privacyLockProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('隐私锁设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Card(
            color: AppColors.sageGreen.withValues(alpha: 0.09),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.verified_user_outlined, color: AppColors.sageGreen, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'PIN 码仅以随机加盐 SHA-256 哈希保存在手机安全存储区，绝不上传云端。桌面小组件不展示日记内容，与隐私锁天然兼容。',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline_rounded),
                  title: const Text('开启隐私锁'),
                  subtitle: Text(config.enabled ? '已启用保护' : '保护你的私密日记与生活照片'),
                  value: config.enabled,
                  onChanged: (val) async {
                    if (val) {
                      if (!config.hasPin) {
                        final created = await _openPinSetup();
                        if (!created) return;
                      }
                      await notifier.updateConfig(config.copyWith(enabled: true, hasPin: true));
                    } else {
                      final verified = await _verifyBeforeChange();
                      if (!verified) return;
                      await notifier.updateConfig(config.copyWith(enabled: false));
                    }
                  },
                ),
                if (config.enabled) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.shield_outlined),
                    title: const Text('锁定范围'),
                    subtitle: Text(config.scope == 'diary' ? '仅锁定「日记」Tab（推荐）' : '打开整个 APP 时锁定'),
                    trailing: DropdownButton<String>(
                      underline: const SizedBox.shrink(),
                      value: config.scope,
                      items: const [
                        DropdownMenuItem(value: 'diary', child: Text('仅锁日记')),
                        DropdownMenuItem(value: 'app', child: Text('锁定整个 APP')),
                      ],
                      onChanged: (v) {
                        if (v != null) notifier.updateConfig(config.copyWith(scope: v));
                      },
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: const Text('指纹 / 面容生物识别解锁'),
                    subtitle: Text(
                      _biometricHardwareAvailable
                          ? '优先调用系统指纹或面容一秒解锁'
                          : '当前设备未检测到可用生物识别，将使用 PIN 码解锁',
                    ),
                    value: config.biometricEnabled && _biometricHardwareAvailable,
                    onChanged: _biometricHardwareAvailable
                        ? (v) => notifier.updateConfig(config.copyWith(biometricEnabled: v))
                        : null,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.timer_outlined),
                    title: const Text('切出后台后自动重新上锁'),
                    trailing: DropdownButton<int>(
                      underline: const SizedBox.shrink(),
                      value: config.autoLockSeconds,
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('立即上锁')),
                        DropdownMenuItem(value: 60, child: Text('1 分钟后')),
                        DropdownMenuItem(value: 300, child: Text('5 分钟后')),
                      ],
                      onChanged: (v) {
                        if (v != null) notifier.updateConfig(config.copyWith(autoLockSeconds: v));
                      },
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.visibility_off_outlined),
                    title: const Text('后台多任务防偷窥遮罩'),
                    subtitle: const Text('切换应用后台时自动遮挡界面，防止预览图泄露日记'),
                    value: config.backgroundShield,
                    onChanged: (v) => notifier.updateConfig(config.copyWith(backgroundShield: v)),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.pin_outlined),
                    title: const Text('修改 4 位 PIN 码'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      final verified = await _verifyBeforeChange();
                      if (!verified || !mounted) return;
                      final ok = await _openPinSetup();
                      if (ok && mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('PIN 码已更新')),
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
