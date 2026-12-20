import 'package:flutter/material.dart';

class OmrCameraOverlay extends StatelessWidget {
  final String guideText;
  final List<Offset>? detectedCorners; // 4 điểm [TL, TR, BR, BL] theo tọa độ màn hình

  const OmrCameraOverlay({
    super.key,
    this.guideText = 'Căn 4 ô vuông đen của phiếu vào 4 góc khung',
    this.detectedCorners,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasLock = detectedCorners != null && detectedCorners!.length == 4;
    final String displayText = hasLock
        ? 'Đã bắt đủ 4 góc — bấm chụp để chấm!'
        : guideText;

    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _OmrGuidePainter(detectedCorners: detectedCorners),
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
                  ? Colors.green.withValues(alpha: 0.85)
                  : Colors.black54,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              displayText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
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

  _OmrGuidePainter({this.detectedCorners});

  @override
  void paint(Canvas canvas, Size size) {
    final bool hasLock = detectedCorners != null && detectedCorners!.length == 4;

    if (hasLock) {
      final pts = detectedCorners!;
      final quadPath = Path()
        ..moveTo(pts[0].dx, pts[0].dy)
        ..lineTo(pts[1].dx, pts[1].dy)
        ..lineTo(pts[2].dx, pts[2].dy)
        ..lineTo(pts[3].dx, pts[3].dy)
        ..close();

      // Làm mờ nhẹ vùng ngoài tứ giác phiếu
      final overlayPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.45);
      final maskPath = Path()
        ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
        ..addPath(quadPath, Offset.zero)
        ..fillType = PathFillType.evenOdd;
      canvas.drawPath(maskPath, overlayPaint);

      // Viền xanh lá bám sát 4 cạnh phiếu
      final linePaint = Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;
      canvas.drawPath(quadPath, linePaint);

      // Vẽ 4 ô vuông động bám đúng 4 ô vuông đen trên tờ bài làm
      final boxFill = Paint()
        ..color = Colors.greenAccent.withValues(alpha: 0.28)
        ..style = PaintingStyle.fill;
      final boxStroke = Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;

      const double boxSize = 24.0;
      for (final p in pts) {
        final rect = Rect.fromCenter(center: p, width: boxSize, height: boxSize);
        canvas.drawRect(rect, boxFill);
        canvas.drawRect(rect, boxStroke);
      }
      return;
    }

    // Khung hướng dẫn mặc định khi chưa bắt đủ 4 góc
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
      ..color = Colors.black.withValues(alpha: 0.55);
    final Path path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(RRect.fromRectAndRadius(frameRect, const Radius.circular(8)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, overlayPaint);

    final Paint borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(frameRect, const Radius.circular(8)),
      borderPaint,
    );

    final Paint cornerPaint = Paint()
      ..color = Colors.white70
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    const double len = 28.0;
    canvas.drawLine(frameRect.topLeft, frameRect.topLeft + const Offset(len, 0), cornerPaint);
    canvas.drawLine(frameRect.topLeft, frameRect.topLeft + const Offset(0, len), cornerPaint);
    canvas.drawLine(frameRect.topRight, frameRect.topRight + const Offset(-len, 0), cornerPaint);
    canvas.drawLine(frameRect.topRight, frameRect.topRight + const Offset(0, len), cornerPaint);
    canvas.drawLine(frameRect.bottomLeft, frameRect.bottomLeft + const Offset(len, 0), cornerPaint);
    canvas.drawLine(frameRect.bottomLeft, frameRect.bottomLeft + const Offset(0, -len), cornerPaint);
    canvas.drawLine(frameRect.bottomRight, frameRect.bottomRight + const Offset(-len, 0), cornerPaint);
    canvas.drawLine(frameRect.bottomRight, frameRect.bottomRight + const Offset(0, -len), cornerPaint);

    final Paint markerPaint = Paint()
      ..color = Colors.amberAccent.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    const double pad = 16.0;
    const double markerSize = 14.0;
    final List<Offset> markers = [
      frameRect.topLeft + const Offset(pad, pad),
      frameRect.topRight + const Offset(-pad - markerSize, pad),
      frameRect.bottomLeft + const Offset(pad, -pad - markerSize),
      frameRect.bottomRight + const Offset(-pad - markerSize, -pad - markerSize),
    ];

    for (final offset in markers) {
      canvas.drawRect(
        Rect.fromLTWH(offset.dx, offset.dy, markerSize, markerSize),
        markerPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OmrGuidePainter oldDelegate) {
    return oldDelegate.detectedCorners != detectedCorners;
  }
}
