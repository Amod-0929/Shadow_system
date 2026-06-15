import 'package:flutter/material.dart';
import 'package:shadow_app/models/quiz_model.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/services/ai_service.dart';
import 'package:shadow_app/services/learning_plan_service.dart';
import 'package:shadow_app/services/local_quiz_service.dart';

class QuizPageContainer extends StatefulWidget {
  final String nodeId;
  final String nodeName;
  final String difficulty;
  final bool useAi;
  final String treeDomain;
  final String treeTitle;
  final List<String> relatedNodeTitles;
  final int questionCount;

  const QuizPageContainer({
    super.key,
    required this.nodeId,
    required this.nodeName,
    this.difficulty = 'Medium',
    this.useAi = false,
    this.treeDomain = '',
    this.treeTitle = '',
    this.relatedNodeTitles = const [],
    this.questionCount = 5,
  });

  @override
  State<QuizPageContainer> createState() => _QuizPageContainerState();
}

class _QuizPageContainerState extends State<QuizPageContainer> {
  late Future<Quiz> _futureQuiz;

  @override
  void initState() {
    super.initState();
    _futureQuiz = _loadQuiz();
  }

  Future<Quiz> _loadQuiz() async {
    if (widget.useAi) {
      return AiService.generateQuestQuiz(
        treeDomain: widget.treeDomain,
        nodeId: widget.nodeId,
        nodeName: widget.nodeName,
        difficulty: widget.difficulty,
        treeTitle: widget.treeTitle,
        relatedNodeTitles: widget.relatedNodeTitles,
        questionCount: widget.questionCount,
      );
    }
    return LocalQuizService.buildQuiz(
      nodeId: widget.nodeId,
      nodeTitle: widget.nodeName,
      difficulty: widget.difficulty,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Quiz>(
      future: _futureQuiz,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Scaffold(
            backgroundColor: ShadowTheme.bg,
            appBar: AppBar(
              backgroundColor: ShadowTheme.surface,
              title: const Text('Preparing Quiz',
                  style: TextStyle(color: ShadowTheme.textPrimary)),
              iconTheme: const IconThemeData(color: ShadowTheme.accent),
            ),
            body: const Center(
              child: CircularProgressIndicator(color: ShadowTheme.accent),
            ),
          );
        }
        return _QuizAttemptPage(quiz: snapshot.data!);
      },
    );
  }
}

class _QuizAttemptPage extends StatefulWidget {
  final Quiz quiz;
  const _QuizAttemptPage({required this.quiz});

  @override
  State<_QuizAttemptPage> createState() => _QuizAttemptPageState();
}

class _QuizAttemptPageState extends State<_QuizAttemptPage> {
  final Map<String, dynamic> _answers = {};
  int _index = 0;

  QuizQuestion get _question => widget.quiz.questions[_index];
  int get _total => widget.quiz.questions.length;
  bool get _isLast => _index >= _total - 1;
  bool get _isFirst => _index == 0;

  bool get _currentAnswered {
    final a = _answers[_question.id];
    switch (_question.type) {
      case QuestionType.multipleChoice:
      case QuestionType.trueFalse:
        return a is int;
      case QuestionType.multiSelect:
        return a is List && a.isNotEmpty;
      case QuestionType.shortAnswer:
        return a is String && a.trim().isNotEmpty;
    }
  }

  void _setAnswer(dynamic value) {
    setState(() => _answers[_question.id] = value);
  }

  void _next() {
    if (!_currentAnswered) {
      _snack('Please answer before continuing.');
      return;
    }
    if (_isLast) {
      _submit();
    } else {
      setState(() => _index++);
    }
  }

  void _prev() {
    if (_isFirst) return;
    setState(() => _index--);
  }

  void _submit() {
    final submission = LocalQuizService.grade(
      quiz: widget.quiz,
      answers: _answers,
    );
    if (submission.isPassed && widget.quiz.nodeId.isNotEmpty) {
      // Fire-and-forget — completion is additive, failure is non-fatal.
      LearningPlanService.markNodeCompleted(widget.quiz.nodeId);
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => QuizResultsPage(
          quiz: widget.quiz,
          submission: submission,
          answers: _answers,
        ),
      ),
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: ShadowTheme.mediumAmber,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_index + 1) / _total;
    return Scaffold(
      backgroundColor: ShadowTheme.bg,
      appBar: AppBar(
        backgroundColor: ShadowTheme.surface,
        title: Text(widget.quiz.title,
            style: const TextStyle(color: ShadowTheme.textPrimary)),
        iconTheme: const IconThemeData(color: ShadowTheme.accent),
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: progress,
            backgroundColor: ShadowTheme.surface,
            valueColor: const AlwaysStoppedAnimation<Color>(ShadowTheme.accent),
            minHeight: 4,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Q${_index + 1} / $_total',
                    style: const TextStyle(
                      color: ShadowTheme.textSecondary,
                      fontWeight: FontWeight.bold,
                    )),
                Text('${(progress * 100).toInt()}%',
                    style: const TextStyle(
                      color: ShadowTheme.accent,
                      fontWeight: FontWeight.bold,
                    )),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _question.text,
                    style: const TextStyle(
                      color: ShadowTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildOptions(_question),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isFirst ? null : _prev,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: ShadowTheme.surfaceAlt),
                        foregroundColor: ShadowTheme.textPrimary,
                      ),
                      child: const Text('Previous'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _next,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ShadowTheme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(_isLast ? 'Submit' : 'Next'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptions(QuizQuestion q) {
    switch (q.type) {
      case QuestionType.multipleChoice:
      case QuestionType.trueFalse:
        return _buildMcq(q);
      case QuestionType.multiSelect:
        return _buildMulti(q);
      case QuestionType.shortAnswer:
        return _buildShort(q);
    }
  }

  Widget _buildMcq(QuizQuestion q) {
    final sel = _answers[q.id];
    return Column(
      children: List.generate(q.options.length, (i) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _OptionTile(
            label: q.options[i],
            selected: sel == i,
            onTap: () => _setAnswer(i),
          ),
        );
      }),
    );
  }

