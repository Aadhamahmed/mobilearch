import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../services/services.dart';

class LocaleController extends GetxController {
  Locale? language;
  RxBool isDarkMode = false.obs;
  MyServices myservices = Get.find();

  @override
  void onInit() {
    super.onInit();
    
    // Load stored language preference
    String? savedLang = myservices.sharedPreferences.getString("lang");
    if (savedLang != null) {
      language = Locale(savedLang);
    } else {
      language = Locale(Get.deviceLocale!.languageCode); // Use device language by default
    }
    // Load Theme Preference
    bool savedTheme = myservices.sharedPreferences.getBool("isDarkMode") ?? true;
    isDarkMode.value = savedTheme;
    Get.changeThemeMode(savedTheme ? ThemeMode.dark : ThemeMode.light);
  }

  // ✅ Fix: Change Language Function
  void changelang(String langCode) {
    language = Locale(langCode);
    myservices.sharedPreferences.setString("lang", langCode);
    Get.updateLocale(language!); // ✅ Ensure GetX updates locale
    update(); // ✅ Notify GetX to update UI
  }

  // ✅ Fix: Change Theme Function
  void changeTheme(bool darkMode) {
    isDarkMode.value = darkMode;
    myservices.sharedPreferences.setBool("isDarkMode", darkMode);
    Get.changeThemeMode(darkMode ? ThemeMode.dark : ThemeMode.light);
  }
}
