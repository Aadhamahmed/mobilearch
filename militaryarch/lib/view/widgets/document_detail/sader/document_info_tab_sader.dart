// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/database/sader_inbox_scope.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/document_detail_text.dart';

class DocumentInfoTabSader extends StatefulWidget {
  const DocumentInfoTabSader({
    super.key,
    required this.theme,
    required this.document,
    required this.controller,
    this.isArchive,
  });

  final ThemeData theme;
  final DocumentModelSader document;
  final DocumentDetailsControllerSader controller;
  final bool? isArchive;

  @override
  State<DocumentInfoTabSader> createState() => _DocumentInfoTabSaderState();
}

class _DocumentInfoTabSaderState extends State<DocumentInfoTabSader> {
  String _topLevelDisplay = 'جاري التحميل...';
  String _fromDepDisplay = '';
  late Worker _documentsWorker;

  bool get _isArchive =>
      widget.isArchive ??
      (widget.controller.inboxSource == SaderInboxSource.archive);

  @override
  void initState() {
    super.initState();
    _fromDepDisplay = widget.document.fromDep;
    getTopLevel();
    _loadFromDepName();
    _documentsWorker = ever(widget.controller.documents, (_) {
      if (mounted) {
        getTopLevel();
        _loadFromDepName();
      }
    });
  }

  @override
  void dispose() {
    _documentsWorker.dispose();
    super.dispose();
  }

  String? _currentTopLevelId() {
    if (widget.controller.documents.isEmpty) return null;
    final index = widget.controller.currentDocumentIndex.value;
    if (index < 0 || index >= widget.controller.documents.length) {
      return null;
    }
    return widget.controller.documents[index].topLevel;
  }

  Future<void> getTopLevel() async {
    final topLevelId = _currentTopLevelId();
    if (topLevelId == null || topLevelId.isEmpty || topLevelId == 'null') {
      if (mounted) {
        setState(() {
          _topLevelDisplay = 'غير محدد';
        });
      }
      return;
    }

    final topLevelDb = await SqlDb().readData(
      "SELECT off_name FROM top_levels WHERE civ_id_card_no = '$topLevelId'",
    );

    if (!mounted) return;

    if (topLevelDb.isNotEmpty) {
      final rawName = topLevelDb.first['off_name']?.toString() ?? 'غير محدد';
      setState(() {
        _topLevelDisplay = _formatTopLevelName(rawName);
      });
    } else {
      setState(() {
        _topLevelDisplay = 'غير محدد';
      });
    }
  }

  String _formatTopLevelName(String name) {
    return name.replaceFirst(RegExp(r'\s*-\s*'), ' / ').trim();
  }

  /// تنسيق وقت المكاتبة لعرض الساعة والدقيقة فقط (HH:mm) بدلاً من الثانية.
  String _formatDocumentTime(String rawTime) =>
      DocumentDateTime.formatTime(rawTime);

