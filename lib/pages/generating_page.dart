import 'package:flutter/material.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/models/skill_tree_model.dart';
import 'package:shadow_app/pages/skill_tree_page.dart';
import 'package:shadow_app/services/ai_service.dart';
import 'package:shadow_app/services/learning_plan_service.dart';

class GeneratingPage extends StatefulWidget {
  final String goal;
  final String domain;
  final int hoursPerWeek;
  final Map<String, int> assessment;

  const GeneratingPage({
    super.key,
    required this.goal,
    required this.domain,
    required this.hoursPerWeek,
    required this.assessment,
  });

  @override
  State<GeneratingPage> createState() => _GeneratingPageState();
}

class _GeneratingPageState extends State<GeneratingPage> {
  String _status = 'Sending prompt...';
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      setState(() => _status = 'Generating skill tree...');
      final json = await AiService.generateSkillTree(
        goal: widget.goal,
        domain: widget.domain,
        hoursPerWeek: widget.hoursPerWeek,
        assessment: widget.assessment,
      );
      final offlineFallback = !AiService.lastCallSucceeded;

      setState(() => _status = 'Validating...');
      final tree = SkillTree.fromJson(json);
      if (tree.nodes.isEmpty) {
        throw Exception('AI returned no nodes');
      }
      if (!mounted) return;

      final accepted = await _confirmGeneratedTree(tree);
      if (!accepted) {
        setState(() => _status = 'Regenerating...');
        return _run();
      }

      setState(() => _status = 'Preparing daily quests...');
      await LearningPlanService.saveAcceptedTree(
        tree: tree,
        domain: widget.domain,
        goal: widget.goal,
      );

      final treeNodes = tree.nodes
          .map((n) => {
                'id': n.id,
                'title': n.title,
                'difficulty': n.difficulty,
              })
          .toList();
      final quests = await AiService.generateDailyQuests(
        treeDomain: widget.domain,
        goal: widget.goal,
        treeTitle: tree.title,
        treeNodes: treeNodes,
      );
      final active = await LearningPlanService.getAcceptedTree();
      if (active != null) {
        await LearningPlanService.saveDailyQuests(
          planKey: LearningPlanService.planKey(active),
          quests: quests,
        );
      }

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => SkillTreePage(
            tree: tree,
            domain: widget.domain,
            goal: widget.goal,
            offlineFallback: offlineFallback,
          ),
        ),
      );
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  Future<bool> _confirmGeneratedTree(SkillTree tree) async {
    return (await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            backgroundColor: ShadowTheme.surface,
            title: const Text(
              'Use this skill tree?',
              style: TextStyle(color: ShadowTheme.textPrimary),
            ),
            content: Text(
              '"${tree.title}" with ${tree.nodes.length} nodes is ready.\n\nIf you continue, related daily quests and MCQ questions will be generated from this tree.',
              style: const TextStyle(color: ShadowTheme.textSecondary),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Regenerate'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ShadowTheme.accent,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Yes, continue'),
              ),
            ],
          ),
        )) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShadowTheme.bg,
      appBar: AppBar(
        backgroundColor: ShadowTheme.surface,
        title: const Text('Generating',
            style: TextStyle(color: ShadowTheme.textPrimary)),
        iconTheme: const IconThemeData(color: ShadowTheme.accent),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _error == null ? _buildLoading() : _buildError(),
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(color: ShadowTheme.accent),
        const SizedBox(height: 20),
        Text(
          _status,
          style: const TextStyle(color: ShadowTheme.textPrimary, fontSize: 16),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline, color: ShadowTheme.hardRed, size: 48),
        const SizedBox(height: 16),
        const Text(
          'Something went wrong',
          style: TextStyle(
            color: ShadowTheme.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _error ?? '',
          style: const TextStyle(color: ShadowTheme.textSecondary),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: () {
            setState(() => _error = null);
            _run();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: ShadowTheme.accent,
            foregroundColor: Colors.white,
          ),
          child: const Text('Retry'),
        ),
      ],
    );
  }
}
