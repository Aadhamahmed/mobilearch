import 'dart:convert';

import 'package:flutter/material.dart';

class DistributionReceiver {
  final String name;
  final String? rank;
  final String? branchName;
  final int distributionType; // 1 = أساسي (للتنفيذ), 0 = معلومية (للعلم والإحاطة)
  final String? note;
  final String? endDate;
  final bool isBranch;
  final bool isReceived;
  final String? receiveStatus;
  final bool hasActionTaken;
  final String? actionStatus;
  final String? actionDetails;
  final String? personCode;

  const DistributionReceiver({
    required this.name,
    this.rank,
    this.branchName,
    this.distributionType = 0,
    this.note,
    this.endDate,
    this.isBranch = false,
    this.isReceived = false,
    this.receiveStatus,
    this.hasActionTaken = false,
    this.actionStatus,
    this.actionDetails,
    this.personCode,
  });

  bool get isExecution => distributionType == 1;

  String get receiveStatusLabel =>
      isReceived ? 'تم الاستلام' : 'لم يتم الاستلام';

  String get actionStatusLabel =>
      (actionStatus != null && actionStatus!.trim().isNotEmpty)
          ? actionStatus!.trim()
          : (hasActionTaken ? 'تم التنفيذ' : 'لم يتم أخذ إجراء');

  DistributionReceiver copyWith({
    bool? isReceived,
    String? receiveStatus,
    bool? hasActionTaken,
    String? actionStatus,
    String? actionDetails,
    String? note,
    String? personCode,
  }) {
    return DistributionReceiver(
      name: name,
      rank: rank,
      branchName: branchName,
      distributionType: distributionType,
      note: note ?? this.note,
      endDate: endDate,
      isBranch: isBranch,
      isReceived: isReceived ?? this.isReceived,
      receiveStatus: receiveStatus ?? this.receiveStatus,
      hasActionTaken: hasActionTaken ?? this.hasActionTaken,
      actionStatus: actionStatus ?? this.actionStatus,
      actionDetails: actionDetails ?? this.actionDetails,
      personCode: personCode ?? this.personCode,
    );
  }

  String get fullNameWithRank {
    final r = (rank ?? '').trim();
    final n = name.trim();
    if (r.isNotEmpty && !n.startsWith(r)) {
      return '$r / $n';
    }
    return n;
  }
}

class DistributionStepModel {
  final int stepIndex;
  final String stepTitle;
  final String senderTitle;
  final String senderName;
  final String? senderRank;
  final String? senderPersonCode;
  final String? date;
  final String? time;
  final String? decision;
  final List<DistributionReceiver> receivers;
  final IconData icon;

  const DistributionStepModel({
    required this.stepIndex,
    required this.stepTitle,
    required this.senderTitle,
    required this.senderName,
    this.senderRank,
    this.senderPersonCode,
    this.date,
    this.time,
    this.decision,
    required this.receivers,
    this.icon = Icons.forward_to_inbox_rounded,
  });

  /// يستخرج اسم الوحدة/الجهة الأم المرسِلة من رد `get_doc_timeline`
  /// (يفضّل صف `EventOrder == 2` «إرسال / تصدير»، وإلا صف `EventOrder == 1` «إنشاء المكاتبة»).
  static String extractSenderUnitFromTimelineApi(dynamic raw) {
    final rows = _extractRows(raw);
    if (rows.isEmpty) return '';

    String exportUnit = '';
    String createUnit = '';

    for (final row in rows) {
      final orderRaw = _pickRaw(row, const [
        'EventOrder',
        'EVENT_ORDER',
        'event_order',
      ]);
      final orderNum = orderRaw is num
          ? orderRaw.toDouble()
          : double.tryParse(orderRaw?.toString().trim() ?? '');
      final eventType = _pickString(row, const [
        'EventType',
        'EVENT_TYPE',
        'event_type',
      ]);
      final actorFrom = _pickString(row, const [
        'ActorFrom',
        'ACTOR_FROM',
        'actor_from',
        'SENDER',
        'SENDER_NAME',
      ]);
      if (actorFrom.isEmpty) continue;

      if (exportUnit.isEmpty &&
          (orderNum == 2.0 || eventType.contains('تصدير'))) {
        exportUnit = actorFrom;
      } else if (createUnit.isEmpty &&
          (orderNum == 1.0 || eventType.contains('إنشاء'))) {
        createUnit = actorFrom;
      }
    }

    return exportUnit.isNotEmpty ? exportUnit : createUnit;
  }

