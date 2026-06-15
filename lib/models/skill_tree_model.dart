class SkillNode {
  final String id;
  final String title;
  final String difficulty;
  final int estHours;
  final List<String> prereqs;
  final String description;
  final List<String> resources;
  final List<String> studySteps;

  SkillNode({
    required this.id,
    required this.title,
    required this.difficulty,
    required this.estHours,
    required this.prereqs,
    this.description = '',
    this.resources = const [],
    this.studySteps = const [],
  });

  factory SkillNode.fromJson(Map<String, dynamic> j) => SkillNode(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? 'Skill').toString(),
        difficulty: (j['difficulty'] ?? 'Easy').toString(),
        estHours: (j['est_hours'] ?? 1) is int
            ? j['est_hours']
            : int.tryParse('${j['est_hours']}') ?? 1,
        prereqs:
            (j['prereqs'] as List?)?.map((e) => e.toString()).toList() ?? [],
        description: (j['description'] ?? '').toString(),
        resources:
            (j['resources'] as List?)?.map((e) => e.toString()).toList() ??
                const [],
        studySteps:
            (j['study_steps'] as List?)?.map((e) => e.toString()).toList() ??
                const [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'difficulty': difficulty,
        'est_hours': estHours,
        'prereqs': prereqs,
        'description': description,
        'resources': resources,
        'study_steps': studySteps,
      };

  SkillNode copyWith({
    List<String>? studySteps,
  }) =>
      SkillNode(
        id: id,
        title: title,
        difficulty: difficulty,
        estHours: estHours,
        prereqs: prereqs,
        description: description,
        resources: resources,
        studySteps: studySteps ?? this.studySteps,
      );
}

class SkillTree {
  final String title;
  final List<SkillNode> nodes;

  SkillTree({required this.title, required this.nodes});

  factory SkillTree.fromJson(Map<String, dynamic> j) => SkillTree(
        title: (j['title'] ?? 'Your Skill Tree').toString(),
        nodes: ((j['nodes'] ?? []) as List)
            .map((n) => SkillNode.fromJson(n as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'nodes': nodes.map((n) => n.toJson()).toList(),
      };
}
