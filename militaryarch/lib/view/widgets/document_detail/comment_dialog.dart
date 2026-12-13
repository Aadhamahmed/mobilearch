import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/constant/color.dart';

void showCommentDialog({
  required String title,
  required String initialComment,
  required Function(String) onSave,
  bool isReadOnly = false,
}) {
  final TextEditingController commentController =
      TextEditingController(text: initialComment);

  final isDark = Theme.of(Get.context!).brightness == Brightness.dark;
  final surfaceColor = isDark ? const Color(0xFF1E293B) : Colors.white;
  final textColor = isDark ? Colors.white : Colors.black87;
  final fieldBgColor = isDark ? const Color(0xFF0F172A) : Colors.grey.shade50;
  final borderColor = isDark ? const Color(0xFF334155) : Colors.grey.shade300;

  Get.dialog(
    Dialog(
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 550,
            minWidth: 320,
            maxHeight: Get.height * 0.75,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColor.primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        isReadOnly
                            ? Icons.visibility_outlined
                            : Icons.assignment_outlined,
                        color: AppColor.primaryColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: isDark ? Colors.white : AppColor.primaryColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          fontFamily: "cairo",
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close,
                        color: isDark ? Colors.white60 : Colors.grey.shade500,
                        size: 20,
                      ),
                      onPressed: () => Get.back(),
                      tooltip: "إغلاق",
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Content (Flexible & Scrollable to prevent any overflow)
                Flexible(
                  child: SingleChildScrollView(
                    child: isReadOnly && initialComment.trim().isEmpty
                        ? Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              vertical: 28,
                              horizontal: 16,
                            ),
                            decoration: BoxDecoration(
                              color: fieldBgColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.assignment_late_outlined,
                                  size: 40,
                                  color: Colors.grey.shade400,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  "لا يوجد تكليف مسجل",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.grey.shade600,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: "cairo",
                                  ),
                                ),
                              ],
                            ),
                          )
                        : TextField(
                            controller: commentController,
                            readOnly: isReadOnly,
                            maxLines: 6,
                            minLines: 3,
                            autofocus: !isReadOnly,
                            decoration: InputDecoration(
                              hintText: isReadOnly
                                  ? "لا يوجد تكليف"
                                  : "أدخل نص التكليف هنا...",
                              hintStyle: TextStyle(
                                color: isDark
                                    ? Colors.white38
                                    : Colors.grey.shade400,
                                fontSize: 14,
                                fontFamily: "cairo",
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: isReadOnly
                                      ? borderColor
                                      : AppColor.primaryColor,
                                  width: isReadOnly ? 1.0 : 1.5,
                                ),
                              ),
                              filled: true,
                              fillColor: fieldBgColor,
                              contentPadding: const EdgeInsets.all(16),
                            ),
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 15,
                              color: textColor,
                              fontFamily: "cairo",
                              height: 1.4,
                            ),
                          ),
                  ),
                ),
                // Actions (only in editable mode)
                if (!isReadOnly) ...[
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Get.back(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                        ),
                        child: Text(
                          "إلغاء",
                          style: TextStyle(
                            color: isDark
                                ? Colors.white70
                                : Colors.grey.shade700,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            fontFamily: "cairo",
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () {
                          onSave(commentController.text.trim());
                          Get.back();
                        },
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text(
                          "حفظ",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            fontFamily: "cairo",
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColor.primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          elevation: 1,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
    barrierDismissible: true,
  );
}
