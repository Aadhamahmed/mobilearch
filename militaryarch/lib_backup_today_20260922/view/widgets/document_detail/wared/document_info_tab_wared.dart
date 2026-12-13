// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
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
    return Container(
      padding: const EdgeInsets.all(20),
      width: Get.width,
      height: Get.height * 0.4,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              SizedBox(
                width: Get.width * 0.25,
                child: DocumentDetailText(
                  icon: Icons.numbers,
                  theme: theme,
                  title: "رقم المكاتبة: ",
                  content: document.documentNumber,
                ),
              ),
              SizedBox(width: Get.width * 0.15),
              if (document.docInNo != null && document.docInNo!.isNotEmpty)
                SizedBox(
                  child: DocumentDetailText(
                    icon: Icons.tag,
                    theme: theme,
                    title: "رقم الارشيف: ",
                    content: document.docInNo!,
                  ),
                ),
            ],
          ),
          SizedBox(height: Get.height * 0.05),
          DocumentDetailText(
              theme: theme,
              title: 'جهة المكاتبة:',
              content: document.fromDep,
              icon: Icons.account_balance),
          SizedBox(height: Get.height * 0.05),
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              SizedBox(
                width: Get.width * 0.25,
                child: DocumentDetailText(
                  theme: theme,
                  title: 'تاريخ المكاتبة:',
                  content: document.documentDate.split(' ')[0],
                  icon: Icons.date_range,
                ),
              ),
              SizedBox(width: Get.width * 0.15),
              DocumentDetailText(
                  theme: theme,
                  title: 'وقت المكاتبة:',
                  content: document.documentTime,
                  icon: Icons.access_time),
            ],
          ),
          SizedBox(height: Get.height * 0.05),
          SizedBox(
            width: Get.width,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(FontAwesomeIcons.fileLines.data,
                    color: AppColor.primaryColor),
                const SizedBox(width: 8),
                Flexible(
                  child: AutoSizeText("الشأن:",
                      style: theme.textTheme.titleMedium),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 10,
                  child: AutoSizeText(
                    document.documentTitle,
                    style: theme.textTheme.bodySmall!
                        .copyWith(fontWeight: FontWeight.bold, fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    maxLines: 2,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: Get.height * 0.05),
          DocumentDetailText(
              theme: theme,
              title: 'الفرع المختص:',
              content: document.fromDistDep,
              icon: FontAwesomeIcons.codeMerge.data),
          SizedBox(height: Get.height * 0.05),
          Row(
            children: [
              SizedBox(
                width: Get.width * 0.25,
                child: Row(
                  children: [
                    const Icon(Icons.bookmark, color: AppColor.primaryColor),
                    const SizedBox(width: 8),
                    Text('الموضوع:', style: theme.textTheme.titleMedium),
                    const SizedBox(
                      width: 15,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blue[700],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        document.documentSubject.trim().isEmpty
                            ? 'غير مسجل'
                            : document.documentSubject,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Container(
                    //   width: 30,
                    //   height: 30,
                    //   decoration: BoxDecoration(
                    //     shape: BoxShape.circle,
                    //     border: Border.all(color: Colors.blue.shade900, width: 2),
                    //   ),
                    //   child: Center(
                    //     child: Icon(
                    //       Icons.add,
                    //       size: 20,
                    //       color: Colors.blue.shade900,
                    //     ),
                    //   ),
                    // )
                  ],
                ),
              ),
              SizedBox(width: Get.width * 0.15),
              Row(
                children: [
                  Icon(
                    Icons.lock,
                    color: theme.brightness == Brightness.dark
                        ? Colors.white
                        : AppColor.primaryColor,
                  ),
                  const SizedBox(width: 8),
                  AutoSizeText('السرية:', style: theme.textTheme.titleMedium),
                  const SizedBox(width: 8),
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                          color: _securityColor(document.security),
                          shape: BoxShape.rectangle,
                          borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        document.security == "غير مسجل"
                            ? "بدون"
                            : document.security,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      )),
                ],
              ),
            ],
          ),
          if (ManagerLevel == "2") ...[
            SizedBox(height: Get.height * 0.05),
            Row(
              children: [
                SizedBox(
                  width: Get.width * 0.25,
                  child: DocumentDetailText(
                    theme: theme,
                    title: 'قرار القائد:',
                    content: _parseNotes(document.managerNotes),
                    icon: Icons.check_circle,
                  ),
                ),
                SizedBox(width: Get.width * 0.15),
                DocumentDetailText(
                    theme: theme,
                    title: 'توزيع القائد:',
                    content: _parseNotes(document.managerFlag),
                    icon: Icons.fact_check),
              ],
            ),
          ],
          if (ManagerLevel == "1" &&
              _hasMeaningfulNotes(document.deputyNotes)) ...[
            SizedBox(height: Get.height * 0.05),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: Get.width * 0.25,
                child: DocumentDetailText(
                  theme: theme,
                  title: 'قرار النائب:',
                  content: _parseNotes(document.deputyNotes),
                  icon: Icons.check_circle,
                ),
              ),
            ),
          ],
          SizedBox(height: Get.height * 0.05),
        ],
      ),
    );
  }

  bool _hasMeaningfulNotes(String? note) {
    final value = (note ?? '').trim();
    if (value.isEmpty) return false;
    if (value.toLowerCase() == 'null') return false;
    return true;
  }

  _parseNotes(String note) {
    if (note == "null") {
      return "لم يتم التأشير";
    } else if (note == '0.0') {
      return "لم يتم التوزيع";
    }
    return note.replaceAll('\n', '\t');
  }

  _securityColor(String security) {
    switch (security) {
      case 'عاجل':
        return Colors.red;
      case 'سري':
        return Colors.orange[500];
      case 'عادي':
        return Colors.green;
      default:
        return Colors.blue;
    }
  }
}
