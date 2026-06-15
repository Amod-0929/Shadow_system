import 'package:shadow_app/models/quiz_model.dart';

/// Generates a quiz for a skill node on-device, no backend required.
///
/// Questions are intentionally skill-agnostic reflective/best-practice
/// items — they plug the node title into the prompts so they feel
/// specific, and they have defensible correct answers so results are
/// always meaningful.
class LocalQuizService {
  static Quiz buildQuiz({
    required String nodeId,
    required String nodeTitle,
    required String difficulty,
  }) {
    final safeTitle = nodeTitle.trim().isEmpty ? 'this skill' : nodeTitle.trim();
    final d = difficulty.isEmpty ? 'Medium' : difficulty;

    return Quiz(
      id: 'local_quiz_$nodeId',
      nodeId: nodeId,
      title: 'Quick Check: $safeTitle',
      description:
          'A short self-check to see if you\'re ready to move on from "$safeTitle".',
      difficulty: d,
      passingScorePercent: 60,
      questions: [
        QuizQuestion(
          id: 'q1',
          type: QuestionType.multipleChoice,
          text:
              'When learning "$safeTitle", which approach is most likely to lead to lasting understanding?',
          options: const [
            'Cramming everything in one long session',
            'Short, regular practice sessions with review',
            'Only reading theory without any practice',
            'Skipping the fundamentals to go straight to advanced topics',
          ],
          correctAnswer: 1,
          explanation:
              'Spaced practice with active review beats cramming or passive reading for long-term retention.',
          points: 1,
        ),
        QuizQuestion(
          id: 'q2',
          type: QuestionType.trueFalse,
          text:
              'Mastering the prerequisites before tackling "$safeTitle" usually makes the whole topic easier.',
          options: const ['True', 'False'],
          correctAnswer: 0,
          explanation:
              'Prerequisites exist because later concepts build on them. Shoring them up removes friction everywhere else.',
          points: 1,
        ),
        QuizQuestion(
          id: 'q3',
          type: QuestionType.multipleChoice,
          text:
              'This node is rated "$d". The best way to approach a $d skill is to:',
          options: const [
            'Rush and hope it clicks',
            'Pace yourself and practice deliberately',
            'Skip it if it gets hard',
            'Memorize definitions without understanding them',
          ],
          correctAnswer: 1,
          explanation:
              'Deliberate practice — working at the edge of your ability with feedback — is how skills at any level stick.',
          points: 1,
        ),
        QuizQuestion(
          id: 'q4',
          type: QuestionType.multiSelect,
          text:
              'Which of these will help you solidify "$safeTitle"? (Select all that apply.)',
          options: const [
            'Apply it in a small project or exercise',
            'Explain it out loud, like teaching someone',
            'Review it again after a few days',
            'Avoid making mistakes at all costs',
          ],
          correctAnswer: const [0, 1, 2],
          explanation:
              'Application, retrieval, and spaced review all build durable skill. Mistakes are feedback, not failure.',
          points: 2,
        ),
        QuizQuestion(
          id: 'q5',
          type: QuestionType.shortAnswer,
          text:
              'In one sentence, what do you hope to be able to do after completing "$safeTitle"?',
          options: const [],
          correctAnswer: '',
          explanation:
              'Any thoughtful answer counts. Writing your own goal makes you more likely to reach it.',
          points: 1,
        ),
      ],
    );
  }

  /// Grade a finished attempt. Returns a [QuizSubmission] with a real score.
  static QuizSubmission grade({
    required Quiz quiz,
    required Map<String, dynamic> answers,
  }) {
    var score = 0;
    var maxScore = 0;

    for (final q in quiz.questions) {
      maxScore += q.points;
      final user = answers[q.id];
      if (_isCorrect(q, user)) score += q.points;
    }

    return QuizSubmission(
      id: 'local_sub_${DateTime.now().millisecondsSinceEpoch}',
      quizId: quiz.id,
      nodeId: quiz.nodeId,
      userAnswers: answers,
      submittedAt: DateTime.now(),
      score: score,
      maxScore: maxScore,
    );
  }

  static bool _isCorrect(QuizQuestion q, dynamic user) {
    switch (q.type) {
      case QuestionType.multipleChoice:
      case QuestionType.trueFalse:
        return user is int && user == q.correctAnswer;
      case QuestionType.multiSelect:
        if (user is! List) return false;
        final expected = (q.correctAnswer as List).map((e) => e as int).toSet();
        final chosen = user.map((e) => e is int ? e : -1).toSet();
        return expected.length == chosen.length &&
            expected.containsAll(chosen);
      case QuestionType.shortAnswer:
        return user is String && user.trim().isNotEmpty;
    }
  }
}