  /// يدمج اسم الوحدة الأم مع الجهة/الفرع المرسل بصيغة «الوحدة الأم - الفرع»
  /// (مثل: «رئاسة هيئه التدريب - فرع الرماية») بدون تكرار إذا كانا متطابقين.
  static String formatFromDepWithParentUnit({
    required String fromDep,
    required String parentUnit,
  }) {
    final cleanFrom = fromDep.trim();
    final cleanParent = _cleanValue(parentUnit);
    if (cleanParent.isEmpty) return cleanFrom;

    if (cleanFrom.isEmpty ||
        cleanFrom == 'غير مسجل' ||
        cleanFrom == '-' ||
        cleanFrom == '--') {
      return cleanParent;
    }

    final normFrom = _normalizeArabicText(cleanFrom);
    final normParent = _normalizeArabicText(cleanParent);
    if (normFrom.isEmpty) return cleanParent;
    if (normParent.isEmpty) return cleanFrom;

    if (normFrom == normParent || normFrom.contains(normParent)) {
      return cleanFrom;
    }
    if (normParent.contains(normFrom)) {
      return cleanParent;
    }

    return '$cleanParent - $cleanFrom';
  }

  static String _normalizeArabicText(String raw) {
    return raw
        .trim()
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// يحوّل رد endpoint `POST api/ArchiveMobile/get_doc_timeline` إلى قائمة مراحل مسار التوزيع.
  ///
  /// عند تمرير [currentUserNid] (أو [currentUserName] كبديل عند غياب `PersonCode`)،
  /// فإن ظهور المستخدم الحالي كمستلم في المسار يعني أنه استلم المكاتبة بالفعل،
  /// فتُعرض حالته `تم الاستلام` حتى لو كان السيرفر ما زال يُرجع `لم يتم الاستلام`
  /// قبل الحفظ/التوزيع (مثل حالة الوارد حديثاً).
  static List<DistributionStepModel> parseTimelineApi(
    dynamic raw, {
    String? currentUserNid,
    String? currentUserName,
  }) {
    final rows = _extractRows(raw);
    if (rows.isEmpty) {
      debugPrint('[DOC-TIMELINE] لا توجد صفوف في الرد');
      return const [];
    }

    final normalizedCurrentUserNid = _normalizeCode(currentUserNid);
    final normalizedCurrentUserName =
        _normalizeArabicPersonName(currentUserName ?? '');

    debugPrint(
      '[DOC-TIMELINE] rows=${rows.length} columns=${rows.first.keys.toList()}',
    );
    for (var i = 0; i < rows.length; i++) {
      debugPrint('[DOC-TIMELINE] row[$i]=${rows[i]}');
    }

    // مسح أولي لرصد صفوف «إجراء متخذ» (EventOrder == 5 أو EventType == "إجراء متخذ")
    // وربطها بالمستلم عن طريق PersonCode أو ActorFrom.
    final personCodeActionTaken =
        <String, ({String status, String details, bool isPositive})>{};
    final actorActionTaken =
        <String, ({String status, String details, bool isPositive})>{};

    for (final row in rows) {
      final evType = _pickString(row, const [
        'EventType',
        'EVENT_TYPE',
        'event_type',
      ]);
      if (!_isActionTakenRow(row, evType)) continue;

      final st = _pickString(row, const [
        'Status',
        'STATUS',
        'status',
      ]);
      final details = _pickString(row, const [
        'ActionDetails',
        'ACTION_DETAILS',
        'action_details',
        'NOTES',
        'NOTE',
        'DECISION',
      ]);
      final actorFrom = _pickString(row, const [
        'ActorFrom',
        'ACTOR_FROM',
        'actor_from',
        'SENDER',
        'SENDER_NAME',
      ]);
      final personCode = _normalizeCode(_pickRaw(row, const [
        'PersonCode',
        'PERSON_CODE',
        'person_code',
      ]));

      final isPositive = !_isNegativeReceiptText(st);
      final resolvedStatus =
          st.isNotEmpty ? st : (isPositive ? 'تم التنفيذ' : 'لم يتم أخذ إجراء');
      final record = (
        status: resolvedStatus,
        details: details,
        isPositive: isPositive,
      );

      if (personCode.isNotEmpty) {
        personCodeActionTaken[personCode] = record;
      }
      if (actorFrom.isNotEmpty) {
        actorActionTaken[actorFrom] = record;
      }
    }

    final steps = <DistributionStepModel>[];

    for (final row in rows) {
      final eventType = _pickString(row, const [
        'EventType',
        'EVENT_TYPE',
        'event_type',
      ]);

      // صف «إجراء متخذ» يُربط بالمستلم في مرحلته ولا يُعرض ككارت توزيع منفصل
      if (_isActionTakenRow(row, eventType)) {
        continue;
      }

      final senderRaw = _pickString(row, const [
        'ActorFrom',
        'ACTOR_FROM',
        'actor_from',
        'SENDER',
        'SENDER_NAME',
        'FROM_NAME',
        'FROM_USER',
        'FROM_OFFICER',
        'FROM_OFF_NAME',
        'FROM_EMP_NAME',
        'FROM_PERSON',
        'FROM_PERSON_NAME',
        'FROM_DEP_NAME',
        'FROM_DEP',
        'FROM_BRANCH_NAME',
        'FROM_UNIT_NAME',
        'SENT_BY',
        'CREATED_BY',
        'OFF_NAME',
        'USER_NAME',
      ]);
      final senderRank = _pickString(row, const [
        'SENDER_RANK',
        'SENDER_RANK_NAME',
        'FROM_RANK',
        'FROM_RANK_NAME',
      ]);
      final senderName = _combineRankAndName(senderRank, senderRaw);

      final rawDate = _pickString(row, const [
        'EventDate',
        'EVENT_DATE',
        'event_date',
        'SEND_DATE',
        'SENDER_DATE',
        'DIST_DATE',
        'DISTRIBUTION_DATE',
        'TAWZE3_DATE',
        'ACTION_DATE',
        'TRANS_DATE',
        'MOVE_DATE',
        'LOG_DATE',
        'CREATED_DATE',
        'CREATION_DATE',
        'DATE',
        'RECIEVE_DATE',
        'RECEIVE_DATE',
        'DOC_DATE',
      ]);
      final rawTime = _pickString(row, const [
        'EventTime',
        'EVENT_TIME',
        'event_time',
        'SEND_TIME',
        'SENDER_TIME',
        'DIST_TIME',
        'DISTRIBUTION_TIME',
        'TAWZE3_TIME',
        'ACTION_TIME',
        'TRANS_TIME',
        'MOVE_TIME',
        'LOG_TIME',
        'CREATED_TIME',
        'TIME',
        'RECIEVE_TIME',
        'RECEIVE_TIME',
      ]);
      final parsedDt = _splitDateAndTime(rawDate, rawTime);

      final statusText = _pickString(row, const [
        'Status',
        'STATUS',
        'status',
        'RECEIVE_STATUS',
        'RECIEVE_STATUS',
      ]);
      final rowNote = _pickString(row, const [
        'ActionDetails',
        'ACTION_DETAILS',
        'action_details',
        'NOTES',
        'NOTE',
        'DISTRIBUTION_NOTE',
        'DECISION',
        'COMMENTS',
        'REMARKS',
        'TASHERA',
      ]);
      final personCode = _normalizeCode(_pickRaw(row, const [
        'PersonCode',
        'PERSON_CODE',
        'person_code',
        'TO_PERSON_CODE',
        'RECEIVER_NID',
        'NID',
      ]));
      final parentPersonCode = _normalizeCode(_pickRaw(row, const [
        'ParentPersonCode',
        'PARENT_PERSON_CODE',
        'parent_person_code',
        'FROM_PERSON_CODE',
        'SENDER_NID',
      ]));

      final distTypeRaw = _pickString(row, const [
        'MAIN_FLAG',
        'DISTRIBUTION_TYPE',
        'DIST_TYPE',
      ]);
      final distType = (distTypeRaw == '1' || distTypeRaw == '1.0') ? 1 : 0;

      final rowIsReceived = _evaluateRowReceived(
        row: row,
        statusText: statusText,
        eventType: eventType,
      );

      final rowReceivers = _extractReceivers(
        row,
        distType,
        rowNote,
        rowIsReceived: rowIsReceived,
        personCode: personCode,
        personCodeActionTaken: personCodeActionTaken,
        actorActionTaken: actorActionTaken,
        currentUserNid: normalizedCurrentUserNid,
        currentUserName: normalizedCurrentUserName,
      );

      // استبعاد خطوات إنشاء المكاتبة / تصديرها من الجهة الخارجية المرسلة (أو أي صف بدون مستلم)
      if (rowReceivers.isEmpty ||
          eventType.contains('إنشاء') ||
          eventType.contains('تصدير')) {
        continue;
      }

      if (senderName.isEmpty &&
          parsedDt.date.isEmpty &&
          parsedDt.time.isEmpty) {
        continue;
      }

      // تجميع الصفوف المتتالية لنفس المرسل وفي نفس التاريخ والوقت داخل كارت واحد (عند وجود مستلمين)
      final hasTimestamp = parsedDt.date.isNotEmpty || parsedDt.time.isNotEmpty;
      if (steps.isNotEmpty &&
          hasTimestamp &&
          senderName.isNotEmpty &&
          rowReceivers.isNotEmpty) {
        final last = steps.last;
        if (last.senderName == senderName &&
            (last.date ?? '') == parsedDt.date &&
            (last.time ?? '') == parsedDt.time &&
            last.receivers.isNotEmpty) {
          final merged = List<DistributionReceiver>.from(last.receivers);
          for (final rec in rowReceivers) {
            final existingIdx = merged.indexWhere(
              (existing) => existing.fullNameWithRank == rec.fullNameWithRank,
            );
            if (existingIdx == -1) {
              merged.add(rec);
            } else {
              final existing = merged[existingIdx];
              final combinedReceived = existing.isReceived || rec.isReceived;
              final combinedHasAction =
                  existing.hasActionTaken || rec.hasActionTaken;
              final combinedActionStatus = existing.hasActionTaken
                  ? existing.actionStatus
                  : (rec.hasActionTaken ? rec.actionStatus : existing.actionStatus);
              final combinedActionDetails =
                  (existing.actionDetails?.trim().isNotEmpty ?? false)
                      ? existing.actionDetails
                      : rec.actionDetails;
              merged[existingIdx] = existing.copyWith(
                isReceived: combinedReceived,
                receiveStatus:
                    combinedReceived ? 'تم الاستلام' : 'لم يتم الاستلام',
                hasActionTaken: combinedHasAction,
                actionStatus: combinedActionStatus,
                actionDetails: combinedActionDetails,
                personCode: (existing.personCode?.trim().isNotEmpty ?? false)
                    ? existing.personCode
                    : rec.personCode,
              );
            }
          }
          steps[steps.length - 1] = DistributionStepModel(
            stepIndex: last.stepIndex,
            stepTitle: last.stepTitle,
            senderTitle: last.senderTitle,
            senderName: last.senderName,
            senderRank: last.senderRank,
            senderPersonCode:
                (last.senderPersonCode?.trim().isNotEmpty ?? false)
                    ? last.senderPersonCode
                    : (parentPersonCode.isNotEmpty ? parentPersonCode : null),
            date: last.date,
            time: last.time,
            decision: last.decision ?? (rowNote.isNotEmpty ? rowNote : null),
            receivers: merged,
            icon: last.icon,
          );
          continue;
        }
      }

      steps.add(
        DistributionStepModel(
          stepIndex: steps.length + 1,
          stepTitle: eventType.isNotEmpty
              ? eventType
              : (steps.isEmpty ? 'التوزيع الأول' : 'إحالة وتوجيه المكاتبة'),
          senderTitle: 'تم الإرسال من',
          senderName: senderName.isNotEmpty ? senderName : '-',
          senderRank: senderRank.isNotEmpty ? senderRank : null,
          senderPersonCode:
              parentPersonCode.isNotEmpty ? parentPersonCode : null,
          date: parsedDt.date.isNotEmpty ? parsedDt.date : null,
          time: parsedDt.time.isNotEmpty ? parsedDt.time : null,
          decision: rowNote.isNotEmpty ? rowNote : null,
          receivers: rowReceivers,
          icon: Icons.alt_route_rounded,
        ),
      );
    }

    _markReceiversWhoForwardedAsReceived(steps);

    debugPrint('[DOC-TIMELINE] parsed steps=${steps.length}');
    return steps;
  }

  /// إذا ظهر مستلم بحالة «لم يتم الاستلام» ثم قام بإرسال/توجيه المكاتبة لأشخاص آخرين
  /// في مرحلة لاحقة من مسار التوزيع، فهذا يؤكد استلامه لها وتُحدَّث حالته إلى «تم الاستلام».
  static void _markReceiversWhoForwardedAsReceived(
    List<DistributionStepModel> steps,
  ) {
    for (var i = 0; i < steps.length - 1; i++) {
      final step = steps[i];
      var changed = false;
      final updatedReceivers = <DistributionReceiver>[];

      for (final rec in step.receivers) {
        if (rec.isReceived) {
          updatedReceivers.add(rec);
          continue;
        }

        final forwardedLater = _hasReceiverForwardedInLaterSteps(
          receiver: rec,
          steps: steps,
          fromStepIndex: i + 1,
        );

        if (forwardedLater) {
          changed = true;
          updatedReceivers.add(
            rec.copyWith(
              isReceived: true,
              receiveStatus: 'تم الاستلام',
            ),
          );
        } else {
          updatedReceivers.add(rec);
        }
      }

      if (changed) {
        steps[i] = DistributionStepModel(
          stepIndex: step.stepIndex,
          stepTitle: step.stepTitle,
          senderTitle: step.senderTitle,
          senderName: step.senderName,
          senderRank: step.senderRank,
          senderPersonCode: step.senderPersonCode,
          date: step.date,
          time: step.time,
          decision: step.decision,
          receivers: updatedReceivers,
          icon: step.icon,
        );
      }
    }
  }

  static bool _hasReceiverForwardedInLaterSteps({
    required DistributionReceiver receiver,
    required List<DistributionStepModel> steps,
    required int fromStepIndex,
  }) {
    final recCode = _normalizeCode(receiver.personCode);
    final recNormName = _normalizeArabicPersonName(receiver.fullNameWithRank);
    final recRawName = _normalizeArabicPersonName(receiver.name);

    for (var j = fromStepIndex; j < steps.length; j++) {
      final later = steps[j];
      if (later.receivers.isEmpty) continue;

      final senderCode = _normalizeCode(later.senderPersonCode);
      if (recCode.isNotEmpty && senderCode.isNotEmpty) {
        if (recCode == senderCode) return true;
        continue;
      }

      final senderNormName = _normalizeArabicPersonName(later.senderName);
      if (senderNormName.isEmpty) continue;
      if ((recNormName.isNotEmpty && senderNormName == recNormName) ||
          (recRawName.isNotEmpty && senderNormName == recRawName)) {
        return true;
      }
    }

    return false;
  }

  static List<DistributionReceiver> _extractReceivers(
    Map<String, dynamic> row,
    int distType,
    String rowNote, {
    required bool rowIsReceived,
    required String personCode,
    required Map<String, ({String status, String details, bool isPositive})>
        personCodeActionTaken,
    required Map<String, ({String status, String details, bool isPositive})>
        actorActionTaken,
    required String currentUserNid,
    required String currentUserName,
  }) {
    bool isLoggedInReceiver({
      required String receiverCode,
      required String receiverName,
    }) {
      if (currentUserNid.isNotEmpty && receiverCode.isNotEmpty) {
        return receiverCode == currentUserNid;
      }
      if (currentUserName.isNotEmpty && receiverCode.isEmpty) {
        final normRecName = _normalizeArabicPersonName(receiverName);
        return normRecName.isNotEmpty && normRecName == currentUserName;
      }
      return false;
    }

    ({bool hasAction, String status, String? details}) resolveActionTaken(
      String receiverName,
    ) {
      final matched = (personCode.isNotEmpty
              ? personCodeActionTaken[personCode]
              : null) ??
          actorActionTaken[receiverName];
      if (matched != null) {
        return (
          hasAction: matched.isPositive,
          status: matched.status,
          details: matched.details.isNotEmpty ? matched.details : null,
        );
      }
      return (
        hasAction: false,
        status: 'لم يتم أخذ إجراء',
        details: null,
      );
    }

    // 1. لو الرد فيه قائمة مستلمين (List) داخل الصف
    final listValue = _pickRaw(row, const [
      'RECEIVERS',
      'RECIEVERS',
      'TO_LIST',
      'RECIPIENTS',
    ]);
    if (listValue is List) {
      final results = <DistributionReceiver>[];
      for (final item in listValue) {
        if (item is String) {
          final clean = _cleanValue(item);
          if (clean.isNotEmpty) {
            final isRec = rowIsReceived ||
                isLoggedInReceiver(
                  receiverCode: personCode,
                  receiverName: clean,
                );
            final act = resolveActionTaken(clean);
            results.add(
              DistributionReceiver(
                name: clean,
                distributionType: distType,
                note: rowNote.isNotEmpty ? rowNote : null,
                isReceived: isRec,
                receiveStatus: isRec ? 'تم الاستلام' : 'لم يتم الاستلام',
                hasActionTaken: act.hasAction,
                actionStatus: act.status,
                actionDetails: act.details,
                personCode: personCode.isNotEmpty ? personCode : null,
              ),
            );
          }
        } else if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final name = _pickString(map, const [
            'RECEIVER',
            'RECIEVER',
            'RECEIVER_NAME',
            'NAME',
            'OFF_NAME',
            'TO_NAME',
            'BRANCH_NAME',
            'DEP_NAME',
          ]);
          final rank = _pickString(map, const [
            'RANK',
            'RANK_NAME',
            'RECEIVER_RANK',
            'TO_RANK',
          ]);
          final itemStatus = _pickString(map, const [
            'Status',
            'STATUS',
            'RECEIVE_STATUS',
            'RECIEVE_STATUS',
          ]);
          final itemPersonCode = _normalizeCode(_pickRaw(map, const [
            'PersonCode',
            'PERSON_CODE',
            'person_code',
            'TO_PERSON_CODE',
            'RECEIVER_NID',
            'NID',
          ]));
          if (name.isNotEmpty) {
            final effectiveCode =
                itemPersonCode.isNotEmpty ? itemPersonCode : personCode;
            final isRec = _isPositiveReceiptText(itemStatus) ||
                (!_isNegativeReceiptText(itemStatus) && rowIsReceived) ||
                isLoggedInReceiver(
                  receiverCode: effectiveCode,
                  receiverName: name,
                );
            final act = resolveActionTaken(name);
            results.add(
              DistributionReceiver(
                name: name,
                rank: rank.isNotEmpty ? rank : null,
                distributionType: distType,
                note: rowNote.isNotEmpty ? rowNote : null,
                isReceived: isRec,
                receiveStatus: isRec ? 'تم الاستلام' : 'لم يتم الاستلام',
                hasActionTaken: act.hasAction,
                actionStatus: act.status,
                actionDetails: act.details,
                personCode: effectiveCode.isNotEmpty ? effectiveCode : null,
              ),
            );
          }
        }
      }
      if (results.isNotEmpty) return results;
    }

    // 2. مستلم واحد (أو نص) داخل الصف
    final receiverName = _pickString(row, const [
      'ActorTo',
      'ACTOR_TO',
      'actor_to',
      'RECEIVER',
      'RECIEVER',
      'RECEIVER_NAME',
      'RECIEVER_NAME',
      'TO_NAME',
      'TO_USER',
      'TO_OFFICER',
      'TO_OFF_NAME',
      'TO_EMP_NAME',
      'TO_PERSON',
      'TO_PERSON_NAME',
      'TO_DEP_NAME',
      'TO_DEP',
      'TO_BRANCH_NAME',
      'TO_UNIT_NAME',
      'BRANCH_NAME',
      'DEP_NAME',
      'SENT_TO',
      'ASSIGNED_TO',
    ]);
    final receiverRank = _pickString(row, const [
      'RECEIVER_RANK',
      'RECIEVER_RANK',
      'RECEIVER_RANK_NAME',
      'TO_RANK',
      'TO_RANK_NAME',
    ]);

    if (receiverName.isEmpty) return const [];

    final isRec = rowIsReceived ||
        isLoggedInReceiver(
          receiverCode: personCode,
          receiverName: receiverName,
        );
    final act = resolveActionTaken(receiverName);

    return [
      DistributionReceiver(
        name: receiverName,
        rank: receiverRank.isNotEmpty ? receiverRank : null,
        distributionType: distType,
        note: rowNote.isNotEmpty ? rowNote : null,
        isReceived: isRec,
        receiveStatus: isRec ? 'تم الاستلام' : 'لم يتم الاستلام',
        hasActionTaken: act.hasAction,
        actionStatus: act.status,
        actionDetails: act.details,
        personCode: personCode.isNotEmpty ? personCode : null,
      ),
    ];
  }

