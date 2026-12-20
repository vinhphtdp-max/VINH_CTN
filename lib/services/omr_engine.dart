import 'dart:io';
import 'dart:math' as math;
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:path_provider/path_provider.dart';

/// Bộ nhận diện phiếu trả lời trắc nghiệm QM 2025 - CV 1239 bằng OpenCV (opencv_dart).
/// Phiên bản v8:
/// 1. Tự động resize ảnh đầu vào về tối đa 1200px chiều rộng để tăng tốc xử lý trên iPhone.
/// 2. Giữ quy trình 2 bước ổn định: Ưu tiên 4 ô vuông đen -> Dự phòng bắt mép giấy (paper_then_4_markers).
/// 3. Tinh chỉnh lại tọa độ (startX, stepX, startY, stepY) khớp sát hơn với ảnh nắn phẳng paper_then_4_markers.
/// 4. Giảm ngưỡng fillThreshold xuống 0.28 để bắt tốt cả vết tô bút chì hơi nhạt.
/// 5. Xuất ảnh debug có vẽ vòng tròn xanh lá (và vòng tròn đỏ cho ô được chọn).
class OmrEngine {
  static const int targetWidth = 1654;
  static const int targetHeight = 2339;
  static const int maxInputWidth = 1200;
  static const double fillThreshold = 0.28;

