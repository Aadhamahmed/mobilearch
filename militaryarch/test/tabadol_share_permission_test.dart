import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tabadol_share_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('TabadolShareHelper.isAllowedUsername', () {
    test('allows exact uppercase MSM', () {
      expect(TabadolShareHelper.isAllowedUsername('MSM'), isTrue);
    });

    test('allows uppercase MSM with surrounding whitespace', () {
      expect(TabadolShareHelper.isAllowedUsername('  MSM  '), isTrue);
    });

    test('rejects lowercase and mixed-case variants of MSM', () {
      expect(TabadolShareHelper.isAllowedUsername('msm'), isFalse);
      expect(TabadolShareHelper.isAllowedUsername('Msm'), isFalse);
      expect(TabadolShareHelper.isAllowedUsername('mSM'), isFalse);
      expect(TabadolShareHelper.isAllowedUsername('MSm'), isFalse);
    });

    test('rejects other usernames, empty strings, and null', () {
      expect(TabadolShareHelper.isAllowedUsername('admin'), isFalse);
      expect(TabadolShareHelper.isAllowedUsername('com'), isFalse);
      expect(TabadolShareHelper.isAllowedUsername('MSM1'), isFalse);
      expect(TabadolShareHelper.isAllowedUsername(''), isFalse);
      expect(TabadolShareHelper.isAllowedUsername('   '), isFalse);
      expect(TabadolShareHelper.isAllowedUsername(null), isFalse);
    });
  });

  group('TabadolShareHelper.isAllowedForCurrentUser', () {
    test('returns true when user_data contains uppercase MSM', () async {
      SharedPreferences.setMockInitialValues({
        'user_data': jsonEncode({'username': 'MSM', 'role': 3}),
      });
      final prefs = await SharedPreferences.getInstance();

      expect(
        TabadolShareHelper.isAllowedForCurrentUser(prefs: prefs),
        isTrue,
      );
    });

    test('returns false when user_data contains lowercase msm', () async {
      SharedPreferences.setMockInitialValues({
        'user_data': jsonEncode({'username': 'msm', 'role': 3}),
      });
      final prefs = await SharedPreferences.getInstance();

      expect(
        TabadolShareHelper.isAllowedForCurrentUser(prefs: prefs),
        isFalse,
      );
    });

    test(
      'prefers active user_data over stale login_user (offline user switch)',
      () async {
        SharedPreferences.setMockInitialValues({
          'user_data': jsonEncode({'username': 'other_user', 'role': 3}),
          'login_user': jsonEncode({'username': 'MSM', 'role': 3}),
        });
        final prefs = await SharedPreferences.getInstance();

        expect(
          TabadolShareHelper.isAllowedForCurrentUser(prefs: prefs),
          isFalse,
        );
      },
    );

    test('falls back to login_user when user_data is absent', () async {
      SharedPreferences.setMockInitialValues({
        'login_user': jsonEncode({'username': 'MSM', 'role': 3}),
      });
      final prefs = await SharedPreferences.getInstance();

      expect(
        TabadolShareHelper.isAllowedForCurrentUser(prefs: prefs),
        isTrue,
      );
    });

    test('supports uppercase JSON keys USERNAME and USER_NAME', () async {
      SharedPreferences.setMockInitialValues({
        'user_data': jsonEncode({'USER_NAME': 'MSM'}),
      });
      final prefs = await SharedPreferences.getInstance();

      expect(
        TabadolShareHelper.isAllowedForCurrentUser(prefs: prefs),
        isTrue,
      );
    });

    test(
      'ignores standalone remember-me username key when no active session exists',
      () async {
        SharedPreferences.setMockInitialValues({
          'username': 'MSM',
        });
        final prefs = await SharedPreferences.getInstance();

        expect(
          TabadolShareHelper.isAllowedForCurrentUser(prefs: prefs),
          isFalse,
        );
      },
    );

    test(
      'handles malformed user_data JSON safely and falls back to login_user',
      () async {
        SharedPreferences.setMockInitialValues({
          'user_data': '{broken json',
          'login_user': jsonEncode({'username': 'MSM'}),
        });
        final prefs = await SharedPreferences.getInstance();

        expect(
          TabadolShareHelper.isAllowedForCurrentUser(prefs: prefs),
          isTrue,
        );
      },
    );

    test('returns false safely when prefs omitted and MyServices not registered', () {
      expect(TabadolShareHelper.isAllowedForCurrentUser(), isFalse);
    });
  });
}
