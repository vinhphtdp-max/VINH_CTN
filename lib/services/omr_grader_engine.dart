import 'dart:io';
import 'dart:math';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import '../models/exam_config.dart';
import '../models/grade_result.dart';
import 'sheet_layout_1239.dart';

class OmrGraderEngine {
  /// Nguong ty le pixel den toi thieu de xac dinh mot o tron da duoc to dam
  static const double fillThreshold = 0.42;

  /// Chenh lech toi thieu de loai truong hop to mo / tay xoa ban
  static const double multiMarkRatio = 0.75;

  /// Xu ly anh phieu chup tu Camera/Thu vien, doc du lieu to va cham diem
  Future<OmrProcessOutput> processAndGrade({
    required String imagePath,
    required ExamConfig config,
  }) async {
    final cv.Mat src = cv.imread(imagePath, flags: cv.IMREAD_COLOR);
    if (src.isEmpty) {
      throw Exception('Khong the doc du lieu anh tu duong dan: $imagePath');
    }

    // 1. Tim 4 moc dinh vi den o 4 goc khung phieu 1239 va can phang anh (Perspective Transform)
    final cv.Mat warpedColor = _detectMarkersAndWarp(src);

    // 2. Chuyen anh xam & phan nguong thich nghi (Adaptive Threshold) de khu bong do
    final cv.Mat gray = cv.cvtColor(warpedColor, cv.COLOR_BGR2GRAY);
    final cv.Mat blurred = cv.gaussianBlur(gray, (5, 5), 0);
    final cv.Mat thresh = cv.adaptiveThreshold(
      blurred,
      255,
      cv.ADAPTIVE_THRESH_GAUSSIAN_C,
      cv.THRESH_BINARY_INV,
      35,
      12,
    );

    // 3. Doc So bao danh (8 chu so) & Ma de (4 chu so)
    final String studentId = _readDigitGrid(
      thresh: thresh,
      cols: 8,
      startX: Sheet1239Layout.sbdStartX,
      stepX: Sheet1239Layout.sbdStepX,
      startY: Sheet1239Layout.sbdStartY,
      stepY: Sheet1239Layout.sbdStepY,
    );

    final String examCode = _readDigitGrid(
      thresh: thresh,
      cols: 4,
      startX: Sheet1239Layout.examCodeStartX,
      stepX: Sheet1239Layout.examCodeStepX,
      startY: Sheet1239Layout.examCodeStartY,
      stepY: Sheet1239Layout.examCodeStepY,
    );

    // Lay bang dap an khop voi ma de (fallback ve ma de dau tien neu chua khai bao)
    final AnswerKey answerKey = config.answerKeys[examCode] ??
        config.answerKeys.values.first;

    // 4. Cham Phan I
    final List<Part1ItemResult> part1Results = _gradePart1(
      thresh: thresh,
      config: config,
      answerKey: answerKey,
    );

    // 5. Cham Phan II
    final List<Part2QuestionResult> part2Results = _gradePart2(
      thresh: thresh,
      config: config,
      answerKey: answerKey,
    );

    // 6. Cham Phan III
    final List<Part3ItemResult> part3Results = _gradePart3(
      thresh: thresh,
      config: config,
      answerKey: answerKey,
    );

    // 7. Tong hop diem va thong ke chi tiet
    final int p1Correct = part1Results.where((e) => e.isCorrect).length;
    final int p1Blank = part1Results.where((e) => e.isBlank).length;
    final double p1Score = p1Correct * config.part1PointPerQuestion;

    int p2CorrectSubs = 0;
    int p2FullCorrectQs = 0;
    double p2Score = 0.0;
    final List<int> p2CompletelyBlankQs = [];
    final List<String> p2PartialBlankSubs = [];

    for (final q in part2Results) {
      p2CorrectSubs += q.correctSubCount;
      if (q.isFullCorrect) p2FullCorrectQs++;
      p2Score += q.score;

      if (q.isCompletelyBlank) {
        p2CompletelyBlankQs.add(q.questionNumber);
      } else {
        for (final sub in q.subItems) {
          if (sub.isBlank) {
            p2PartialBlankSubs.add('${q.questionNumber}${sub.label}');
          }
        }
      }
    }

    final int p3Correct = part3Results.where((e) => e.isCorrect).length;
    final int p3Blank = part3Results.where((e) => e.isBlank).length;
    final double p3Score = p3Correct * config.part3PointPerQuestion;

    // Khong lam tron trung gian, chi lam tron diem tong den 2 chu so thap phan
    final double rawTotal = p1Score + p2Score + p3Score;
    final double totalScore = (rawTotal * 100).roundToDouble() / 100.0;

    final GradeResult gradeResult = GradeResult(
      studentId: studentId,
      examCode: examCode,
      part1Results: part1Results,
      part2Results: part2Results,
      part3Results: part3Results,
      part1CorrectCount: p1Correct,
      part1BlankCount: p1Blank,
      part1Score: p1Score,
      part2CorrectSubCount: p2CorrectSubs,
      part2FullCorrectQuestionCount: p2FullCorrectQs,
      part2CompletelyBlankQuestions: p2CompletelyBlankQs,
      part2PartialBlankSubItems: p2PartialBlankSubs,
      part2Score: p2Score,
      part3CorrectCount: p3Correct,
      part3BlankCount: p3Blank,
      part3Score: p3Score,
      totalScore: totalScore,
    );

    // Luu anh da can phang tam thoi de buoc ve ket qua (ImageAnnotator) su dung
    final String warpedTempPath =
        '${Directory.systemTemp.path}/warped_${DateTime.now().millisecondsSinceEpoch}.jpg';
    cv.imwrite(warpedTempPath, warpedColor);

    return OmrProcessOutput(
      warpedImagePath: warpedTempPath,
      gradeResult: gradeResult,
    );
  }

