import 'dart:io';

import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/utils/signature_date_overlay.dart';
import 'package:newmsdcarcheive/model/signature_model.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/signature_rename_dialog.dart';

Color parseSignatureLibraryColor(String colorHex) {
  try {
    var value = colorHex;
    if (value.length == 6) {
      value = 'FF$value';
    }
    if (!value.startsWith('0x')) {
      value = '0x$value';
    }
    return AppColor.migrateLegacyInk(Color(int.parse(value)));
  } catch (_) {
    return Colors.grey;
  }
}

/// كارد توقيع موحّد — يدعم الشكل المقسم الجديد (الاسم فوق، التعديل والحذف تحت، وبتاريخ تحت).
class SignatureLibraryCard extends StatelessWidget {
  const SignatureLibraryCard({
    super.key,
    required this.signature,
    required this.width,
    required this.height,
    required this.onTap,
    this.onEdit,
    this.onDelete,
    this.isSelected = false,
    this.isDark = false,
    this.horizontalGap = 20,
    this.dateBadgeFontSize = 10,
    this.actionBadgeSize = 24,
    this.nameFontSize = 12,
    this.dotSize = 12,
    this.dateBadgeColor,
    this.selectedAccentColor,
    this.splitBottomActions,
    this.actionIconSize = 13.0,
  });

  final Signature signature;
  final double width;
  final double height;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool isSelected;
  final bool isDark;
  final double horizontalGap;
  final double dateBadgeFontSize;
  final double actionBadgeSize;
  final double nameFontSize;
  final double dotSize;
  final Color? dateBadgeColor;
  final Color? selectedAccentColor;
  final bool? splitBottomActions;
  final double actionIconSize;

  static double listTopInset({
    double dateBadgeFontSize = 10,
    double actionBadgeSize = 24,
    bool splitBottomActions = false,
  }) {
    if (splitBottomActions) return 0.0;
    final dateH = signatureWithDateBadgeHeight(fontSize: dateBadgeFontSize);
    return (dateH > actionBadgeSize ? dateH : actionBadgeSize) / 2;
  }

