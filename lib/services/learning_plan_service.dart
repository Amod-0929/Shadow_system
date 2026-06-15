import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadow_app/models/quest_model.dart';
import 'package:shadow_app/models/skill_tree_model.dart';

class ActiveLearningPlan {
  final SkillTree tree;
  final String domain;
  final String goal;
  final String treeId;

  const ActiveLearningPlan({
    required this.tree,
    required this.domain,
    required this.goal,
    required this.treeId,
  });
}

class LearningPlanService {
  static const _kActivePlan = 'active_learning_plan_v1';
  static const _kDailyQuests = 'daily_quests_v1';
  static const _kDailyQuestsDate = 'daily_quests_date_v1';
  static const _kDailyQuestsPlanKey = 'daily_quests_plan_key_v1';
  static const _kCompletedNodes = 'completed_nodes_v1';

  /// Saves the accepted tree. If [treeId] is provided, it is preserved (so
  /// later edits to study_steps / completions don't orphan prior data);
  /// otherwise a fresh stable ID is minted.
  static Future<String> saveAcceptedTree({
    required SkillTree tree,
    required String domain,
    required String goal,
    String? treeId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final id = treeId ?? _mintTreeId();
    final payload = <String, dynamic>{
      'tree_id': id,
      'domain': domain.trim(),
      'goal': goal.trim(),
      'tree': tree.toJson(),
    };
    await prefs.setString(_kActivePlan, jsonEncode(payload));
    return id;
  }

  static Future<ActiveLearningPlan?> getAcceptedTree() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kActivePlan);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return null;
    final treeJson = decoded['tree'];
    if (treeJson is! Map<String, dynamic>) return null;
    // Back-compat: trees saved before tree_id was introduced get one on read
    // (computed from content) so completions keyed on planKey still line up
    // for the lifetime of that tree.
    final id = (decoded['tree_id'] ?? '').toString();
    final tree = SkillTree.fromJson(treeJson);
    return ActiveLearningPlan(
      tree: tree,
      domain: (decoded['domain'] ?? '').toString(),
      goal: (decoded['goal'] ?? '').toString(),
      treeId: id.isNotEmpty ? id : _legacyIdFor(tree),
    );
  }

  static String _mintTreeId() {
    final rnd = Random.secure();
    final a = rnd.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
    final b = rnd.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
    return 'tree_${DateTime.now().millisecondsSinceEpoch}_$a$b';
  }

  /// Stable-ish derived id for pre-v2 saves — uses tree title + first node id.
  static String _legacyIdFor(SkillTree tree) {
    final firstNode = tree.nodes.isEmpty ? '' : tree.nodes.first.id;
    return 'legacy_${tree.title.hashCode}_$firstNode';
  }

  static Future<void> saveDailyQuests({
    required String planKey,
    required List<Quest> quests,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kDailyQuests,
      jsonEncode(quests.map((q) => q.toJson()).toList()),
    );
    await prefs.setString(_kDailyQuestsDate, _todayKey());
    await prefs.setString(_kDailyQuestsPlanKey, planKey);
  }

  static Future<List<Quest>> getDailyQuests({
    required String planKey,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final dateKey = prefs.getString(_kDailyQuestsDate);
    final cachedPlan = prefs.getString(_kDailyQuestsPlanKey);
    final raw = prefs.getString(_kDailyQuests);
    if (dateKey != _todayKey() || cachedPlan != planKey || raw == null) {
      return const [];
    }

    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    final out = <Quest>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      out.add(Quest.fromJson(item.cast<String, dynamic>()));
    }
    return out;
  }

  static Future<Set<String>> getCompletedNodes(String planKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('${_kCompletedNodes}_$planKey');
    if (raw == null || raw.isEmpty) return <String>{};
    final decoded = jsonDecode(raw);
    if (decoded is! List) return <String>{};
    return decoded.map((e) => e.toString()).toSet();
  }

  static Future<void> saveCompletedNodes(
    String planKey,
    Set<String> completed,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '${_kCompletedNodes}_$planKey',
      jsonEncode(completed.toList()),
    );
  }

  static Future<void> markNodeCompleted(String nodeId) async {
    final active = await getAcceptedTree();
    if (active == null || nodeId.isEmpty) return;
    final key = planKey(active);
    final current = await getCompletedNodes(key);
    if (current.add(nodeId)) {
      await saveCompletedNodes(key, current);
    }
  }

  /// Stable key tied to the tree's persistent ID — survives study_steps
  /// updates, node-order shuffles, or title renames, so completions / quests
  /// don't orphan on minor edits.
  static String planKey(ActiveLearningPlan plan) => plan.treeId;

  static String _todayKey() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }
}