  /// Tim 4 o vuong den dinh vi o 4 goc khung phieu va bien doi phoi canh ve kich thuoc chuan
  cv.Mat _detectMarkersAndWarp(cv.Mat src) {
    final cv.Mat gray = cv.cvtColor(src, cv.COLOR_BGR2GRAY);
    final cv.Mat thresh = cv.threshold(gray, 90, 255, cv.THRESH_BINARY_INV).$2;
    final (contours, _) = cv.findContours(
      thresh,
      cv.RETR_EXTERNAL,
      cv.CHAIN_APPROX_SIMPLE,
    );

    final List<cv.Point2f> markerCenters = [];
    final double minArea = src.rows * src.cols * 0.00012;
    final double maxArea = src.rows * src.cols * 0.004;

    for (final cnt in contours) {
      final double area = cv.contourArea(cnt);
      if (area < minArea || area > maxArea) continue;

      final cv.Rect rect = cv.boundingRect(cnt);
      final double aspectRatio = rect.width / rect.height;
      final double extent = area / (rect.width * rect.height);

      // Moc dinh vi la hinh vuong den dac (ty le canh ~ 1.0, do dac > 0.78)
      if (aspectRatio >= 0.75 && aspectRatio <= 1.30 && extent >= 0.78) {
        markerCenters.add(
          cv.Point2f(
            rect.x + rect.width / 2.0,
            rect.y + rect.height / 2.0,
          ),
        );
      }
    }

    // Neu tim thay du >= 4 moc o 4 goc thi sap xep theo thu tu: Tren-Trai, Tren-Phai, Duoi-Phai, Duoi-Trai
    if (markerCenters.length >= 4) {
      final List<cv.Point2f> corners = _orderFourCorners(markerCenters, src.cols, src.rows);
      final cv.VecPoint2f srcPts = cv.VecPoint2f.fromList(corners);
      final cv.VecPoint2f dstPts = cv.VecPoint2f.fromList([
        cv.Point2f(0, 0),
        cv.Point2f(Sheet1239Layout.warpedWidth.toDouble(), 0),
        cv.Point2f(Sheet1239Layout.warpedWidth.toDouble(), Sheet1239Layout.warpedHeight.toDouble()),
        cv.Point2f(0, Sheet1239Layout.warpedHeight.toDouble()),
      ]);

      final cv.Mat transformMatrix = cv.getPerspectiveTransform2f(srcPts, dstPts);
      return cv.warpPerspective(
        src,
        transformMatrix,
        (Sheet1239Layout.warpedWidth, Sheet1239Layout.warpedHeight),
      );
    }

    // Fallback neu anh da duoc cat sat khung
    return cv.resize(
      src,
      (Sheet1239Layout.warpedWidth, Sheet1239Layout.warpedHeight),
    );
  }

