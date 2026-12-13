// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/model/distribution_step_model.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/document_detail_text.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/wared/data_cell_security_wared.dart'; // ignore: unused_import

class DocumentInfoTabWared extends StatelessWidget {
  const DocumentInfoTabWared({
    super.key,
    required this.theme,
    required this.document,
    required this.ManagerLevel,
    required this.controller,
  });

  final ThemeData theme;
  final ManagerLevel;
  final DocumentModel document;
  final DocumentDetailsControllerWared controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final stackPairs = constraints.maxWidth < 680;
        final horizontalPadding = isWide ? 32.0 : 20.0;
        const topPadding = 16.0;
        const minRowGap = 20.0;
        final totalWideSlots =
            controller.inboxSource.isDirectionBranch ? 7 : 8;
        const reservedNoteSlotHeight = 28.0;

        Widget buildPair(Widget first, Widget? second, {bool alignCenter = false}) {
          if (stackPairs) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                first,
                if (second != null) ...[
                  const SizedBox(height: minRowGap),
                  second,
                ],
              ],
            );
          }
          return Row(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: alignCenter
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.baseline,
            textBaseline: alignCenter ? null : TextBaseline.alphabetic,
            children: [
              Expanded(child: first),
              const SizedBox(width: 16),
              Expanded(child: second ?? const SizedBox.shrink()),
            ],
          );
        }

        Widget buildDetailsContent({required bool stretchVertically}) {
          return Obx(() {
            final docs = controller.documents;
            final idx = controller.currentDocumentIndex.value;
            final activeDoc = (idx >= 0 && idx < docs.length)
                ? docs[idx]
                : document;
            final hasManagerDecision =
                _hasMeaningfulNotes(activeDoc.managerNotes);
            final hasDeputyOpinion =
                _hasMeaningfulNotes(activeDoc.deputyNotes);
            final parentUnit = controller.timelineSenderUnitDocId.value ==
                    document.documentId.trim()
                ? controller.timelineSenderUnit.value
                : '';
            final formattedFromDep =
                DistributionStepModel.formatFromDepWithParentUnit(
              fromDep: document.fromDep,
              parentUnit: parentUnit,
            );

            final rows = <Widget>[
              DocumentDetailText(
                theme: theme,
                title: 'جهة المكاتبة:',
                content: formattedFromDep,
                icon: Icons.account_balance,
                wrapContent: true,
              ),
              DocumentDetailText(
                theme: theme,
                title: 'الشأن:',
                content: document.documentTitle,
                icon: FontAwesomeIcons.fileLines.data,
                wrapContent: true,
              ),
              buildPair(
                DocumentDetailText(
                  icon: Icons.pin_outlined,
                  theme: theme,
                  title: "رقم المكاتبة:",
                  content: document.documentNumber,
                ),
                (document.docInNo != null && document.docInNo!.isNotEmpty)
                    ? DocumentDetailText(
                        icon: Icons.archive_outlined,
                        theme: theme,
                        title: "رقم الارشيف:",
                        content: document.docInNo!,
                      )
                    : null,
              ),
              buildPair(
                DocumentDetailText(
                  theme: theme,
                  title: 'تاريخ الورود:',
                  content: document.effectiveDocDate.split(' ')[0],
                  icon: Icons.date_range,
                ),
                DocumentDetailText(
                  theme: theme,
                  title: 'توقيت الورود:',
                  content: document.effectiveDocTime,
                  icon: Icons.access_time,
                ),
              ),
              buildPair(
                _buildBadgeDetail(
                  icon: Icons.bookmark,
                  title: 'الموضوع:',
                  badgeText: document.documentSubject.trim().isEmpty
                      ? 'غير مسجل'
                      : document.documentSubject,
                  badgeColor: Colors.blue[700]!,
                ),
                _buildBadgeDetail(
                  icon: Icons.lock,
                  title: 'السرية:',
                  badgeText: document.security == "غير مسجل"
                      ? "بدون"
                      : document.security,
                  badgeColor: _securityColor(document.security),
                ),
                alignCenter: true,
              ),
              if (!controller.inboxSource.isDirectionBranch)
                DocumentDetailText(
                  theme: theme,
                  title: 'الفرع المختص:',
                  content: document.fromDistDep,
                  icon: FontAwesomeIcons.codeMerge.data,
                  wrapContent: true,
                ),
              if (hasManagerDecision)
                DocumentDetailText(
                  theme: theme,
                  title: 'قرار القائد:',
                  content: _parseNotes(activeDoc.managerNotes),
                  icon: Icons.check_circle,
                  wrapContent: true,
                ),
              if (hasDeputyOpinion)
                DocumentDetailText(
                  theme: theme,
                  title: 'رأي النائب:',
                  content: _deputyOpinion(activeDoc.deputyNotes),
                  icon: Icons.check_circle,
                  wrapContent: true,
                ),
            ];

            // في الوضع العريض نحجز مكان «قرار القائد» و«رأي النائب» (إجمالي 8 خانات)
            // ليبقى توزيع الصفوف ثابتاً ومتساوياً دائماً، ومكانهما فارغاً عند عدم ظهورهما.
            if (stretchVertically) {
              while (rows.length < totalWideSlots) {
                rows.add(const SizedBox(height: reservedNoteSlotHeight));
              }
            }

            final spacedRows = <Widget>[
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: minRowGap),
                  child: row,
                ),
              // عنصر فارغ سفلي يجعل المسافة بعد آخر صف مساوية تماماً للمسافة بين الصفوف
              // بينما تظل المسافة أعلى «جهة المكاتبة» صغيرة ومحاذاة لبداية مسار التوزيع (16px).
              if (stretchVertically) const SizedBox.shrink(),
            ];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: stretchVertically
                  ? MainAxisAlignment.spaceBetween
                  : MainAxisAlignment.start,
              children: spacedRows,
            );
          });
        }

        final minDetailsHeight = constraints.hasBoundedHeight
            ? (constraints.maxHeight - topPadding).clamp(0.0, double.infinity)
            : 0.0;

        return SizedBox(
          width: double.infinity,
          height: constraints.hasBoundedHeight ? constraints.maxHeight : null,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              topPadding,
              horizontalPadding,
              0,
            ),
            child: minDetailsHeight > 0
                ? ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minDetailsHeight),
                    child: buildDetailsContent(stretchVertically: true),
                  )
                : buildDetailsContent(stretchVertically: false),
          ),
        );
      },
    );
  }

  Widget _buildBadgeDetail({
    required IconData icon,
    required String title,
    required String badgeText,
    required Color badgeColor,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final iconColor = isDark ? Colors.white : AppColor.primaryColor;
    final titleStyle = (theme.textTheme.titleMedium ??
            const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColor.primaryColor,
            ))
        .copyWith(height: 1.35);

    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.rtl,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: Center(
                      child: Icon(icon, size: 21, color: iconColor),
                    ),
                  ),
                ),
              ),
              TextSpan(
                text: title.trimRight(),
                style: titleStyle,
              ),
            ],
          ),
          textDirection: TextDirection.rtl,
          maxLines: 1,
          softWrap: false,
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: badgeColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              badgeText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                height: 1.3,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  bool _hasMeaningfulNotes(String? note) {
    final cleaned = _fromFirstWord(note ?? '');
    if (cleaned.isEmpty) return false;
    final lower = cleaned.toLowerCase();
    if (lower == 'null' ||
        cleaned == '0' ||
        cleaned == '0.0' ||
        cleaned == '--' ||
        cleaned == '-') {
      return false;
    }
    return true;
  }

  String _deputyOpinion(String note) {
    final cleaned = _fromFirstWord(note);
    if (cleaned.isEmpty || cleaned.toLowerCase() == 'null') {
      return 'لم يتم التأشير';
    }
    return cleaned;
  }

  String _parseNotes(String note) {
    final cleaned = _fromFirstWord(note);
    if (cleaned.isEmpty || cleaned.toLowerCase() == 'null') {
      return 'لم يتم التأشير';
    }
    if (cleaned == '0' || cleaned == '0.0') {
      return 'لم يتم التوزيع';
    }
    if (cleaned == '1' || cleaned == '1.0') {
      return 'تم تعديل التأشيرة';
    }
    return cleaned;
  }

  /// سطر واحد يبدأ من أول كلمة، من غير سطر فاضي أو newline ينزّل النص تحت البيان.
  String _fromFirstWord(String note) {
    return note
        .replaceAll('\r\n', ' ')
        .replaceAll('\n', ' ')
        .replaceAll('\r', ' ')
        .replaceAll('\u2028', ' ')
        .replaceAll('\u2029', ' ')
        .replaceAll(RegExp(r'[\u200B\u200C\u200D\u200E\u200F\uFEFF]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Color _securityColor(String security) {
    switch (security) {
      case 'عاجل':
        return Colors.red;
      case 'سري':
        return Colors.orange[500]!;
      case 'عادي':
        return Colors.green;
      default:
        return Colors.blue;
    }
  }
}