  static bool _isActionTakenRow(Map<String, dynamic> row, String eventType) {
    final orderRaw = _pickRaw(row, const [
      'EventOrder',
      'EVENT_ORDER',
      'event_order',
    ]);
    final orderNum = orderRaw is num
        ? orderRaw.toDouble()
        : double.tryParse(orderRaw?.toString().trim() ?? '');
    if (orderNum != null && orderNum == 5.0) return true;
    return eventType.contains('إجراء متخذ') || eventType.contains('اجراء متخذ');
  }

  static String _normalizeCode(dynamic value) {
    if (value == null) return '';
    if (value is int) return value.toString();
    if (value is double) {
      if (value == value.truncateToDouble()) return value.toInt().toString();
      return value.toString();
    }
    final text = _cleanValue(value);
    if (RegExp(r'^\d+\.0$').hasMatch(text)) {
      return text.substring(0, text.length - 2);
    }
    return text;
  }

  /// يوحّد اسم الضابط العربي للمقارنة (يحذف الرتبة قبل `/` ويوحّد الألف والياء والتاء المربوطة).
  static String _normalizeArabicPersonName(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return '';
    final slashIdx = text.indexOf('/');
    if (slashIdx >= 0 && slashIdx < text.length - 1) {
      text = text.substring(slashIdx + 1).trim();
    }
    text = text
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text;
  }

