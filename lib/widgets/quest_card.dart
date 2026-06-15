import 'package:flutter/material.dart';
import 'package:shadow_app/models/quest_model.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/pages/quiz_page.dart';

class QuestCard extends StatelessWidget {
  final Quest quest;
  final int questNumber;
  final VoidCallback? onStart;

  const QuestCard({
    Key? key,
    required this.quest,
    required this.questNumber,
    this.onStart,
  }) : super(key: key);

  Color _getDifficultyColor() {
    if (quest.difficulty == Difficulty.easy) return ShadowTheme.easyGreen;
    if (quest.difficulty == Difficulty.medium) return ShadowTheme.mediumAmber;
    return ShadowTheme.hardRed;
  }

  String _getDifficultyLabel() {
    if (quest.difficulty == Difficulty.easy) return 'Easy';
    if (quest.difficulty == Difficulty.medium) return 'Medium';
    return 'Hard';
  }

  IconData _getDifficultyIcon() {
    if (quest.difficulty == Difficulty.easy) return Icons.eco_rounded;
    if (quest.difficulty == Difficulty.medium)
      return Icons.local_fire_department_rounded;
    return Icons.whatshot_rounded;
  }

  int _getXpReward() {
    if (quest.difficulty == Difficulty.easy) return 50;
    if (quest.difficulty == Difficulty.medium) return 100;
    return 200;
  }

  // Pre-calculated hex opacity colors for accent (0xFF7B61FF)
  // 0.12 opacity = 0x1E, 0.15 = 0x26, 0.2 = 0x33, 0.3 = 0x4D
  static const Color _accentBorder = Color(0x1F7B61FF); // ~12%
  static const Color _accentIcon = Color(0x267B61FF); // ~15%
  static const Color _accentIconBorder = Color(0x4D7B61FF); // ~30%

  void _navigateToQuiz(BuildContext context) {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            QuizPageContainer(nodeId: quest.nodeId, nodeName: quest.title),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.05, 0),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              )),
              child: child,
            ),
          );
        },
      ),
    );
  }

  void _startQuest(BuildContext context) {
    if (onStart != null) {
      onStart!();
      return;
    }
    _navigateToQuiz(context);
  }

  @override
  Widget build(BuildContext context) {
    final Color difficultyColor = _getDifficultyColor();

    return Card(
      color: ShadowTheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(
          color: _accentBorder,
          width: 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        splashColor: ShadowTheme.accentGlow,
        highlightColor: Colors.transparent,
        onTap: () => _startQuest(context),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(difficultyColor),
              const SizedBox(height: 14),
              _buildMetaRow(),
              const SizedBox(height: 16),
              const _Divider(),
              const SizedBox(height: 14),
              _buildFooter(context, difficultyColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(Color difficultyColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _accentIcon,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _accentIconBorder),
          ),
          child: Icon(quest.icon, color: ShadowTheme.accent, size: 24),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'QUEST #$questNumber',
                style: const TextStyle(
                  color: ShadowTheme.accent,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                quest.title,
                style: const TextStyle(
                  color: ShadowTheme.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.school_rounded,
                      color: ShadowTheme.textSecondary, size: 13),
                  const SizedBox(width: 4),
                  Text(
                    quest.skillName,
                    style: const TextStyle(
                      color: ShadowTheme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        _DifficultyBadge(
          label: _getDifficultyLabel(),
          color: difficultyColor,
          icon: _getDifficultyIcon(),
        ),
      ],
    );
  }

  Widget _buildMetaRow() {
    return Row(
      children: [
        _MetaChip(
          icon: Icons.access_time_rounded,
          label: quest.estimatedTime,
          color: ShadowTheme.textSecondary,
        ),
        const SizedBox(width: 10),
        _MetaChip(
          icon: Icons.stars_rounded,
          label: '+${_getXpReward()} XP',
          color: ShadowTheme.gold,
        ),
        const SizedBox(width: 10),
        _MetaChip(
          icon: Icons.question_answer_rounded,
          label: '${quest.questionCount} Questions',
          color: ShadowTheme.textSecondary,
        ),
      ],
    );
  }

  Widget _buildFooter(BuildContext context, Color difficultyColor) {
    return Row(
      children: [
        Row(
          children: List.generate(3, (i) {
            final bool filled = i <= quest.difficulty.index;
            // Use fixed semi-transparent versions of difficulty colors
            Color dotBorder;
            if (filled) {
              dotBorder = Color.fromARGB(
                128,
                difficultyColor.a == 1.0
                    ? (difficultyColor.r * 255).round()
                    : (difficultyColor.r * 255).round().clamp(0, 255),
                (difficultyColor.g * 255).round().clamp(0, 255),
                (difficultyColor.b * 255).round().clamp(0, 255),
              );
            } else {
              dotBorder = const Color(0x338B8FA8);
            }
            return Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled ? difficultyColor : ShadowTheme.surfaceAlt,
                border: Border.all(color: dotBorder),
              ),
            );
          }),
        ),
        const Spacer(),
        _StartButton(onPressed: () => _startQuest(context)),
      ],
    );
  }
}

// ─────────────────────────────────────────
// Divider
// ─────────────────────────────────────────
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            Color(0x337B61FF),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
// Difficulty Badge
// ─────────────────────────────────────────
class _DifficultyBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;

  const _DifficultyBadge({
    required this.label,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    // Build bg and border from the color with fixed opacity via fromARGB
    final int r = (color.r * 255).round().clamp(0, 255);
    final int g = (color.g * 255).round().clamp(0, 255);
    final int b = (color.b * 255).round().clamp(0, 255);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Color.fromARGB(30, r, g, b),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Color.fromARGB(100, r, g, b)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
// Meta Chip
// ─────────────────────────────────────────
class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MetaChip({
    Key? key,
    required this.icon,
    required this.label,
    required this.color,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: ShadowTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
// Start Button
// ─────────────────────────────────────────
class _StartButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _StartButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: ShadowTheme.accent,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Start Quest',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
          SizedBox(width: 6),
          Icon(Icons.arrow_forward_rounded, size: 16),
        ],
      ),
    );
  }
}
