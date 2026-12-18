import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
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
    );

    await _controller!.initialize();
    if (mounted) {
      setState(() {});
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
    if (_isFlashOn && _controller != null && _controller!.value.isInitialized) {
      _controller!.setFlashMode(FlashMode.off);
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
          if (_controller != null && _controller!.value.isInitialized)
            CameraPreview(_controller!)
          else
            const Center(child: CircularProgressIndicator()),
          const IgnorePointer(
            child: OmrCameraOverlay(),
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
                backgroundColor: Colors.white,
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
