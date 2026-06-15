import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shadow_app/models/quest_model.dart';
import 'package:shadow_app/models/quiz_model.dart';

/// Generates a skill tree for the learner.
///
/// Strategy:
///   1. Try the remote AI provider (BigModel / glm-4-flash) with a short timeout.
///   2. If anything fails — network, auth, bad JSON, empty nodes — silently fall
///      back to a deterministic local generator so the app always progresses.
class AiService {
  // Ollama Cloud API. The key below is a bearer token, used as-is (no JWT).
  static const String _apiKey =
      '2843d7d2b65146e9aef3b1564576dcf3.OM1ynafn11aqDqFYN8Mumzau';
  static const String _endpoint = 'https://ollama.com/api/chat';
  static const String _model = 'gpt-oss:120b';
  // gpt-oss:120b is a 120B-param model. A full tree response (~2-3k tokens)
  // regularly takes 30-90s on Ollama Cloud; keep headroom.
  static const Duration _timeout = Duration(seconds: 120);

  /// Diagnostics — inspect in adb logcat (tag `AiService`) or via the
  /// public getters to confirm whether the remote API is actually being hit.
  static int _lastStatusCode = 0;
  static String _lastError = '';
  static int get lastStatusCode => _lastStatusCode;
  static String get lastError => _lastError;
  static bool get lastCallSucceeded =>
      _lastStatusCode == 200 && _lastError.isEmpty;