  static bool _isNegativeReceiptText(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;
    return t.contains('لم يتم') ||
        t.contains('غير مستلم') ||
        t.contains('عدم') ||
        t.contains('انتظار') ||
        t == '0' ||
        t.toLowerCase() == 'false';
  }

  static bool _isPositiveReceiptText(String text) {
    final t = text.trim();
    if (t.isEmpty || _isNegativeReceiptText(t)) return false;
    return t.contains('استلام') ||
        t.contains('إستلام') ||
        t.contains('أستلام') ||
        t.contains('مستلم') ||
        t.contains('اطلاع') ||
        t.contains('إطلاع') ||
        t.contains('قراءة') ||
        t == '1' ||
        t.toLowerCase() == 'true';
  }

  static bool _evaluateRowReceived({
    required Map<String, dynamic> row,
    required String statusText,
    required String eventType,
  }) {
    if (_isNegativeReceiptText(statusText)) {
      return false;
    }
    if (_isPositiveReceiptText(statusText) ||
        _isPositiveReceiptText(eventType)) {
      return true;
    }
    final flag = _pickString(row, const [
      'IS_RECEIVED',
      'RECEIVED_FLAG',
      'RECIEVE_FLAG',
      'IS_READ',
      'READ_FLAG',
    ]);
    if (flag == '1' || flag == '1.0' || flag.toLowerCase() == 'true') {
      return true;
    }
    final recDate = _pickString(row, const [
      'RECIEVE_DATE',
      'RECEIVE_DATE',
    ]);
    if (recDate.isNotEmpty) return true;

    return false;
  }

