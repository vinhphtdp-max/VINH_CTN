import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../services/app_storage.dart';
import 'camera_scan_screen.dart';

class ClassSelectScreen extends StatefulWidget {
  const ClassSelectScreen({super.key});

  @override
  State<ClassSelectScreen> createState() => _ClassSelectScreenState();
}

class _ClassSelectScreenState extends State<ClassSelectScreen> {
  Map<String, List<StudentRecord>> _classes = {};

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    final data = await AppStorage.loadClasses();
    if (mounted) setState(() => _classes = data);
  }

  Future<void> _startGradingForClass(String className) async {
    final XFile? picked = await Navigator.push<XFile>(
      context,
      MaterialPageRoute(builder: (_) => const CameraScanScreen()),
    );
    if (picked == null) return;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã chụp phiếu chấm cho lớp $className')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final classNames = _classes.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn lớp để chấm bài')),
      body: classNames.isEmpty
          ? const Center(
              child: Text('Chưa có lớp nào. Hãy vào "Nhập danh sách học sinh" trước.'),
            )
          : ListView.builder(
              itemCount: classNames.length,
              itemBuilder: (ctx, i) {
                final c = classNames[i];
                final total = _classes[c]!.length;
                final graded = _classes[c]!.where((s) => s.score != null).length;
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: ListTile(
                    leading: const Icon(Icons.camera_alt, color: Colors.deepOrange),
                    title: Text('Lớp $c',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Đã chấm: $graded / $total học sinh'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _startGradingForClass(c),
                  ),
                );
              },
            ),
    );
  }
}
