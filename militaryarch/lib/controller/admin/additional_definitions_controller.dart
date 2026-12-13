import 'package:get/get.dart';

import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/app_settings_service.dart';

class AdditionalDefinitionsController extends GetxController {
  final AppSettingsService _settings = Get.find<AppSettingsService>();

  final RxBool isLoading = false.obs;
  final RxBool burnDistributionsOnPdf = true.obs;

  @override
  void onInit() {
    super.onInit();
    loadSettings();
  }

  Future<void> loadSettings() async {
    isLoading.value = true;
    try {
      burnDistributionsOnPdf.value =
          await _settings.shouldBurnDistributionsOnPdf(forceRefresh: true);
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> saveSettings() async {
    isLoading.value = true;
    try {
      await _settings.setBurnDistributionsOnPdf(burnDistributionsOnPdf.value);
      showStatusSnackbar(
        'تم الحفظ',
        'تم حفظ التعريفات الإضافية',
        isSuccess: true,
      );
    } catch (_) {
      showStatusSnackbar(
        'خطأ',
        'تعذّر حفظ الإعدادات',
        isSuccess: false,
      );
    } finally {
      isLoading.value = false;
    }
  }
}
