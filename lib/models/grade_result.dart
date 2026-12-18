class BubbleStatus {
  static const String blank = 'TRONG';
  static const String invalid = 'LOI';
}

class Part1ItemResult {
  final int questionNumber;
  final String studentAnswer; // "A".."D", "TRONG", "LOI"
  final String correctAnswer;
  final bool isCorrect;
  final bool isBlank;
  final double centerXNorm; // Toa do chuan hoa tren anh phieu da can phang (0.0 -> 1.0)
  final double centerYNorm;

  Part1ItemResult({
    required this.questionNumber,
    required this.studentAnswer,
    required this.correctAnswer,
    required this.isCorrect,
    required this.isBlank,
    required this.centerXNorm,
    required this.centerYNorm,
  });
}

class Part2SubItemResult {
  final String label; // 'a', 'b', 'c', 'd'
  final String studentChoice; // 'D', 'S', 'TRONG', 'LOI'
  final bool correctChoice; // true = D, false = S
  final bool isCorrect;
  final bool isBlank;
  final double centerXNorm;
  final double centerYNorm;

  Part2SubItemResult({
    required this.label,
    required this.studentChoice,
    required this.correctChoice,
    required this.isCorrect,
    required this.isBlank,
    required this.centerXNorm,
    required this.centerYNorm,
  });
}

class Part2QuestionResult {
  final int questionNumber;
  final List<Part2SubItemResult> subItems;
  final int correctSubCount;
  final double score;

  Part2QuestionResult({
    required this.questionNumber,
    required this.subItems,
    required this.correctSubCount,
    required this.score,
  });

  bool get isCompletelyBlank => subItems.every((e) => e.isBlank);
  bool get isFullCorrect => correctSubCount == 4;
}

class Part3ItemResult {
  final int questionNumber;
  final String studentAnswer; // Chuoi da ghep hoac "TRONG" / "LOI"
  final String correctAnswer;
  final bool isCorrect;
  final bool isBlank;
  final double centerXNorm;
  final double centerYNorm;

  Part3ItemResult({
    required this.questionNumber,
    required this.studentAnswer,
    required this.correctAnswer,
    required this.isCorrect,
    required this.isBlank,
    required this.centerXNorm,
    required this.centerYNorm,
  });
}

class GradeResult {
  final String studentId; // SBD 8 chu so
  final String examCode; // Ma de 4 chu so
  final List<Part1ItemResult> part1Results;
  final List<Part2QuestionResult> part2Results;
  final List<Part3ItemResult> part3Results;

  final int part1CorrectCount;
  final int part1BlankCount;
  final double part1Score;

  final int part2CorrectSubCount;
  final int part2FullCorrectQuestionCount;
  final List<int> part2CompletelyBlankQuestions; // VD: [2] -> "bo trong cau 2"
  final List<String> part2PartialBlankSubItems; // VD: ["3c", "3d", "4a"]
  final double part2Score;

  final int part3CorrectCount;
  final int part3BlankCount;
  final double part3Score;

  final double totalScore; // Lam tron 2 chu so thap phan

  GradeResult({
    required this.studentId,
    required this.examCode,
    required this.part1Results,
    required this.part2Results,
    required this.part3Results,
    required this.part1CorrectCount,
    required this.part1BlankCount,
    required this.part1Score,
    required this.part2CorrectSubCount,
    required this.part2FullCorrectQuestionCount,
    required this.part2CompletelyBlankQuestions,
    required this.part2PartialBlankSubItems,
    required this.part2Score,
    required this.part3CorrectCount,
    required this.part3BlankCount,
    required this.part3Score,
    required this.totalScore,
  });

  /// Dinh dang thong ke bo trong Phan II theo dung yeu cau:
  /// - Bo trong ca 4 y -> "bo trong cau X"
  /// - Bo trong le tung y -> "bo trong 3c, 3d, 4a"
  String get part2BlankSummaryText {
    final List<String> segments = [];
    if (part2CompletelyBlankQuestions.isNotEmpty) {
      segments.add(
          'bo trong cau ${part2CompletelyBlankQuestions.join(", ")}');
    }
    if (part2PartialBlankSubItems.isNotEmpty) {
      segments.add('bo trong ${part2PartialBlankSubItems.join(", ")}');
    }
    if (segments.isEmpty) {
      return '0 y';
    }
    return '${part2TotalBlankSubCount} y (${segments.join("; ")})';
  }

  int get part2TotalBlankSubCount =>
      part2CompletelyBlankQuestions.length * 4 +
      part2PartialBlankSubItems.length;
}