  Future<void> _loadFromDepName() async {
    if (!mounted || widget.controller.documents.isEmpty) return;

    final index = widget.controller.currentDocumentIndex.value;
    if (index < 0 || index >= widget.controller.documents.length) return;

    final fromDep = widget.controller.documents[index].fromDep;
    if (fromDep.isEmpty) {
      setState(() => _fromDepDisplay = 'غير محدد');
      return;
    }

    final rows = await SqlDb().readData(
      "SELECT branch_name FROM branches WHERE branch_code = '${fromDep.replaceAll("'", "''")}'",
    );

    if (!mounted) return;

    setState(() {
      _fromDepDisplay = rows.isNotEmpty
          ? rows.first['branch_name']?.toString() ?? fromDep
          : fromDep;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DocumentDetailText(
            icon: Icons.numbers,
            theme: widget.theme,
            title: "رقم المكاتبة :",
            content: widget.document.documentNumber,
          ),
          SizedBox(height: Get.height * 0.05),
          Row(
            children: [
              DocumentDetailText(
                theme: widget.theme,
                title: 'تاريخ المكاتبة :',
                content: widget.document.documentDate.split(' ')[0],
                icon: Icons.date_range,
              ),
              SizedBox(width: Get.width * 0.3),
              DocumentDetailText(
                theme: widget.theme,
                title: 'وقت المكاتبة :',
                content: _formatDocumentTime(widget.document.documentTime),
                icon: Icons.access_time,
              ),
            ],
          ),
          SizedBox(height: Get.height * 0.05),
          DocumentDetailText(
            theme: widget.theme,
            title: 'الشأن :',
            content: widget.document.documentTitle,
            icon: FontAwesomeIcons.fileLines.data,
            wrapContent: true,
          ),
          SizedBox(height: Get.height * 0.05),
          Row(
            children: [
              DocumentDetailText(
                theme: widget.theme,
                title: 'الموضوع :',
                content: widget.document.documentSubject.trim().isEmpty
                    ? 'غير مسجل'
                    : widget.document.documentSubject.trim(),
                icon: Icons.bookmark,
              ),
              SizedBox(width: Get.width * 0.3),
              DocumentDetailText(
                theme: widget.theme,
                title: 'السرية :',
                content: widget.document.security,
                icon: Icons.lock,
              ),
            ],
          ),
          SizedBox(height: Get.height * 0.05),
          DocumentDetailText(
            theme: widget.theme,
            title: 'صادر الى :',
            content: widget.document.toDep,
            icon: Icons.account_balance,
            wrapContent: true,
          ),
          SizedBox(height: Get.height * 0.05),
          Row(
            children: [
              DocumentDetailText(
                  theme: widget.theme,
                  title: 'الفرع المختص :',
                  content: _fromDepDisplay.isEmpty
                      ? widget.document.fromDep
                      : _fromDepDisplay,
                  icon: FontAwesomeIcons.codeMerge.data),
              SizedBox(width: Get.width * 0.3),
              DocumentDetailText(
                  theme: widget.theme,
                  title: 'المختص :',
                  content: widget.document.senderWithRank,
                  icon: Icons.person),
            ],
          ),
          SizedBox(height: Get.height * 0.05),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Icon(Icons.person, color: AppColor.primaryColor),
              const SizedBox(width: 8),
              AutoSizeText('موجه من :',
                  style: widget.theme.textTheme.titleMedium),
              const SizedBox(width: 8),
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: AutoSizeText(
                        widget.document.lastSenderWithRank,
                        style: widget.theme.textTheme.bodySmall!.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        maxLines: 2,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'عرض المخطط الزمني لمسار المكاتبة',
                      child: InkWell(
                        onTap: () {
                          DefaultTabController.of(context).animateTo(4);
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color:
                                AppColor.primaryColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color:
                                  AppColor.primaryColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.schedule,
                                  size: 16, color: AppColor.primaryColor),
                              const SizedBox(width: 4),
                              Text(
                                'المخطط الزمني',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColor.primaryColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!_isArchive) ...[
            SizedBox(height: Get.height * 0.05),
            SizedBox(
              width: Get.width,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      DocumentDetailText(
                        theme: widget.theme,
                        title: ' الحالة:',
                        content: "",
                        icon: FontAwesomeIcons.listCheck.data,
                      ),
                      const SizedBox(width: 12),
                      Obx(() {
                        final docs = widget.controller.documents;
                        final idx =
                            widget.controller.currentDocumentIndex.value;
                        if (docs.isEmpty || idx < 0 || idx >= docs.length) {
                          return const SizedBox.shrink();
                        }
                        final isConfirmed = docs[idx].isConfirmed;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: isConfirmed == 0
                                ? Colors.orange
                                : isConfirmed == 1
                                    ? Colors.red
                                    : Colors.green,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isConfirmed == 0
                                ? 'منتظر التصديق'
                                : isConfirmed == 1
                                    ? 'لم يتم التصديق'
                                    : 'تم التصديق',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                  SizedBox(width: Get.width * 0.3),
                  Obx(
                    () {
                      final docs = widget.controller.documents;
                      final idx = widget.controller.currentDocumentIndex.value;
                      if (docs.isEmpty || idx < 0 || idx >= docs.length) {
                        return const SizedBox.shrink();
                      }
                      final doc = docs[idx];
                      if (doc.isConfirmed != 2) {
                        return const SizedBox.shrink();
                      }

                      final topLevelId = doc.topLevel;
                      final hasTopLevel = topLevelId != null &&
                          topLevelId.isNotEmpty &&
                          topLevelId != 'null';

                      return Row(
                        children: [
                          Text(
                            ' المستوى الأعلى:',
                            style: widget.theme.textTheme.bodySmall!.copyWith(
                                fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: hasTopLevel ? Colors.green : Colors.orange,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _topLevelDisplay,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: Get.height * 0.05),
        ],
      ),
    );
  }
}
