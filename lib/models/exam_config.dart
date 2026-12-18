enum SubjectType {
  math, // Toan: Phan III 0.50 diem/cau
  other, // Cac mon trac nghiem khac: Phan III 0.25 diem/cau
  custom, // Tuy chinh thang diem
}

class ExamConfig {
  final int? id;
  final String name;
  final SubjectType subjectType;
  final int part1Count; // Mac dinh toi da 40
  final int part2Count; // Mac dinh toi da 8
  final int part3Count; // Mac dinh toi da 6
  final double part1PointPerQuestion; // Mac dinh 0.25
  final double part2MaxPointPerQuestion; // Mac dinh 1.00 (luy tien 0.1, 0.25, 0.5, 1.0)
  final double part3PointPerQuestion; // Toan: 0.50, Mon khac: 0.25
  final Map<String, AnswerKey> answerKeys; // Key la Ma de 4 chu so (vd: "0203")

  ExamConfig({
    this.id,
    required this.name,
    this.subjectType = SubjectType.math,
    this.part1Count = 40,
    this.part2Count = 8,
    this.part3Count = 6,
    this.part1PointPerQuestion = 0.25,
    this.part2MaxPointPerQuestion = 1.00,
    double? part3PointPerQuestion,
    required this.answerKeys,
  }) : part3PointPerQuestion = part3PointPerQuestion ??
            (subjectType == SubjectType.math ? 0.50 : 0.25);
}

class AnswerKey {
  final String examCode; // VD: "0203"
  final List<String> part1; // ["A", "B", "D", ...]
  final List<List<bool>> part2; // [[true, false, true, false], ...] (true = Dung, false = Sai)
  final List<String> part3; // ["-1,5", "2025", ...]

  AnswerKey({
    required this.examCode,
    required this.part1,
    required this.part2,
    required this.part3,
  });
}
