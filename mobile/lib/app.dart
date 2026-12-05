import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/network/api_exception.dart';
import 'features/session/session_controller.dart';
import 'ui/app_theme.dart';
import 'ui/home_shell.dart';
import 'ui/login_screen.dart';
import 'ui/privacy_cover.dart';

class SecureChatApp extends ConsumerWidget {
  const SecureChatApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    return MaterialApp(
      title: 'SecureChat',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      builder: (context, child) {
        return PrivacyCover(child: child ?? const SizedBox.shrink());
      },
      home: session.when(
        loading: () => const SplashScreen(),
        error: (error, stackTrace) => SessionErrorScreen(
          detail: error is ApiException ? error.message : null,
        ),
        data: (view) => switch (view) {
          SessionSignedOut() => const LoginScreen(),
          SessionBlocked blocked => IdentityBlockedScreen(session: blocked),
          SessionReady() => const HomeShell(),
        },
      ),
    );
  }
}