  @override
  Widget build(BuildContext context) {
    final color = parseSignatureLibraryColor(signature.color);
    final borderColor =
        isSelected ? (selectedAccentColor ?? AppColor.primaryColor) : color;
    // صغّر الخط على الكروت الضيقة حتى لا تخرج شارة «بتاريخ».
    final resolvedDateFont =
        width < 120 ? dateBadgeFontSize.clamp(8.0, 9.0) : dateBadgeFontSize;
    final dateBadgeH = signatureWithDateBadgeHeight(fontSize: resolvedDateFont);
    final topInset =
        dateBadgeH > actionBadgeSize ? dateBadgeH / 2 : actionBadgeSize / 2;
    final dateBadgeMaxWidth = (width - 10).clamp(36.0, width);

    final useSplitActions =
        splitBottomActions ?? (onEdit != null || onDelete != null);

    if (useSplitActions) {
      return SizedBox(
        width: width + horizontalGap * 2,
        height: height,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalGap),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: borderColor,
                    width: isSelected ? 3 : 2,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  color: isDark ? Colors.grey[850] : Colors.white,
                ),
                child: Column(
                  children: [
                    // 1. اسم التوقيع فوق
                    Container(
                      decoration: BoxDecoration(
                        color: isDark ? Colors.grey[800] : Colors.grey[200],
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(6),
                          topRight: Radius.circular(6),
                        ),
                        border: Border(
                          bottom: BorderSide(
                            color: isDark ? Colors.white12 : Colors.black12,
                            width: 1,
                          ),
                        ),
                      ),
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(
                          vertical: height < 150 ? 4 : 6, horizontal: 6),
                      child: Center(
                        child: Text(
                          signature.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: nameFontSize,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                    // 2. وسط الكارد: صورة التوقيع + كلمة بتاريخ من تحت
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              child: Image.file(
                                File(signature.signaturePath),
                                fit: BoxFit.contain,
                                width: double.infinity,
                                height: double.infinity,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.broken_image,
                                  color:
                                      isDark ? Colors.white54 : Colors.black38,
                                ),
                              ),
                            ),
                          ),
                          if (signature.withDate)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: signatureWithDateBadge(
                                backgroundColor:
                                    dateBadgeColor ?? AppColor.primaryColor,
                                fontSize: resolvedDateFont,
                                maxWidth: dateBadgeMaxWidth,
                              ),
                            ),
                        ],
                      ),
                    ),
                    // 3. أسفل الكارد: أزرار التعديل والحذف واخدين عرض الكارد ومقسومين بالنص
                    if (onEdit != null || onDelete != null)
                      Container(
                        height: height < 150 ? 28 : 34,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF222831)
                              : const Color(0xFFF3F4F6),
                          borderRadius: const BorderRadius.only(
                            bottomLeft: Radius.circular(6),
                            bottomRight: Radius.circular(6),
                          ),
                          border: Border(
                            top: BorderSide(
                              color: isDark ? Colors.white12 : Colors.black12,
                              width: 1,
                            ),
                          ),
                        ),
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: Row(
                            children: [
                              // النص على اليمين للتعديل
                              Expanded(
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: onEdit,
                                    borderRadius: const BorderRadius.only(
                                      bottomRight: Radius.circular(6),
                                    ),
                                    child: Container(
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.edit_note_rounded,
                                            size: actionIconSize,
                                            color: isDark
                                                ? Colors.blue.shade300
                                                : AppColor.primaryColor,
                                          ),
                                          const SizedBox(width: 3),
                                          Flexible(
                                            child: Text(
                                              'تعديل',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize:
                                                    height < 150 ? 11 : 12,
                                                fontWeight: FontWeight.bold,
                                                color: isDark
                                                    ? Colors.blue.shade300
                                                    : AppColor.primaryColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              // فاصل عمودي بين النصفين
                              Container(
                                width: 1,
                                height: height < 150 ? 16 : 20,
                                color: isDark ? Colors.white12 : Colors.black12,
                              ),
                              // النص على اليسار للحذف
                              Expanded(
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: (onDelete != null &&
                                            signature.canDelete)
                                        ? onDelete
                                        : null,
                                    borderRadius: const BorderRadius.only(
                                      bottomLeft: Radius.circular(6),
                                    ),
                                    child: Container(
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.delete_outline_rounded,
                                            size: actionIconSize,
                                            color: signature.canDelete
                                                ? (isDark
                                                    ? Colors.red.shade300
                                                    : Colors.red.shade700)
                                                : Colors.grey,
                                          ),
                                          const SizedBox(width: 3),
                                          Flexible(
                                            child: Text(
                                              'حذف',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize:
                                                    height < 150 ? 11 : 12,
                                                fontWeight: FontWeight.bold,
                                                color: signature.canDelete
                                                    ? (isDark
                                                        ? Colors.red.shade300
                                                        : Colors.red.shade700)
                                                    : Colors.grey,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: width + horizontalGap * 2,
      height: height + topInset,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: topInset,
            left: horizontalGap,
            right: horizontalGap,
            bottom: 0,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: borderColor,
                      width: isSelected ? 3 : 2,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    color: isDark ? Colors.grey[850] : Colors.white,
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                          child: Image.file(
                            File(signature.signaturePath),
                            fit: BoxFit.contain,
                            width: double.infinity,
                            height: double.infinity,
                            errorBuilder: (_, __, ___) => Icon(
                              Icons.broken_image,
                              color: isDark ? Colors.white54 : Colors.black38,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey[800] : Colors.grey[300],
                          borderRadius: const BorderRadius.only(
                            bottomLeft: Radius.circular(6),
                            bottomRight: Radius.circular(6),
                          ),
                        ),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Center(
                          child: Text(
                            signature.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: nameFontSize,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (signature.withDate)
            Positioned(
              top: topInset - dateBadgeH / 2,
              left: horizontalGap,
              right: horizontalGap,
              child: Center(
                child: signatureWithDateBadge(
                  backgroundColor: dateBadgeColor ?? AppColor.primaryColor,
                  fontSize: resolvedDateFont,
                  maxWidth: dateBadgeMaxWidth,
                ),
              ),
            ),
          if (onEdit != null)
            Positioned(
              top: topInset - actionBadgeSize / 2,
              right: horizontalGap - actionBadgeSize / 2,
              child: signatureEditNameButton(
                size: actionBadgeSize,
                onTap: onEdit!,
              ),
            ),
          if (onDelete != null && signature.canDelete)
            Positioned(
              top: topInset - actionBadgeSize / 2,
              left: horizontalGap - actionBadgeSize / 2,
              child: signatureDeleteCardButton(
                size: actionBadgeSize,
                onTap: onDelete!,
              ),
            ),
        ],
      ),
    );
  }
}