  List<cv.Point2f> _orderFourCorners(List<cv.Point2f> pts, int width, int height) {
    cv.Point2f topLeft = pts.first;
    cv.Point2f topRight = pts.first;
    cv.Point2f bottomRight = pts.first;
    cv.Point2f bottomLeft = pts.first;

    double minSum = double.infinity;
    double maxSum = -double.infinity;
    double minDiff = double.infinity;
    double maxDiff = -double.infinity;

    for (final p in pts) {
      final double sum = p.x + p.y;
      final double diff = p.y - p.x;
      if (sum < minSum) {
        minSum = sum;
        topLeft = p;
      }
      if (sum > maxSum) {
        maxSum = sum;
        bottomRight = p;
      }
      if (diff < minDiff) {
        minDiff = diff;
        topRight = p;
      }
      if (diff > maxDiff) {
        maxDiff = diff;
        bottomLeft = p;
      }
    }
    return [topLeft, topRight, bottomRight, bottomLeft];
  }

  /// Do ty le pixel trang (da dao nguong) trong vung hinh tron tai toa do (normX, normY)
  double _measureBubbleFillRatio(cv.Mat thresh, double normX, double normY, {double radiusNorm = 0.0085}) {
    final int cx = (normX * thresh.cols).round();
    final int cy = (normY * thresh.rows).round();
    final int r = max(4, (radiusNorm * thresh.cols).round());

    final int x1 = max(0, cx - r);
    final int y1 = max(0, cy - r);
    final int x2 = min(thresh.cols - 1, cx + r);
    final int y2 = min(thresh.rows - 1, cy + r);

    if (x2 <= x1 || y2 <= y1) return 0.0;

    final cv.Mat roi = thresh.region(cv.Rect(x1, y1, x2 - x1, y2 - y1));
    final int nonZero = cv.countNonZero(roi);
    final int totalArea = (x2 - x1) * (y2 - y1);
    return nonZero / totalArea;
  }

  String _readDigitGrid({
    required cv.Mat thresh,
    required int cols,
    required double startX,
    required double stepX,
    required double startY,
    required double stepY,
  }) {
    final StringBuffer sb = StringBuffer();
    for (int c = 0; c < cols; c++) {
      int bestDigit = -1;
      double bestScore = fillThreshold;
      for (int d = 0; d <= 9; d++) {
        final double ratio = _measureBubbleFillRatio(
          thresh,
          startX + c * stepX,
          startY + d * stepY,
          radiusNorm: 0.007,
        );
        if (ratio > bestScore) {
          bestScore = ratio;
          bestDigit = d;
        }
      }
      sb.write(bestDigit >= 0 ? '$bestDigit' : '?');
    }
    return sb.toString();
  }

