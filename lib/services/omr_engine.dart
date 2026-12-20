import 'dart:io';
import 'dart:math' as math;
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:path_provider/path_provider.dart';

/// Bộ nhận diện phiếu trả lời trắc nghiệm QM 2025 - CV 1239 bằng OpenCV (opencv_dart).
/// Phiên bản v12 - Nhận diện ĐỘNG 4 ô vuông đen theo từng ảnh chụp (Dynamic Corner Markers):
/// - Tự động dò 4 ô vuông đen định vị (TL, TR, BR, BL) riêng cho từng bài làm của học sinh.
/// - Có nhánh dự phòng bắt mép giấy rồi quét lại 4 ô vuông đen bên trong (paper_then_4_markers).
/// - Sau khi nắn phẳng về khung chuẩn 1654 x 2339, áp dụng bộ tọa độ chuẩn từ PDF gốc:
/// 1. Thu nhỏ ảnh đầu vào (maxInputWidth = 1200px) để tăng tốc độ xử lý trên iPhone.
/// 2. Nắn phẳng khung phiếu (ưu tiên 4 ô vuông đen -> dự phòng mép giấy paper_then_4_markers)
///    về kích thước chuẩn A4 (1654 x 2339).
/// 3. Khử bóng đổ & chuẩn hóa độ tương phản bằng Morphological Closing (kernel 25x25)
///    + divide + đảo ngược màu (nền = 0, nét tô = 0..255).
/// 4. Tự động hít tâm ô tròn (Local Bubble Snapping) trong phạm vi an toàn +-4 px.
/// 5. Chấm điểm theo độ chênh lệch tương đối (Relative Gap Scoring):
///    đo cường độ trung bình trên lõi 75% bán kính, so sánh S1 > minFloor và S1 - S2 > minGap.
/// 6. Bộ tọa độ 612 ô tròn khớp trực tiếp với omr_grid_exact_pdf.png.
/// 7. Xuất ảnh debug có vòng tròn xanh lá (và đỏ cho ô được chọn, vàng cho MULTI_MARK).
class OmrEngine {
  static const int targetWidth = 1654;
  static const int targetHeight = 2339;
  static const int maxInputWidth = 1200;

  // Ngưỡng cho Relative Gap Scoring (thang độ sáng 0..255 sau khi khử bóng và đảo màu)
  static const double minFloor = 40.0;
  static const double minGap = 25.0;
  static const int snapRadiusPx = 6;

