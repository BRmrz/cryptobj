import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui/app_theme.dart';
import 'ui/screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const CryptobjApp());
}

class CryptobjApp extends StatelessWidget {
  const CryptobjApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cryptobj',
      debugShowCheckedModeBanner: false,
      theme: CryptobjTheme.dark(),
      home: const HomeScreen(),
    );
  }
}