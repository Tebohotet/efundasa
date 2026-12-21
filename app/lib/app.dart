import 'package:flutter/material.dart';

import 'brand.dart';
import 'config/env.dart';
import 'features/auth/auth_gate.dart';
import 'features/chat/chat_pages.dart' show appMessengerKey, appNavigatorKey;

class EFundaSAApp extends StatelessWidget {
  const EFundaSAApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      scaffoldMessengerKey: appMessengerKey,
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
      // A clear corner label on the test system, so nobody enters real learners there by mistake.
      builder: (context, child) => Env.isProd || Env.useEmulators
          ? child!
          : Banner(message: 'TEST', location: BannerLocation.topEnd, child: child!),
    );
  }
}
