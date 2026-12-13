import 'dart:convert';
import 'dart:io';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import '../database/per_handler.dart';
import '../database/db_handler.dart';

class MyServices extends GetxService {
  late SharedPreferences sharedPreferences;
  final RxBool isInitialized = false.obs;
  final RxString errorMessage = ''.obs;

  Future<MyServices> init() async {
    try {
      sharedPreferences = await SharedPreferences.getInstance();
      //تهيئة قاععدة البيانات
      final SqlDb sqlDb = SqlDb();
      await sqlDb.db;          // لتأكيد الاتصال

      // حذف قاعدة البيانات أثناء التطوير
      // await sqlDb.deleteDatabase();

      // Request permissions
      final hasPermission = await PermissionsHandler.requestPermissions();
      if (!hasPermission) {
        errorMessage.value = 'Storage permission not granted. Cannot load JSON.';
        }
      if (await saveUserCredentials(username: "admin", password: "1234", hasBiometric: false)) {
        errorMessage.value = 'user data stored succ .';
        }
      isInitialized.value = true;
      return this;
    } catch (e) {
      errorMessage.value = 'Error initializing services: $e';
      isInitialized.value = false;
      return this;
    }
  }

  Future<Map<String, dynamic>?> loadJsonFile(String filePath) async {
    try {
      errorMessage.value = '';
      final file = File(filePath);
      
      if (!await file.exists()) {
        errorMessage.value = 'File not found at: $filePath';
        return null;
      }

      final contents = await file.readAsString();
      final jsonData = json.decode(contents);
      
      if (jsonData == null) {
        errorMessage.value = 'Invalid JSON data in file';
        return null;
      }

      // Check if USERINFO.NID exists and has changed
      if (jsonData['USERINFO'] != null && jsonData['USERINFO']['NID'] != null) {
        final currentNid = jsonData['USERINFO']['NID'].toString();
        final storedNid = sharedPreferences.getString('last_nid');
        
        if (storedNid != null && storedNid != currentNid) {
          // NID has changed, reset credentials to default
          await clearUserCredentials();
          await saveUserCredentials(
            username: "admin",
            password: "1234",
            hasBiometric: false,
          );
          }
        
        // Store the current NID
        await sharedPreferences.setString('last_nid', currentNid);
      }

      return jsonData;
    } catch (e) {
      errorMessage.value = 'Error loading file: $e';
      return null;
    }
  }

  Future<bool> _requestPefrmission() async {
    try {
      final status = await Permission.storage.status;

      if (status.isGranted) {
        return true;
      }

      final result = await Permission.storage.request();

      if (result.isGranted) {
        return true;
      } else if (result.isPermanentlyDenied) {
        errorMessage.value = 'Storage permission permanently denied. Please enable in app settings.';
        await openAppSettings();
      } else {
        errorMessage.value = 'Storage permission denied';
        }

      return false;
    } catch (e) {
      errorMessage.value = 'Error requesting permission: $e';
      return false;
    }
  }

  // Helper method to check if services are ready
  bool get isReady => isInitialized.value;

  // Save user credentials and biometric status
  Future<bool> saveUserCredentials({
    required String username,
    required String password,
    required bool hasBiometric,
  }) async {
    try {
      // Check if credentials already exist
      final existingUsername = sharedPreferences.getString('username');
      if (existingUsername != null) {
        return true;
      }

      await sharedPreferences.setString('username', username);
      await sharedPreferences.setString('password', password);
      await sharedPreferences.setBool('has_biometric', hasBiometric);
      return true;
    } catch (e) {
      errorMessage.value = 'Error saving credentials: $e';
      return false;
    }
  }

  // Get user credentials and biometric status
  Map<String, dynamic> getUserCredentials() {
    try {
      final username = sharedPreferences.getString('username') ?? '';
      final password = sharedPreferences.getString('password') ?? '';
      final hasBiometric = sharedPreferences.getBool('has_biometric') ?? false;

      return {
        'username': username,
        'password': password,
        'has_biometric': hasBiometric,
      };
    } catch (e) {
      errorMessage.value = 'Error getting credentials: $e';
      return {
        'username': '',
        'password': '',
        'has_biometric': false,
      };
    }
  }

  // Clear user credentials
  Future<bool> clearUserCredentials() async {
    try {
      await sharedPreferences.remove('username');
      await sharedPreferences.remove('password');
      await sharedPreferences.remove('has_biometric');
      return true;
    } catch (e) {
      errorMessage.value = 'Error clearing credentials: $e';
      return false;
    }
  }

  // Store user data from database
  Future<void> setUserData(Map<String, dynamic> userData) async {
    try {
      await sharedPreferences.setString('user_data', json.encode(userData));
      } catch (e) {
      errorMessage.value = 'Error storing user data: $e';
      }
  }
}

Future<void> initialServices() async {
  try {
    await Get.putAsync(() => MyServices().init());
    } catch (e) {
    rethrow;
  }
}