  static List<Map<String, dynamic>> _extractRows(dynamic raw) {
    dynamic current = raw;
    if (current is String) {
      final trimmed = current.trim();
      if (trimmed.isEmpty) return const [];
      try {
        current = jsonDecode(trimmed);
      } catch (_) {
        return const [];
      }
    }

    if (current is List) {
      return current
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    if (current is Map) {
      final map = Map<String, dynamic>.from(current);
      // فك غلاف data / Data إن وُجد
      final inner = map['data'] ?? map['Data'] ?? map['DATA'];
      if (inner != null && !identical(inner, current)) {
        final fromInner = _extractRows(inner);
        if (fromInner.isNotEmpty) return fromInner;
      }

      const listKeys = [
        'tracks',
        'TRACKS',
        'Tracks',
        'TIMELINE',
        'timeline',
        'Timeline',
        'DOC_TIMELINE',
        'doc_timeline',
        'DISTRIBUTIONS',
        'distributions',
        'ROWS',
        'rows',
        'RESULT',
        'result',
        'ITEMS',
        'items',
        'LIST',
        'list',
      ];
      for (final key in listKeys) {
        final v = map[key];
        if (v is List) {
          final rows = v
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (rows.isNotEmpty) return rows;
        }
      }

      // أي أول قيمة من نوع List تحتوي على Maps داخل الرد
      for (final value in map.values) {
        if (value is List) {
          final rows = value
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (rows.isNotEmpty) return rows;
        }
      }

      // لو الرد نفسه صف واحد مباشرة
      final hasTimelineField = map.keys.any((k) {
        final u = k.toUpperCase();
        return u.contains('ACTOR') ||
            u.contains('SENDER') ||
            u.contains('RECEIVER') ||
            u.contains('RECIEVER') ||
            u.contains('FROM_') ||
            u.contains('TO_');
      });
      if (hasTimelineField) return [map];
    }

    return const [];
  }

  static dynamic _pickRaw(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      if (map.containsKey(k) && map[k] != null) return map[k];
    }
    final upperToKey = <String, String>{};
    for (final existing in map.keys) {
      upperToKey[existing.trim().toUpperCase()] = existing;
    }
    for (final k in keys) {
      final matched = upperToKey[k.toUpperCase()];
      if (matched != null && map[matched] != null) return map[matched];
    }
    return null;
  }

