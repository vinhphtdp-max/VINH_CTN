import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../services/app_storage.dart';

class ExportResultsScreen extends StatefulWidget {
  const ExportResultsScreen({super.key});

  @override
  State<ExportResultsScreen> createState() => _ExportResultsScreenState();
}

class _ExportResultsScreenState extends State<ExportResultsScreen> {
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

  Future<void> _exportClassExcel(String className) async {
    final students = _classes[className] ?? [];
    final excel = Excel.createExcel();
    final sheet = excel[className];
    excel.delete('Sheet1');

    sheet.appendRow([
      TextCellValue('STT'),
      TextCellValue('Họ tên học sinh'),
      TextCellValue('Lớp'),
      TextCellValue('Điểm'),
    ]);

    for (final s in students) {
      sheet.appendRow([
        IntCellValue(s.stt),
        TextCellValue(s.fullName),
        TextCellValue(s.className),
        s.score != null ? DoubleCellValue(s.score!) : TextCellValue(''),
      ]);
    }

    final dir = await getTemporaryDirectory();
    final filePath = '${dir.path}/Bang_Diem_Lop_$className.xlsx';
    final fileBytes = excel.save();
    if (fileBytes == null) return;

    final file = File(filePath);
    await file.writeAsBytes(fileBytes, flush: true);
    await Share.shareXFiles([XFile(filePath)], text: 'Bảng điểm lớp $className');
  }

  @override
  Widget build(BuildContext context) {
    final classNames = _classes.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Xuất kết quả')),
      body: classNames.isEmpty
          ? const Center(child: Text('Chưa có dữ liệu bảng điểm lớp nào.'))
          : ListView.builder(
              itemCount: classNames.length,
              itemBuilder: (ctx, i) {
                final c = classNames[i];
                final total = _classes[c]!.length;
                final graded = _classes[c]!.where((s) => s.score != null).length;
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: ListTile(
                    leading: const Icon(Icons.table_chart, color: Colors.indigo),
                    title: Text('Bảng điểm lớp $c',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Đã có điểm: $graded / $total học sinh'),
                    trailing: ElevatedButton.icon(
                      onPressed: () => _exportClassExcel(c),
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text('Xuất Excel'),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