  static Future<Map<String, dynamic>> generateSkillTree({
    required String goal,
    required String domain,
    required int hoursPerWeek,
    required Map<String, int> assessment,
  }) async {
    final desiredNodeCount = _desiredNodeCount(
      goal: goal,
      hoursPerWeek: hoursPerWeek,
      assessment: assessment,
    );

    // Always LLM-generate so every tree is unique to this learner's goal.
    // Two retries with different seeds before falling back.
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final ai = await _tryRemote(
          goal: goal,
          domain: domain,
          hoursPerWeek: hoursPerWeek,
          assessment: assessment,
          desiredNodeCount: desiredNodeCount,
          seed: DateTime.now().microsecondsSinceEpoch ^ (attempt * 9973),
        ).timeout(_timeout);

        if (ai != null && _isUsable(ai)) {
          _sanitizePrereqs(ai);
          if (_validatePrereqs(ai)) {
            return _enrichTree(
              ai,
              domain: domain,
              goal: goal,
              desiredNodeCount: desiredNodeCount,
            );
          }
          developer.log(
            'Tree failed prereq validation — retrying',
            name: 'AiService',
          );
        }
      } catch (_) {
        // retry
      }
    }

    // Emergency offline fallback — still goal-derived, never a canned template.
    return _emergencyTree(
      goal: goal,
      domain: domain,
      hoursPerWeek: hoursPerWeek,
      desiredNodeCount: desiredNodeCount,
    );
  }

  static Future<List<Quest>> generateDailyQuests({
    required String treeDomain,
    String goal = '',
    String treeTitle = '',
    List<Map<String, String>> treeNodes = const [],
    int count = 5,
  }) async {
    try {
      final json = await _tryRemoteDailyQuests(
        treeDomain: treeDomain,
        goal: goal,
        treeTitle: treeTitle,
        treeNodes: treeNodes,
        count: count,
      ).timeout(_timeout);
      if (json != null) {
        final quests = _parseQuests(json);
        if (quests.isNotEmpty) return quests;
      }
    } catch (_) {
      // Fall through to local.
    }

    return fallbackDailyQuestsFromNodes(
      treeDomain: treeDomain,
      nodes: treeNodes,
    );
  }

  /// Generates 4-7 concrete, ordered sub-concepts for one skill-tree node.
  /// Falls back to the keyword map if the remote call fails.
  static Future<List<String>> generateNodeStudySteps({
    required String nodeTitle,
    required String domain,
    String goal = '',
    List<String> prereqTitles = const [],
  }) async {
    try {
      final json = await _tryRemoteNodeSteps(
        nodeTitle: nodeTitle,
        domain: domain,
        goal: goal,
        prereqTitles: prereqTitles,
      ).timeout(_timeout);
      if (json != null) {
        final raw = (json['study_steps'] as List?) ?? const [];
        final steps = raw
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();
        if (steps.length >= 3) return steps;
      }
    } catch (_) {}
    return _studyStepsForTitle(title: nodeTitle, domain: domain);
  }

  static Future<Map<String, dynamic>?> _tryRemoteNodeSteps({
    required String nodeTitle,
    required String domain,
    required String goal,
    required List<String> prereqTitles,
  }) async {
    final prereq = prereqTitles.isEmpty
        ? 'none'
        : prereqTitles.take(4).join(', ');
    final text = await _ollamaChat(
      temperature: 0.3,
      system:
          'You are an expert tutor. Return ONLY valid JSON, no prose, no markdown fences.',
      user: '''
Break the skill-tree node below into an ordered study sequence.

Domain: $domain
Learner goal: ${goal.trim().isEmpty ? domain : goal.trim()}
Node title: $nodeTitle
Prerequisite nodes already covered: $prereq

Return ONLY this JSON:
{
  "study_steps": [
    "<sub-concept 1 — name a specific technique, rule, or skill>",
    "<sub-concept 2>",
    "<sub-concept 3>",
    "<sub-concept 4>",
    "<sub-concept 5>"
  ]
}

Rules:
- 4 to 7 steps.
- Each step names a SPECIFIC concept, technique, operation, or sub-skill — never a generic verb like "practice" or "review".
- Order matters: earlier steps are prerequisites for later ones.
- Tailor wording to "$nodeTitle" specifically. Do not reuse wording that would fit any node.
- Example for "Linked Lists": ["Time complexity of insert/delete/search", "C++ struct node and pointer basics", "Insert at head and tail", "Traverse and delete by value", "Reverse iteratively and recursively", "Detect a cycle with two pointers"].
- Example for "Dijkstra's Algorithm": ["Shortest-path problem definition and assumptions", "Relaxation operation on an edge", "Priority queue / min-heap mechanics", "Pseudocode walk-through on a 5-node graph", "Why it fails with negative weights"].
''',
    );
    if (text == null) return null;
    return _parseJson(text);
  }

  /// Single HTTP path to Ollama Cloud's `/api/chat` endpoint.
  /// Returns the assistant message text, or null on any failure.
  static Future<String?> _ollamaChat({
    required double temperature,
    required String system,
    required String user,
  }) async {
    try {
      final resp = await http.post(
        Uri.parse(_endpoint),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': _model,
          'stream': false,
          'messages': [
            {'role': 'system', 'content': system},
            {'role': 'user', 'content': user},
          ],
          'options': {'temperature': temperature},
        }),
      );
      _lastStatusCode = resp.statusCode;
      if (resp.statusCode != 200) {
        _lastError =
            'HTTP ${resp.statusCode}: ${resp.body.substring(0, resp.body.length.clamp(0, 240))}';
        developer.log(_lastError, name: 'AiService');
        return null;
      }
      _lastError = '';
      developer.log('HTTP 200 (${_model})', name: 'AiService');
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      final text =
          (decoded['message']?['content'] ?? '').toString();
      return text.isEmpty ? null : text;
    } catch (e) {
      _lastError = e.toString();
      developer.log('Exception: $_lastError', name: 'AiService');
      return null;
    }
  }

  static Future<Quiz> generateQuestQuiz({
    required String treeDomain,
    required String nodeId,
    required String nodeName,
    required String difficulty,
    String treeTitle = '',
    List<String> relatedNodeTitles = const [],
    int questionCount = 5,
  }) async {
    try {
      final json = await _tryRemoteQuestQuiz(
        treeDomain: treeDomain,
        nodeId: nodeId,
        nodeName: nodeName,
        difficulty: difficulty,
        treeTitle: treeTitle,
        relatedNodeTitles: relatedNodeTitles,
        questionCount: questionCount,
      ).timeout(_timeout);
      if (json != null) {
        final quiz = _parseQuiz(json);
        if (quiz != null && quiz.questions.isNotEmpty) return quiz;
      }
    } catch (_) {
      // Fall through to local.
    }

    return _localQuestMcqQuiz(
      nodeId: nodeId,
      nodeName: nodeName,
      difficulty: difficulty,
      questionCount: questionCount,
    );
  }

  // ---------------------------------------------------------------------------
  // Remote (Ollama Cloud) path
  // ---------------------------------------------------------------------------

  static Future<Map<String, dynamic>?> _tryRemote({
    required String goal,
    required String domain,
    required int hoursPerWeek,
    required Map<String, int> assessment,
    required int desiredNodeCount,
    required int seed,
  }) async {
    final text = await _ollamaChat(
      temperature: 0.8,
      system:
          'You are a curriculum designer who builds custom skill trees tailored to each individual learner. You NEVER reuse generic boilerplate. Return ONLY valid JSON, no prose, no markdown fences.',
      user: _userPrompt(
        goal,
        domain,
        hoursPerWeek,
        assessment,
        desiredNodeCount,
        seed,
      ),
    );
    if (text == null) return null;
    return _parseJson(text);
  }

  static Future<Map<String, dynamic>?> _tryRemoteDailyQuests({
    required String treeDomain,
    required String goal,
    required String treeTitle,
    required List<Map<String, String>> treeNodes,
    required int count,
  }) async {
    final nodeList = treeNodes
        .map((n) => '${n['id']}: ${n['title']} (${n['difficulty']})')
        .join('\n');
    final text = await _ollamaChat(
      temperature: 0.5,
      system:
          'You design daily learning quests. Return ONLY valid JSON with no markdown.',
      user: '''
Generate exactly $count daily MCQ practice quests for this skill tree.

Tree domain: $treeDomain
Tree title: ${treeTitle.trim().isEmpty ? treeDomain : treeTitle.trim()}
Goal: ${goal.trim().isEmpty ? treeDomain : goal.trim()}
Tree nodes (use these as quest topics and node_id source):
$nodeList

Return ONLY this JSON:
{
  "quests": [
    {
      "id": "q1",
      "node_id": "snake_case_node_id",
      "title": "specific quest title",
      "skill_name": "$treeDomain",
      "estimated_minutes": 20,
      "difficulty": "Easy|Medium|Hard",
      "type": "quiz",
      "question_count": 5
    }
  ]
}

Rules:
- Every quest must be specific to the domain.
- Every quest should target one of the listed tree nodes.
- node_id should match one of the listed node ids.
- type must always be "quiz".
- question_count between 4 and 8.
''',
    );
    if (text == null) return null;
    return _parseJson(text);
  }

  static Future<Map<String, dynamic>?> _tryRemoteQuestQuiz({
    required String treeDomain,
    required String nodeId,
    required String nodeName,
    required String difficulty,
    required String treeTitle,
    required List<String> relatedNodeTitles,
    required int questionCount,
  }) async {
    final related = relatedNodeTitles.take(8).join(', ');
    final text = await _ollamaChat(
      temperature: 0.35,
      system:
          'You create high-quality assessments. Return ONLY valid JSON, no prose.',
      user: '''
Create an MCQ-only quiz for a daily quest.

Domain: $treeDomain
Tree title: ${treeTitle.trim().isEmpty ? treeDomain : treeTitle.trim()}
Skill node: $nodeName
Related tree topics: ${related.isEmpty ? nodeName : related}
Difficulty: $difficulty
Question count: $questionCount

Return ONLY this JSON:
{
  "id": "quiz_$nodeId",
  "node_id": "$nodeId",
  "title": "Quick Check: $nodeName",
  "description": "One sentence",
  "difficulty": "$difficulty",
  "passing_score_percent": 70,
  "questions": [
    {
      "id": "q1",
      "text": "question text",
      "type": "multipleChoice",
      "options": ["A","B","C","D"],
      "correct_answer": 1,
      "explanation": "brief why",
      "points": 1
    }
  ]
}

Rules:
- MCQ only.
- Every question must have exactly 4 options.
- correct_answer must be an integer index in [0, 3].
- Questions must match the domain and node topic.
''',
    );
    if (text == null) return null;
    return _parseJson(text);
  }

  static String _userPrompt(
    String goal,
    String domain,
    int hoursPerWeek,
    Map<String, int> assessment,
    int desiredNodeCount,
    int seed,
  ) =>
      '''
Design a CUSTOM, UNIQUE skill tree tailored to THIS specific learner's goal
below. Do NOT produce a generic "intro to domain" tree — every node title must
reflect the learner's specific goal, level, and context.

Hard rules on specificity:
- If two learners gave different goals in the same domain, their trees MUST
  differ in at least half of the node titles.
- Node titles name concrete topics ("Virtual Envs & pip", "Pentatonic Scales",
  "Dijkstra's Algorithm") — never generic stages ("Fundamentals", "Core Theory",
  "Deep Dive", "Advanced Topics", "Capstone" alone).
- The capstone node title references the learner's stated goal directly.
- Vary node titles, difficulty order, and branching by the learner's
  self-assessment: stronger learners skip trivial nodes, weaker learners get
  finer-grained early nodes.

Learner profile:
- Goal: $goal
- Domain: $domain
- Hours per week: $hoursPerWeek
- Self-assessed prior knowledge (0=none, 2=strong): ${jsonEncode(assessment)}
- Target node count: $desiredNodeCount
- Diversity seed (use it to vary node selection / ordering): $seed

Return ONLY this JSON shape (no markdown, no prose):
{
  "title": "<short title>",
  "nodes": [
    {
      "id": "n1",
      "title": "<specific skill name>",
      "difficulty": "Easy|Medium|Hard",
      "est_hours": <int>,
      "prereqs": [],
      "description": "<1-2 sentences, concrete, no filler>",
      "study_steps": [
        "<specific sub-concept 1 to learn first — e.g. 'Time complexity of insert/delete/search'>",
        "<specific sub-concept 2 — e.g. 'C++ struct node and pointer basics'>",
        "<specific sub-concept 3 — e.g. 'Singly linked list insertion at head and tail'>",
        "<specific sub-concept 4 — e.g. 'Traversal and deletion by value'>",
        "<specific sub-concept 5 — e.g. 'Reverse a linked list iteratively'>"
      ],
      "resources": ["<domain.com or specific doc name>", "..."]
    }
  ],
  "edges": [{"from": "n1", "to": "n2"}]
}

Rules:
- Node count should scale with scope: 6-8 for narrow goals, 9-12 for moderate goals, 13-18 for broad goals.
- Aim close to the target node count unless prerequisites clearly require more or fewer nodes.
- Every title is a SPECIFIC concept/topic name, not a generic stage.
- description is short (1-2 sentences), concrete, and NEVER uses filler like "practice with examples" or "solve graded tasks".
- study_steps MUST contain 4-6 ordered, concrete sub-concepts the learner studies in order. Each step names a SPECIFIC concept, technique, or sub-skill unique to this node — not generic verbs. For "Linked Lists": ["Time complexity of common operations", "C++ node struct and pointers", "Insert at head/tail", "Traverse and delete by value", "Reverse iteratively and recursively"].
- Never reuse the same study_steps across nodes. Each node has its own concrete sequence.
- Include 1-3 resource strings per node when you can (URLs, book names, course names).

BRANCHING STRUCTURE (critical — not a linear chain):
- After 1-2 shared foundation nodes, split into AT LEAST 3 PARALLEL BRANCHES that explore different sub-areas of the goal at the same time.
- Each branch has 2-4 of its own nodes; branches do NOT share middle nodes.
- Add AT LEAST 2 cross-branch "integration" nodes whose prereqs include one node from each of two different branches.
- The final capstone has prereqs drawn from the tips of all branches (at least 3 prereqs).
- Total: at least 4 nodes must have 2+ prerequisites. The tree must be a DAG with visible branching, NOT a linear sequence.
- Edges reflect prerequisites; difficulty scales with depth.
- The final node is a capstone project tied to the stated goal.
''';

  static Map<String, dynamic>? _parseJson(String raw) {
    final s = raw.trim();
    final start = s.indexOf('{');
    final end = s.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      final decoded = jsonDecode(s.substring(start, end + 1));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static bool _isUsable(Map<String, dynamic>? tree) {
    if (tree == null) return false;
    final nodes = tree['nodes'];
    return nodes is List && nodes.isNotEmpty;
  }

  /// Drops prereq IDs that don't reference a real node and any self-loops.
  /// Mutates the tree in place.
  static void _sanitizePrereqs(Map<String, dynamic> tree) {
    final nodes = (tree['nodes'] as List).whereType<Map>().toList();
    final known = <String>{
      for (final n in nodes) (n['id'] ?? '').toString(),
    }..remove('');
    for (final n in nodes) {
      final id = (n['id'] ?? '').toString();
      final prereqs = ((n['prereqs'] as List?) ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty && e != id && known.contains(e))
          .toSet()
          .toList();
      n['prereqs'] = prereqs;
    }
  }

  /// Rejects trees with cycles, duplicate IDs, or no roots. Assumes
  /// `_sanitizePrereqs` already ran.
  static bool _validatePrereqs(Map<String, dynamic> tree) {
    final nodes = (tree['nodes'] as List).whereType<Map>().toList();
    if (nodes.isEmpty) return false;

    final ids = <String>[];
    final adj = <String, List<String>>{};
    for (final n in nodes) {
      final id = (n['id'] ?? '').toString();
      if (id.isEmpty) return false;
      if (ids.contains(id)) return false; // duplicate id
      ids.add(id);
      adj[id] = ((n['prereqs'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
    }

    final hasRoot = adj.values.any((p) => p.isEmpty);
    if (!hasRoot) return false;

    // DFS cycle detection.
    final color = <String, int>{for (final id in ids) id: 0};
    bool hasCycle(String u) {
      color[u] = 1;
      for (final v in adj[u] ?? const <String>[]) {
        if (color[v] == 1) return true;
        if (color[v] == 0 && hasCycle(v)) return true;
      }
      color[u] = 2;
      return false;
    }

    for (final id in ids) {
      if (color[id] == 0 && hasCycle(id)) return false;
    }
    return true;
  }

  static List<Quest> _parseQuests(Map<String, dynamic> json) {
    final raw = (json['quests'] as List?) ?? const [];
    final out = <Quest>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final quest = Quest.fromJson(item.cast<String, dynamic>());
      out.add(quest);
    }
    return out;
  }

  static Quiz? _parseQuiz(Map<String, dynamic> json) {
    final normalized = Map<String, dynamic>.from(json);
    final questionsRaw = (normalized['questions'] as List?) ?? const [];
    final questions = <Map<String, dynamic>>[];
    for (final item in questionsRaw) {
      if (item is! Map) continue;
      final q = Map<String, dynamic>.from(item.cast<String, dynamic>());
      final options = ((q['options'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      final answer = q['correct_answer'];
      final idx = answer is int ? answer : int.tryParse('$answer') ?? -1;
      if (options.length != 4 || idx < 0 || idx > 3) continue;
      q['type'] = 'multipleChoice';
      q['options'] = options;
      q['correct_answer'] = idx;
      questions.add(q);
    }
    if (questions.length < 3) return null;
    normalized['questions'] = questions;
    return Quiz.fromJson(normalized);
  }

  // ---------------------------------------------------------------------------
  // Emergency offline fallback — derives nodes from the learner's own goal text
  // so two users with different goals never get the same tree.
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> _emergencyTree({
    required String goal,
    required String domain,
    required int hoursPerWeek,
    required int desiredNodeCount,
  }) {
    final cleanGoal = goal.trim().isEmpty ? domain.trim() : goal.trim();
    final cleanDomain = domain.trim().isEmpty ? cleanGoal : domain.trim();
    final rnd = Random(
      (cleanGoal + cleanDomain + '$hoursPerWeek').hashCode ^
          DateTime.now().microsecondsSinceEpoch,
    );

    // 1. Extract aspects (branch subjects) from the learner's own goal.
    final aspects = _extractAspects(cleanGoal, cleanDomain, rnd);
    // Enforce at least 3 branches so the display has actual branching.
    while (aspects.length < 3) {
      aspects.add(_syntheticAspect(cleanDomain, aspects, rnd));
    }
    final branchCount = min(aspects.length, desiredNodeCount >= 12 ? 5 : 4);
    final branches = aspects.take(branchCount).toList();

    // 2. Varied phrasing pools per stage — no single canned scaffold.
    final stage0 = <String>[
      'Orientation: $cleanDomain for your goal',
      'Scope & tooling for $cleanDomain',
      'Map the path to "${_shortenGoal(cleanGoal)}"',
      'Set up a workspace for $cleanDomain',
    ];
    final stage1 = <String>[
      'Shared foundations across $cleanDomain',
      'Core vocabulary of $cleanDomain',
      'Mental model for $cleanDomain',
    ];
    final stageEarly = <String>[
      'Intro to', 'Essentials of', 'Getting started with',
      'Baseline', 'Primer on',
    ];
    final stageMid = <String>[
      'Working with', 'Applied', 'Patterns in',
      'Deep-dive:', 'Build with',
    ];
    final stageLate = <String>[
      'Advanced', 'Edge cases in', 'Optimizing',
      'Performance of', 'Debugging',
    ];

    final nodes = <Map<String, dynamic>>[];
    var nextNum = 1;
    String newId() => 'n${nextNum++}';

    // 3. Shared root.
    final rootId = newId();
    nodes.add(_node(
      id: rootId,
      title: stage0[rnd.nextInt(stage0.length)],
      difficulty: 'Easy',
      hours: _scaleHours(2, hoursPerWeek),
      prereqs: const [],
      description:
          'Scope "$cleanGoal" and lay out how $cleanDomain delivers it.',
    ));

    // 4. Second shared node (the foundation every branch builds on).
    final foundationId = newId();
    nodes.add(_node(
      id: foundationId,
      title: stage1[rnd.nextInt(stage1.length)],
      difficulty: 'Easy',
      hours: _scaleHours(3, hoursPerWeek),
      prereqs: [rootId],
      description:
          'The cross-cutting basics you\'ll reuse in every branch of this tree.',
    ));

    // 5. Per-branch chains (2 or 3 stages each), fanning out from foundation.
    final branchTips = <String>[];
    final branchMiddles = <String>[];
    for (final aspect in branches) {
      final depth = 2 + rnd.nextInt(2); // 2 or 3
      var prevId = foundationId;
      for (var s = 0; s < depth; s++) {
        final pool = s == 0
            ? stageEarly
            : s == 1
                ? stageMid
                : stageLate;
        final prefix = pool[rnd.nextInt(pool.length)];
        final id = newId();
        nodes.add(_node(
          id: id,
          title: '$prefix $aspect',
          difficulty: s == 0 ? 'Easy' : (s == 1 ? 'Medium' : 'Hard'),
          hours: _scaleHours(3 + s * 2, hoursPerWeek),
          prereqs: [prevId],
          description:
              'Build competence in $aspect as it relates to "$cleanGoal".',
        ));
        if (s == depth - 2) branchMiddles.add(id);
        prevId = id;
      }
      branchTips.add(prevId);
    }

    // 6. Cross-branch integration nodes: pair branch tips so multiple nodes
    //    end up with 2+ prereqs from different branches.
    final integrationTips = <String>[];
    if (branchTips.length >= 2) {
      for (var i = 0; i + 1 < branchTips.length; i += 2) {
        final a = branches[i];
        final b = branches[i + 1];
        final id = newId();
        nodes.add(_node(
          id: id,
          title: 'Integrate: $a + $b',
          difficulty: 'Hard',
          hours: _scaleHours(5, hoursPerWeek),
          prereqs: [branchTips[i], branchTips[i + 1]],
          description: 'Merge techniques from $a and $b into one workflow.',
        ));
        integrationTips.add(id);
      }
      // Odd branch out: cross-link to a branch middle for a DAG edge.
      if (branchTips.length.isOdd) {
        final lastTip = branchTips.last;
        final crossId = newId();
        final pair = branchMiddles.isEmpty
            ? rootId
            : branchMiddles[rnd.nextInt(branchMiddles.length)];
        nodes.add(_node(
          id: crossId,
          title: 'Bridge: ${branches.last} ↔ shared foundations',
          difficulty: 'Medium',
          hours: _scaleHours(4, hoursPerWeek),
          prereqs: [lastTip, pair],
          description:
              'Connect ${branches.last} back to the shared foundations so the capstone composes cleanly.',
        ));
        integrationTips.add(crossId);
      }
    }

    // 7. Capstone fans in from every surviving tip (all branches if no
    //    integration, otherwise integration nodes + any unpaired branch tips).
    final fanIn = integrationTips.isEmpty ? branchTips : integrationTips;
    final capstoneId = newId();
    nodes.add(_node(
      id: capstoneId,
      title: 'Capstone: $cleanGoal',
      difficulty: 'Hard',
      hours: _scaleHours(10, hoursPerWeek),
      prereqs: fanIn.length >= 2 ? fanIn : [...fanIn, foundationId],
      description:
          'End-to-end project that directly delivers your goal: "$cleanGoal".',
    ));

    return _enrichTree(
      {'title': cleanGoal, 'nodes': nodes, 'edges': <Map<String, String>>[]},
      domain: cleanDomain,
      goal: cleanGoal,
      desiredNodeCount: desiredNodeCount,
    );
  }

  static Map<String, dynamic> _node({
    required String id,
    required String title,
    required String difficulty,
    required int hours,
    required List<String> prereqs,
    required String description,
  }) =>
      {
        'id': id,
        'title': title,
        'difficulty': difficulty,
        'est_hours': hours,
        'prereqs': prereqs,
        'description': description,
        'resources': const <String>[],
      };

  /// Break the goal into distinct aspects (branch subjects). Uses phrase
  /// separators first; falls back to keyword slicing so single-phrase goals
  /// like "mobile app development" still produce multiple branches.
  static List<String> _extractAspects(
    String goal,
    String domain,
    Random rnd,
  ) {
    final separators = RegExp(r'(,| and | & |/|\+| then | plus | with )');
    final byPhrase = goal
        .split(separators)
        .map((s) => s.trim())
        .where((s) => s.length > 1)
        .toList();
    if (byPhrase.length >= 2) return byPhrase;

    // Single-phrase goal — derive aspects from meaningful keywords.
    final words = goal
        .split(RegExp(r'\s+'))
        .where((w) =>
            w.length > 3 && !_stopWords.contains(w.toLowerCase()))
        .toList();
    final out = <String>{};
    if (words.length >= 2) out.add('${words[0]} ${words[1]}');
    if (words.length >= 3) out.add('${words[1]} ${words[2]}');
    if (words.isNotEmpty) {
      out.add('${words.last} in $domain');
    }
    if (out.isEmpty) {
      out.addAll([
        'theory of $domain',
        'practice of $domain',
        'tooling for $domain',
      ]);
    }
    return out.toList();
  }

  /// Fills in an additional aspect when the goal itself yielded too few.
  static String _syntheticAspect(
    String domain,
    List<String> existing,
    Random rnd,
  ) {
    final candidates = <String>[
      'tooling & workflow for $domain',
      'common pitfalls in $domain',
      'real-world projects in $domain',
      'debugging in $domain',
      'performance in $domain',
      'testing & validation in $domain',
      'reading others\' $domain code',
    ];
    candidates.shuffle(rnd);
    for (final c in candidates) {
      if (!existing.contains(c)) return c;
    }
    return '${domain} extras';
  }

  static String _shortenGoal(String goal) {
    final w = goal.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (w.length <= 6) return goal;
    return '${w.take(6).join(' ')}...';
  }

  static Quiz _localQuestMcqQuiz({
    required String nodeId,
    required String nodeName,
    required String difficulty,
    required int questionCount,
  }) {
    final safeTitle = nodeName.trim().isEmpty ? 'this skill' : nodeName.trim();
    final d = difficulty.isEmpty ? 'Medium' : difficulty;
    final count = questionCount.clamp(3, 8);

    final bank = <QuizQuestion>[
      QuizQuestion(
        id: 'q1',
        text:
            'What is the best first step before solving a problem in "$safeTitle"?',
        type: QuestionType.multipleChoice,
        options: const [
          'Jump straight to coding',
          'Clarify the requirements and success criteria',
          'Copy a random solution online',
          'Skip planning and rely on trial-and-error',
        ],
        correctAnswer: 1,
        explanation:
            'Clear requirements reduce rework and improve solution quality.',
      ),
      QuizQuestion(
        id: 'q2',
        text:
            'Which practice improves long-term retention in "$safeTitle" most?',
        type: QuestionType.multipleChoice,
        options: const [
          'One long cram session',
          'Short repeated practice with review',
          'Reading once without exercises',
          'Avoiding mistakes at all costs',
        ],
        correctAnswer: 1,
        explanation:
            'Spaced repetition with active recall creates durable memory.',
      ),
      QuizQuestion(
        id: 'q3',
        text: 'For a "$d" topic, what is the most reliable learning strategy?',
        type: QuestionType.multipleChoice,
        options: const [
          'Skip fundamentals',
          'Alternate theory with focused practice',
          'Memorize definitions only',
          'Wait until motivation is perfect',
        ],
        correctAnswer: 1,
        explanation:
            'Alternating concepts and practice builds both understanding and fluency.',
      ),
      QuizQuestion(
        id: 'q4',
        text: 'How should you handle incorrect quiz answers in "$safeTitle"?',
        type: QuestionType.multipleChoice,
        options: const [
          'Ignore them and continue',
          'Review why the answer was wrong and retry a similar question',
          'Memorize the correct letter only',
          'Lower the difficulty immediately',
        ],
        correctAnswer: 1,
        explanation: 'Error analysis turns mistakes into targeted learning.',
      ),
      QuizQuestion(
        id: 'q5',
        text:
            'What best indicates you are ready for the next node after "$safeTitle"?',
        type: QuestionType.multipleChoice,
        options: const [
          'You recognize the vocabulary',
          'You can apply concepts in a small practical task',
          'You watched one video',
          'You scored well once by guessing',
        ],
        correctAnswer: 1,
        explanation:
            'Applied performance is a stronger signal than passive familiarity.',
      ),
      QuizQuestion(
        id: 'q6',
        text:
            'Which study pattern is least effective for mastering "$safeTitle"?',
        type: QuestionType.multipleChoice,
        options: const [
          'Consistent weekly cadence',
          'Practicing with feedback',
          'Passive rereading without retrieval',
          'Mixing easy and challenging problems',
        ],
        correctAnswer: 2,
        explanation:
            'Passive rereading feels productive but typically yields weak recall.',
      ),
      QuizQuestion(
        id: 'q7',
        text: 'What is the best use of explanations after each MCQ?',
        type: QuestionType.multipleChoice,
        options: const [
          'Skip them if you got it right',
          'Use them to identify patterns in your reasoning',
          'Only read them at the end of the week',
          'Treat them as optional trivia',
        ],
        correctAnswer: 1,
        explanation:
            'Explanations strengthen mental models and reduce repeated mistakes.',
      ),
      QuizQuestion(
        id: 'q8',
        text:
            'When a topic in "$safeTitle" feels too hard, what should you do first?',
        type: QuestionType.multipleChoice,
        options: const [
          'Abandon the topic',
          'Break it into smaller subskills and practice sequentially',
          'Increase question volume without review',
          'Switch to unrelated topics',
        ],
        correctAnswer: 1,
        explanation:
            'Decomposition makes complex topics manageable and measurable.',
      ),
    ];

    return Quiz(
      id: 'local_ai_quiz_$nodeId',
      nodeId: nodeId,
      title: 'Quick Check: $safeTitle',
      description: 'MCQ daily quest for "$safeTitle".',
      difficulty: d,
      passingScorePercent: 70,
      questions: bank.take(count).toList(),
    );
  }

  static int _scaleHours(int base, int hoursPerWeek) {
    if (hoursPerWeek <= 0) return base;
    final scaled = (base * (0.75 + hoursPerWeek / 20)).round();
    return scaled.clamp(1, 20);
  }

  static Map<String, dynamic> _enrichTree(
    Map<String, dynamic> tree, {
    required String domain,
    required String goal,
    required int desiredNodeCount,
  }) {
    final nodes = ((tree['nodes'] as List?) ?? const [])
        .whereType<Map>()
        .map((n) => Map<String, dynamic>.from(n.cast<String, dynamic>()))
        .toList();
    if (nodes.isEmpty) return tree;

    // Filler padding nodes are removed — they produced the vague generic
    // "$domain Pattern Deconstruction" nodes. Trust the template/LLM output.
    _ensureSpecificNodeDetails(nodes, domain: domain);
    _rebuildEdges(tree, nodes);
    tree['nodes'] = nodes;
    return tree;
  }

  static int _desiredNodeCount({
    required String goal,
    required int hoursPerWeek,
    required Map<String, int> assessment,
  }) {
    final cleanGoal = goal.trim();
    final separators = RegExp(r'(,| and | & |/|\+)');
    final conceptParts = cleanGoal
        .split(separators)
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final conceptCount =
        conceptParts.isEmpty ? 1 : conceptParts.length.clamp(1, 6);

    final avgKnowledge = assessment.isEmpty
        ? 0.0
        : assessment.values.reduce((a, b) => a + b) / assessment.length;
    final beginnerBoost = avgKnowledge < 0.8 ? 2 : 0;
    final timeBoost = hoursPerWeek >= 10 ? 2 : (hoursPerWeek >= 6 ? 1 : 0);
    final verbosityBoost = cleanGoal.split(RegExp(r'\s+')).length > 10 ? 1 : 0;

    final base =
        6 + (conceptCount * 2) + beginnerBoost + timeBoost + verbosityBoost;
    return base.clamp(6, 18);
  }

  static void _ensureSpecificNodeDetails(
    List<Map<String, dynamic>> nodes, {
    required String domain,
  }) {
    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final rawTitle = (node['title'] ?? '').toString().trim();
      final rawDescription = (node['description'] ?? '').toString().trim();

      final title = _looksGenericTitle(rawTitle)
          ? _specificTitleFromContext(
              domain: domain,
              rawDescription: rawDescription,
              index: i,
            )
          : rawTitle;
      node['title'] = title;

      // Keep concrete descriptions intact; only trim repetitive filler.
      node['description'] = _trimFillerDescription(rawDescription);

      // Preserve LLM-returned study steps if present; otherwise leave empty so
      // the UI fetches per-tree custom steps on demand.
      final existing = ((node['study_steps'] as List?) ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      node['study_steps'] = existing.length >= 3 ? existing : const <String>[];
    }
  }

  static String _trimFillerDescription(String raw) {
    if (raw.isEmpty) return '';
    // Strip the old 50-word filler pattern if it slipped through.
    final fillerMarkers = [
      'first learn',
      'then practice',
      'worked examples',
      'graded tasks',
      'connect this node',
      'summarize mistakes',
      'trusted docs',
    ];
    final lower = raw.toLowerCase();
    var hits = 0;
    for (final m in fillerMarkers) {
      if (lower.contains(m)) hits++;
    }
    if (hits >= 3) return '';
    return raw;
  }

  static String _specificTitleFromContext({
    required String domain,
    required String rawDescription,
    required int index,
  }) {
    final tokens = rawDescription
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 3 && !_stopWords.contains(w))
        .take(3)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .toList();
    if (tokens.isEmpty) {
      return '$domain Concept ${index + 1}';
    }
    return '${tokens.join(' ')} in $domain';
  }

  // (Removed: _buildSpecificDescription / _toFiftyWords — study steps replace
  // the repetitive templated description.)

  static bool _looksGenericTitle(String title) {
    final t = title.toLowerCase();
    const generic = [
      'fundamental',
      'fundamentals',
      'basics',
      'overview',
      'introduction',
      'core',
      'deep dive',
      'advanced topics',
      'capstone',
      'milestone',
      'track',
      'theory',
    ];
    return t.isEmpty || generic.any(t.contains);
  }

  /// Returns an ordered list of specific sub-concepts to study for this node.
  /// Each string names a concrete thing to learn, not a generic verb.
  static List<String> _studyStepsForTitle({
    required String title,
    required String domain,
  }) {
    final t = title.toLowerCase();

    // ── Data Structures & Algorithms ─────────────────────────────────────
    if (t.contains('linked list')) {
      return [
        'Time complexity of insert, delete, search, access',
        'C++ node struct and pointer fundamentals',
        'Singly linked list: insert at head and tail',
        'Traverse the list and delete a node by value',
        'Reverse a linked list iteratively and recursively',
        'Detect a cycle using Floyd\'s two-pointer technique',
      ];
    }
    if (t.contains('array')) {
      return [
        'Contiguous memory layout and indexing',
        'Time complexity: O(1) access vs O(n) insert/delete',
        'Two-pointer technique on sorted arrays',
        'Sliding window for subarray problems',
        'Prefix sums and range queries',
      ];
    }
    if (t.contains('stack')) {
      return [
        'LIFO behavior and the stack invariant',
        'Implement push/pop/peek with an array and a linked list',
        'Balanced parentheses problem',
        'Next greater element using a monotonic stack',
        'Expression evaluation (postfix/infix)',
      ];
    }
    if (t.contains('queue')) {
      return [
        'FIFO behavior and when to use it',
        'Array-based circular queue implementation',
        'Deque and double-ended operations',
        'BFS-style level traversal with a queue',
        'Priority queue vs plain queue',
      ];
    }
    if (t.contains('hash') || t.contains('map') || t.contains('dict')) {
      return [
        'Hash function basics and uniform distribution',
        'Collision resolution: chaining vs open addressing',
        'Amortized O(1) insert/lookup analysis',
        'Two-sum and anagram grouping patterns',
        'When to choose a hash map vs a sorted structure',
      ];
    }
    if (t.contains('tree') && !t.contains('skill tree')) {
      return [
        'Binary tree node structure and terminology',
        'Recursive preorder/inorder/postorder traversal',
        'Iterative DFS using an explicit stack',
        'Level-order (BFS) traversal with a queue',
        'Height, depth, and balance checks',
        'BST insert, search, and in-order property',
      ];
    }
    if (t.contains('graph')) {
      return [
        'Adjacency list vs adjacency matrix tradeoffs',
        'BFS for shortest path in unweighted graphs',
        'DFS for connectivity and cycle detection',
        'Topological sort on a DAG',
        'Dijkstra\'s algorithm with a min-heap',
      ];
    }
    if (t.contains('dynamic programming') || t.contains(' dp')) {
      return [
        'Identify overlapping subproblems and optimal substructure',
        'Define the DP state precisely',
        'Write the transition / recurrence relation',
        'Top-down memoization',
        'Bottom-up tabulation',
        'Space optimization using rolling arrays',
      ];
    }
    if (t.contains('recursion') || t.contains('backtrack')) {
      return [
        'Base case and recursive case design',
        'Call-stack tracing on small inputs',
        'Tail recursion vs general recursion',
        'Backtracking template: choose / explore / un-choose',
        'Subsets, permutations, and N-queens',
      ];
    }
    if (t.contains('sort')) {
      return [
        'Comparison model and Ω(n log n) lower bound',
        'Bubble, selection, insertion — mechanics and when they win',
        'Merge sort: divide, merge, O(n log n)',
        'Quick sort: partition, pivot choice, worst case',
        'Stability and in-place properties',
      ];
    }
    if (t.contains('search')) {
      return [
        'Linear search and when it\'s enough',
        'Binary search on sorted arrays',
        'Finding first/last occurrence variants',
        'Binary search on the answer (parametric search)',
      ];
    }
    if (t.contains('big-o') ||
        t.contains('big o') ||
        t.contains('complexity')) {
      return [
        'Asymptotic notation: O, Ω, Θ',
        'Counting operations in loops and nested loops',
        'Amortized analysis (dynamic array example)',
        'Space complexity vs time complexity',
        'Compare O(1), O(log n), O(n), O(n log n), O(n²), O(2ⁿ)',
      ];
    }

    // ── Languages ─────────────────────────────────────────────────────────
    if (t.contains('c++') || t.contains('cpp')) {
      return [
        'Compile + run with g++; basic types and I/O',
        'Pointers, references, and memory model',
        'Structs and classes; constructors/destructors',
        'STL: vector, map, set, pair',
        'Iterators and range-based for loops',
        'RAII and smart pointers (unique_ptr, shared_ptr)',
      ];
    }
    if (t.contains('python') && !t.contains('pythonic')) {
      return [
        'Variables, numbers, strings, booleans',
        'Control flow: if/elif/else, for, while',
        'List, tuple, dict, set and when to use each',
        'Functions, *args/**kwargs, default args',
        'Modules, imports, and virtual environments',
      ];
    }
    if (t.contains('javascript') || t == 'js' || t.contains('js basics')) {
      return [
        'let/const/var and primitive types',
        'Functions, arrow functions, and closures',
        'Arrays and objects; destructuring and spread',
        'DOM selection and event listeners',
        'Asynchronous code: callbacks → Promises → async/await',
      ];
    }
    if (t.contains('typescript')) {
      return [
        'Primitive and literal types; type vs interface',
        'Unions, intersections, and narrowing',
        'Generics and constraints',
        'Utility types: Partial, Pick, Record',
        'Migrating a JS file to TS end-to-end',
      ];
    }
    if (t.contains('dart')) {
      return [
        'Variables, null-safety, and late',
        'Collections: List, Map, Set',
        'Classes, constructors, named params',
        'Futures, async/await, and Streams',
      ];
    }

    // ── Frameworks ────────────────────────────────────────────────────────
    if (t.contains('flutter')) {
      return [
        'StatelessWidget vs StatefulWidget lifecycle',
        'Layout widgets: Row, Column, Stack, Expanded',
        'BuildContext and when it\'s valid',
        'State updates with setState and rebuild boundaries',
        'Navigator push/pop and named routes',
      ];
    }
    if (t.contains('react') && !t.contains('react native')) {
      return [
        'Components, props, and JSX',
        'useState for local state updates',
        'useEffect dependencies and cleanup',
        'Lifting state up and prop drilling',
        'Keys in lists and conditional rendering',
      ];
    }
    if (t.contains('html')) {
      return [
        'Document structure: doctype, head, body',
        'Semantic tags: header, nav, main, article, footer',
        'Forms and input types',
        'Accessibility: alt text, labels, ARIA basics',
      ];
    }
    if (t.contains('css')) {
      return [
        'The box model: content, padding, border, margin',
        'Selectors and specificity',
        'Flexbox: main/cross axis, justify, align',
        'CSS Grid: tracks, areas, auto-placement',
        'Responsive design with media queries',
      ];
    }
    if (t.contains('sql')) {
      return [
        'SELECT, WHERE, ORDER BY, LIMIT',
        'INSERT / UPDATE / DELETE',
        'INNER, LEFT, RIGHT, FULL JOINs',
        'GROUP BY with aggregates and HAVING',
        'Indexes and how they affect query plans',
      ];
    }
    if (t.contains('git')) {
      return [
        'init, add, commit, status, log',
        'Branching, checkout, merge',
        'Remotes: clone, push, pull, fetch',
        'Resolving merge conflicts',
        'Rebase vs merge — when to use each',
      ];
    }

    // ── Math / ML ─────────────────────────────────────────────────────────
    if (t.contains('linear algebra')) {
      return [
        'Vectors and vector operations',
        'Matrix multiplication and its geometric meaning',
        'Determinants and invertibility',
        'Eigenvalues and eigenvectors (intuition)',
        'Dot product, projection, orthogonality',
      ];
    }
    if (t.contains('calculus') && t.contains('differen')) {
      return [
        'Limits and continuity',
        'Derivative as slope / rate of change',
        'Power, product, quotient, chain rules',
        'Implicit differentiation',
        'Optimization: critical points and second-derivative test',
      ];
    }
    if (t.contains('probability')) {
      return [
        'Sample spaces and events',
        'Conditional probability and independence',
        'Bayes\' theorem with worked examples',
        'Random variables: expectation and variance',
        'Common distributions: Bernoulli, binomial, normal',
      ];
    }
    if (t.contains('neural') || t.contains('deep learning')) {
      return [
        'Perceptron and activation functions',
        'Forward propagation',
        'Loss functions and gradient descent',
        'Backpropagation on a small network',
        'Train a one-hidden-layer MLP on MNIST',
      ];
    }
    if (t.contains('prompt')) {
      return [
        'Zero-shot vs few-shot prompting',
        'System vs user role separation',
        'Chain-of-thought / step-by-step',
        'Structured output with JSON schemas',
        'Measuring prompt quality on a small eval set',
      ];
    }

    // ── Fallback: derive from the title words ────────────────────────────
    final words = title
        .replaceAll(RegExp(r'[^a-zA-Z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) =>
            w.trim().isNotEmpty && !_stopWords.contains(w.toLowerCase()))
        .toList();
    final topic = words.isEmpty ? title : words.join(' ');
    return [
      'Definition and terminology of $topic',
      'The 3-5 core rules / mechanics of $topic',
      'A worked example solved step-by-step',
      'Apply $topic to a small hands-on exercise',
      'Common mistakes and how to recognize them',
    ];
  }

  static const Set<String> _stopWords = {
    'the',
    'and',
    'for',
    'with',
    'from',
    'into',
    'this',
    'that',
    'your',
    'using',
    'learn',
    'study',
    'concept',
    'concepts',
    'topic',
    'topics',
    'node',
    'domain',
    'track',
  };

  static void _rebuildEdges(
    Map<String, dynamic> tree,
    List<Map<String, dynamic>> nodes,
  ) {
    final edges = <Map<String, String>>[];
    for (final node in nodes) {
      final to = (node['id'] ?? '').toString();
      if (to.isEmpty) continue;
      final prereqs = ((node['prereqs'] as List?) ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty);
      for (final from in prereqs) {
        edges.add({'from': from, 'to': to});
      }
    }
    tree['edges'] = edges;
  }
}
