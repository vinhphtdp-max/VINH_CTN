# Gói cập nhật hệ thống Chấm Trắc Nghiệm 1239 (Flutter)

## Cách sử dụng
1. Giải nén file `.zip` này và chép đè các thư mục `lib/`, `test/` và file `analysis_options.yaml` vào dự án Flutter hiện tại (`D:\VINH_CTN`).
2. Mở `pubspec_dependencies_snippet.yaml`, chép các gói trong `dependencies:` vào file `pubspec.yaml` của dự án.
3. Chạy lệnh:
   - `flutter pub get`
   - `flutter analyze`
4. Kết nối hàm chấm OMR/OpenCV hiện có của bạn vào `lib/screens/answer_key_screen.dart` và `lib/screens/class_select_screen.dart`.
5. Đẩy code lên GitHub và build lại bản **Release** trên Codemagic.
