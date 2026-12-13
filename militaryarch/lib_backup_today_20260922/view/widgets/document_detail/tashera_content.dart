// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tashera_table.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/search_bar_tashera.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/document_action_dialog_style.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/view/widgets/voice_to_text_button.dart';

class TasheraContent extends StatelessWidget {
  const TasheraContent({
    super.key,
    required this.controller,
    required TextEditingController searchController,
    required this.height,
    required this.width,
  }) : _searchController = searchController;

  final DocumentDetailsControllerWared controller;
  final TextEditingController _searchController;
  final double height;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
          Obx(
            () => Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SearchBarTashera(
                    controller: controller,
                    searchController: _searchController),
                controller.selectedTasherat.isNotEmpty
                    ? ElevatedButton(
                        onPressed: () {
                          // controller.saveTasherat();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF195A8C),
                          padding: const EdgeInsets.symmetric(
                              vertical: 10, horizontal: 20),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                        ),
                        child: const Row(
                          children: [
                            AutoSizeText(
                              "حفظ",
                              style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'Cairo'),
                              maxLines: 1,
                              minFontSize: 5,
                            ),
                            SizedBox(width: 8),
                            Icon(
                              Icons.save,
                              color: Colors.white,
                              size: 20,
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
                ElevatedButton.icon(
                  onPressed: () {
                    showTasheratDialog(context, controller);
                  },
                  style: ElevatedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: const Color(0xFF195A8C),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(
                    'إضافة تأشيرة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TasheraTable(
                height: height, width: width, controller: controller),
          )
        ]),
      ),
    );
  }

  void showTasheratDialog(
      BuildContext context, DocumentDetailsControllerWared controller) {
    final TextEditingController newTasheratController = TextEditingController();
    final style = DocumentActionDialogStyle.of(context);

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: style.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: Get.width * 0.4,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.note_alt, color: style.accent, size: 24),
                      const SizedBox(width: 8),
                      Text(
                        'إضافة تأشيرة جديدة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold,
                          color: style.primaryText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: newTasheratController,
                          maxLines: 3,
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            color: style.primaryText,
                          ),
                          decoration: InputDecoration(
                            labelText: 'نص التأشيرة',
                            hintText: 'أدخل نص التأشيرة هنا',
                            labelStyle: TextStyle(
                              fontFamily: 'Cairo',
                              color: style.accent,
                            ),
                            hintStyle: TextStyle(
                              fontFamily: 'Cairo',
                              color: style.secondaryText,
                            ),
                            filled: true,
                            fillColor: style.subtleFill,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: style.borderColor),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: style.borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: style.accent),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      VoiceToTextButton(
                        showLabel: false,
                        onTranscript: (text) {
                          appendVoiceTranscript(
                              newTasheratController, text);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: Text(
                          'إلغاء',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w600,
                            color: style.secondaryText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          if (newTasheratController.text.trim().isNotEmpty) {
                            controller
                                .addTasherat(newTasheratController.text.trim());
                            Navigator.of(dialogContext).pop();
                          } else {
                            showStatusSnackbar(
                              'تنبيه',
                              'يرجى إدخال نص التأشيرة',
                              isSuccess: false,
                              isBottom: true,
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: style.accent,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: const Text(
                          'إضافة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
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
}
