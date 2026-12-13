import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

/// هل نعرض نافذة «هل تم التوقيع يدوياً؟» قبل الحفظ؟
///
/// - «حفظ وإرسال»: بتظهر لو إعداد «التذكير بالتوقيع في الوارد» مفعّل ومفيش
///   توقيع سريع معلّق، حتى لو مفيش تعديلات تانية.
/// - «إرسال للمدير»: السلوك القديم (بتظهر لو في تعديلات ومفيش توقيع معلّق).
bool shouldAskForSignature({
  required bool reminderEnabled,
  required bool isSendToManager,
  required bool hasPendingSignature,
  required bool hasUnsavedChanges,
}) {
  if (hasPendingSignature) return false;
  if (isSendToManager) return hasUnsavedChanges;
  return reminderEnabled;
}

/// Returns `true` if the user confirms manual signing, `false` on cancel.
Future<bool?> showManualSignatureConfirmDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (dialogContext) {
      return Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColor.warningColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.draw_outlined,
                    color: AppColor.warningColor,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'تنبيه',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                    color: AppColor.primaryColor,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColor.forthColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColor.primaryColor.withValues(alpha: 0.12),
                    ),
                  ),
                  child: const Text(
                    'لم يتم اضافه توقيع سريع',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      height: 1.5,
                      color: AppColor.textColor,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'هل تم التوقيع يدويا؟',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColor.primaryColor,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColor.errorColor,
                          side: const BorderSide(color: AppColor.errorColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: const Text(
                          'إلغاء',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColor.primaryColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        child: const Text(
                          'نعم، تم التوقيع',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
