import 'package:flutter/material.dart';
import 'package:shadow_app/models/quest_model.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/pages/quiz_page.dart';
import 'package:shadow_app/services/ai_service.dart';
import 'package:shadow_app/services/learning_plan_service.dart';
import 'package:shadow_app/widgets/quest_card.dart';

class DailyQuestPage extends StatefulWidget {
  const DailyQuestPage({super.key});

  @override
  State<DailyQuestPage> createState() => _DailyQuestPageState();
}

class _DailyQuestPageState extends State<DailyQuestPage> {
  late Future<_DailyQuestData> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  Future<_DailyQuestData> _loadData() async {
    final active = await LearningPlanService.getAcceptedTree();
    if (active == null) return const _DailyQuestData.noPlan();

    final key = LearningPlanService.planKey(active);
    final cached = await LearningPlanService.getDailyQuests(planKey: key);
    if (cached.isNotEmpty) {
      return _DailyQuestData(plan: active, quests: cached);
    }

    final nodes = active.tree.nodes
        .map((n) => {
              'id': n.id,
              'title': n.title,
              'difficulty': n.difficulty,
            })
        .toList();
    final quests = await AiService.generateDailyQuests(
      treeDomain: active.domain,
      goal: active.goal,
      treeTitle: active.tree.title,
      treeNodes: nodes,
    );
    await LearningPlanService.saveDailyQuests(planKey: key, quests: quests);
    return _DailyQuestData(plan: active, quests: quests);
  }

  void _reload() {
    setState(() => _dataFuture = _loadData());
  }

  String _difficultyLabel(Difficulty d) {
    if (d == Difficulty.easy) return 'Easy';
    if (d == Difficulty.hard) return 'Hard';
    return 'Medium';
  }

  void _startQuest(BuildContext context, Quest quest, ActiveLearningPlan plan) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizPageContainer(
          nodeId: quest.nodeId,
          nodeName: quest.title,
          difficulty: _difficultyLabel(quest.difficulty),
          useAi: true,
          treeDomain: plan.domain,
          treeTitle: plan.tree.title,
          relatedNodeTitles:
              plan.tree.nodes.map((n) => n.title).take(12).toList(),
          questionCount: quest.questionCount,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShadowTheme.bg,
      appBar: _buildAppBar(),
      body: FutureBuilder<_DailyQuestData>(
        future: _dataFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: ShadowTheme.accent),
            );
          }
          final data = snapshot.data!;
          if (!data.hasPlan) {
            return _buildNoPlanState(context);
          }
          return _buildBody(context, data);
        },
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: ShadowTheme.surface,
      elevation: 0,
      centerTitle: false,
      leading: const Padding(
        padding: EdgeInsets.only(left: 16),
        child: Icon(
          Icons.shield_moon_rounded,
          color: ShadowTheme.accent,
          size: 28,
        ),
      ),
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SHADOW SYSTEM',
            style: TextStyle(
              color: ShadowTheme.accent,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 3,
            ),
          ),
          Text(
            'Daily Quests',
            style: TextStyle(
              color: ShadowTheme.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          onPressed: _reload,
          icon: const Icon(Icons.refresh_rounded, color: ShadowTheme.accent),
          tooltip: 'Refresh quests',
        ),
        const Padding(
          padding: EdgeInsets.only(right: 12),
          child: _XpBadge(),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          height: 1,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                ShadowTheme.accent,
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoPlanState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.auto_awesome, size: 46, color: ShadowTheme.accent),
            SizedBox(height: 14),
            Text(
              'No accepted AI skill tree found.',
              style: TextStyle(
                color: ShadowTheme.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 8),
            Text(
              'Generate a skill tree and confirm it to unlock related daily quests and MCQ questions.',
              style: TextStyle(color: ShadowTheme.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, _DailyQuestData data) {
    final plan = data.plan!;
    final quests = data.quests;
    return Column(
      children: [
        _ActiveTreeBanner(treeTitle: plan.tree.title, domain: plan.domain),
        _DailyProgressBar(totalQuests: quests.length),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: quests.length,
            itemBuilder: (BuildContext context, int index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: QuestCard(
                  quest: quests[index],
                  questNumber: index + 1,
                  onStart: () => _startQuest(context, quests[index], plan),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DailyQuestData {
  final ActiveLearningPlan? plan;
  final List<Quest> quests;

  const _DailyQuestData({required this.plan, required this.quests});
  const _DailyQuestData.noPlan()
      : plan = null,
        quests = const [];

  bool get hasPlan => plan != null;
}

class _ActiveTreeBanner extends StatelessWidget {
  final String treeTitle;
  final String domain;

  const _ActiveTreeBanner({required this.treeTitle, required this.domain});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ShadowTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x267B61FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Active AI Skill Tree',
            style: TextStyle(
              color: ShadowTheme.accent,
              fontSize: 11,
              letterSpacing: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            treeTitle,
            style: const TextStyle(
              color: ShadowTheme.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            domain,
            style:
                const TextStyle(color: ShadowTheme.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _XpBadge extends StatelessWidget {
  const _XpBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: ShadowTheme.accentGlow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0x807B61FF),
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt, color: ShadowTheme.gold, size: 16),
          SizedBox(width: 4),
          Text(
            '1,240 XP',
            style: TextStyle(
              color: ShadowTheme.gold,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyProgressBar extends StatelessWidget {
  final int totalQuests;
  const _DailyProgressBar({required this.totalQuests});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ShadowTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0x267B61FF),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Daily Progress',
                style: TextStyle(
                  color: ShadowTheme.textSecondary,
                  fontSize: 12,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '0 / $totalQuests Quests',
                style: const TextStyle(
                  color: ShadowTheme.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: const LinearProgressIndicator(
              value: 0.0,
              minHeight: 8,
              backgroundColor: ShadowTheme.surfaceAlt,
              valueColor: AlwaysStoppedAnimation<Color>(ShadowTheme.accent),
            ),
          ),
        ],
      ),
    );
  }
}