  static String _pickString(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      if (map.containsKey(k)) {
        final clean = _cleanValue(map[k]);
        if (clean.isNotEmpty) return clean;
      }
    }
    final upperToKey = <String, String>{};
    for (final existing in map.keys) {
      upperToKey[existing.trim().toUpperCase()] = existing;
    }
    for (final k in keys) {
      final matched = upperToKey[k.toUpperCase()];
      if (matched != null) {
        final clean = _cleanValue(map[matched]);
        if (clean.isNotEmpty) return clean;
      }
    }
    return '';
  }

  static String _cleanValue(dynamic value) {
    if (value == null) return '';
    final text = value.toString().trim();
    if (text.isEmpty ||
        text == '--' ||
        text == '-' ||
        text == '__BRANCH__') {
      return '';
    }
    final lower = text.toLowerCase();
    if (lower == 'null' || lower == 'none') return '';
    return text;
  }

  static String _combineRankAndName(String rank, String name) {
    if (rank.isEmpty) return name;
    if (name.isEmpty) return rank;
    if (name.startsWith(rank)) return name;
    return '$rank / $name';
  }

  static ({String date, String time}) _splitDateAndTime(
    String rawDate,
    String rawTime,
  ) {
    var date = rawDate.trim();
    var time = rawTime.trim();

    // صيغة ArchiveApi الشائعة: "2026/08/15 (14:15:40 )"
    final openParen = date.indexOf('(');
    final closeParen = date.indexOf(')');
    if (openParen > 0 && closeParen > openParen) {
      final embeddedTime = date.substring(openParen + 1, closeParen).trim();
      date = date.substring(0, openParen).trim();
      if (time.isEmpty && embeddedTime.isNotEmpty) {
        time = embeddedTime;
      }
    }

    // صيغة ISO: "2026-11-22T10:30:00"
    if (date.contains('T')) {
      final parts = date.split('T');
      date = parts[0].trim();
      if (time.isEmpty && parts.length > 1) {
        time = parts[1].split('.').first.trim();
      }
    }

    // صيغة مفصولة بمسافة: "2026/11/22 10:30:00" أو "2026/11/22 10:30 ص"
    if (date.contains(' ')) {
      final firstSpace = date.indexOf(' ');
      final afterSpace = date.substring(firstSpace + 1).trim();
      if (afterSpace.contains(':')) {
        date = date.substring(0, firstSpace).trim();
        if (time.isEmpty) {
          time = afterSpace;
        }
      }
    }

    return (date: date, time: time);
  }
}
