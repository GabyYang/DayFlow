import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:dayflow/core/theme/app_theme.dart';
import 'package:dayflow/data/database/app_database.dart';
import 'package:flutter/material.dart';

/// 轻量级成就庆祝弹窗（带彩带、星星、勋章与个性化祝贺，安静模式或关闭动画时优雅降级）
class CelebrationDialog extends StatefulWidget {
  final Achievement achievement;
  final bool playAnimation;

  const CelebrationDialog({
    super.key,
    required this.achievement,
    required this.playAnimation,
  });

  @override
  State<CelebrationDialog> createState() => _CelebrationDialogState();
}

class _CelebrationDialogState extends State<CelebrationDialog> {
  late final ConfettiController _confetti;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 3));
    if (widget.playAnimation) {
      _confetti.play();
    }
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  IconData _badgeIcon(String name) {
    switch (name) {
      case 'wb_sunny':
        return Icons.wb_sunny_rounded;
      case 'emoji_events':
        return Icons.emoji_events_rounded;
      case 'workspace_premium':
        return Icons.workspace_premium_rounded;
      case 'local_fire_department':
        return Icons.local_fire_department_rounded;
      case 'military_tech':
        return Icons.military_tech_rounded;
      case 'verified':
        return Icons.verified_rounded;
      default:
        return Icons.auto_awesome_rounded;
    }
  }

  Color _badgeColor(String category) {
    switch (category) {
      case 'monthly':
        return AppColors.warmAmber;
      case 'weekly':
        return AppColors.terracotta;
      case 'streak':
        return const Color(0xFFE06D44);
      default:
        return AppColors.sageGreen;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _badgeColor(widget.achievement.category);

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _badgeIcon(widget.achievement.iconName),
                    size: 42,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.achievement.title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.achievement.description,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('收下这份成就', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.playAnimation)
          ConfettiWidget(
            confettiController: _confetti,
            blastDirection: pi / 2,
            blastDirectionality: BlastDirectionality.explosive,
            emissionFrequency: 0.06,
            numberOfParticles: 24,
            maxBlastForce: 22,
            minBlastForce: 8,
            gravity: 0.25,
            colors: const [
              AppColors.sageGreen,
              AppColors.terracotta,
              AppColors.warmAmber,
              AppColors.softBlue,
              AppColors.softLavender,
            ],
          ),
      ],
    );
  }
}
