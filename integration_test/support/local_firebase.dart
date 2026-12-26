import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class LocalFirebase {
  static const projectId = 'demo-highway-help';
  static const host = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );

  static Future<void> initialize() async {
    if (kReleaseMode) {
      throw StateError('Integration tests must not use a release build.');
    }

    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'local-emulator-only',
        appId: '1:1234567890:android:abc123',
        messagingSenderId: '1234567890',
        projectId: projectId,
      ),
    );

    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    final firestore = FirebaseFirestore.instance;
    firestore.settings = const Settings(persistenceEnabled: false);
    firestore.useFirestoreEmulator(host, 8080);
  }

  static Future<String> verificationCodeFor(String phoneNumber) async {
    final client = HttpClient();
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    try {
      while (DateTime.now().isBefore(deadline)) {
        final request = await client.getUrl(
          Uri(
            scheme: 'http',
            host: host,
            port: 9099,
            path: '/emulator/v1/projects/$projectId/verificationCodes',
          ),
        );
        final response = await request.close();
        final body = await response.transform(utf8.decoder).join();
        if (response.statusCode != HttpStatus.ok) {
          throw StateError(
            'Could not read the local Auth emulator verification code '
            '(HTTP ${response.statusCode}).',
          );
        }

        final payload = jsonDecode(body) as Map<String, dynamic>;
        final codes = payload['verificationCodes'] as List<dynamic>? ?? [];
        for (final item in codes) {
          final entry = item as Map<String, dynamic>;
          if (entry['phoneNumber'] == phoneNumber && entry['code'] is String) {
            return entry['code'] as String;
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    } finally {
      client.close(force: true);
    }
    throw StateError(
      'The local Auth emulator did not issue a verification code for '
      '$phoneNumber.',
    );
  }

  static Future<void> approveMechanic(String uid) async {
    final client = HttpClient();
    try {
      final request = await client.patchUrl(
        Uri(
          scheme: 'http',
          host: host,
          port: 8080,
          path:
              '/v1/projects/$projectId/databases/(default)/documents/'
              'mechanics/$uid',
          queryParameters: const {'updateMask.fieldPaths': 'approvalStatus'},
        ),
      );
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer owner');
      request.add(
        utf8.encode(
          jsonEncode({
            'fields': {
              'approvalStatus': {'stringValue': 'approved'},
            },
          }),
        ),
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != HttpStatus.ok) {
        throw StateError(
          'Could not approve the mechanic in the local Firestore emulator '
          '(HTTP ${response.statusCode}): $body',
        );
      }
    } finally {
      client.close(force: true);
    }
  }
}
