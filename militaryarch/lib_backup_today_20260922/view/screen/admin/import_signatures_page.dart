import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class ImportSignaturesPage extends StatelessWidget {
  ImportSignaturesPage({super.key});

  final ImportSignaturesController controller =
      Get.find<ImportSignaturesController>();

  void _showDeleteDialog(BuildContext context,
      ImportSignaturesController controller, String label) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;

    showDialog(
      context: context,
      builder: (context) {
        return Center(
          child: SizedBox(
            width: screenWidth > 500 ? 380 : screenWidth * 0.85,
            child: Dialog(
              backgroundColor: isDark ? const Color(0xFF002B46) : Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        size: 48,
                        color: isDark ? Colors.amber[300] : Colors.amber[800]),
                    const SizedBox(height: 16),
                    Text('تأكيد الحذف',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: isDark ? Colors.white : Colors.black,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'cairo',
                        )),
                    const SizedBox(height: 12),
                    Text(
                      'هل تريد حذف توقيع ($label) ؟',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: isDark ? Colors.white : Colors.black87,
                        fontFamily: 'cairo',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isDark
                                ? const Color(0xFF2C3E50)
                                : Colors.grey[300],
                            foregroundColor:
                                isDark ? Colors.white : Colors.black,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 12),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('إلغاء',
                              style: TextStyle(fontFamily: 'cairo')),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColor.primaryColor,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 12),
                          ),
                          onPressed: () {
                            Navigator.of(context).pop();
                            controller.removeSelectedSignature(label);
                          },
                          child: const Text('حذف',
                              style: TextStyle(fontFamily: 'cairo')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStaticSignaturesSection(
      ThemeData theme, bool isDark, ImportSignaturesController controller) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.draw_sharp, color: Colors.blue, size: 36),
            const SizedBox(width: 8),
            Text(
              'توقيعات القائد:',
              style: theme.textTheme.titleMedium?.copyWith(
                color: isDark ? Colors.white : AppColor.primaryColor,
                fontWeight: FontWeight.bold,
                fontSize: 22,
                fontFamily: 'cairo',
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Center(
          child: Obx(
            () => Wrap(
              alignment: WrapAlignment.center,
              spacing: 20,
              runSpacing: 20,
              children: [
                _buildSignatureCard(
                    "التوقيع الأسود", Colors.black, controller),
                _buildSignatureCard(
                    "التوقيع الأخضر", AppColor.pdfBurnGreen, controller),
                _buildSignatureCard(
                    "التوقيع الأزرق", const Color(0xFF3500FA), controller),
                _buildSignatureCard(
                    "التوقيع الأحمر", AppColor.pdfBurnRed, controller),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSignatureCard(
      String label, Color borderColor, ImportSignaturesController controller) {
    return GestureDetector(
      onTap: controller.isSaving.value
          ? null
          : () =>
              controller.pickImages(label, borderColor.toARGB32().toRadixString(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 160,
            height: 200,
            decoration: BoxDecoration(
              border: Border.all(color: borderColor, width: 2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Stack(
                      children: [
                        Obx(() {
                          final signature = controller.signatureMap[label];
                          return Stack(
                            children: [
                              if (signature != null &&
                                  signature.signaturePath.isNotEmpty &&
                                  File(signature.signaturePath).existsSync())
                                Image.file(
                                  File(signature.signaturePath),
                                  fit: BoxFit.fill,
                                  width: double.infinity,
                                  height: double.infinity,
                                )
                              else
                                Image.asset(
                                  "assets/images/signature.png",
                                  fit: BoxFit.contain,
                                  width: double.infinity,
                                  height: double.infinity,
                                ),
                              if (signature != null &&
                                  signature.canDelete &&
                                  signature.signaturePath.isNotEmpty &&
                                  File(signature.signaturePath).existsSync())
                                Positioned(
                                  top: 8,
                                  left: 8,
                                  child: GestureDetector(
                                    onTap: () {
                                      _showDeleteDialog(
                                        Get.context!,
                                        controller,
                                        label,
                                      );
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white
                                            .withValues(alpha: 0.7),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.delete,
                                        color: Colors.red,
                                        size: 34,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(8),
                      bottomRight: Radius.circular(8),
                    ),
                  ),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(label,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'cairo')),
                      const SizedBox(width: 6),
                      Icon(Icons.circle, color: borderColor, size: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF002B46) : Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24.0,
                      vertical: 20.0,
                    ),
                    child: Column(
                      children: [
                        _buildStaticSignaturesSection(
                            theme, isDark, controller),
                        const SizedBox(height: 36),
                        const Spacer(),
                        Center(
                          child: Obx(() {
                            return SizedBox(
                              width: 360,
                              height: 48,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 24, vertical: 12),
                                  backgroundColor: controller.isSaving.value ||
                                          !controller.hasChanges.value
                                      ? Colors.grey[700]
                                      : AppColor.primaryColor,
                                ),
                                onPressed: controller.isSaving.value ||
                                        !controller.hasChanges.value
                                    ? null
                                    : controller.saveSignatures,
                                child: controller.isSaving.value
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2.5,
                                        ),
                                      )
                                    : const Text(
                                        'حفظ التوقيعات',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: 'cairo',
                                        ),
                                      ),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
