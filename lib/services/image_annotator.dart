import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import '../models/grade_result.dart';
import 'sheet_layout_1239.dart';

class ImageAnnotator {
  /// Ve truc tiep dau Dung/Sai (V / X) len tung cau va bang tong hop muc do
  /// vao goc duoi ben phai cua anh phieu 1239.
  Future<String> annotateGradedSheet({
    required String warpedImagePath,
    required GradeResult result,
  }) async {
    final bytes = await File(warpedImagePath).readAsBytes();
    final img.Image? canvas = img.decodeImage(bytes);
    if (canvas == null) {
      throw Exception('Khong the giai ma anh de ve ket qua.');
    }

    final int w = canvas.width;
    final int h = canvas.height;

    final img.Color redInk = img.ColorRgb8(220, 20, 20);
    final img.Color greenInk = img.ColorRgb8(18, 155, 55);
    final img.Color whiteBg = img.ColorRgba8(255, 255, 255, 240);

    // 1. Danh dau ✓ (Xanh) hoac ✗ (Do) len tung cau Phan I
    for (final item in result.part1Results) {
      final int cx = (item.centerXNorm * w).round();
      final int cy = (item.centerYNorm * h).round();
      if (item.isCorrect) {
        _drawCheckMark(canvas, cx, cy, 14, greenInk);
      } else {
        _drawCrossMark(canvas, cx, cy, 13, redInk);
        // Ghi dap an dung bang muc do ben canh neu lam sai/bo trong
        img.drawString(
          canvas,
          item.correctAnswer,
          font: img.arial24,
          x: cx + 16,
          y: cy - 12,
          color: redInk,
        );
      }
    }

    // 2. Danh dau ✓ / ✗ len tung y a, b, c, d cua Phan II
    for (final q in result.part2Results) {
      for (final sub in q.subItems) {
        final int cx = (sub.centerXNorm * w).round();
        final int cy = (sub.centerYNorm * h).round();
        if (sub.isCorrect) {
          _drawCheckMark(canvas, cx, cy, 12, greenInk);
        } else {
          _drawCrossMark(canvas, cx, cy, 11, redInk);
        }
      }
    }

    // 3. Danh dau ✓ / ✗ len tung cau Phan III
    for (final item in result.part3Results) {
      final int cx = (item.centerXNorm * w).round();
      final int cy = (item.centerYNorm * h).round();
      if (item.isCorrect) {
        _drawCheckMark(canvas, cx, cy, 16, greenInk);
      } else {
        _drawCrossMark(canvas, cx, cy, 15, redInk);
        img.drawString(
          canvas,
          'DA: ${item.correctAnswer}',
          font: img.arial24,
          x: cx + 18,
          y: cy - 12,
          color: redInk,
        );
      }
    }

    // 4. Ve Khung Ket Qua Cham Diem bang MUC DO o goc duoi ben phai phieu
    final int boxX1 = (Sheet1239Layout.resultBoxX * w).round();
    final int boxY1 = (Sheet1239Layout.resultBoxY * h).round();
    final int boxX2 = ((Sheet1239Layout.resultBoxX + Sheet1239Layout.resultBoxW) * w).round();
    final int boxY2 = ((Sheet1239Layout.resultBoxY + Sheet1239Layout.resultBoxH) * h).round();

    img.fillRect(
      canvas,
      x1: boxX1,
      y1: boxY1,
      x2: boxX2,
      y2: boxY2,
      color: whiteBg,
    );
    img.drawRect(
      canvas,
      x1: boxX1,
      y1: boxY1,
      x2: boxX2,
      y2: boxY2,
      color: redInk,
      thickness: 3,
    );

    int textX = boxX1 + 16;
    int textY = boxY1 + 14;
    const int lineHeight = 32;

    final String header =
        'KET QUA CHAM | Ma de: ${result.examCode} | SBD: ${result.studentId}';
    img.drawString(canvas, header, font: img.arial24, x: textX, y: textY, color: redInk);
    textY += lineHeight + 4;

    final String p1Line =
        'Phan I: Dung ${result.part1CorrectCount}/${result.part1Results.length} | Trong: ${result.part1BlankCount} | Diem: ${result.part1Score.toStringAsFixed(2)}';
    img.drawString(canvas, p1Line, font: img.arial24, x: textX, y: textY, color: redInk);
    textY += lineHeight;

    final String p2Line1 =
        'Phan II: Dung ${result.part2CorrectSubCount}/${result.part2Results.length * 4} y (${result.part2FullCorrectQuestionCount} cau 4y) | Diem: ${result.part2Score.toStringAsFixed(2)}';
    img.drawString(canvas, p2Line1, font: img.arial24, x: textX, y: textY, color: redInk);
    textY += lineHeight;

    final String p2BlankLine = '   -> P.II Khong tra loi: ${result.part2BlankSummaryText}';
    img.drawString(canvas, p2BlankLine, font: img.arial24, x: textX, y: textY, color: redInk);
    textY += lineHeight;

    final String p3Line =
        'Phan III: Dung ${result.part3CorrectCount}/${result.part3Results.length} | Trong: ${result.part3BlankCount} | Diem: ${result.part3Score.toStringAsFixed(2)}';
    img.drawString(canvas, p3Line, font: img.arial24, x: textX, y: textY, color: redInk);
    textY += lineHeight + 6;

    // Duong ke ngang phan cach tong diem
    img.drawLine(
      canvas,
      x1: boxX1 + 12,
      y1: textY - 4,
      x2: boxX2 - 12,
      y2: textY - 4,
      color: redInk,
      thickness: 2,
    );

    final String totalLine =
        'TONG DIEM TOAN BAI: ${result.totalScore.toStringAsFixed(2)} / 10.00';
    img.drawString(canvas, totalLine, font: img.arial24, x: textX, y: textY + 6, color: redInk);

    final Directory appDocDir = await getApplicationDocumentsDirectory();
    final String outPath =
        '${appDocDir.path}/graded_${result.studentId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(outPath).writeAsBytes(img.encodeJpg(canvas, quality: 95));
    return outPath;
  }

  /// Ve dau tich ✓ dam net
  void _drawCheckMark(img.Image canvas, int cx, int cy, int size, img.Color color) {
    img.drawLine(
      canvas,
      x1: cx - size,
      y1: cy,
      x2: cx - (size ~/ 3),
      y2: cy + size,
      color: color,
      thickness: 4,
    );
    img.drawLine(
      canvas,
      x1: cx - (size ~/ 3),
      y1: cy + size,
      x2: cx + size + 4,
      y2: cy - size,
      color: color,
      thickness: 4,
    );
  }

  /// Ve dau cheo ✗ dam net
  void _drawCrossMark(img.Image canvas, int cx, int cy, int size, img.Color color) {
    img.drawLine(
      canvas,
      x1: cx - size,
      y1: cy - size,
      x2: cx + size,
      y2: cy + size,
      color: color,
      thickness: 4,
    );
    img.drawLine(
      canvas,
      x1: cx + size,
      y1: cy - size,
      x2: cx - size,
      y2: cy + size,
      color: color,
      thickness: 4,
    );
  }
}
