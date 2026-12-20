import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../services/app_storage.dart';
import '../services/omr_engine.dart';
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

  /// Mở màn hình Nhập đáp án thủ công
  Future<void> _openManualInput() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ManualAnswerInputScreen()),
    );
    if (result == true) {
      await _loadKeys();
    }
  }

  /// Chụp phiếu đáp án -> lấy mã đề & đáp án các câu -> hiển thị bảng kiểm tra
  Future<void> _scanAnswerSheet() async {
    final XFile? picked = await Navigator.push<XFile>(
      context,
      MaterialPageRoute(builder: (_) => const CameraScanScreen()),
    );
    if (picked == null) return;

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    final scannedData = await _recognizeAnswerSheet(picked.path);
    if (!mounted) return;
    Navigator.pop(context); // Đóng loading

    if (!mounted) return;
    final bool? confirmed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AnswerKeyPreviewScreen(
          imagePath: picked.path,
          debugImagePath: scannedData['debugImagePath'] as String?,
          detectMode: scannedData['detectMode'] as String?,
          initialExamCode: scannedData['examCode'] as String,
          initialSubject: scannedData['subject'] as String,
          initialPart1: Map<String, String>.from(scannedData['part1'] as Map),
          initialPart2: Map<String, String>.from(scannedData['part2'] as Map),
          initialPart3: Map<String, String>.from(scannedData['part3'] as Map),
        ),
      ),
    );

    if (confirmed == true) {
      await _loadKeys();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã nhập đáp án vào dữ liệu để chấm bài!')),
        );
      }
    }
  }

  /// Nhận dạng Mã đề và đáp án các phần từ ảnh chụp phiếu đáp án bằng OpenCV (OmrEngine)
  Future<Map<String, dynamic>> _recognizeAnswerSheet(String imagePath) async {
    try {
      return await OmrEngine.recognizeSheet(imagePath);
    } catch (e) {
      debugPrint('Lỗi nhận diện OMR: $e');
      return {
        'examCode': '',
        'subject': 'Các môn khác',
        'part1': <String, String>{},
        'part2': <String, String>{},
        'part3': <String, String>{},
      };
    }
  }

  String _summarizeKey(dynamic item) {
    if (item is! Map) return 'Đã lưu trong dữ liệu phần mềm';
    final subject = item['subject'] ?? 'Các môn khác';
    final p1 = (item['part1'] is Map) ? (item['part1'] as Map).length : 0;
    final p2 = (item['part2'] is Map) ? (item['part2'] as Map).length : 0;
    final p3 = (item['part3'] is Map) ? (item['part3'] as Map).length : 0;
    return 'Môn: $subject  |  P1: $p1 câu  •  P2: $p2 câu  •  P3: $p3 câu';
  }

  Future<void> _deleteKey(String code) async {
    final prefsKeys = Map<String, dynamic>.from(_answerKeys);
    prefsKeys.remove(code);
    // Lưu lại bằng cách ghi đè từng mã đề hoặc hiển thị thông báo
    await AppStorage.saveAnswerKey(code, {'deleted': true});
    await _loadKeys();
  }

  @override
  Widget build(BuildContext context) {
    final codes = _answerKeys.keys
        .where((k) => !(_answerKeys[k] is Map && _answerKeys[k]['deleted'] == true))
        .toList()
      ..sort();

    return Scaffold(
      appBar: AppBar(title: const Text('Nhập đáp án')),
      body: Column(
        children: [
          // Hai nút ngang hàng: Nhập thủ công & Chụp phiếu đáp án
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _openManualInput,
                    icon: const Icon(Icons.edit_note),
                    label: const Text(
                      'Nhập thủ công',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _scanAnswerSheet,
                    icon: const Icon(Icons.camera_alt),
                    label: const Text(
                      'Chụp phiếu đáp án',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 16),
          Expanded(
            child: codes.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Chưa có mã đề nào.\nChọn "Nhập thủ công" hoặc "Chụp phiếu đáp án" ở phía trên.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54, fontSize: 15),
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: codes.length,
                    itemBuilder: (ctx, i) {
                      final code = codes[i];
                      final item = _answerKeys[code];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        child: ListTile(
                          leading: const Icon(Icons.qr_code_2,
                              color: Colors.blue, size: 32),
                          title: Text(
                            'Mã đề: $code',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(_summarizeKey(item)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            if (item is Map) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AnswerKeyPreviewScreen(
                                    imagePath: item['imagePath']?.toString(),
                                    initialExamCode: code,
                                    initialSubject:
                                        item['subject']?.toString() ??
                                            'Các môn khác',
                                    initialPart1: item['part1'] is Map
                                        ? Map<String, String>.from(
                                            (item['part1'] as Map).map(
                                                (k, v) => MapEntry(
                                                    k.toString(), v.toString())))
                                        : {},
                                    initialPart2: item['part2'] is Map
                                        ? Map<String, String>.from(
                                            (item['part2'] as Map).map(
                                                (k, v) => MapEntry(
                                                    k.toString(), v.toString())))
                                        : {},
                                    initialPart3: item['part3'] is Map
                                        ? Map<String, String>.from(
                                            (item['part3'] as Map).map(
                                                (k, v) => MapEntry(
                                                    k.toString(), v.toString())))
                                        : {},
                                    isReadOnlyPreview: false,
                                  ),
                                ),
                              ).then((_) => _loadKeys());
                            }
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Tiện ích phân tích & kiểm tra định dạng đáp án nhập thủ công
class AnswerParser {
  /// Phần 1: 1.A, 2.B, ... (số câu . A/B/C/D)
  static Map<String, String> parsePart1(String input) {
    final result = <String, String>{};
    final regex = RegExp(r'(\d+)\s*\.\s*([A-Da-d])');
    for (final m in regex.allMatches(input)) {
      result[m.group(1)!] = m.group(2)!.toUpperCase();
    }
    return result;
  }

  /// Phần 2: 1.DSSD, 2.SDDD, ... (số câu . 4 ký tự D/S)
  static Map<String, String> parsePart2(String input) {
    final result = <String, String>{};
    final regex = RegExp(r'(\d+)\s*\.\s*([DdSsĐđ]{4})');
    for (final m in regex.allMatches(input)) {
      final raw = m
          .group(2)!
          .toUpperCase()
          .replaceAll('Đ', 'D');
      result[m.group(1)!] = raw;
    }
    return result;
  }

  /// Phần 3: 1.xxxx trong đó x là số, riêng ký tự thứ 2 có thể là số hoặc dấu "."
  /// Hỗ trợ tối đa 4 ký tự (hoặc số có dấu trừ đứng đầu nếu cần)
  static Map<String, String> parsePart3(String input) {
    final result = <String, String>{};
    final tokens = input
        .split(RegExp(r'[,;\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    final itemRegex = RegExp(r'^(\d+)\s*\.\s*([0-9][0-9\.][0-9]{0,2})$');
    for (final token in tokens) {
      final m = itemRegex.firstMatch(token);
      if (m != null) {
        result[m.group(1)!] = m.group(2)!;
      }
    }
    return result;
  }

  static List<String> validatePart3InvalidTokens(String input) {
    final invalid = <String>[];
    final tokens = input
        .split(RegExp(r'[,;\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    final itemRegex = RegExp(r'^(\d+)\s*\.\s*([0-9][0-9\.][0-9]{0,2})$');
    for (final token in tokens) {
      if (!itemRegex.hasMatch(token)) {
        invalid.add(token);
      }
    }
    return invalid;
  }
}

/// Màn hình Nhập đáp án thủ công
class ManualAnswerInputScreen extends StatefulWidget {
  const ManualAnswerInputScreen({super.key});

  @override
  State<ManualAnswerInputScreen> createState() =>
      _ManualAnswerInputScreenState();
}

class _ManualAnswerInputScreenState extends State<ManualAnswerInputScreen> {
  final TextEditingController _examCodeController = TextEditingController();
  final TextEditingController _part1Controller = TextEditingController();
  final TextEditingController _part2Controller = TextEditingController();
  final TextEditingController _part3Controller = TextEditingController();

  String _selectedSubject = 'Toán'; // 'Toán' hoặc 'Các môn khác'

  @override
  void dispose() {
    _examCodeController.dispose();
    _part1Controller.dispose();
    _part2Controller.dispose();
    _part3Controller.dispose();
    super.dispose();
  }

  Future<void> _saveManualAnswerKey() async {
    final examCode = _examCodeController.text.trim();
    if (examCode.isEmpty) {
      _showMsg('Vui lòng nhập Mã đề.');
      return;
    }

    final part1Text = _part1Controller.text.trim();
    final part2Text = _part2Controller.text.trim();
    final part3Text = _part3Controller.text.trim();

    final part1 = AnswerParser.parsePart1(part1Text);
    final part2 = AnswerParser.parsePart2(part2Text);
    final invalidP3 = AnswerParser.validatePart3InvalidTokens(part3Text);

    if (invalidP3.isNotEmpty) {
      _showMsg(
          'Phần 3 sai định dạng ở mục: ${invalidP3.join(", ")}. Yêu cầu dạng 1.xxxx (x là số, ký tự thứ 2 có thể là số hoặc dấu ".").');
      return;
    }

    final part3 = AnswerParser.parsePart3(part3Text);

    if (part1.isEmpty && part2.isEmpty && part3.isEmpty) {
      _showMsg('Vui lòng nhập ít nhất một phần đáp án hợp lệ.');
      return;
    }

    await AppStorage.saveAnswerKey(examCode, {
      'source': 'manual',
      'subject': _selectedSubject,
      'part1': part1,
      'part2': part2,
      'part3': part3,
      'updatedAt': DateTime.now().toIso8601String(),
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Đã lưu đáp án mã đề $examCode (Môn: $_selectedSubject)'),
        ),
      );
      Navigator.pop(context, true);
    }
  }

  void _showMsg(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nhập đáp án thủ công')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            // 1. Mã đề
            const Text('Mã đề', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            TextField(
              controller: _examCodeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Ví dụ: 0203',
              ),
            ),
            const SizedBox(height: 16),

            // 2. Chọn môn
            const Text('Chọn môn', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Toán')),
                    selected: _selectedSubject == 'Toán',
                    onSelected: (_) =>
                        setState(() => _selectedSubject = 'Toán'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Các môn khác')),
                    selected: _selectedSubject == 'Các môn khác',
                    onSelected: (_) =>
                        setState(() => _selectedSubject = 'Các môn khác'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 3. Phần 1
            const Text('Phần 1 (Trắc nghiệm nhiều lựa chọn)',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text(
              'Nhập dạng: 1.A, 2.B, ... (1 là số câu, A là đáp án)',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _part1Controller,
              maxLines: 3,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: '1.A, 2.B, 3.C, 4.D, ...',
              ),
            ),
            const SizedBox(height: 16),

            // 4. Phần 2
            const Text('Phần 2 (Trắc nghiệm Đúng / Sai)',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text(
              'Nhập dạng: 1.DSSD, ... (1 là số câu; a=Đúng, b=Sai, c=Sai, d=Đúng)',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _part2Controller,
              maxLines: 3,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: '1.DSSD, 2.SDDD, ...',
              ),
            ),
            const SizedBox(height: 16),

            // 5. Phần 3
            const Text('Phần 3 (Trả lời ngắn)',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text(
              'Nhập dạng: 1.xxxx (x là số; riêng x thứ 2 có thể là số hoặc dấu ".")',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _part3Controller,
              maxLines: 3,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: '1.1234, 2.5.75, 3.0.25, ...',
              ),
            ),
            const SizedBox(height: 24),

            ElevatedButton.icon(
              onPressed: _saveManualAnswerKey,
              icon: const Icon(Icons.save),
              label: const Text(
                'Lưu đáp án',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bảng hiển thị đáp án sau khi chụp phiếu (hoặc xem lại mã đề) để kiểm tra trước khi lưu
class AnswerKeyPreviewScreen extends StatefulWidget {
  final String? imagePath;
  final String? debugImagePath;
  final String? detectMode;
  final String initialExamCode;
  final String initialSubject;
  final Map<String, String> initialPart1;
  final Map<String, String> initialPart2;
  final Map<String, String> initialPart3;
  final bool isReadOnlyPreview;

  const AnswerKeyPreviewScreen({
    super.key,
    this.imagePath,
    this.debugImagePath,
    this.detectMode,
    required this.initialExamCode,
    required this.initialSubject,
    required this.initialPart1,
    required this.initialPart2,
    required this.initialPart3,
    this.isReadOnlyPreview = false,
  });

  @override
  State<AnswerKeyPreviewScreen> createState() => _AnswerKeyPreviewScreenState();
}

class _AnswerKeyPreviewScreenState extends State<AnswerKeyPreviewScreen> {
  late final TextEditingController _examCodeController;
  late final TextEditingController _part1Controller;
  late final TextEditingController _part2Controller;
  late final TextEditingController _part3Controller;
  late String _subject;

  @override
  void initState() {
    super.initState();
    _examCodeController = TextEditingController(text: widget.initialExamCode);
    _subject = widget.initialSubject;
    _part1Controller = TextEditingController(
      text: _formatMap(widget.initialPart1),
    );
    _part2Controller = TextEditingController(
      text: _formatMap(widget.initialPart2),
    );
    _part3Controller = TextEditingController(
      text: _formatMap(widget.initialPart3),
    );
  }

  String _formatMap(Map<String, String> map) {
    final keys = map.keys.toList()
      ..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
    return keys.map((k) => '$k.${map[k]}').join(', ');
  }

  @override
  void dispose() {
    _examCodeController.dispose();
    _part1Controller.dispose();
    _part2Controller.dispose();
    _part3Controller.dispose();
    super.dispose();
  }

  Future<void> _confirmAndSave() async {
    final examCode = _examCodeController.text.trim();
    if (examCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng kiểm tra và nhập Mã đề.')),
      );
      return;
    }

    final invalidP3 =
        AnswerParser.validatePart3InvalidTokens(_part3Controller.text.trim());
    if (invalidP3.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                'Phần 3 sai định dạng: ${invalidP3.join(", ")} (yêu cầu dạng 1.xxxx).')),
      );
      return;
    }

    await AppStorage.saveAnswerKey(examCode, {
      'source': widget.imagePath != null ? 'camera' : 'manual',
      'imagePath': widget.imagePath,
      'subject': _subject,
      'part1': AnswerParser.parsePart1(_part1Controller.text),
      'part2': AnswerParser.parsePart2(_part2Controller.text),
      'part3': AnswerParser.parsePart3(_part3Controller.text),
      'updatedAt': DateTime.now().toIso8601String(),
    });

    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kiểm tra bảng đáp án')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
              ),
              child: const Text(
                'Hãy kiểm tra lại Mã đề và đáp án các câu hỏi được tô. Nếu cần, bạn có thể chỉnh sửa trực tiếp trước khi bấm "Đồng ý lưu để chấm bài".',
                style: TextStyle(fontSize: 13),
              ),
            ),
            const SizedBox(height: 16),
            if (widget.debugImagePath != null && File(widget.debugImagePath!).existsSync()) ...[
              Text(
                'Ảnh nắn phẳng kiểm tra (Chế độ: ${widget.detectMode ?? "auto"}):',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(widget.debugImagePath!),
                  height: 260,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _examCodeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Mã đề',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Môn: ',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Toán'),
                  selected: _subject == 'Toán',
                  onSelected: (_) => setState(() => _subject = 'Toán'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Các môn khác'),
                  selected: _subject == 'Các môn khác',
                  onSelected: (_) =>
                      setState(() => _subject = 'Các môn khác'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _part1Controller,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Phần 1 (dạng 1.A, 2.B, ...)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _part2Controller,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Phần 2 (dạng 1.DSSD, ...)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _part3Controller,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Phần 3 (dạng 1.xxxx)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Hủy / Chụp lại'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _confirmAndSave,
                    icon: const Icon(Icons.check_circle),
                    label: const Text(
                      'Đồng ý lưu để chấm bài',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