  static Future<Map<String, dynamic>> recognizeSheet(String imagePath) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      throw Exception('Không tìm thấy tệp ảnh: $imagePath');
    }

    cv.Mat src = cv.imread(imagePath, flags: cv.IMREAD_COLOR);
    if (src.isEmpty) {
      throw Exception('Không thể đọc dữ liệu ảnh bằng OpenCV.');
    }

    // Bước 0: Thu nhỏ ảnh camera (nếu quá lớn) để OpenCV xử lý nhanh trên iPhone
    if (src.cols > maxInputWidth) {
      final scale = maxInputWidth / src.cols;
      final newH = (src.rows * scale).round();
      final resized = cv.resize(src, (maxInputWidth, newH));
      src.dispose();
      src = resized;
    }

    cv.Mat? gray;
    cv.Mat? blur;
    cv.Mat? thresh;
    cv.Mat? warped;
    cv.Mat? warpedThresh;
    cv.Mat? debugMat;

    String detectMode = 'resize_fallback';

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

      // Bước 1: Ưu tiên bắt 4 ô vuông đen ở 4 góc trong khung phiếu
      var corners = _findCornerMarkers(thresh);
      if (corners != null && corners.length == 4) {
        warped = _fourPointWarp(gray, corners, targetWidth, targetHeight);
        detectMode = '4_markers';
      } else {
        // Bước 2: Dự phòng - Tìm đường viền tứ giác lớn nhất của mép tờ giấy
        final paperQuad = _findPaperQuad(blur);
        if (paperQuad != null && paperQuad.length == 4) {
          final paperWarped =
              _fourPointWarp(gray, paperQuad, targetWidth, targetHeight);
          final pBlur = cv.gaussianBlur(paperWarped, (5, 5), 0);
          final pThresh = cv.adaptiveThreshold(
            pBlur,
            255,
            cv.ADAPTIVE_THRESH_GAUSSIAN_C,
            cv.THRESH_BINARY_INV,
            21,
            10,
          );
          final innerCorners = _findCornerMarkers(pThresh);
          if (innerCorners != null && innerCorners.length == 4) {
            warped = _fourPointWarp(
              paperWarped,
              innerCorners,
              targetWidth,
              targetHeight,
            );
            paperWarped.dispose();
            detectMode = 'paper_then_4_markers';
          } else {
            warped = paperWarped;
            detectMode = 'paper_edge_only';
          }
          pBlur.dispose();
          pThresh.dispose();
        } else {
          // Nhánh cuối: resize toàn ảnh về kích thước chuẩn A4
          warped = cv.resize(gray, (targetWidth, targetHeight));
          detectMode = 'resize_fallback';
        }
      }

      warpedThresh = cv.adaptiveThreshold(
        warped,
        255,
        cv.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv.THRESH_BINARY_INV,
        21,
        10,
      );

      // Tạo ảnh debug màu từ ảnh đã nắn phẳng
      debugMat = cv.cvtColor(warped, cv.COLOR_GRAY2BGR);

      final examCode = _readExamCode(warpedThresh, debugMat);
      final sbd = _readSbd(warpedThresh, debugMat);
      final part1 = _readPart1(warpedThresh, debugMat);
      final part2 = _readPart2(warpedThresh, debugMat);
      final part3 = _readPart3(warpedThresh, debugMat);

      // Lưu ảnh debug ra thư mục tạm
      final tempDir = await getTemporaryDirectory();
      final debugPath =
          '${tempDir.path}/omr_debug_${DateTime.now().millisecondsSinceEpoch}.jpg';
      cv.imwrite(debugPath, debugMat);

      return {
        'examCode': examCode,
        'sbd': sbd,
        'subject': 'Các môn khác',
        'part1': part1,
        'part2': part2,
        'part3': part3,
        'debugImagePath': debugPath,
        'detectMode': detectMode,
      };
    } finally {
      src.dispose();
      gray?.dispose();
      blur?.dispose();
      thresh?.dispose();
      warped?.dispose();
      warpedThresh?.dispose();
      debugMat?.dispose();
    }
  }

  /// Bước 2 dự phòng: Tìm đường viền tứ giác lớn nhất (mép tờ giấy trắng)
  static List<cv.Point2f>? _findPaperQuad(cv.Mat blurGray) {
    final edges = cv.canny(blurGray, 50, 150);
    final (contours, hierarchy) = cv.findContours(
      edges,
      cv.RETR_EXTERNAL,
      cv.CHAIN_APPROX_SIMPLE,
    );

    final double minPaperArea = (blurGray.cols * blurGray.rows) * 0.20;
    double bestArea = 0;
    List<cv.Point2f>? bestQuad;

    for (int i = 0; i < contours.length; i++) {
      final cnt = contours[i];
      final area = cv.contourArea(cnt);
      if (area < minPaperArea || area <= bestArea) continue;

      final peri = cv.arcLength(cnt, true);
      final approx = cv.approxPolyDP(cnt, 0.02 * peri, true);
      if (approx.length == 4) {
        final pts = <cv.Point2f>[];
        for (int j = 0; j < 4; j++) {
          final p = approx[j];
          pts.add(cv.Point2f(p.x.toDouble(), p.y.toDouble()));
        }
        bestQuad = _orderPoints(pts);
        bestArea = area;
      }
      approx.dispose();
    }

    contours.dispose();
    hierarchy.dispose();
    edges.dispose();
    return bestQuad;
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
    return _orderPoints(candidates);
  }

  /// Sắp xếp 4 điểm cực trị theo thứ tự TL, TR, BR, BL
  static List<cv.Point2f> _orderPoints(List<cv.Point2f> candidates) {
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

  /// Tính tỉ lệ pixel vết tô và vẽ vòng tròn xanh lá lên ảnh debugMat
  static double _bubbleFillRatio(
    cv.Mat thresh,
    cv.Mat debugMat,
    double normX,
    double normY, {
    double radiusNorm = 0.0085,
  }) {
    final int cx = (normX * thresh.cols).round();
    final int cy = (normY * thresh.rows).round();
    final int r = math.max((radiusNorm * thresh.cols).round(), 4);

    // Vẽ vòng tròn xanh lá (BGR: 0, 255, 0) tại vị trí đang quét
    cv.circle(
      debugMat,
      cv.Point(cx, cy),
      r,
      cv.Scalar(0, 255, 0, 255),
      thickness: 2,
    );

    final int x1 = math.max(cx - r, 0);
    final int y1 = math.max(cy - r, 0);
    final int x2 = math.min(cx + r, thresh.cols - 1);
    final int y2 = math.min(cy + r, thresh.rows - 1);
    if (x2 <= x1 || y2 <= y1) return 0.0;

    final roi = thresh.region(cv.Rect(x1, y1, x2 - x1, y2 - y1));
    final nonZero = cv.countNonZero(roi);
    final total = (x2 - x1) * (y2 - y1);
    roi.dispose();
    final ratio = total > 0 ? nonZero / total : 0.0;

    // Nếu vượt ngưỡng tô -> tô thêm vòng tròn đỏ dày bên trong để dễ thấy ô nào được chọn
    if (ratio >= fillThreshold) {
      cv.circle(
        debugMat,
        cv.Point(cx, cy),
        math.max(r - 3, 2),
        cv.Scalar(0, 0, 255, 255),
        thickness: 2,
      );
    }

    return ratio;
  }

  /// Đọc 8. Mã đề (4 cột x 10 hàng số 0..9) - đã tinh chỉnh sang trái & lên trên
  static String _readExamCode(cv.Mat thresh, cv.Mat debugMat) {
    const double startX = 0.835;
    const double stepX = 0.0245;
    const double startY = 0.106;
    const double stepY = 0.024;

    final buffer = StringBuffer();
    for (int col = 0; col < 4; col++) {
      int bestDigit = -1;
      double bestRatio = fillThreshold;
      for (int row = 0; row < 10; row++) {
        final ratio = _bubbleFillRatio(
          thresh,
          debugMat,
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

  /// Đọc 7. Số báo danh (8 cột x 10 hàng số 0..9) - đã tinh chỉnh sang trái & lên trên
  static String _readSbd(cv.Mat thresh, cv.Mat debugMat) {
    const double startX = 0.612;
    const double stepX = 0.0238;
    const double startY = 0.106;
    const double stepY = 0.024;

    final buffer = StringBuffer();
    for (int col = 0; col < 8; col++) {
      int bestDigit = -1;
      double bestRatio = fillThreshold;
      for (int row = 0; row < 10; row++) {
        final ratio = _bubbleFillRatio(
          thresh,
          debugMat,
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

  /// Đọc PHẦN I (40 câu, 4 block x 10 câu x 4 đáp án A/B/C/D) - đã giảm blockStartX khoảng 0.025
  static Map<String, String> _readPart1(cv.Mat thresh, cv.Mat debugMat) {
    const List<double> blockStartX = [0.068, 0.293, 0.518, 0.743];
    const double stepX = 0.045;
    const double startY = 0.368;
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
            debugMat,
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

  /// Đọc PHẦN II (8 câu Đúng / Sai, mỗi câu 4 ý a/b/c/d) - đã tinh chỉnh qStartX & startY
  static Map<String, String> _readPart2(cv.Mat thresh, cv.Mat debugMat) {
    const List<double> qStartX = [
      0.063, 0.170,
      0.290, 0.397,
      0.520, 0.627,
      0.747, 0.855,
    ];
    const double dsOffset = 0.048;
    const double startY = 0.634;
    const double stepY = 0.0205;

    final Map<String, String> result = {};
    for (int q = 0; q < 8; q++) {
      final sb = StringBuffer();
      bool hasAnyMark = false;
      for (int item = 0; item < 4; item++) {
        final double dRatio = _bubbleFillRatio(
          thresh,
          debugMat,
          qStartX[q],
          startY + item * stepY,
        );
        final double sRatio = _bubbleFillRatio(
          thresh,
          debugMat,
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

  /// Đọc PHẦN III (6 câu trả lời ngắn, mỗi câu 4 cột) - đã tinh chỉnh qStartX & startY
  static Map<String, String> _readPart3(cv.Mat thresh, cv.Mat debugMat) {
    const List<double> qStartX = [0.046, 0.202, 0.358, 0.514, 0.670, 0.826];
    const double colStepX = 0.0255;
    const double startY = 0.777;
    const double rowStepY = 0.0175;

    final Map<String, String> result = {};
    for (int q = 0; q < 6; q++) {
      final sb = StringBuffer();
      bool hasAny = false;
      for (int col = 0; col < 4; col++) {
        String? ch;
        double bestRatio = fillThreshold;

        if (col >= 1 && col <= 2) {
          final dotRatio = _bubbleFillRatio(
            thresh,
            debugMat,
            qStartX[q] + col * colStepX,
            startY - rowStepY,
            radiusNorm: 0.007,
          );
          if (dotRatio > bestRatio) {
            bestRatio = dotRatio;
            ch = '.';
          }
        }

        for (int digit = 0; digit < 10; digit++) {
          final ratio = _bubbleFillRatio(
            thresh,
            debugMat,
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
