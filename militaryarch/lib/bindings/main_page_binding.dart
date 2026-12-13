import 'package:get/get.dart';

import '../controller/main_page_controller.dart';

class MainPageBinding extends Bindings {
  @override
  void dependencies() {
    if (Get.isRegistered<MainPageController>()) {
      Get.delete<MainPageController>(force: true);
    }
    Get.put<MainPageController>(MainPageController(), permanent: true);
  }
}

