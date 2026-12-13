import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:device_info_plus/device_info_plus.dart';

class PermissionsHandler {
  /// طلب صلاحيات التخزين/الملفات فقط (مش فيديو ولا صوت).
  static Future<bool> requestPermissions() async {
    if (!Platform.isAndroid) return true;

    final sdkInt = await _getAndroidSdkVersion();
    if (sdkInt >= 33) {
      return await _requestAndroid13Permissions();
    }
    if (sdkInt >= 30) {
      return await _requestAndroid11Permissions();
    }
    return await _requestAndroid10Permissions();
  }

  static Future<int> _getAndroidSdkVersion() async {
    final androidInfo = await DeviceInfoPlugin().androidInfo;
    return androidInfo.version.sdkInt;
  }

  /// Android 13+: صور للمعرض + إدارة التخزين عند الحاجة للاستيراد/التصدير.
  static Future<bool> _requestAndroid13Permissions() async {
    final statuses = await [
      Permission.photos,
      Permission.manageExternalStorage,
    ].request();
    return statuses.values.every((status) => status.isGranted);
  }

  static Future<bool> _requestAndroid11Permissions() async {
    final statuses = await [
      Permission.storage,
      Permission.manageExternalStorage,
    ].request();
    return statuses.values.every((status) => status.isGranted);
  }

  static Future<bool> _requestAndroid10Permissions() async {
    final statuses = await [
      Permission.storage,
    ].request();
    return statuses.values.every((status) => status.isGranted);
  }

  static Future<void> checkPermanentDenial(BuildContext context) async {
    final isPermanentlyDenied = await Permission.storage.isPermanentlyDenied ||
        await Permission.manageExternalStorage.isPermanentlyDenied ||
        await Permission.photos.isPermanentlyDenied;

    if (isPermanentlyDenied && context.mounted) {
      _showSettingsDialog(context);
    }
  }

  static void _showSettingsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('صلاحيات مطلوبة'),
        content: const Text(
          'يرجى السماح بصلاحيات الملفات من الإعدادات لمتابعة العمل.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () async {
              await openAppSettings();
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('فتح الإعدادات'),
          ),
        ],
      ),
    );
  }
}