  List<Part1ItemResult> _gradePart1({
    required cv.Mat thresh,
    required ExamConfig config,
    required AnswerKey answerKey,
  }) {
    const options = ['A', 'B', 'C', 'D'];
    final List<Part1ItemResult> results = [];
    final int totalQs = min(config.part1Count, answerKey.part1.length);

    for (int qIdx = 0; qIdx < totalQs; qIdx++) {
      final int colBlock = qIdx ~/ 10; // 0..3
      final int rowInBlock = qIdx % 10; // 0..9
      final double baseX = Sheet1239Layout.part1ColStartX[colBlock];
      final double y = Sheet1239Layout.part1StartY + rowInBlock * Sheet1239Layout.part1RowStepY;

      final List<double> scores = [];
      for (int optIdx = 0; optIdx < 4; optIdx++) {
        final double x = baseX + optIdx * Sheet1239Layout.part1OptionStepX;
        scores.add(_measureBubbleFillRatio(thresh, x, y));
      }

      final List<int> markedIndices = [];
      for (int i = 0; i < 4; i++) {
        if (scores[i] >= fillThreshold) markedIndices.add(i);
      }

      String studentAns;
      double markX;
      if (markedIndices.isEmpty) {
        studentAns = BubbleStatus.blank;
        // Dat dau X o ben phai cot D neu bo trong
        markX = baseX + 3.6 * Sheet1239Layout.part1OptionStepX;
      } else if (markedIndices.length > 1) {
        studentAns = BubbleStatus.invalid;
        markX = baseX + markedIndices.first * Sheet1239Layout.part1OptionStepX;
      } else {
        final int chosenIdx = markedIndices.first;
        studentAns = options[chosenIdx];
        markX = baseX + chosenIdx * Sheet1239Layout.part1OptionStepX;
      }

      final String correctAns = answerKey.part1[qIdx].toUpperCase();
      final bool isCorrect = studentAns == correctAns;

      results.add(
        Part1ItemResult(
          questionNumber: qIdx + 1,
          studentAnswer: studentAns,
          correctAnswer: correctAns,
          isCorrect: isCorrect,
          isBlank: studentAns == BubbleStatus.blank,
          centerXNorm: markX,
          centerYNorm: y,
        ),
      );
    }
    return results;
  }

  List<Part2QuestionResult> _gradePart2({
    required cv.Mat thresh,
    required ExamConfig config,
    required AnswerKey answerKey,
  }) {
    const subLabels = ['a', 'b', 'c', 'd'];
    final List<Part2QuestionResult> results = [];
    final int totalQs = min(config.part2Count, answerKey.part2.length);

    for (int qIdx = 0; qIdx < totalQs; qIdx++) {
      final int blockIdx = qIdx ~/ 2; // 0..3
      final int isSecondInBlock = qIdx % 2; // 0 hoac 1
      final double dungX = Sheet1239Layout.part2BlockStartX[blockIdx] +
          isSecondInBlock * Sheet1239Layout.part2SubQuestionOffsetX;
      final double saiX = dungX + Sheet1239Layout.part2SaiOffsetX;

      final List<Part2SubItemResult> subResults = [];
      int correctSubCount = 0;

      for (int subIdx = 0; subIdx < 4; subIdx++) {
        final double y = Sheet1239Layout.part2StartY + subIdx * Sheet1239Layout.part2RowStepY;
        final double dungScore = _measureBubbleFillRatio(thresh, dungX, y);
        final double saiScore = _measureBubbleFillRatio(thresh, saiX, y);

        final bool markedDung = dungScore >= fillThreshold;
        final bool markedSai = saiScore >= fillThreshold;

        String studentChoice;
        double markX;
        if (!markedDung && !markedSai) {
          studentChoice = BubbleStatus.blank;
          markX = saiX + 0.022;
        } else if (markedDung && markedSai) {
          studentChoice = BubbleStatus.invalid;
          markX = dungX;
        } else if (markedDung) {
          studentChoice = 'D';
          markX = dungX;
        } else {
          studentChoice = 'S';
          markX = saiX;
        }

        final bool expectedDung = answerKey.part2[qIdx][subIdx];
        final bool isSubCorrect =
            (studentChoice == 'D' && expectedDung) ||
            (studentChoice == 'S' && !expectedDung);

        if (isSubCorrect) correctSubCount++;

        subResults.add(
          Part2SubItemResult(
            label: subLabels[subIdx],
            studentChoice: studentChoice,
            correctChoice: expectedDung,
            isCorrect: isSubCorrect,
            isBlank: studentChoice == BubbleStatus.blank,
            centerXNorm: markX,
            centerYNorm: y,
          ),
        );
      }

      // Thang diem luy tien chuan Bo GD&DT
      double ratio = 0.0;
      if (correctSubCount == 1) ratio = 0.10;
      if (correctSubCount == 2) ratio = 0.25;
      if (correctSubCount == 3) ratio = 0.50;
      if (correctSubCount == 4) ratio = 1.00;

      results.add(
        Part2QuestionResult(
          questionNumber: qIdx + 1,
          subItems: subResults,
          correctSubCount: correctSubCount,
          score: ratio * config.part2MaxPointPerQuestion,
        ),
      );
    }
    return results;
  }

