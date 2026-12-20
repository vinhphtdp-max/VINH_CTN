import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../services/omr_engine.dart';
import '../widgets/omr_camera_overlay.dart';

class CameraScanScreen extends StatefulWidget {
  const CameraScanScreen({super.key});

  @override
  State<CameraScanScreen> createState() => _CameraScanScreenState();
}

class _CameraScanScreenState extends State<CameraScanScreen> {
  CameraController? _controller;
  bool _isTaking = false;
  bool _isFlashOn = false;
  bool _isProcessingFrame = false;
  DateTime _lastFrameTime = DateTime.fromMillisecondsSinceEpoch(0);
  List<Offset>? _smoothedCorners;
  bool _isRectLocked = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return;

    _controller = CameraController(
      cameras.first,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: Platform.isIOS
          ? ImageFormatGroup.bgra8888
          : ImageFormatGroup.yuv420,
    );

    await _controller!.initialize();
    if (!mounted) return;

    try {
      await _controller!.startImageStream(_onCameraFrame);
    } catch (e) {
      debugPrint('Không khởi động được image stream: $e');
    }

    if (mounted) {
      setState(() {});
    }
  }

  void _onCameraFrame(CameraImage image) {
    if (_isTaking || _isProcessingFrame || !mounted) return;

    final now = DateTime.now();
    if (now.difference(_lastFrameTime).inMilliseconds < 100) return;
    _lastFrameTime = now;

    _isProcessingFrame = true;
    try {
      final plane = image.planes.first;
      final size = MediaQuery.of(context).size;

      List<List<double>> normCorners = [];
      bool isLocked = false;

      if (image.format.group == ImageFormatGroup.yuv420) {
        final detected = OmrEngine.detectCornersFromYPlane(
          plane.bytes,
          image.width,
          image.height,
          plane.bytesPerRow,
        );
        if (detected != null && detected.length == 4) {
          normCorners = detected;
          isLocked = true;
        }
      } else {
        final res = OmrEngine.detectCornersFromBgra(
          plane.bytes,
          image.width,
          image.height,
          plane.bytesPerRow,
        );
        normCorners = List<List<double>>.from(res['corners'] as List);
        isLocked = res['isLocked'] == true;
      }

      if (!mounted) return;

      if (normCorners.isNotEmpty) {
        final rawOffsets = normCorners
            .map((p) => Offset(p[0] * size.width, p[1] * size.height))
            .toList();

        if (_smoothedCorners == null || _smoothedCorners!.length != rawOffsets.length) {
          _smoothedCorners = rawOffsets;
        } else {
          const double alpha = 0.50;
          _smoothedCorners = List<Offset>.generate(rawOffsets.length, (i) {
            return Offset.lerp(_smoothedCorners![i], rawOffsets[i], alpha)!;
          });
        }
        _isRectLocked = isLocked;
        setState(() {});
      } else if (_smoothedCorners != null || _isRectLocked) {
        setState(() {
          _smoothedCorners = null;
          _isRectLocked = false;
        });
      }
    } catch (e) {
      debugPrint('Lỗi dò góc trực tiếp: $e');
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<void> _toggleFlash() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      final newMode = _isFlashOn ? FlashMode.off : FlashMode.torch;
      await _controller!.setFlashMode(newMode);
      if (mounted) {
        setState(() => _isFlashOn = !_isFlashOn);
      }
    } catch (e) {
      debugPrint('Không bật/tắt được đèn Flash: $e');
    }
  }

  Future<void> _takePicture() async {
    if (_controller == null || !_controller!.value.isInitialized || _isTaking) {
      return;
    }

    setState(() => _isTaking = true);
    try {
      if (_controller!.value.isStreamingImages) {
        await _controller!.stopImageStream();
      }

      final XFile file = await _controller!.takePicture();

      if (_isFlashOn) {
        await _controller!.setFlashMode(FlashMode.off);
        _isFlashOn = false;
      }

      if (mounted) {
        Navigator.pop(context, file);
      }
    } catch (e) {
      debugPrint('Lỗi khi chụp ảnh: $e');
      if (mounted) {
        setState(() => _isTaking = false);
      }
    }
  }

  @override
  void dispose() {
    if (_controller != null && _controller!.value.isInitialized) {
      if (_controller!.value.isStreamingImages) {
        _controller!.stopImageStream();
      }
      if (_isFlashOn) {
        _controller!.setFlashMode(FlashMode.off);
      }
    }
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Chạm trực tiếp vào vùng ảnh camera để chụp khi đã căn xong
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _isTaking ? null : _takePicture,
            child: (_controller != null && _controller!.value.isInitialized)
                ? CameraPreview(_controller!)
                : const Center(child: CircularProgressIndicator()),
          ),
          IgnorePointer(
            child: OmrCameraOverlay(
              detectedCorners: _smoothedCorners,
              isRectLocked: _isRectLocked,
            ),
          ),
          Positioned(
            top: 44,
            left: 16,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          Positioned(
            top: 44,
            right: 16,
            child: IconButton(
              icon: Icon(
                _isFlashOn ? Icons.flash_on : Icons.flash_off,
                color: _isFlashOn ? Colors.yellowAccent : Colors.white,
                size: 28,
              ),
              onPressed: _toggleFlash,
            ),
          ),
          Positioned(
            bottom: 36,
            left: 0,
            right: 0,
            child: Center(
              child: FloatingActionButton.large(
                onPressed: _isTaking ? null : _takePicture,
                backgroundColor: _isRectLocked ? Colors.greenAccent : Colors.white,
                child: _isTaking
                    ? const CircularProgressIndicator(color: Colors.black)
                    : const Icon(
                        Icons.camera_alt,
                        color: Colors.black,
                        size: 36,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
