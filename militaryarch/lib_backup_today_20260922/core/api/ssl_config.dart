import 'dart:io';

import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_config.dart';

/// Configures TLS trust for internal servers signed by a private CA.
class SslConfig {
  SslConfig._();

  static Future<IOHttpClientAdapter> createAdapter() async {
    final securityContext = await _loadSecurityContext();

    return IOHttpClientAdapter(
      createHttpClient: () {
        final hasCa = securityContext != null;
        final client = hasCa
            ? HttpClient(context: securityContext)
            : HttpClient();

        // CA covers milplatform. VTT is a separate internal host and may
        // present a cert the archive CA does not include.
        client.badCertificateCallback = (cert, host, port) {
          if (_isVttHost(host)) return true;
          if (!hasCa) return _allowTrustedHost(cert, host, port);
          return false;
        };

        return client;
      },
    );
  }

  static Future<SecurityContext?> _loadSecurityContext() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      if (!manifest.listAssets().contains(AppConfig.caCertificateAsset)) {
        if (kDebugMode) {
          print(
            'ℹ️ [SSL] CA cert not found in bundle (${AppConfig.caCertificateAsset}). '
            'Using host trust fallback for ${AppConfig.trustedHost}.',
          );
        }
        return null;
      }

      final certData = await rootBundle.load(AppConfig.caCertificateAsset);
      if (certData.lengthInBytes == 0) {
        return null;
      }
      final context = SecurityContext(withTrustedRoots: true);
      context.setTrustedCertificatesBytes(certData.buffer.asUint8List());
      return context;
    } catch (e) {
      if (kDebugMode) {
        print(
          '⚠️ [SSL] CA cert could not be loaded: $e. '
          'Using host trust fallback for ${AppConfig.trustedHost}.',
        );
      }
      return null;
    }
  }

  static bool _allowTrustedHost(
    X509Certificate cert,
    String host,
    int port,
  ) {
    return host == AppConfig.trustedHost ||
        host.endsWith('.${AppConfig.trustedHost}') ||
        _isVttHost(host);
  }

  static bool _isVttHost(String host) {
    return host == AppConfig.vttHost || host.endsWith('.${AppConfig.vttHost}');
  }
}
