import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const ChamTn1239App());
}

class ChamTn1239App extends StatelessWidget {
  const ChamTn1239App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Phần mềm Chấm Trắc Nghiệm',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
