import 'package:flutter/material.dart';
import 'answer_key_screen.dart';
import 'student_import_screen.dart';
import 'class_select_screen.dart';
import 'export_results_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Phần mềm Chấm Trắc Nghiệm'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListView(
          children: [
            _buildMenuCard(
              context,
              icon: Icons.fact_check_outlined,
              color: Colors.blue,
              title: 'Nhập đáp án',
              subtitle: 'Nhập thủ công đáp án hoặc Chụp ảnh phiếu có đáp án',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AnswerKeyScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _buildMenuCard(
              context,
              icon: Icons.group_add_outlined,
              color: Colors.teal,
              title: 'Nhập danh sách học sinh',
              subtitle: 'Để xuất bảng điểm',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const StudentImportScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _buildMenuCard(
              context,
              icon: Icons.camera_alt_outlined,
              color: Colors.deepOrange,
              title: 'Chấm bài',
              subtitle: 'Chụp hình phiếu trả lời để chấm',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ClassSelectScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _buildMenuCard(
              context,
              icon: Icons.file_download_outlined,
              color: Colors.indigo,
              title: 'Xuất kết quả',
              subtitle: 'Xuất bảng điểm của các lớp',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ExportResultsScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        leading: CircleAvatar(
          radius: 26,
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(icon, color: color, size: 28),
        ),
        title: Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            subtitle,
            style: const TextStyle(fontSize: 14, color: Colors.black54),
          ),
        ),
        trailing: const Icon(Icons.chevron_right, size: 28),
        onTap: onTap,
      ),
    );
  }
}
