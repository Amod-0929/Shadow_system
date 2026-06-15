/// Comprehensive quiz system model.
enum QuestionType { multipleChoice, trueFalse, shortAnswer, multiSelect }

class Quiz {
  final String id;
  final String nodeId; // which skill this quiz is for
  final String title;
  final String description;
  final List<QuizQuestion> questions;
  final int passingScorePercent;
  final String difficulty;

  Quiz({
    required this.id,
    required this.nodeId,
    required this.title,
    required this.description,
    required this.questions,
    this.passingScorePercent = 70,
    required this.difficulty,
  });

  factory Quiz.fromJson(Map<String, dynamic> json) => Quiz(
        id: json['id'] ?? '',
        nodeId: json['node_id'] ?? '',
        title: json['title'] ?? 'Quiz',
        description: json['description'] ?? '',
        questions: (json['questions'] as List<dynamic>?)
                ?.map((q) => QuizQuestion.fromJson(q as Map<String, dynamic>))
                .toList() ??
            [],
        passingScorePercent: json['passing_score_percent'] ?? 70,
        difficulty: json['difficulty'] ?? 'Easy',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'node_id': nodeId,
        'title': title,
        'description': description,
        'questions': questions.map((q) => q.toJson()).toList(),
        'passing_score_percent': passingScorePercent,
        'difficulty': difficulty,
      };
}

class QuizQuestion {
  final String id;
  final String text;
  final QuestionType type;
  final List<String> options;
  final dynamic correctAnswer; // int (index) for MCQ/TrueFalse, String for short answer
  final String explanation;
  final int points; // points awarded if correct

  QuizQuestion({
    required this.id,
    required this.text,
    required this.type,
    required this.options,
    required this.correctAnswer,
    required this.explanation,
    this.points = 1,
  });

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
        id: json['id'] ?? '',
        text: json['text'] ?? '',
        type: _parseQuestionType(json['type'] ?? 'multipleChoice'),
        options: (json['options'] as List<dynamic>?)?.map((o) => o.toString()).toList() ?? [],
        correctAnswer: json['correct_answer'],
        explanation: json['explanation'] ?? '',
        points: json['points'] ?? 1,
      );

  static QuestionType _parseQuestionType(String type) {
    switch (type.toLowerCase()) {
      case 'trufalse':
      case 'true_false':
        return QuestionType.trueFalse;
      case 'shortanswer':
      case 'short_answer':
        return QuestionType.shortAnswer;
      case 'multiselect':
      case 'multi_select':
        return QuestionType.multiSelect;
      default:
        return QuestionType.multipleChoice;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'type': type.toString().split('.').last,
        'options': options,
        'correct_answer': correctAnswer,
        'explanation': explanation,
        'points': points,
      };
}

/// User's quiz submission and results.
class QuizSubmission {
  final String id;
  final String quizId;
  final String nodeId;
  final Map<String, dynamic> userAnswers; // question_id -> user's answer
  final DateTime submittedAt;
  final int score;
  final int maxScore;

  QuizSubmission({
    required this.id,
    required this.quizId,
    required this.nodeId,
    required this.userAnswers,
    required this.submittedAt,
    required this.score,
    required this.maxScore,
  });

  /// Calculate percentage score.
  int get percentageScore => maxScore == 0 ? 0 : ((score / maxScore) * 100).toInt();

  bool get isPassed => percentageScore >= 70;

  factory QuizSubmission.fromJson(Map<String, dynamic> json) => QuizSubmission(
        id: json['id'] ?? '',
        quizId: json['quiz_id'] ?? '',
        nodeId: json['node_id'] ?? '',
        userAnswers: json['user_answers'] ?? {},
        submittedAt: DateTime.parse(json['submitted_at'] ?? DateTime.now().toIso8601String()),
        score: json['score'] ?? 0,
        maxScore: json['max_score'] ?? 100,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'quiz_id': quizId,
        'node_id': nodeId,
        'user_answers': userAnswers,
        'submitted_at': submittedAt.toIso8601String(),
        'score': score,
        'max_score': maxScore,
      };
}

/// Quiz state while taking the quiz.
class QuizAttempt {
  int currentQuestionIndex;
  Map<String, dynamic> answers; // question_id -> answer

  QuizAttempt({
    this.currentQuestionIndex = 0,
    Map<String, dynamic>? answers,
  }) : answers = answers ?? {};

  void recordAnswer(String questionId, dynamic answer) {
    answers[questionId] = answer;
  }

  void nextQuestion() => currentQuestionIndex++;
  void previousQuestion() => currentQuestionIndex--;

  bool get isComplete => currentQuestionIndex < 0;
}