  Widget _buildMulti(QuizQuestion q) {
    final current = (_answers[q.id] as List?)?.cast<int>() ?? <int>[];
    return Column(
      children: List.generate(q.options.length, (i) {
        final selected = current.contains(i);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _OptionTile(
            label: q.options[i],
            selected: selected,
            isCheckbox: true,
            onTap: () {
              final next = List<int>.from(current);
              if (selected) {
                next.remove(i);
              } else {
                next.add(i);
              }
              _setAnswer(next);
            },
          ),
        );
      }),
    );
  }

  Widget _buildShort(QuizQuestion q) {
    final current = (_answers[q.id] as String?) ?? '';
    return TextFormField(
      initialValue: current,
      onChanged: (v) => _setAnswer(v),
      minLines: 3,
      maxLines: 5,
      style: const TextStyle(color: ShadowTheme.textPrimary),
      decoration: InputDecoration(
        hintText: 'Type your answer...',
        hintStyle: const TextStyle(color: ShadowTheme.textSecondary),
        filled: true,
        fillColor: ShadowTheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: ShadowTheme.surfaceAlt),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: ShadowTheme.surfaceAlt),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: ShadowTheme.accent),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool isCheckbox;

  const _OptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.isCheckbox = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? ShadowTheme.accent.withOpacity(0.15)
              : ShadowTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? ShadowTheme.accent : ShadowTheme.surfaceAlt,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: isCheckbox ? BoxShape.rectangle : BoxShape.circle,
                borderRadius: isCheckbox ? BorderRadius.circular(4) : null,
                color: selected ? ShadowTheme.accent : Colors.transparent,
                border: Border.all(
                  color:
                      selected ? ShadowTheme.accent : ShadowTheme.textSecondary,
                  width: 2,
                ),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: selected
                      ? ShadowTheme.textPrimary
                      : ShadowTheme.textPrimary,
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class QuizResultsPage extends StatelessWidget {
  final Quiz quiz;
  final QuizSubmission submission;
  final Map<String, dynamic> answers;

  const QuizResultsPage({
    super.key,
    required this.quiz,
    required this.submission,
    required this.answers,
  });

  @override
  Widget build(BuildContext context) {
    final passed = submission.isPassed;
    return Scaffold(
      backgroundColor: ShadowTheme.bg,
      appBar: AppBar(
        backgroundColor: ShadowTheme.surface,
        title: const Text('Results',
            style: TextStyle(color: ShadowTheme.textPrimary)),
        iconTheme: const IconThemeData(color: ShadowTheme.accent),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color:
                    (passed ? ShadowTheme.easyGreen : ShadowTheme.mediumAmber)
                        .withOpacity(0.2),
              ),
              child: Icon(
                passed ? Icons.emoji_events_rounded : Icons.refresh_rounded,
                size: 54,
                color: passed ? ShadowTheme.easyGreen : ShadowTheme.mediumAmber,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              passed ? 'Nice work!' : 'Keep practicing',
              style: const TextStyle(
                color: ShadowTheme.textPrimary,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: ShadowTheme.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Text(
                    '${submission.percentageScore}%',
                    style: TextStyle(
                      color: passed
                          ? ShadowTheme.easyGreen
                          : ShadowTheme.mediumAmber,
                      fontSize: 44,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${submission.score} / ${submission.maxScore} points',
                    style: const TextStyle(color: ShadowTheme.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            ...quiz.questions.map((q) => _buildReviewCard(q)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ShadowTheme.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Back to Skill'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewCard(QuizQuestion q) {
    final user = answers[q.id];
    final correct = LocalQuizService.grade(
          quiz: Quiz(
            id: 'tmp',
            nodeId: 'tmp',
            title: '',
            description: '',
            difficulty: '',
            questions: [q],
          ),
          answers: {q.id: user},
        ).score >
        0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ShadowTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: correct ? ShadowTheme.easyGreen : ShadowTheme.hardRed,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                correct ? Icons.check_circle : Icons.cancel,
                color: correct ? ShadowTheme.easyGreen : ShadowTheme.hardRed,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  q.text,
                  style: const TextStyle(
                    color: ShadowTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (q.explanation.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              q.explanation,
              style: const TextStyle(
                color: ShadowTheme.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
