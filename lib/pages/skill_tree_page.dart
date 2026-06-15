import 'package:flutter/material.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/models/skill_tree_model.dart';
import 'package:shadow_app/services/ai_service.dart';
import 'package:shadow_app/services/learning_plan_service.dart';

class SkillTreePage extends StatefulWidget {
  final SkillTree tree;
  final String domain;
  final String goal;
  final bool offlineFallback;

  const SkillTreePage({
    super.key,
    required this.tree,
    this.domain = '',
    this.goal = '',
    this.offlineFallback = false,
  });

  @override
  State<SkillTreePage> createState() => _SkillTreePageState();
}

class _SkillTreePageState extends State<SkillTreePage> {
  static const double _nodeW = 150;
  static const double _nodeH = 72;
  static const double _rowGap = 110;
  static const double _colGap = 24;
  static const double _padding = 40;

  final Set<String> _completed = {};
  final Set<String> _loadingSteps = {};
  late Map<String, SkillNode> _byId;
  late final Map<String, int> _levelOf;
  late final Map<String, int> _branchOf;
  late final List<List<SkillNode>> _levels;
  late final Size _canvasSize;
  late final Map<String, Offset> _positions;

  @override
  void initState() {
    super.initState();
    _byId = {for (final n in widget.tree.nodes) n.id: n};
    _levelOf = _computeLevels(widget.tree.nodes, _byId);
    _branchOf = _computeBranches(widget.tree.nodes, _levelOf);
    _levels = _groupByLevel(widget.tree.nodes, _levelOf, _branchOf);
    _positions = _layout(_levels);
    _canvasSize = _canvasBounds(_positions);
    _loadCompletedNodes();
  }

  Future<void> _loadCompletedNodes() async {
    final active = await LearningPlanService.getAcceptedTree();
    if (active == null || !mounted) return;
    if (active.tree.title != widget.tree.title) return;
    final saved = await LearningPlanService.getCompletedNodes(
      LearningPlanService.planKey(active),
    );
    if (!mounted || saved.isEmpty) return;
    setState(() => _completed.addAll(saved));
  }

  Future<void> _persistCompleted() async {
    final active = await LearningPlanService.getAcceptedTree();
    if (active == null) return;
    if (active.tree.title != widget.tree.title) return;
    await LearningPlanService.saveCompletedNodes(
      LearningPlanService.planKey(active),
      _completed,
    );
  }

  Future<List<String>> _ensureStudySteps(SkillNode n) async {
    if (n.studySteps.isNotEmpty) return n.studySteps;
    if (_loadingSteps.contains(n.id)) return const [];
    setState(() => _loadingSteps.add(n.id));
    final prereqTitles =
        n.prereqs.map((id) => _byId[id]?.title ?? '').toList();
    final steps = await AiService.generateNodeStudySteps(
      nodeTitle: n.title,
      domain: widget.domain,
      goal: widget.goal,
      prereqTitles: prereqTitles,
    );
    if (!mounted) return steps;
    final updated = n.copyWith(studySteps: steps);
    setState(() {
      _byId = {..._byId, n.id: updated};
      _loadingSteps.remove(n.id);
    });
    _persistTree();
    return steps;
  }

  Future<void> _persistTree() async {
    final active = await LearningPlanService.getAcceptedTree();
    if (active == null) return;
    // Only persist if this page's tree matches the active plan.
    if (active.tree.title != widget.tree.title) return;
    final newTree = SkillTree(
      title: widget.tree.title,
      nodes: widget.tree.nodes.map((n) => _byId[n.id] ?? n).toList(),
    );
    await LearningPlanService.saveAcceptedTree(
      tree: newTree,
      domain: widget.domain.isEmpty ? active.domain : widget.domain,
      goal: widget.goal.isEmpty ? active.goal : widget.goal,
      treeId: active.treeId,
    );
  }

  bool _isUnlocked(SkillNode n) =>
      n.prereqs.every((p) => _completed.contains(p));

  void _toggle(SkillNode n) {
    if (!_isUnlocked(n) && !_completed.contains(n.id)) return;
    setState(() {
      if (_completed.contains(n.id)) {
        // Un-completing a node also un-completes anything that depended on it.
        _completed.remove(n.id);
        final dependents = _allDependentsOf(n.id);
        _completed.removeAll(dependents);
      } else {
        _completed.add(n.id);
      }
    });
    _persistCompleted();
  }

  Set<String> _allDependentsOf(String id) {
    final out = <String>{};
    final stack = [id];
    while (stack.isNotEmpty) {
      final cur = stack.removeLast();
      for (final n in widget.tree.nodes) {
        if (n.prereqs.contains(cur) && !out.contains(n.id)) {
          out.add(n.id);
          stack.add(n.id);
        }
      }
    }
    return out;
  }

