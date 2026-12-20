import 'dart:io';
import 'dart:math' as math;
import 'package:opencv_dart/opencv_dart.dart' as cv;

/// Bộ nhận diện phiếu trả lời trắc nghiệm QM 2025 - CV 1239 bằng OpenCV (opencv_dart).
/// Quy trình:
/// 1. Đọc ảnh -> grayscale -> GaussianBlur -> adaptiveThreshold.
/// 2. Tìm 4 ô vuông đen định vị ở 4 góc tờ phiếu.
/// 3. Nắn thẳng phối cảnh (Perspective Transform) về kích thước chuẩn A4 (1654 x 2339).
/// 4. Đọc độ đậm từng ô tròn (bubble fill ratio) cho Mã đề, SBD, Phần I, Phần II, Phần III.
class OmrEngine {
  static const int targetWidth = 1654;
  static const int targetHeight = 2339;
  static const double fillThreshold = 0.34;

  /// Nhận diện phiếu đáp án hoặc phiếu học sinh từ đường dẫn file ảnh.
  static Future<Map<String, dynamic>> recognizeSheet(String imagePath) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      throw Exception('Không tìm thấy tệp ảnh: $imagePath');
    }

    final src = cv.imread(imagePath, flags: cv.IMREAD_COLOR);
    if (src.isEmpty) {
      throw Exception('Không thể đọc dữ liệu ảnh bằng OpenCV.');
    }

    cv.Mat? gray;
    cv.Mat? blur;
    cv.Mat? thresh;
    cv.Mat? warped;
    cv.Mat? warpedThresh;

    try {
      gray = cv.cvtColor(src, cv.COLOR_BGR2GRAY);
      blur = cv.gaussianBlur(gray, (5, 5), 0);
      thresh = cv.adaptiveThreshold(
        blur,
        255,
        cv.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv.THRESH_BINARY_INV,
        21,
        10,
      );

      final corners = _findCornerMarkers(thresh);
      if (corners != null && corners.length == 4) {
        warped = _fourPointWarp(gray, corners, targetWidth, targetHeight);
      } else {
        // Fallback: resize toàn ảnh về kích thước chuẩn nếu không bắt đủ 4 mốc góc
        warped = cv.resize(gray, (targetWidth, targetHeight));
      }

      warpedThresh = cv.adaptiveThreshold(
        warped,
        255,
        cv.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv.THRESH_BINARY_INV,
        21,
        10,
      );

      final examCode = _readExamCode(warpedThresh);
      final sbd = _readSbd(warpedThresh);
      final part1 = _readPart1(warpedThresh);
      final part2 = _readPart2(warpedThresh);
      final part3 = _readPart3(warpedThresh);

      return {
        'examCode': examCode,
        'sbd': sbd,
        'subject': 'Các môn khác',
        'part1': part1,
        'part2': part2,
        'part3': part3,
      };
    } finally {
      src.dispose();
      gray?.dispose();
      blur?.dispose();
      thresh?.dispose();
      warped?.dispose();
      warpedThresh?.dispose();
    }
  }

  /// Tìm 4 hình vuông đen lớn ở 4 góc phiếu (TL, TR, BR, BL)
  static List<cv.Point2f>? _findCornerMarkers(cv.Mat thresh) {
    final (contours, hierarchy) = cv.findContours(
      thresh,
      cv.RETR_EXTERNAL,
      cv.CHAIN_APPROX_SIMPLE,
    );

    final int w = thresh.cols;
    final int h = thresh.rows;
    final double minArea = (w * h) * 0.00018;
    final double maxArea = (w * h) * 0.015;

    final List<cv.Point2f> candidates = [];
    for (int i = 0; i < contours.length; i++) {
      final cnt = contours[i];
      final area = cv.contourArea(cnt);
      if (area < minArea || area > maxArea) continue;

      final rect = cv.boundingRect(cnt);
      final aspect = rect.width / math.max(rect.height, 1);
      if (aspect < 0.7 || aspect > 1.4) continue;

      final extent = area / math.max(rect.width * rect.height, 1);
      if (extent < 0.65) continue;

      candidates.add(cv.Point2f(
        rect.x + rect.width / 2.0,
        rect.y + rect.height / 2.0,
      ));
    }

    contours.dispose();
    hierarchy.dispose();

    if (candidates.length < 4) return null;

    // Chọn 4 điểm cực trị gần 4 góc ảnh nhất (TL, TR, BR, BL)
    cv.Point2f tl = candidates.first;
    cv.Point2f tr = candidates.first;
    cv.Point2f br = candidates.first;
    cv.Point2f bl = candidates.first;

    double minSum = double.infinity;
    double maxSum = -double.infinity;
    double minDiff = double.infinity;
    double maxDiff = -double.infinity;

    for (final p in candidates) {
      final sum = p.x + p.y;
      final diff = p.y - p.x;
      if (sum < minSum) {
        minSum = sum;
        tl = p;
      }
      if (sum > maxSum) {
        maxSum = sum;
        br = p;
      }
      if (diff < minDiff) {
        minDiff = diff;
        tr = p;
      }
      if (diff > maxDiff) {
        maxDiff = diff;
        bl = p;
      }
    }

    return [tl, tr, br, bl];
  }

  /// Nắn phối cảnh từ 4 điểm mốc về khung chuẩn width x height
  static cv.Mat _fourPointWarp(
    cv.Mat gray,
    List<cv.Point2f> pts,
    int width,
    int height,
  ) {
    final srcPts = cv.VecPoint2f.fromList(pts);
    final dstPts = cv.VecPoint2f.fromList([
      cv.Point2f(0, 0),
      cv.Point2f(width - 1.0, 0),
      cv.Point2f(width - 1.0, height - 1.0),
      cv.Point2f(0, height - 1.0),
    ]);

    final matrix = cv.getPerspectiveTransform2f(srcPts, dstPts);
    final warped = cv.warpPerspective(gray, matrix, (width, height));

    srcPts.dispose();
    dstPts.dispose();
    matrix.dispose();
    return warped;
  }

  /// Tính tỉ lệ pixel trắng (tương ứng vết tô bút chì/bút mực trên ảnh nhị phân đảo ngược)
  static double _bubbleFillRatio(
    cv.Mat thresh,
    double normX,
    double normY, {
    double radiusNorm = 0.0085,
  }) {
    final int cx = (normX * thresh.cols).round();
    final int cy = (normY * thresh.rows).round();
    final int r = math.max((radiusNorm * thresh.cols).round(), 4);

    final int x1 = math.max(cx - r, 0);
    final int y1 = math.max(cy - r, 0);
    final int x2 = math.min(cx + r, thresh.cols - 1);
    final int y2 = math.min(cy + r, thresh.rows - 1);
    if (x2 <= x1 || y2 <= y1) return 0.0;

    final roi = thresh.region(cv.Rect(x1, y1, x2 - x1, y2 - y1));
    final nonZero = cv.countNonZero(roi);
    final total = (x2 - x1) * (y2 - y1);
    roi.dispose();
    return total > 0 ? nonZero / total : 0.0;
  }

  /// Đọc 8. Mã đề (4 cột x 10 hàng số 0..9)
  static String _readExamCode(cv.Mat thresh) {
    const double startX = 0.858;
    const double stepX = 0.0245;
    const double startY = 0.118;
    const double stepY = 0.024;

    final buffer = StringBuffer();
    for (int col = 0; col < 4; col++) {
      int bestDigit = -1;
      double bestRatio = fillThreshold;
      for (int row = 0; row < 10; row++) {
        final ratio = _bubbleFillRatio(
          thresh,
          startX + col * stepX,
          startY + row * stepY,
          radiusNorm: 0.0075,
        );
        if (ratio > bestRatio) {
          bestRatio = ratio;
          bestDigit = row;
        }
      }
      if (bestDigit >= 0) buffer.write(bestDigit);
    }
    return buffer.toString();
  }

  /// Đọc 7. Số báo danh (8 cột x 10 hàng số 0..9)
  static String _readSbd(cv.Mat thresh) {
    const double startX = 0.635;
    const double stepX = 0.0238;
    const double startY = 0.118;
    const double stepY = 0.024;

    final buffer = StringBuffer();
    for (int col = 0; col < 8; col++) {
      int bestDigit = -1;
      double bestRatio = fillThreshold;
      for (int row = 0; row < 10; row++) {
        final ratio = _bubbleFillRatio(
          thresh,
          startX + col * stepX,
          startY + row * stepY,
          radiusNorm: 0.0075,
        );
        if (ratio > bestRatio) {
          bestRatio = ratio;
          bestDigit = row;
        }
      }
      if (bestDigit >= 0) buffer.write(bestDigit);
    }
    return buffer.toString();
  }

  /// Đọc PHẦN I (40 câu, 4 block x 10 câu x 4 đáp án A/B/C/D)
  static Map<String, String> _readPart1(cv.Mat thresh) {
    const List<double> blockStartX = [0.095, 0.320, 0.545, 0.770];
    const double stepX = 0.045;
    const double startY = 0.376;
    const double stepY = 0.0205;
    const List<String> letters = ['A', 'B', 'C', 'D'];

    final Map<String, String> result = {};
    for (int b = 0; b < 4; b++) {
      for (int q = 0; q < 10; q++) {
        final int qNum = b * 10 + q + 1;
        String? selected;
        double bestRatio = fillThreshold;

        for (int opt = 0; opt < 4; opt++) {
          final ratio = _bubbleFillRatio(
            thresh,
            blockStartX[b] + opt * stepX,
            startY + q * stepY,
          );
          if (ratio > bestRatio) {
            bestRatio = ratio;
            selected = letters[opt];
          }
        }
        if (selected != null) {
          result['$qNum'] = selected;
        }
      }
    }
    return result;
  }

  /// Đọc PHẦN II (8 câu Đúng / Sai, mỗi câu 4 ý a/b/c/d)
  static Map<String, String> _readPart2(cv.Mat thresh) {
    const List<double> qStartX = [
      0.088, 0.195,
      0.315, 0.422,
      0.545, 0.652,
      0.772, 0.880,
    ];
    const double dsOffset = 0.048;
    const double startY = 0.642;
    const double stepY = 0.0205;

    final Map<String, String> result = {};
    for (int q = 0; q < 8; q++) {
      final sb = StringBuffer();
      bool hasAnyMark = false;
      for (int item = 0; item < 4; item++) {
        final double dRatio = _bubbleFillRatio(
          thresh,
          qStartX[q],
          startY + item * stepY,
        );
        final double sRatio = _bubbleFillRatio(
          thresh,
          qStartX[q] + dsOffset,
          startY + item * stepY,
        );
        if (dRatio >= fillThreshold && dRatio >= sRatio) {
          sb.write('D');
          hasAnyMark = true;
        } else if (sRatio >= fillThreshold && sRatio > dRatio) {
          sb.write('S');
          hasAnyMark = true;
        } else {
          sb.write('S');
        }
      }
      if (hasAnyMark) {
        result['${q + 1}'] = sb.toString();
      }
    }
    return result;
  }

  /// Đọc PHẦN III (6 câu trả lời ngắn, mỗi câu 4 cột)
  static Map<String, String> _readPart3(cv.Mat thresh) {
    const List<double> qStartX = [0.068, 0.224, 0.380, 0.536, 0.692, 0.848];
    const double colStepX = 0.0255;
    const double startY = 0.785;
    const double rowStepY = 0.0175;

    final Map<String, String> result = {};
    for (int q = 0; q < 6; q++) {
      final sb = StringBuffer();
      bool hasAny = false;
      for (int col = 0; col < 4; col++) {
        String? ch;
        double bestRatio = fillThreshold;

        // Hàng dấu chấm/phẩy (riêng cột 1, 2, 3)
        if (col >= 1 && col <= 2) {
          final dotRatio = _bubbleFillRatio(
            thresh,
            qStartX[q] + col * colStepX,
            startY - rowStepY,
            radiusNorm: 0.007,
          );
          if (dotRatio > bestRatio) {
            bestRatio = dotRatio;
            ch = '.';
          }
        }

        // Hàng chữ số 0..9
        for (int digit = 0; digit < 10; digit++) {
          final ratio = _bubbleFillRatio(
            thresh,
            qStartX[q] + col * colStepX,
            startY + digit * rowStepY,
            radiusNorm: 0.007,
          );
          if (ratio > bestRatio) {
            bestRatio = ratio;
            ch = '$digit';
          }
        }

        if (ch != null) {
          sb.write(ch);
          hasAny = true;
        }
      }
      if (hasAny) {
        result['${q + 1}'] = sb.toString();
      }
    }
    return result;
  }
}
