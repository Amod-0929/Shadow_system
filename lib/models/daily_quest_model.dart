/// Enhanced quest model with more properties for tracking and scheduling.
enum QuestStatus { pending, inProgress, completed, skipped }

class DailyQuest {
  final String id;
  final String title;
  final String nodeId; // link to skill node
  final String nodeName;
  final String description;
  final String type; // 'learn', 'practice', 'quiz', 'review'
  final int estimatedMinutes;
  final String difficulty; // Easy, Medium, Hard
  final DateTime dueDate;
  QuestStatus status;
  final List<String> prerequisites; // skill node IDs

  DailyQuest({
    required this.id,
    required this.title,
    required this.nodeId,
    required this.nodeName,
    required this.description,
    required this.type,
    required this.estimatedMinutes,
    required this.difficulty,
    required this.dueDate,
    this.status = QuestStatus.pending,
    this.prerequisites = const [],
  });

  /// Convert from API response.
  factory DailyQuest.fromJson(Map<String, dynamic> json) => DailyQuest(
        id: json['id'] ?? '',
        title: json['title'] ?? 'Quest',
        nodeId: json['node_id'] ?? '',
        nodeName: json['node_name'] ?? 'Skill',
        description: json['description'] ?? '',
        type: json['type'] ?? 'learn',
        estimatedMinutes: json['estimated_minutes'] ?? 30,
        difficulty: json['difficulty'] ?? 'Easy',
        dueDate: DateTime.parse(json['due_date'] ?? DateTime.now().toIso8601String()),
        status: _parseStatus(json['status'] ?? 'pending'),
        prerequisites: (json['prerequisites'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
      );

  static QuestStatus _parseStatus(String status) {
    switch (status.toLowerCase()) {
      case 'in_progress':
        return QuestStatus.inProgress;
      case 'completed':
        return QuestStatus.completed;
      case 'skipped':
        return QuestStatus.skipped;
      default:
        return QuestStatus.pending;
    }
  }

  /// Convert to JSON for API submission.
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'node_id': nodeId,
        'node_name': nodeName,
        'description': description,
        'type': type,
        'estimated_minutes': estimatedMinutes,
        'difficulty': difficulty,
        'due_date': dueDate.toIso8601String(),
        'status': status.toString().split('.').last,
        'prerequisites': prerequisites,
      };

  /// Check if prerequisites are satisfied (will be checked against completed nodes).
  bool canStart(Set<String> completedNodeIds) {
    if (prerequisites.isEmpty) return true;
    return prerequisites.every((prereq) => completedNodeIds.contains(prereq));
  }
}

/// Daily quest summary (aggregated stats for the day).
class DailyQuestSummary {
  final DateTime date;
  final List<DailyQuest> quests;
  final int totalMinutes;
  final int completedCount;

  DailyQuestSummary({
    required this.date,
    required this.quests,
    this.totalMinutes = 0,
    this.completedCount = 0,
  });

  int get totalQuests => quests.length;
  int get pendingQuests => quests.where((q) => q.status == QuestStatus.pending).length;
  int get inProgressQuests => quests.where((q) => q.status == QuestStatus.inProgress).length;
  int get completionPercentage => totalQuests == 0 ? 0 : ((completedCount / totalQuests) * 100).toInt();
}
