import 'package:flutter/material.dart';

import 'screens/simulador_page.dart';

void main() => runApp(const SimuladorApp());

class SimuladorApp extends StatelessWidget {
  const SimuladorApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Simulador MonteCarlo 1M',
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xffeaf5ee),
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff006b5b))
          .copyWith(primary: const Color(0xff006555), surface: Colors.white),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
    ),
    home: const SimuladorPage(),
  );
}
