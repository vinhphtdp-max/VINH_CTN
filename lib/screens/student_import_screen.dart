import 'dart:io';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../services/app_storage.dart';

class StudentImportScreen extends StatefulWidget {
  const StudentImportScreen({super.key});

  @override
  State<StudentImportScreen> createState() => _StudentImportScreenState();
}

class _StudentImportScreenState extends State<StudentImportScreen> {
  final TextEditingController _manualController = TextEditingController();
  Map<String, List<StudentRecord>> _classes = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final data = await AppStorage.loadClasses();
    if (mounted) setState(() => _classes = data);
  }

  Future<void> _saveManualInput() async {
    final lines = _manualController.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    if (lines.isEmpty) return;

    final updated = Map<String, List<StudentRecord>>.from(_classes);
    for (final line in lines) {
      final parts = line.split(',');
      if (parts.length < 2) continue;
      final name = parts[0].trim();
      final className = parts[1].trim();
      updated.putIfAbsent(className, () => []);
      updated[className]!.add(
        StudentRecord(
          stt: updated[className]!.length + 1,
          fullName: name,
          className: className,
          score: null,
        ),
      );
    }

    await AppStorage.saveClasses(updated);
    _manualController.clear();
    await _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã tách và lưu danh sách theo từng lớp!')),
      );
    }
  }

  Future<void> _importFromExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    if (result == null || result.files.single.path == null) return;

    final bytes = File(result.files.single.path!).readAsBytesSync();
    final excel = Excel.decodeBytes(bytes);
    final updated = Map<String, List<StudentRecord>>.from(_classes);

    for (final sheetName in excel.tables.keys) {
      final table = excel.tables[sheetName]!;
      final List<StudentRecord> students = [];
      int autoStt = 1;

      for (int r = 1; r < table.rows.length; r++) {
        final row = table.rows[r];
        if (row.length < 2) continue;
        final sttText = row[0]?.value?.toString().trim() ?? '';
        final fullName = row[1]?.value?.toString().trim() ?? '';
        if (fullName.isEmpty) continue;
        final className = (row.length > 2 && row[2]?.value != null)
            ? row[2]!.value.toString().trim()
            : sheetName;

        students.add(
          StudentRecord(
            stt: int.tryParse(sttText) ?? autoStt,
            fullName: fullName,
            className: className.isEmpty ? sheetName : className,
            score: null,
          ),
        );
        autoStt++;
      }

      if (students.isNotEmpty) {
        updated[sheetName] = students;
      }
    }

    await AppStorage.saveClasses(updated);
    await _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã nhập Excel thành công (${updated.length} lớp)!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final classNames = _classes.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Nhập danh sách học sinh')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            ElevatedButton.icon(
              onPressed: _importFromExcel,
              icon: const Icon(Icons.upload_file),
              label: const Text('Nhập từ file Excel (.xlsx)'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Cấu trúc cột: STT | Họ tên học sinh | Lớp | Điểm (để trống).\nMỗi sheet là danh sách 1 lớp, tên sheet là tên lớp.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const Divider(height: 28),
            const Text(
              'Hoặc nhập tay nhiều lớp (mỗi dòng: Họ tên, Lớp):',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _manualController,
              maxLines: 5,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Nguyễn Văn An, 12A1\nTrần Thị Bình, 12A2',
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _saveManualInput,
              child: const Text('Lưu & Tách theo từng lớp'),
            ),
            const Divider(height: 28),
            Text(
              'Danh sách lớp đã lưu (${classNames.length}):',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            ...classNames.map(
              (c) => ListTile(
                leading: const Icon(Icons.class_, color: Colors.teal),
                title: Text('Lớp $c'),
                subtitle: Text('${_classes[c]!.length} học sinh'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