  static Future<Map<String, dynamic>> recognizeSheet(String imagePath) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      throw Exception('Không tìm thấy tệp ảnh: $imagePath');
    }

    cv.Mat src = cv.imread(imagePath, flags: cv.IMREAD_COLOR);
    if (src.isEmpty) {
      throw Exception('Không thể đọc dữ liệu ảnh bằng OpenCV.');
    }

    // Bước 0: Thu nhỏ ảnh camera (nếu quá lớn) để tăng tốc xử lý trên iPhone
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
    cv.Mat? warpedGray;
    cv.Mat? invNormalized;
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

      // Bước 1: Nắn phẳng khung phiếu (ưu tiên 4 ô vuông đen -> dự phòng mép giấy)
      final corners = _findCornerMarkers(thresh);
      if (corners != null && corners.length == 4) {
        warpedGray = _fourPointWarp(gray, corners, targetWidth, targetHeight);
        detectMode = '4_markers';
      } else {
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
            warpedGray = _fourPointWarp(
              paperWarped,
              innerCorners,
              targetWidth,
              targetHeight,
            );
            paperWarped.dispose();
            detectMode = 'paper_then_4_markers';
          } else {
            warpedGray = paperWarped;
            detectMode = 'paper_edge_only';
          }
          pBlur.dispose();
          pThresh.dispose();
        } else {
          warpedGray = cv.resize(gray, (targetWidth, targetHeight));
          detectMode = 'resize_fallback';
        }
      }

      // Bước 2: Khử bóng đổ & chuẩn hóa độ tương phản nền giấy
      invNormalized = _normalizeIllumination(warpedGray);

      // Tạo ảnh debug màu từ ảnh xám đã nắn phẳng
      debugMat = cv.cvtColor(warpedGray, cv.COLOR_GRAY2BGR);

      // Đọc 4 phân vùng với bộ tọa độ chuẩn khóa cứng từ PDF gốc
      final examCode = _readExamCode(invNormalized, debugMat);
      final sbd = _readSbd(invNormalized, debugMat);
      final part1 = _readPart1(invNormalized, debugMat);
      final part2 = _readPart2(invNormalized, debugMat);
      final part3 = _readPart3(invNormalized, debugMat);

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
        'detectMode': '$detectMode + v17_strict_rect_manual_capture',
      };
    } finally {
      src.dispose();
      gray?.dispose();
      blur?.dispose();
      thresh?.dispose();
      warpedGray?.dispose();
      invNormalized?.dispose();
      debugMat?.dispose();
    }
  }

  /// Bước 2: Khử bóng đổ bằng Morphological Closing (kernel 25x25) + divide + đảo màu (255 - norm)
  static cv.Mat _normalizeIllumination(cv.Mat grayImg) {
    final kernel = cv.getStructuringElement(cv.MORPH_ELLIPSE, (25, 25));
    final background = cv.morphologyEx(grayImg, cv.MORPH_CLOSE, kernel);
    final normalized = cv.divide(grayImg, background, scale: 255.0);
    final inverted = cv.bitwiseNOT(normalized);
    // Kéo giãn tương phản tuyến tính 0..255 để nền sạch nhiễu (~0) và vết tô bật sáng rõ
    final stretched = cv.normalize(
      inverted,
      cv.Mat.empty(),
      alpha: 0,
      beta: 255,
      normType: cv.NORM_MINMAX,
    );

    kernel.dispose();
    background.dispose();
    normalized.dispose();
    inverted.dispose();
    return stretched;
  }

  /// Bước 3 & 4: Tự động hít tâm ô tròn (giới hạn +-4 px) và đo cường độ trung bình trên lõi 75% bán kính
  static double _measureBubbleScore(
    cv.Mat invImg,
    cv.Mat debugMat,
    double normX,
    double normY, {
    double radiusNorm = 0.0085,
  }) {
    final int estX = (normX * invImg.cols).round();
    final int estY = (normY * invImg.rows).round();
    final int r = math.max((radiusNorm * invImg.cols).round(), 5);

    // Local Bubble Snapping: Tìm trọng tâm cường độ trong vùng đệm nhỏ quanh (estX, estY)
    int bestX = estX;
    int bestY = estY;
    final int sx1 = math.max(estX - snapRadiusPx, 0);
    final int sy1 = math.max(estY - snapRadiusPx, 0);
    final int sx2 = math.min(estX + snapRadiusPx + 1, invImg.cols);
    final int sy2 = math.min(estY + snapRadiusPx + 1, invImg.rows);

    if (sx2 > sx1 && sy2 > sy1) {
      final snapRoi = invImg.region(cv.Rect(sx1, sy1, sx2 - sx1, sy2 - sy1));
      final moments = cv.moments(snapRoi);
      if (moments.m00 > 500) {
        final int offsetX = (moments.m10 / moments.m00).round() - (sx2 - sx1) ~/ 2;
        final int offsetY = (moments.m01 / moments.m00).round() - (sy2 - sy1) ~/ 2;
        bestX = (estX + offsetX.clamp(-snapRadiusPx, snapRadiusPx))
            .clamp(0, invImg.cols - 1);
        bestY = (estY + offsetY.clamp(-snapRadiusPx, snapRadiusPx))
            .clamp(0, invImg.rows - 1);
      }
      snapRoi.dispose();
    }

    // Vẽ vòng tròn xanh lá (BGR: 0, 255, 0) tại vị trí đã hít tâm
    cv.circle(
      debugMat,
      cv.Point(bestX, bestY),
      r,
      cv.Scalar(0, 255, 0, 255),
      thickness: 2,
    );

    // Đo cường độ trung bình trên lõi hình tròn 75% bán kính để loại bỏ viền in sẵn
    final int innerR = math.max((r * 0.82).round(), 3);
    final int x1 = math.max(bestX - innerR, 0);
    final int y1 = math.max(bestY - innerR, 0);
    final int x2 = math.min(bestX + innerR, invImg.cols - 1);
    final int y2 = math.min(bestY + innerR, invImg.rows - 1);
    if (x2 <= x1 || y2 <= y1) return 0.0;

    final roi = invImg.region(cv.Rect(x1, y1, x2 - x1, y2 - y1));
    final mask = cv.Mat.zeros(y2 - y1, x2 - x1, cv.MatType.CV_8UC1);
    cv.circle(
      mask,
      cv.Point((x2 - x1) ~/ 2, (y2 - y1) ~/ 2),
      innerR,
      cv.Scalar(255, 255, 255, 255),
      thickness: -1,
    );

    final meanScalar = cv.mean(roi, mask: mask);
    final double score = meanScalar.val1;

    roi.dispose();
    mask.dispose();
    return score;
  }

  /// Bước 4: Đánh giá nhóm chọn 1 đáp án dựa trên độ chênh lệch tương đối (Relative Gap Scoring)
  static String? _evaluateSingleChoice(
    List<double> scores,
    List<String> labels, {
    double floor = minFloor,
    double gap = minGap,
  }) {
    if (scores.isEmpty) return null;
    if (scores.length == 1) {
      return scores[0] >= floor ? labels[0] : null;
    }

    final indices = List<int>.generate(scores.length, (i) => i);
    indices.sort((a, b) => scores[b].compareTo(scores[a]));

    final int bestIdx = indices[0];
    final int secondIdx = indices[1];
    final double bestScore = scores[bestIdx];
    final double secondScore = scores[secondIdx];

    if (bestScore < floor) {
      return null; // Bỏ trống
    }
    if ((bestScore - secondScore) < gap && secondScore >= floor) {
      return '?'; // MULTI_MARK: Tô đè 2 ô
    }
    return labels[bestIdx];
  }

  /// Tìm đường viền tứ giác lớn nhất (mép tờ giấy trắng)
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


  /// Kiểm tra 4 điểm [TL, TR, BR, BL] có tạo thành hình chữ nhật hợp lệ không
  /// (loại bỏ tam giác, hình thang hoặc tứ giác bị méo quá mức).
  static bool _isValidRectangle(List<cv.Point2f> pts) {
    if (pts.length != 4) return false;
    final tl = pts[0];
    final tr = pts[1];
    final br = pts[2];
    final bl = pts[3];

    double dist(cv.Point2f a, cv.Point2f b) =>
        math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));

    final topW = dist(tl, tr);
    final botW = dist(bl, br);
    final leftH = dist(tl, bl);
    final rightH = dist(tr, br);

    if (topW < 20 || botW < 20 || leftH < 20 || rightH < 20) return false;

    // 1. Hai cạnh đối diện phải gần bằng nhau (chống hình thang / tam giác)
    final wRatio = topW / botW;
    final hRatio = leftH / rightH;
    if (wRatio < 0.78 || wRatio > 1.28) return false;
    if (hRatio < 0.78 || hRatio > 1.28) return false;

    // 2. Tỉ lệ chiều cao / chiều rộng của khung phiếu chuẩn A4 (~1.41)
    final avgW = (topW + botW) / 2.0;
    final avgH = (leftH + rightH) / 2.0;
    final aspect = avgH / avgW;
    if (aspect < 1.20 || aspect > 1.65) return false;

    // 3. Cả 4 góc phải gần vuông (72°..108°)
    double angleDeg(cv.Point2f a, cv.Point2f b, cv.Point2f c) {
      final v1x = a.x - b.x;
      final v1y = a.y - b.y;
      final v2x = c.x - b.x;
      final v2y = c.y - b.y;
      final len1 = math.sqrt(v1x * v1x + v1y * v1y);
      final len2 = math.sqrt(v2x * v2x + v2y * v2y);
      if (len1 < 1e-6 || len2 < 1e-6) return 0.0;
      final cosTheta = ((v1x * v2x + v1y * v2y) / (len1 * len2)).clamp(-1.0, 1.0);
      return math.acos(cosTheta) * 180.0 / math.pi;
    }

    final aTL = angleDeg(bl, tl, tr);
    final aTR = angleDeg(tl, tr, br);
    final aBR = angleDeg(tr, br, bl);
    final aBL = angleDeg(br, bl, tl);

    for (final ang in [aTL, aTR, aBR, aBL]) {
      if (ang < 72.0 || ang > 108.0) return false;
    }

    return true;
  }

  /// Lọc đúng 4 ô vuông đen lớn nhất nằm ở 4 góc phần tư [TL, TR, BR, BL].
  /// Trả về bản đồ {pts: List<cv.Point2f>, isLocked: bool}.
  /// Nếu chưa đủ 4 góc hợp lệ (hình chữ nhật), isLocked = false để màn hình chỉ vẽ ô vàng rời rạc.
  static (List<cv.Point2f>, bool) _filterCornerMarkersStrict(
    List<(cv.Point2f, double)> rawCandidates,
    int imgW,
    int imgH,
  ) {
    if (rawCandidates.isEmpty) return (<cv.Point2f>[], false);

    // Sắp xếp giảm dần theo diện tích để ưu tiên 4 ô vuông đen lớn nhất
    rawCandidates.sort((a, b) => b.$2.compareTo(a.$2));
    final double maxArea = rawCandidates.first.$2;

    // Loại bỏ các ô mốc đen nhỏ (nhỏ hơn 55% diện tích ô lớn nhất)
    final largeOnly = rawCandidates.where((c) => c.$2 >= maxArea * 0.55).toList();
    if (largeOnly.isEmpty) return (<cv.Point2f>[], false);

    final double midX = imgW / 2.0;
    final double midY = imgH / 2.0;

    // Chia 4 góc phần tư: mỗi vùng chọn 1 ô vuông đen lớn nhất
    (cv.Point2f, double)? tl, tr, br, bl;
    for (final c in largeOnly) {
      final p = c.$1;
      if (p.x < midX && p.y < midY) {
        if (tl == null || c.$2 > tl.$2) tl = c;
      } else if (p.x >= midX && p.y < midY) {
        if (tr == null || c.$2 > tr.$2) tr = c;
      } else if (p.x >= midX && p.y >= midY) {
        if (br == null || c.$2 > br.$2) br = c;
      } else {
        if (bl == null || c.$2 > bl.$2) bl = c;
      }
    }

    final found = <cv.Point2f>[];
    if (tl != null) found.add(tl.$1);
    if (tr != null) found.add(tr.$1);
    if (br != null) found.add(br.$1);
    if (bl != null) found.add(bl.$1);

    if (found.length == 4 && _isValidRectangle(found)) {
      return (found, true);
    }
    return (found, false);
  }

  /// Tìm 4 hình vuông đen lớn ở 4 góc phiếu (TL, TR, BR, BL) - Đã lọc chặt hình chữ nhật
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

    final List<(cv.Point2f, double)> candidates = [];
    for (int i = 0; i < contours.length; i++) {
      final cnt = contours[i];
      final area = cv.contourArea(cnt);
      if (area < minArea || area > maxArea) continue;

      final rect = cv.boundingRect(cnt);
      final aspect = rect.width / math.max(rect.height, 1);
      if (aspect < 0.70 || aspect > 1.40) continue;

      final extent = area / math.max(rect.width * rect.height, 1);
      if (extent < 0.65) continue;

      candidates.add((
        cv.Point2f(
          rect.x + rect.width / 2.0,
          rect.y + rect.height / 2.0,
        ),
        area,
      ));
    }

    contours.dispose();
    hierarchy.dispose();

    final (pts, isLocked) = _filterCornerMarkersStrict(candidates, w, h);
    return isLocked ? pts : null;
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

  /// Vẽ vòng tròn đỏ (chọn) hoặc vàng (MULTI_MARK) lên ảnh debug
  static void _markDebugChoice(
    cv.Mat debugMat,
    double normX,
    double normY,
    bool isMulti, {
    double radiusNorm = 0.0085,
  }) {
    final int cx = (normX * debugMat.cols).round();
    final int cy = (normY * debugMat.rows).round();
    final int r = math.max((radiusNorm * debugMat.cols).round() - 2, 3);
    final color = isMulti
        ? cv.Scalar(0, 215, 255, 255) // Vàng cho MULTI_MARK
        : cv.Scalar(0, 0, 255, 255); // Đỏ cho ô được chọn
    cv.circle(debugMat, cv.Point(cx, cy), r, color, thickness: 3);
  }

  /// Đọc 8. Mã đề thi (4 cột x 10 hàng số 0..9) - Tọa độ chuẩn PDF
  static String _readExamCode(cv.Mat invImg, cv.Mat debugMat) {
    const double startX = 0.9066;
    const double stepX = 0.0217;
    const double startY = 0.0744;
    const double stepY = 0.0212;
    final labels = List<String>.generate(10, (i) => '$i');

    final buffer = StringBuffer();
    for (int col = 0; col < 4; col++) {
      final scores = <double>[];
      for (int row = 0; row < 10; row++) {
        scores.add(_measureBubbleScore(
          invImg,
          debugMat,
          startX + col * stepX,
          startY + row * stepY,
          radiusNorm: 0.0075,
        ));
      }
      final chosen = _evaluateSingleChoice(scores, labels);
      if (chosen != null) {
        buffer.write(chosen);
        if (chosen != '?') {
          final rowIdx = int.parse(chosen);
          _markDebugChoice(
            debugMat,
            startX + col * stepX,
            startY + rowIdx * stepY,
            false,
            radiusNorm: 0.0075,
          );
        }
      }
    }
    return buffer.toString();
  }

  /// Đọc 7. Số báo danh (8 cột x 10 hàng số 0..9) - Tọa độ chuẩn PDF (đã bỏ cột chữ số in bên trái)
  static String _readSbd(cv.Mat invImg, cv.Mat debugMat) {
    const double startX = 0.6940;
    const double stepX = 0.0226;
    const double startY = 0.0744;
    const double stepY = 0.0212;
    final labels = List<String>.generate(10, (i) => '$i');

    final buffer = StringBuffer();
    for (int col = 0; col < 8; col++) {
      final scores = <double>[];
      for (int row = 0; row < 10; row++) {
        scores.add(_measureBubbleScore(
          invImg,
          debugMat,
          startX + col * stepX,
          startY + row * stepY,
          radiusNorm: 0.0075,
        ));
      }
      final chosen = _evaluateSingleChoice(scores, labels);
      if (chosen != null) {
        buffer.write(chosen);
        if (chosen != '?') {
          final rowIdx = int.parse(chosen);
          _markDebugChoice(
            debugMat,
            startX + col * stepX,
            startY + rowIdx * stepY,
            false,
            radiusNorm: 0.0075,
          );
        }
      }
    }
    return buffer.toString();
  }

  /// Tìm độ lệch cục bộ (dx, dy) dựa vào mốc đen nhỏ ngay đầu PHẦN I
  static (double, double) _findPart1AnchorOffset(cv.Mat invImg) {
    // Vùng tìm kiếm dự kiến quanh ô vuông đen nhỏ cạnh block 1 & block 2 (x ~ 0.25..0.29, y ~ 0.32..0.37)
    final int sx1 = (0.24 * invImg.cols).round();
    final int sy1 = (0.31 * invImg.rows).round();
    final int sx2 = (0.30 * invImg.cols).round();
    final int sy2 = (0.38 * invImg.rows).round();
    if (sx2 <= sx1 || sy2 <= sy1) return (0.0, 0.0);

    cv.Mat? roi;
    cv.Mat? bin;
    try {
      roi = invImg.region(cv.Rect(sx1, sy1, sx2 - sx1, sy2 - sy1));
      final (_, th) = cv.threshold(roi, 110, 255, cv.THRESH_BINARY);
      bin = th;
      final (contours, hierarchy) = cv.findContours(
        bin,
        cv.RETR_EXTERNAL,
        cv.CHAIN_APPROX_SIMPLE,
      );

      double bestArea = 0;
      double? bestCx;
      double? bestCy;
      for (int i = 0; i < contours.length; i++) {
        final cnt = contours[i];
        final area = cv.contourArea(cnt);
        if (area < 150 || area > 2500) continue;
        final rect = cv.boundingRect(cnt);
        final aspect = rect.width / math.max(rect.height, 1);
        if (aspect < 0.6 || aspect > 1.5) continue;
        if (area > bestArea) {
          bestArea = area;
          bestCx = (sx1 + rect.x + rect.width / 2.0) / invImg.cols;
          bestCy = (sy1 + rect.y + rect.height / 2.0) / invImg.rows;
        }
      }
      contours.dispose();
      hierarchy.dispose();

      if (bestCx != null && bestCy != null) {
        // Tọa độ lý thuyết của mốc đen nhỏ đầu PHẦN I trên PDF chuẩn
        const double refX = 0.264;
        const double refY = 0.344;
        final double dx = (bestCx - refX).clamp(-0.025, 0.025);
        final double dy = (bestCy - refY).clamp(-0.025, 0.025);
        return (dx, dy);
      }
    } catch (_) {
      // Bỏ qua nếu không tìm thấy mốc phụ
    } finally {
      roi?.dispose();
      bin?.dispose();
    }
    return (0.0, 0.0);
  }

  /// Đọc PHẦN I (40 câu, 4 block x 10 câu x 4 đáp án A/B/C/D) - Có bù lệch cục bộ từ mốc đen đầu Phần I
  static Map<String, String> _readPart1(cv.Mat invImg, cv.Mat debugMat) {
    final (dx, dy) = _findPart1AnchorOffset(invImg);
    const List<double> blockStartX = [0.0879, 0.3230, 0.5575, 0.7930];
    const double stepX = 0.0468;
    const double startY = 0.3705;
    const double stepY = 0.0164;
    const List<String> letters = ['A', 'B', 'C', 'D'];

    final Map<String, String> result = {};
    for (int b = 0; b < 4; b++) {
      for (int q = 0; q < 10; q++) {
        final int qNum = b * 10 + q + 1;
        final scores = <double>[];
        for (int opt = 0; opt < 4; opt++) {
          scores.add(_measureBubbleScore(
            invImg,
            debugMat,
            blockStartX[b] + opt * stepX + dx,
            startY + q * stepY + dy,
          ));
        }
        final chosen = _evaluateSingleChoice(scores, letters);
        if (chosen != null) {
          result['$qNum'] = chosen;
          if (chosen != '?') {
            final optIdx = letters.indexOf(chosen);
            _markDebugChoice(
              debugMat,
              blockStartX[b] + optIdx * stepX + dx,
              startY + q * stepY + dy,
              false,
            );
          }
        }
      }
    }
    return result;
  }

  /// Đọc PHẦN II (8 câu Đúng / Sai, mỗi câu 4 ý a/b/c/d) - Tọa độ chuẩn PDF
  static Map<String, String> _readPart2(cv.Mat invImg, cv.Mat debugMat) {
    const List<double> dCols = [
      0.0877, 0.1829,
      0.3238, 0.4178,
      0.5580, 0.6536,
      0.7938, 0.8879,
    ];
    const List<double> sCols = [
      0.1348, 0.2288,
      0.3706, 0.4645,
      0.6049, 0.7004,
      0.8410, 0.9350,
    ];
    const double startY = 0.6082;
    const double stepY = 0.0162;

    final Map<String, String> result = {};
    for (int q = 0; q < 8; q++) {
      final sb = StringBuffer();
      bool hasAnyMark = false;
      for (int item = 0; item < 4; item++) {
        final double dX = dCols[q];
        final double sX = sCols[q];
        final double y = startY + item * stepY;

        final double dScore = _measureBubbleScore(invImg, debugMat, dX, y);
        final double sScore = _measureBubbleScore(invImg, debugMat, sX, y);
        final chosen = _evaluateSingleChoice([dScore, sScore], ['D', 'S']);
        if (chosen == 'D') {
          sb.write('D');
          hasAnyMark = true;
          _markDebugChoice(debugMat, dX, y, false);
        } else if (chosen == 'S') {
          sb.write('S');
          hasAnyMark = true;
          _markDebugChoice(debugMat, sX, y, false);
        } else if (chosen == '?') {
          sb.write('?');
          hasAnyMark = true;
          _markDebugChoice(debugMat, dX, y, true);
        } else {
          sb.write('-');
        }
      }
      if (hasAnyMark) {
        result['${q + 1}'] = sb.toString();
      }
    }
    return result;
  }

  /// Đọc PHẦN III (6 câu trả lời ngắn, mỗi câu 4 cột, 12 hàng gồm '-', ',', '0..9') - Tọa độ chuẩn PDF
  static Map<String, String> _readPart3(cv.Mat invImg, cv.Mat debugMat) {
    const List<double> qStartX = [
      0.0804, 0.2304, 0.3803, 0.5306, 0.6821, 0.8320
    ];
    const double colStepX = 0.0325;
    const List<double> digitYs = [
      0.7888, 0.8053, 0.8224, 0.8395, 0.8557,
      0.8723, 0.8895, 0.9057, 0.9233, 0.9404,
    ];
    const double minusY = 0.7544;
    const double dotY = 0.7706;

    final Map<String, String> result = {};
    for (int q = 0; q < 6; q++) {
      final sb = StringBuffer();
      bool hasAny = false;
      for (int col = 0; col < 4; col++) {
        final double x = qStartX[q] + col * colStepX;
        final scores = <double>[];
        final labels = <String>[];
        final coords = <(double, double)>[];

        // Hàng dấu trừ (chỉ cột 0)
        if (col == 0) {
          scores.add(_measureBubbleScore(invImg, debugMat, x, minusY, radiusNorm: 0.0072));
          labels.add('-');
          coords.add((x, minusY));
        }

        // Hàng dấu phẩy/chấm (cột 1 và cột 2)
        if (col == 1 || col == 2) {
          scores.add(_measureBubbleScore(invImg, debugMat, x, dotY, radiusNorm: 0.0072));
          labels.add('.');
          coords.add((x, dotY));
        }

        // 10 hàng chữ số 0..9
        for (int digit = 0; digit < 10; digit++) {
          final y = digitYs[digit];
          scores.add(_measureBubbleScore(invImg, debugMat, x, y, radiusNorm: 0.0072));
          labels.add('$digit');
          coords.add((x, y));
        }

        final chosen = _evaluateSingleChoice(scores, labels);
        if (chosen != null) {
          sb.write(chosen);
          hasAny = true;
          if (chosen != '?') {
            final idx = labels.indexOf(chosen);
            _markDebugChoice(
              debugMat,
              coords[idx].$1,
              coords[idx].$2,
              false,
              radiusNorm: 0.0072,
            );
          }
        }
      }
      if (hasAny) {
        result['${q + 1}'] = sb.toString();
      }
    }
    return result;
  }

  /// Dò nhanh 4 ô vuông đen ở 4 góc trực tiếp từ mặt phẳng Y (grayscale) của CameraImage
  /// phục vụ Live 4-Corner Tracking theo thời gian thực trên màn hình camera.
  /// Trả về 4 điểm chuẩn hóa (0..1) theo thứ tự [TL, TR, BR, BL], hoặc null nếu chưa bắt đủ 4 góc.
  static List<List<double>>? detectCornersFromYPlane(
    dynamic yBytes,
    int width,
    int height,
    int bytesPerRow,
  ) {
    cv.Mat? gray;
    cv.Mat? small;
    cv.Mat? blur;
    cv.Mat? thresh;

    try {
      // Tạo Mat grayscale từ mặt phẳng Y (hỗ trợ trường hợp có padding bytesPerRow > width)
      if (bytesPerRow == width) {
        gray = cv.Mat.fromList(height, width, cv.MatType.CV_8UC1, yBytes);
      } else {
        final compact = List<int>.filled(width * height, 0);
        for (int r = 0; r < height; r++) {
          final srcStart = r * bytesPerRow;
          final dstStart = r * width;
          for (int c = 0; c < width; c++) {
            compact[dstStart + c] = yBytes[srcStart + c];
          }
        }
        gray = cv.Mat.fromList(height, width, cv.MatType.CV_8UC1, compact);
      }

      // Thu nhỏ để chạy mượt (~480px chiều rộng)
      const int targetW = 480;
      if (width > targetW) {
        final scale = targetW / width;
        final newH = (height * scale).round();
        small = cv.resize(gray, (targetW, newH));
      } else {
        small = gray.clone();
      }

      // Tăng độ tương phản cục bộ bằng CLAHE để tách rõ 4 ô vuông đen khỏi nền giấy xám
      final clahe = cv.createCLAHE(clipLimit: 3.0, tileGridSize: (8, 8));
      final enhanced = clahe.apply(small);
      blur = cv.gaussianBlur(enhanced, (5, 5), 0);
      thresh = cv.adaptiveThreshold(
        blur,
        255,
        cv.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv.THRESH_BINARY_INV,
        25,
        12,
      );
      clahe.dispose();
      enhanced.dispose();

      final corners = _findCornerMarkers(thresh);
      if (corners == null || corners.length != 4) return null;

      final sw = small.cols.toDouble();
      final sh = small.rows.toDouble();
      return corners
          .map((p) => <double>[
                (p.x / sw).clamp(0.0, 1.0),
                (p.y / sh).clamp(0.0, 1.0),
              ])
          .toList();
    } catch (_) {
      return null;
    } finally {
      gray?.dispose();
      small?.dispose();
      blur?.dispose();
      thresh?.dispose();
    }
  }

  /// Dò nhanh 4 ô vuông đen lớn ở 4 góc từ buffer BGRA8888 trên iOS bằng OpenCV C++.
  /// Trả về Map gồm:
  /// - 'corners': List<List<double>> (1..4 điểm chuẩn hóa 0..1)
  /// - 'isLocked': bool (true CHỈ KHI đủ 4 góc lớn tạo thành hình chữ nhật hợp lệ)
  static Map<String, dynamic> detectCornersFromBgra(
    dynamic bgraBytes,
    int width,
    int height,
    int bytesPerRow,
  ) {
    cv.Mat? bgra;
    cv.Mat? gray;
    cv.Mat? rotated;
    cv.Mat? small;
    cv.Mat? blur;
    cv.Mat? thresh;

    try {
      final int rowStride = width * 4;
      if (bytesPerRow == rowStride) {
        bgra = cv.Mat.fromList(height, width, cv.MatType.CV_8UC4, bgraBytes);
      } else {
        final compact = List<int>.filled(height * rowStride, 0);
        for (int r = 0; r < height; r++) {
          final srcStart = r * bytesPerRow;
          final dstStart = r * rowStride;
          for (int c = 0; c < rowStride; c++) {
            compact[dstStart + c] = bgraBytes[srcStart + c];
          }
        }
        bgra = cv.Mat.fromList(height, width, cv.MatType.CV_8UC4, compact);
      }

      gray = cv.cvtColor(bgra, cv.COLOR_BGRA2GRAY);

      if (gray.cols > gray.rows) {
        rotated = cv.rotate(gray, cv.ROTATE_90_CLOCKWISE);
      } else {
        rotated = gray.clone();
      }

      const int targetW = 480;
      if (rotated.cols > targetW) {
        final scale = targetW / rotated.cols;
        final newH = (rotated.rows * scale).round();
        small = cv.resize(rotated, (targetW, newH));
      } else {
        small = rotated.clone();
      }

      final clahe = cv.createCLAHE(clipLimit: 3.0, tileGridSize: (8, 8));
      final enhanced = clahe.apply(small);
      blur = cv.gaussianBlur(enhanced, (5, 5), 0);
      thresh = cv.adaptiveThreshold(
        blur,
        255,
        cv.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv.THRESH_BINARY_INV,
        25,
        12,
      );
      clahe.dispose();
      enhanced.dispose();

      final (contours, hierarchy) = cv.findContours(
        thresh,
        cv.RETR_EXTERNAL,
        cv.CHAIN_APPROX_SIMPLE,
      );

      final int sw = small.cols;
      final int sh = small.rows;
      final double minArea = (sw * sh) * 0.00018;
      final double maxArea = (sw * sh) * 0.018;

      final List<(cv.Point2f, double)> candidates = [];
      for (int i = 0; i < contours.length; i++) {
        final cnt = contours[i];
        final area = cv.contourArea(cnt);
        if (area < minArea || area > maxArea) continue;

        final rect = cv.boundingRect(cnt);
        final aspect = rect.width / math.max(rect.height, 1);
        if (aspect < 0.70 || aspect > 1.40) continue;

        final extent = area / math.max(rect.width * rect.height, 1);
        if (extent < 0.65) continue;

        candidates.add((
          cv.Point2f(
            rect.x + rect.width / 2.0,
            rect.y + rect.height / 2.0,
          ),
          area,
        ));
      }

      contours.dispose();
      hierarchy.dispose();

      final (pts, isLocked) = _filterCornerMarkersStrict(candidates, sw, sh);
      return {
        'corners': pts
            .map((p) => <double>[
                  (p.x / sw).clamp(0.0, 1.0),
                  (p.y / sh).clamp(0.0, 1.0),
                ])
            .toList(),
        'isLocked': isLocked,
      };
    } catch (_) {
      return {'corners': <List<double>>[], 'isLocked': false};
    } finally {
      bgra?.dispose();
      gray?.dispose();
      rotated?.dispose();
      small?.dispose();
      blur?.dispose();
      thresh?.dispose();
    }
  }
}
