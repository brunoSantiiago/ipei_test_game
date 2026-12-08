import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'core/di/app_di.dart';
import 'ui/pages/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  final di = AppDi.create();
  runApp(MyApp(di: di));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, required this.di});

  final AppDi di;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void dispose() {
    widget.di.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Playzulo PoC',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: HomePage(
        playGamePort: widget.di.playGamePort,
        recordGameResultPort: widget.di.recordGameResultPort,
      ),
    );
  }
}
