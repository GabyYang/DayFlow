import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/data/services/privacy_lock_service.dart';
import 'package:flutter/material.dart';

/// 4 位 PIN 码 + 指纹/面容解锁或设置组件
class PinLockView extends StatefulWidget {
  final String title;
  final String subtitle;
  final bool isSetupMode;
  final bool allowBiometric;
  final PrivacyLockService service;
  final VoidCallback? onUnlocked;
  final ValueChanged<String>? onPinCreated;

  const PinLockView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.service,
    this.isSetupMode = false,
    this.allowBiometric = true,
    this.onUnlocked,
    this.onPinCreated,
  });

  @override
  State<PinLockView> createState() => _PinLockViewState();
}

class _PinLockViewState extends State<PinLockView> {
  String _input = '';
  String? _firstSetupPin;
  String? _errorText;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isSetupMode && widget.allowBiometric) {
      _checkAndPromptBiometric();
    }
  }

  Future<void> _checkAndPromptBiometric() async {
    final ok = await widget.service.isBiometricAvailable();
    if (!mounted) return;
    setState(() => _biometricAvailable = ok);
    if (ok) {
      await _triggerBiometric();
    }
  }

  Future<void> _triggerBiometric() async {
    final success = await widget.service.authenticateWithBiometrics(
      reason: '验证指纹或面容以解锁 ${widget.title}',
    );
    if (success && mounted) {
      widget.onUnlocked?.call();
    }
  }

  Future<void> _onDigit(String digit) async {
    if (_input.length >= 4) return;
    setState(() {
      _errorText = null;
      _input += digit;
    });

    if (_input.length == 4) {
      await Future.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;

      if (widget.isSetupMode) {
        if (_firstSetupPin == null) {
          setState(() {
            _firstSetupPin = _input;
            _input = '';
          });
        } else if (_firstSetupPin == _input) {
          widget.onPinCreated?.call(_input);
        } else {
          setState(() {
            _errorText = '两次输入的 PIN 码不一致，请重新设置';
            _firstSetupPin = null;
            _input = '';
          });
        }
      } else {
        final valid = await widget.service.verifyPin(_input);
        if (!mounted) return;
        if (valid) {
          widget.onUnlocked?.call();
        } else {
          setState(() {
            _errorText = 'PIN 码不正确，请重试';
            _input = '';
          });
        }
      }
    }
  }

  void _onBackspace() {
    if (_input.isEmpty) return;
    setState(() => _input = _input.substring(0, _input.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displaySubtitle = widget.isSetupMode
        ? (_firstSetupPin == null ? widget.subtitle : '请再次输入 4 位 PIN 码以确认')
        : widget.subtitle;

    return Container(
      color: theme.scaffoldBackgroundColor,
      width: double.infinity,
      height: double.infinity,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.sageGreen.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_outline_rounded, size: 32, color: AppColors.sageGreen),
              ),
              const SizedBox(height: 16),
              Text(
                widget.title,
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                displaySubtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 26),

              // 4 位 PIN 圆点指示器
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (i) {
                  final filled = i < _input.length;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 16,
                    height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled ? AppColors.sageGreen : Colors.transparent,
                      border: Border.all(
                        color: _errorText != null
                            ? AppColors.priorityHigh
                            : (filled ? AppColors.sageGreen : theme.dividerColor),
                        width: 2,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 20,
                child: _errorText != null
                    ? Text(
                        _errorText!,
                        style: const TextStyle(color: AppColors.priorityHigh, fontSize: 12),
                      )
                    : null,
              ),
              const SizedBox(height: 16),

              // 数字键盘
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 18,
                  childAspectRatio: 1.15,
                  children: [
                    for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                      _PinKeyButton(label: d, onTap: () => _onDigit(d)),
                    if (!widget.isSetupMode && widget.allowBiometric && _biometricAvailable)
                      _PinKeyButton(
                        icon: Icons.fingerprint_rounded,
                        accent: true,
                        onTap: _triggerBiometric,
                      )
                    else
                      const SizedBox.shrink(),
                    _PinKeyButton(label: '0', onTap: () => _onDigit('0')),
                    _PinKeyButton(
                      icon: Icons.backspace_outlined,
                      onTap: _onBackspace,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinKeyButton extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final bool accent;
  final VoidCallback onTap;

  const _PinKeyButton({
    this.label,
    this.icon,
    this.accent = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: accent
          ? AppColors.sageGreen.withValues(alpha: 0.14)
          : theme.cardTheme.color,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Center(
          child: label != null
              ? Text(
                  label!,
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
                )
              : Icon(
                  icon,
                  size: 26,
                  color: accent ? AppColors.sageGreen : theme.colorScheme.onSurface,
                ),
        ),
      ),
    );
  }
}

/// 后台多任务切换防偷窥暖米白遮罩
class BackgroundPrivacyShield extends StatelessWidget {
  const BackgroundPrivacyShield({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.scaffoldBackgroundColor,
      width: double.infinity,
      height: double.infinity,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.sageGreen.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.spa_rounded, size: 36, color: AppColors.sageGreen),
          ),
          const SizedBox(height: 14),
          Text(
            'DayFlow 隐私保护中',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
