import 'package:flutter/material.dart';

enum Difficulty { easy, medium, hard }

class Quest {
  final String id;
  final String nodeId;
  final String title;
  final String skillName;
  final String estimatedTime;
  final Difficulty difficulty;
  final IconData icon;
  final int questionCount;

  Quest({
    required this.id,
    required this.nodeId,
    required this.title,
    required this.skillName,
    required this.estimatedTime,
    required this.difficulty,
    required this.icon,
    this.questionCount = 5,
  });

  factory Quest.fromJson(Map<String, dynamic> json) {
    final title = (json['title'] ?? 'Quest').toString();
    final minutes = json['estimated_minutes'];
    final estimatedTime =
        minutes is int ? '${minutes.clamp(5, 120)} min' : '20 min';

    return Quest(
      id: (json['id'] ??
              title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_'))
          .toString(),
      nodeId: (json['node_id'] ??
              title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_'))
          .toString(),
      title: title,
      skillName: (json['skill_name'] ?? 'General').toString(),
      estimatedTime: estimatedTime,
      difficulty: _parseDifficulty((json['difficulty'] ?? 'Medium').toString()),
      icon: _iconFor((json['type'] ?? json['icon'] ?? 'quiz').toString()),
      questionCount: (json['question_count'] is int)
          ? (json['question_count'] as int).clamp(3, 15)
          : 5,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'node_id': nodeId,
        'title': title,
        'skill_name': skillName,
        'estimated_minutes': _estimatedMinutes(),
        'difficulty': difficultyLabel,
        'type': 'quiz',
        'question_count': questionCount,
      };

  String get difficultyLabel {
    if (difficulty == Difficulty.easy) return 'Easy';
    if (difficulty == Difficulty.hard) return 'Hard';
    return 'Medium';
  }

  int _estimatedMinutes() {
    final first = estimatedTime.split(' ').first;
    return int.tryParse(first) ?? 20;
  }

  static Difficulty _parseDifficulty(String raw) {
    switch (raw.toLowerCase()) {
      case 'easy':
        return Difficulty.easy;
      case 'hard':
        return Difficulty.hard;
      default:
        return Difficulty.medium;
    }
  }

  static IconData _iconFor(String raw) {
    final s = raw.toLowerCase();
    if (s.contains('code')) return Icons.code_rounded;
    if (s.contains('review')) return Icons.rate_review_rounded;
    if (s.contains('learn')) return Icons.menu_book_rounded;
    return Icons.quiz_rounded;
  }
}

List<Quest> fallbackDailyQuestsForTree(String treeDomain) => [
      Quest(
        id: 'q1',
        nodeId: 'fundamentals',
        title: '$treeDomain Fundamentals Check',
        skillName: treeDomain,
        estimatedTime: '20 min',
        difficulty: Difficulty.easy,
        icon: Icons.menu_book_rounded,
      ),
      Quest(
        id: 'q2',
        nodeId: 'applied_practice',
        title: '$treeDomain Applied Practice',
        skillName: treeDomain,
        estimatedTime: '25 min',
        difficulty: Difficulty.medium,
        icon: Icons.code_rounded,
      ),
      Quest(
        id: 'q3',
        nodeId: 'capstone_readiness',
        title: '$treeDomain Capstone Readiness',
        skillName: treeDomain,
        estimatedTime: '30 min',
        difficulty: Difficulty.hard,
        icon: Icons.quiz_rounded,
      ),
    ];

List<Quest> fallbackDailyQuestsFromNodes({
  required String treeDomain,
  required List<Map<String, String>> nodes,
}) {
  if (nodes.isEmpty) return fallbackDailyQuestsForTree(treeDomain);
  final selected = nodes.take(5).toList();
  final quests = <Quest>[];
  for (var i = 0; i < selected.length; i++) {
    final node = selected[i];
    final diff = (node['difficulty'] ?? 'Medium').toLowerCase();
    final difficulty = diff == 'easy'
        ? Difficulty.easy
        : diff == 'hard'
            ? Difficulty.hard
            : Difficulty.medium;
    quests.add(
      Quest(
        id: 'q_${node['id'] ?? i}',
        nodeId: node['id'] ?? 'node_$i',
        title: '${node['title'] ?? 'Skill'} Quick Check',
        skillName: treeDomain,
        estimatedTime: '${20 + (i * 5)} min',
        difficulty: difficulty,
        icon: Icons.quiz_rounded,
      ),
    );
  }
  return quests;
}
