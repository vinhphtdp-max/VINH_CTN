import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class StudentRecord {
  int stt;
  String fullName;
  String className;
  String sbd;
  double? score;

  StudentRecord({
    required this.stt,
    required this.fullName,
    required this.className,
    this.sbd = '',
    this.score,
  });

  Map<String, dynamic> toJson() => {
        'stt': stt,
        'fullName': fullName,
        'className': className,
        'sbd': sbd,
        'score': score,
      };

  factory StudentRecord.fromJson(Map<String, dynamic> json) => StudentRecord(
        stt: json['stt'] ?? 0,
        fullName: json['fullName'] ?? '',
        className: json['className'] ?? '',
        sbd: json['sbd'] ?? '',
        score: json['score'] != null ? (json['score'] as num).toDouble() : null,
      );
}

class AppStorage {
  static const String _keyClasses = 'omr_classes_data_v1';
  static const String _keyAnswerKeys = 'omr_answer_keys_v1';

  static Future<void> saveClasses(Map<String, List<StudentRecord>> classes) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = classes.map(
      (k, v) => MapEntry(k, v.map((s) => s.toJson()).toList()),
    );
    await prefs.setString(_keyClasses, jsonEncode(encoded));
  }

  static Future<Map<String, List<StudentRecord>>> loadClasses() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyClasses);
    if (raw == null) return {};
    final Map<String, dynamic> decoded = jsonDecode(raw);
    return decoded.map(
      (k, v) => MapEntry(
        k,
        (v as List).map((item) => StudentRecord.fromJson(item)).toList(),
      ),
    );
  }

  static Future<void> updateStudentScore({
    required String className,
    required int studentIndex,
    required double totalScore,
  }) async {
    final classes = await loadClasses();
    if (classes.containsKey(className) &&
        studentIndex >= 0 &&
        studentIndex < classes[className]!.length) {
      classes[className]![studentIndex].score = totalScore;
      await saveClasses(classes);
    }
  }

  static Future<void> saveAnswerKey(
    String examCode,
    Map<String, dynamic> answers,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final allKeys = await loadAnswerKeys();
    allKeys[examCode] = answers;
    await prefs.setString(_keyAnswerKeys, jsonEncode(allKeys));
  }

  static Future<Map<String, dynamic>> loadAnswerKeys() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyAnswerKeys);
    if (raw == null) return {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }
}
