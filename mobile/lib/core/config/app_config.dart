import 'dart:io';

import 'package:flutter/foundation.dart';

class AppInfo {
  static const version = '1.0.0';
}

class AppConfig {
  static const baseUrl = String.fromEnvironment(
    'SECURECHAT_BASE_URL',
    defaultValue: 'https://localhost:7077',
  );

  /// Public development certificate, supplied by path at debug launch.
  /// Release builds ignore this value so a dev CA cannot be enabled in release.
  static const devCertPath = String.fromEnvironment('SECURECHAT_DEV_CERT');

  static SecurityContext? debugSecurityContext() {
    if (!kDebugMode || devCertPath.isEmpty) {
      return null;
    }
    final file = File(devCertPath);
    if (!file.existsSync()) {
      throw StateError(
        'SECURECHAT_DEV_CERT does not point to a readable certificate file.',
      );
    }
    final context = SecurityContext(withTrustedRoots: true);
    context.setTrustedCertificatesBytes(file.readAsBytesSync());
    return context;
  }
}
