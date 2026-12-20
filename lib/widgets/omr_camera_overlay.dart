import 'package:flutter/material.dart';

class OmrCameraOverlay extends StatelessWidget {
  final String guideText;
  final List<Offset>? detectedCorners; // 1..4 điểm theo tọa độ màn hình
  final bool isRectLocked;

  const OmrCameraOverlay({
    super.key,
    this.guideText = 'Đưa 4 ô vuông đen lớn ở 4 góc phiếu vào khung',
    this.detectedCorners,
    this.isRectLocked = false,
  });

  @override
  Widget build(BuildContext context) {
    final int count = detectedCorners?.length ?? 0;
    final bool hasLock = isRectLocked && count == 4;
    final String displayText = hasLock
        ? 'Đã nhận đúng hình chữ nhật — bấm nút hoặc chạm ảnh để chụp!'
        : (count > 0
            ? 'Đang bám $count/4 ô góc lớn (chưa đủ hình chữ nhật)'
            : guideText);

    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _OmrGuidePainter(
              detectedCorners: detectedCorners,
              isRectLocked: hasLock,
            ),
          ),
        ),
        Positioned(
          top: 48,
          left: 20,
          right: 20,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: hasLock
                  ? Colors.green.withValues(alpha: 0.90)
                  : (count > 0
                      ? Colors.amber.shade800.withValues(alpha: 0.85)
                      : Colors.black54),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              displayText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _OmrGuidePainter extends CustomPainter {
  final List<Offset>? detectedCorners;
  final bool isRectLocked;

  _OmrGuidePainter({this.detectedCorners, this.isRectLocked = false});

  @override
  void paint(Canvas canvas, Size size) {
    final pts = detectedCorners ?? const <Offset>[];

    if (isRectLocked && pts.length == 4) {
      final quadPath = Path()
        ..moveTo(pts[0].dx, pts[0].dy)
        ..lineTo(pts[1].dx, pts[1].dy)
        ..lineTo(pts[2].dx, pts[2].dy)
        ..lineTo(pts[3].dx, pts[3].dy)
        ..close();

      final overlayPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.42);
      final maskPath = Path()
        ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
        ..addPath(quadPath, Offset.zero)
        ..fillType = PathFillType.evenOdd;
      canvas.drawPath(maskPath, overlayPaint);

      final linePaint = Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5;
      canvas.drawPath(quadPath, linePaint);

      final boxFill = Paint()
        ..color = Colors.greenAccent.withValues(alpha: 0.30)
        ..style = PaintingStyle.fill;
      final boxStroke = Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;

      const double boxSize = 26.0;
      for (final p in pts) {
        final rect = Rect.fromCenter(center: p, width: boxSize, height: boxSize);
        canvas.drawRect(rect, boxFill);
        canvas.drawRect(rect, boxStroke);
      }
      return;
    }

    // Khung dẫn đường mờ
    final double frameWidth = size.width * 0.88;
    final double frameHeight = frameWidth * (297 / 210);
    final double maxH = size.height * 0.72;
    final double finalH = frameHeight > maxH ? maxH : frameHeight;
    final double finalW = finalH * (210 / 297);

    final Rect frameRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.48),
      width: finalW,
      height: finalH,
    );

    final Paint overlayPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.48);
    final Path path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(RRect.fromRectAndRadius(frameRect, const Radius.circular(8)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, overlayPaint);

    final Paint cornerPaint = Paint()
      ..color = Colors.white70
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    const double len = 26.0;
    canvas.drawLine(frameRect.topLeft, frameRect.topLeft + const Offset(len, 0), cornerPaint);
    canvas.drawLine(frameRect.topLeft, frameRect.topLeft + const Offset(0, len), cornerPaint);
    canvas.drawLine(frameRect.topRight, frameRect.topRight + const Offset(-len, 0), cornerPaint);
    canvas.drawLine(frameRect.topRight, frameRect.topRight + const Offset(0, len), cornerPaint);
    canvas.drawLine(frameRect.bottomLeft, frameRect.bottomLeft + const Offset(len, 0), cornerPaint);
    canvas.drawLine(frameRect.bottomLeft, frameRect.bottomLeft + const Offset(0, -len), cornerPaint);
    canvas.drawLine(frameRect.bottomRight, frameRect.bottomRight + const Offset(-len, 0), cornerPaint);
    canvas.drawLine(frameRect.bottomRight, frameRect.bottomRight + const Offset(0, -len), cornerPaint);

    // Chưa đủ 4 góc hình chữ nhật: chỉ vẽ các ô vuông vàng rời rạc
    if (pts.isNotEmpty) {
      final yellowFill = Paint()
        ..color = Colors.amberAccent.withValues(alpha: 0.28)
        ..style = PaintingStyle.fill;
      final yellowStroke = Paint()
        ..color = Colors.amberAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;
      const double boxSize = 24.0;
      for (final p in pts) {
        final rect = Rect.fromCenter(center: p, width: boxSize, height: boxSize);
        canvas.drawRect(rect, yellowFill);
        canvas.drawRect(rect, yellowStroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OmrGuidePainter oldDelegate) {
    return oldDelegate.detectedCorners != detectedCorners ||
        oldDelegate.isRectLocked != isRectLocked;
  }
}
