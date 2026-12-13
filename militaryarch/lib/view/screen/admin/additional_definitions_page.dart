import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/admin/additional_definitions_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/common/page_heading.dart';
import 'package:newmsdcarcheive/view/widgets/login/login_button.dart';

class AdditionalDefinitionsPage extends StatelessWidget {
  const AdditionalDefinitionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(AdditionalDefinitionsController());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Obx(() {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PageHeading(
                  icon: Icons.tune,
                  title: 'تعريفات إضافية',
                  subtitle: 'تعريفات تُستخدم داخل التطبيق',
                ),
                const SizedBox(height: 24),
                Container(
                  width: Get.width * 0.55,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withOpacity(0.05)
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? Colors.white12
                          : AppColor.primaryColor.withOpacity(0.15),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: controller.burnDistributionsOnPdf.value,
                        onChanged: controller.isLoading.value
                            ? null
                            : (value) {
                                controller.burnDistributionsOnPdf.value =
                                    value ?? true;
                              },
                        title: const Text(
                          'تحريق التوزيعات على PDF',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'عند التفعيل: تُرسم التوزيعات على ملف المكاتبة عند الحفظ.\n'
                          'عند الإيقاف: تُحفظ التوزيعات في النظام فقط دون تحريقها على PDF.',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 180,
                  child: LoginButton(
                    text: controller.isLoading.value ? 'جاري الحفظ...' : 'حفظ',
                    onPressed: controller.isLoading.value
                        ? () {}
                        : controller.saveSettings,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}
