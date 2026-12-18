import 'package:flutter/material.dart';

class OmrCameraOverlay extends StatelessWidget {
  final String guideText;

  const OmrCameraOverlay({
    super.key,
    this.guideText = 'Căn 4 ô vuông đen của phiếu vào 4 góc khung',
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _OmrGuidePainter(),
          ),
        ),
        Positioned(
          top: 48,
          left: 20,
          right: 20,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              guideText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _OmrGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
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
      ..color = Colors.greenAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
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
      ..color = Colors.greenAccent.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
