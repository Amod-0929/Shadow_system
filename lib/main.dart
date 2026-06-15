import 'package:flutter/material.dart';
import 'package:shadow_app/pages/home_page.dart';
import 'package:shadow_app/pages/on_Boarding_page.dart';
import 'package:shadow_app/models/ShadowTheme.dart';
import 'package:shadow_app/services/local_auth_service.dart';

void main() {
  runApp(const ShadowSystemApp());
}

class ShadowSystemApp extends StatelessWidget {
  const ShadowSystemApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Skill Tree App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: const ColorScheme.dark(
          primary: ShadowTheme.accent,
          surface: ShadowTheme.surface,
        ),
        useMaterial3: true,
      ),
      home: const _AuthGate(),
    );
  }
}

/// Decides the first screen based on whether there's a signed-in user.
class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  late final Future<LocalUser?> _userFuture;

  @override
  void initState() {
    super.initState();
    _userFuture = LocalAuthService.currentUser();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LocalUser?>(
      future: _userFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: ShadowTheme.bg,
            body: Center(
              child: CircularProgressIndicator(
                valueColor:
                    AlwaysStoppedAnimation<Color>(ShadowTheme.accent),
              ),
            ),
          );
        }
        return snapshot.data != null
            ? const HomePage()
            : const OnBoardingPage();
      },
    );
  }
}
