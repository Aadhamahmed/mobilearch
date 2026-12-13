import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/services.dart';

class ThemeController extends GetxController {
  static const String themeKey = 'theme_mode';

  var themeMode = ThemeMode.light.obs;

  Future<ThemeController> init() async {
    await loadThemeFromPrefs();
    return this;
  }

  Future<void> loadThemeFromPrefs() async {
    final prefs = Get.find<MyServices>().sharedPreferences;
    final saved = prefs.getString(themeKey);
    final mode = saved == 'dark' ? ThemeMode.dark : ThemeMode.light;
    themeMode.value = mode;
    Get.changeThemeMode(mode);
  }

  Future<void> _persistTheme(ThemeMode mode) async {
    await Get.find<MyServices>().sharedPreferences.setString(
          themeKey,
          mode == ThemeMode.dark ? 'dark' : 'light',
        );
  }

  void setLightMode() {
    if (themeMode.value == ThemeMode.light) return;
    themeMode.value = ThemeMode.light;
    Get.changeThemeMode(ThemeMode.light);
    _persistTheme(ThemeMode.light);
    showStatusSnackbar(
      'المظهر',
      'تم تفعيل الوضع الفاتح',
      isSuccess: true,
      isBottom: true,
    );
  }

  void setDarkMode() {
    if (themeMode.value == ThemeMode.dark) return;
    themeMode.value = ThemeMode.dark;
    Get.changeThemeMode(ThemeMode.dark);
    _persistTheme(ThemeMode.dark);
    showStatusSnackbar(
      'المظهر',
      'تم تفعيل الوضع الداكن',
      isSuccess: true,
      isBottom: true,
    );
  }
}
