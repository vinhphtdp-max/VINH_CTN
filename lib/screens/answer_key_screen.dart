import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../services/app_storage.dart';
import 'camera_scan_screen.dart';

class AnswerKeyScreen extends StatefulWidget {
  const AnswerKeyScreen({super.key});

  @override
  State<AnswerKeyScreen> createState() => _AnswerKeyScreenState();
}

class _AnswerKeyScreenState extends State<AnswerKeyScreen> {
  Map<String, dynamic> _answerKeys = {};

  @override
  void initState() {
    super.initState();
    _loadKeys();
  }

  Future<void> _loadKeys() async {
    final data = await AppStorage.loadAnswerKeys();
    if (mounted) setState(() => _answerKeys = data);
  }

  Future<void> _scanAnswerSheet() async {
    final XFile? picked = await Navigator.push<XFile>(
      context,
      MaterialPageRoute(builder: (_) => const CameraScanScreen()),
    );
    if (picked == null) return;

    final String detectedExamCode = await _askExamCodeDialog() ?? '';
    if (detectedExamCode.isEmpty) return;

    await AppStorage.saveAnswerKey(detectedExamCode, {
      'imagePath': picked.path,
      'updatedAt': DateTime.now().toIso8601String(),
    });

    await _loadKeys();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã lưu đáp án mã đề $detectedExamCode')),
      );
    }
  }

  Future<String?> _askExamCodeDialog() async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận mã đề'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Mã đề (4 chữ số)',
            hintText: 'Ví dụ: 0203',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final codes = _answerKeys.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Nhập đáp án')),
      body: codes.isEmpty
          ? const Center(
              child: Text('Chưa có mã đề nào. Nhấn nút bên dưới để chụp phiếu đáp án.'),
            )
          : ListView.builder(
              itemCount: codes.length,
              itemBuilder: (ctx, i) {
                final code = codes[i];
                return ListTile(
                  leading: const Icon(Icons.qr_code_2, color: Colors.blue),
                  title: Text('Mã đề: $code',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Đã lưu trong dữ liệu phần mềm'),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scanAnswerSheet,
        icon: const Icon(Icons.camera_alt),
        label: const Text('Chụp phiếu đáp án'),
      ),
    );
  }
}
