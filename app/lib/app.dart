import 'package:flutter/material.dart';

import 'features/auth/auth_gate.dart';

/// eFundaSA brand blue (from the original logo colours).
const brandBlue = Color(0xFF0098D1);

class EFundaSAApp extends StatelessWidget {
  const EFundaSAApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'eFundaSA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: brandBlue),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: brandBlue, brightness: Brightness.dark),
      ),
      home: const AuthGate(),
    );
  }
}