  Color _difficultyColor(String d) {
    switch (d.toLowerCase()) {
      case 'hard':
        return ShadowTheme.hardRed;
      case 'medium':
        return ShadowTheme.mediumAmber;
      default:
        return ShadowTheme.easyGreen;
    }
  }

  double _progress() {
    if (widget.tree.nodes.isEmpty) return 0;
    return _completed.length / widget.tree.nodes.length;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ShadowTheme.bg,
      appBar: AppBar(
        backgroundColor: ShadowTheme.surface,
        title: Text(widget.tree.title,
            style: const TextStyle(color: ShadowTheme.textPrimary)),
        iconTheme: const IconThemeData(color: ShadowTheme.accent),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: _progress(),
            backgroundColor: ShadowTheme.surfaceAlt,
            valueColor:
                const AlwaysStoppedAnimation<Color>(ShadowTheme.accent),
            minHeight: 4,
          ),
        ),
      ),
      body: Column(children: [
        if (widget.offlineFallback)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: ShadowTheme.mediumAmber.withOpacity(0.15),
            child: Row(
              children: [
                const Icon(Icons.cloud_off,
                    size: 16, color: ShadowTheme.mediumAmber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Offline mode — tree built locally. AI error: '
                    '${AiService.lastError.isEmpty ? "timeout" : AiService.lastError}',
                    style: const TextStyle(
                      color: ShadowTheme.mediumAmber,
                      fontSize: 11,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        Expanded(child: _buildCanvas()),
      ]),
    );
  }

  Widget _buildCanvas() {
    return InteractiveViewer(
        constrained: false,
        minScale: 0.5,
        maxScale: 2.5,
        boundaryMargin: const EdgeInsets.all(200),
        child: SizedBox(
          width: _canvasSize.width,
          height: _canvasSize.height,
          child: Stack(
            children: [
              // Connector lines
              Positioned.fill(
                child: CustomPaint(
                  painter: _EdgePainter(
                    nodes: widget.tree.nodes,
                    positions: _positions,
                    completed: _completed,
                    nodeSize: const Size(_nodeW, _nodeH),
                  ),
                ),
              ),
              // Nodes
              for (final n in widget.tree.nodes)
                Positioned(
                  left: _positions[n.id]!.dx,
                  top: _positions[n.id]!.dy,
                  width: _nodeW,
                  height: _nodeH,
                  child: _NodeCard(
                    node: n,
                    done: _completed.contains(n.id),
                    locked: !_isUnlocked(n) && !_completed.contains(n.id),
                    color: _difficultyColor(n.difficulty),
                    onTap: () => _showDetails(n),
                  ),
                ),
            ],
          ),
        ),
    );
  }

  void _showDetails(SkillNode n) {
    final locked = !_isUnlocked(n) && !_completed.contains(n.id);
    final done = _completed.contains(n.id);
    final color = _difficultyColor(n.difficulty);

    showModalBottomSheet(
      context: context,
      backgroundColor: ShadowTheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final prereqTitles = n.prereqs
            .map((id) => _byId[id]?.title ?? id)
            .toList(growable: false);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (_, scrollCtrl) => SingleChildScrollView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  n.title,
                  style: const TextStyle(
                    color: ShadowTheme.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _chip(n.difficulty, color),
                    const SizedBox(width: 8),
                    _chip('${n.estHours}h', ShadowTheme.textSecondary),
                    if (locked) ...[
                      const SizedBox(width: 8),
                      _chip('Locked', ShadowTheme.hardRed),
                    ],
                    if (done) ...[
                      const SizedBox(width: 8),
                      _chip('Done', ShadowTheme.easyGreen),
                    ],
                  ],
                ),
                if (n.description.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('Overview',
                      style: TextStyle(
                          color: ShadowTheme.textSecondary,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(
                    n.description,
                    style: const TextStyle(
                      color: ShadowTheme.textPrimary,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                const Text('Study in this order',
                    style: TextStyle(
                        color: ShadowTheme.textSecondary,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                FutureBuilder<List<String>>(
                  future: _ensureStudySteps(n),
                  builder: (_, snap) {
                    final current = _byId[n.id] ?? n;
                    final steps = current.studySteps;
                    if (steps.isEmpty &&
                        snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ShadowTheme.accent,
                              ),
                            ),
                            SizedBox(width: 12),
                            Text(
                              'Generating concept breakdown...',
                              style: TextStyle(
                                color: ShadowTheme.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    if (steps.isEmpty) {
                      return const Text(
                        'No breakdown available.',
                        style: TextStyle(
                          color: ShadowTheme.textSecondary,
                          fontSize: 13,
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < steps.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  margin: const EdgeInsets.only(top: 1),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.18),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    steps[i],
                                    style: const TextStyle(
                                      color: ShadowTheme.textPrimary,
                                      fontSize: 14,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
                if (n.resources.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('Resources',
                      style: TextStyle(
                          color: ShadowTheme.textSecondary,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  for (final r in n.resources)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.link,
                              size: 14, color: ShadowTheme.accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(r,
                                style: const TextStyle(
                                    color: ShadowTheme.textPrimary,
                                    fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                ],
                if (prereqTitles.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('Requires',
                      style: TextStyle(
                          color: ShadowTheme.textSecondary,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  for (final t in prereqTitles)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text('• $t',
                          style: const TextStyle(
                              color: ShadowTheme.textPrimary, fontSize: 14)),
                    ),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: locked
                        ? null
                        : () {
                            _toggle(n);
                            Navigator.pop(ctx);
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: done
                          ? ShadowTheme.surfaceAlt
                          : ShadowTheme.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(
                      locked
                          ? 'Unlock prerequisites first'
                          : done
                              ? 'Mark Incomplete'
                              : 'Mark Complete',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }

  // ---------------------------------------------------------------------------
  // Layout
  // ---------------------------------------------------------------------------

  /// Level = longest prereq chain from any root. Roots sit at level 0.
  static Map<String, int> _computeLevels(
    List<SkillNode> nodes,
    Map<String, SkillNode> byId,
  ) {
    final cache = <String, int>{};
    int levelOf(String id, Set<String> seen) {
      if (cache.containsKey(id)) return cache[id]!;
      if (seen.contains(id)) return 0; // cycle guard
      seen.add(id);
      final node = byId[id];
      if (node == null || node.prereqs.isEmpty) {
        cache[id] = 0;
        return 0;
      }
      var best = 0;
      for (final p in node.prereqs) {
        final l = levelOf(p, seen) + 1;
        if (l > best) best = l;
      }
      seen.remove(id);
      cache[id] = best;
      return best;
    }

    for (final n in nodes) {
      levelOf(n.id, <String>{});
    }
    return cache;
  }

  static List<List<SkillNode>> _groupByLevel(
    List<SkillNode> nodes,
    Map<String, int> levelOf,
    Map<String, int> branchOf,
  ) {
    final maxLevel =
        levelOf.values.fold<int>(0, (a, b) => a > b ? a : b);
    final out = List.generate(maxLevel + 1, (_) => <SkillNode>[]);
    for (final n in nodes) {
      out[levelOf[n.id] ?? 0].add(n);
    }
    // Sort each level by branch so siblings from the same branch stay
    // adjacent — this is what makes the DAG look branched instead of flat.
    for (final row in out) {
      row.sort((a, b) {
        final ba = branchOf[a.id] ?? 999;
        final bb = branchOf[b.id] ?? 999;
        if (ba != bb) return ba.compareTo(bb);
        return a.id.compareTo(b.id);
      });
    }
    return out;
  }

  /// Propagate a branch tag down from foundation nodes so every descendant
  /// inherits the branch of its first-met ancestor. Integration / capstone
  /// nodes that merge branches are sandwiched between them visually.
  static Map<String, int> _computeBranches(
    List<SkillNode> nodes,
    Map<String, int> levelOf,
  ) {
    // Roots and shared-foundation nodes (level 0 / 1 with <=1 prereq) share
    // branch 0. Everything else inherits the minimum branch index from its
    // prereqs; the first node at a given level with multiple parents gets
    // a new branch index mid-way between its parents.
    final ordered = [...nodes]
      ..sort((a, b) =>
          (levelOf[a.id] ?? 0).compareTo(levelOf[b.id] ?? 0));
    final branchOf = <String, int>{};
    var nextBranch = 1;

    // Shared spine (levels 0 and 1, single-prereq) → branch 0.
    for (final n in ordered) {
      final lv = levelOf[n.id] ?? 0;
      if (lv <= 1 && n.prereqs.length <= 1) branchOf[n.id] = 0;
    }

    // Assign each child: inherit only-parent's branch; if 1st child assign
    // parent branch, subsequent children fork into new branch indices.
    final childCount = <String, int>{};
    for (final n in ordered) {
      if (branchOf.containsKey(n.id)) continue;
      if (n.prereqs.isEmpty) {
        branchOf[n.id] = nextBranch++;
        continue;
      }
      if (n.prereqs.length == 1) {
        final p = n.prereqs.first;
        final used = childCount[p] ?? 0;
        childCount[p] = used + 1;
        branchOf[n.id] = used == 0
            ? (branchOf[p] ?? 0)
            : nextBranch++;
        continue;
      }
      // Multi-parent (integration / capstone): average of parent branches
      // keeps it visually between them.
      final parentBranches = n.prereqs
          .map((p) => branchOf[p])
          .whereType<int>()
          .toList();
      if (parentBranches.isEmpty) {
        branchOf[n.id] = nextBranch++;
      } else {
        final avg = parentBranches.reduce((a, b) => a + b) ~/
            parentBranches.length;
        branchOf[n.id] = avg;
      }
    }
    return branchOf;
  }

  static Map<String, Offset> _layout(List<List<SkillNode>> levels) {
    final widest = levels.fold<int>(0, (m, l) => l.length > m ? l.length : m);
    final rowWidth = widest * _nodeW + (widest - 1).clamp(0, 999) * _colGap;

    final positions = <String, Offset>{};
    for (var row = 0; row < levels.length; row++) {
      final nodesInRow = levels[row];
      final thisRowWidth =
          nodesInRow.length * _nodeW + (nodesInRow.length - 1) * _colGap;
      final startX = _padding + (rowWidth - thisRowWidth) / 2;
      final y = _padding + row * _rowGap;
      for (var i = 0; i < nodesInRow.length; i++) {
        final x = startX + i * (_nodeW + _colGap);
        positions[nodesInRow[i].id] = Offset(x, y);
      }
    }
    return positions;
  }

  static Size _canvasBounds(Map<String, Offset> positions) {
    var maxX = 0.0;
    var maxY = 0.0;
    for (final p in positions.values) {
      if (p.dx + _nodeW > maxX) maxX = p.dx + _nodeW;
      if (p.dy + _nodeH > maxY) maxY = p.dy + _nodeH;
    }
    return Size(maxX + _padding, maxY + _padding);
  }
}

class _NodeCard extends StatelessWidget {
  final SkillNode node;
  final bool done;
  final bool locked;
  final Color color;
  final VoidCallback onTap;

  const _NodeCard({
    required this.node,
    required this.done,
    required this.locked,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = done
        ? color.withOpacity(0.18)
        : locked
            ? ShadowTheme.surfaceAlt
            : ShadowTheme.surface;
    final border = done
        ? color
        : locked
            ? const Color(0x22FFFFFF)
            : ShadowTheme.accent.withOpacity(0.5);
    final titleColor =
        locked ? ShadowTheme.textSecondary : ShadowTheme.textPrimary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: 1.5),
            boxShadow: done
                ? [
                    BoxShadow(
                      color: color.withOpacity(0.35),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color.withOpacity(done ? 0.9 : 0.2),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  done
                      ? Icons.check
                      : locked
                          ? Icons.lock_outline
                          : Icons.star,
                  color: done ? Colors.white : color,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      node.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        decoration:
                            done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${node.difficulty} • ${node.estHours}h',
                      style: TextStyle(
                        color: color,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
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

class _EdgePainter extends CustomPainter {
  final List<SkillNode> nodes;
  final Map<String, Offset> positions;
  final Set<String> completed;
  final Size nodeSize;

  _EdgePainter({
    required this.nodes,
    required this.positions,
    required this.completed,
    required this.nodeSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final active = Paint()
      ..color = ShadowTheme.accent
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final dormant = Paint()
      ..color = ShadowTheme.surfaceAlt
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    for (final child in nodes) {
      final childPos = positions[child.id];
      if (childPos == null) continue;
      final childCenterTop = Offset(
        childPos.dx + nodeSize.width / 2,
        childPos.dy,
      );

      for (final prereqId in child.prereqs) {
        final parentPos = positions[prereqId];
        if (parentPos == null) continue;
        final parentCenterBottom = Offset(
          parentPos.dx + nodeSize.width / 2,
          parentPos.dy + nodeSize.height,
        );

        final path = Path()
          ..moveTo(parentCenterBottom.dx, parentCenterBottom.dy);
        final midY =
            (parentCenterBottom.dy + childCenterTop.dy) / 2;
        path.cubicTo(
          parentCenterBottom.dx, midY,
          childCenterTop.dx, midY,
          childCenterTop.dx, childCenterTop.dy,
        );

        final isActive = completed.contains(prereqId);
        canvas.drawPath(path, isActive ? active : dormant);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EdgePainter old) =>
      old.completed != completed || old.positions != positions;
}