  List<Part3ItemResult> _gradePart3({
    required cv.Mat thresh,
    required ExamConfig config,
    required AnswerKey answerKey,
  }) {
    final List<Part3ItemResult> results = [];
    final int totalQs = min(config.part3Count, answerKey.part3.length);

    for (int qIdx = 0; qIdx < totalQs; qIdx++) {
      final double baseX = Sheet1239Layout.part3ColBlockStartX[qIdx];
      final double baseY = Sheet1239Layout.part3StartY;

      final List<String?> colChars = List.filled(4, null);
      bool hasMultiMarkError = false;

      for (int c = 0; c < 4; c++) {
        final double x = baseX + c * Sheet1239Layout.part3DigitStepX;
        final List<String> detectedInCol = [];

        // Hang 0: dau '-' (chi co o cot 0)
        if (c == 0) {
          if (_measureBubbleFillRatio(thresh, x, baseY, radiusNorm: 0.007) >= fillThreshold) {
            detectedInCol.add('-');
          }
        }
        // Hang 1: dau ',' (chi co o cot 1 va cot 2)
        if (c == 1 || c == 2) {
          if (_measureBubbleFillRatio(thresh, x, baseY + Sheet1239Layout.part3RowStepY, radiusNorm: 0.007) >= fillThreshold) {
            detectedInCol.add(',');
          }
        }
        // Hang 2..11: chu so 0..9
        for (int d = 0; d <= 9; d++) {
          final double y = baseY + (d + 2) * Sheet1239Layout.part3RowStepY;
          if (_measureBubbleFillRatio(thresh, x, y, radiusNorm: 0.007) >= fillThreshold) {
            detectedInCol.add('$d');
          }
        }

        if (detectedInCol.length > 1) {
          hasMultiMarkError = true;
        } else if (detectedInCol.length == 1) {
          colChars[c] = detectedInCol.first;
        }
      }

      // Kiem tra quy tac can trai (khong duoc bo trong cot ben trai ma to cot ben phai)
      bool seenBlank = false;
      bool alignmentError = false;
      final StringBuffer valueSb = StringBuffer();

      for (int c = 0; c < 4; c++) {
        if (colChars[c] == null) {
          seenBlank = true;
        } else {
          if (seenBlank) alignmentError = true;
          valueSb.write(colChars[c]);
        }
      }

      String studentAns;
      if (hasMultiMarkError || alignmentError) {
        studentAns = BubbleStatus.invalid;
      } else if (valueSb.isEmpty) {
        studentAns = BubbleStatus.blank;
      } else {
        studentAns = valueSb.toString();
      }

      // Chuan hoa dau phay va dau cham thap phan de doi chieu
      final String normStudent = studentAns.replaceAll('.', ',').trim();
      final String normExpected = answerKey.part3[qIdx].replaceAll('.', ',').trim();
      final bool isCorrect =
          studentAns != BubbleStatus.blank &&
          studentAns != BubbleStatus.invalid &&
          normStudent == normExpected;

      results.add(
        Part3ItemResult(
          questionNumber: qIdx + 1,
          studentAnswer: studentAns,
          correctAnswer: answerKey.part3[qIdx],
          isCorrect: isCorrect,
          isBlank: studentAns == BubbleStatus.blank,
          centerXNorm: baseX + 1.5 * Sheet1239Layout.part3DigitStepX,
          centerYNorm: baseY - 0.015, // Vi tri ngay duoi tieu de "Cau X"
        ),
      );
    }
    return results;
  }
}

class OmrProcessOutput {
  final String warpedImagePath;
  final GradeResult gradeResult;

  OmrProcessOutput({
    required this.warpedImagePath,
    required this.gradeResult,
  });
}
