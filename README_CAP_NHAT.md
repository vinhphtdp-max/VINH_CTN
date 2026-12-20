# Gói cập nhật hệ thống Phần mềm chấm trắc nghiệm (iOS 15.0)

## Các nội dung đã cập nhật & khắc phục
1. **Nâng cấp phiên bản iOS lên `15.0`**: Đã cập nhật `platform :ios, '15.0'` và `IPHONEOS_DEPLOYMENT_TARGET = '15.0'` trong `ios/Podfile`.
2. **Tắt Code Signing cho Pods**: Đã thêm `CODE_SIGNING_ALLOWED = 'NO'`, `CODE_SIGNING_REQUIRED = 'NO'`, `EXPANDED_CODE_SIGN_IDENTITY = ''` trong `ios/Podfile` để build `--no-codesign` trên Codemagic không bị lỗi Development Team.
3. **Sửa `pubspec.yaml`**: Bổ sung `environment: sdk: '>=3.4.0 <4.0.0'`, đầy đủ các gói (`camera`, `shared_preferences`, `file_picker`, `excel`, `path_provider`, `share_plus`) và bật lại `opencv_dart: ^1.3.0` cho bản build iOS.
4. **Sửa lỗi chuỗi trong `lib/screens/student_import_screen.dart`**: Khắc phục lỗi xuống dòng thật trong `.split('\n')` và `hintText`.
5. **Làm sạch lỗi phân tích tĩnh**: Cập nhật `analysis_options.yaml`, `test/widget_test.dart`, đổi `.withOpacity()` sang `.withValues(alpha:)` trong `lib/widgets/omr_camera_overlay.dart`.
