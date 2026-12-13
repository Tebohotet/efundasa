import 'package:flutter/material.dart';

import 'brand.dart';
import 'features/auth/auth_gate.dart';

class EFundaSAApp extends StatelessWidget {
  const EFundaSAApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'eFundaSA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Brand.blue, secondary: Brand.green),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Brand.blue, brightness: Brightness.dark),
      ),
      home: const AuthGate(),
    );
  }
}
