import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/model/distribution_step_model.dart';
import 'package:newmsdcarcheive/model/document_model.dart';

typedef _ReceiverItem = ({
  String name,
  bool isReceived,
  bool hasActionTaken,
  String actionStatus,
  String actionDetails,
});

class DistributionPathWared extends StatefulWidget {
  final DocumentDetailsControllerWared controller;
  final DocumentModel document;
  final ThemeData theme;

  const DistributionPathWared({
    super.key,
    required this.controller,
    required this.document,
    required this.theme,
  });

  @override
  State<DistributionPathWared> createState() => _DistributionPathWaredState();
}

class _DistributionPathWaredState extends State<DistributionPathWared> {
  static const double _maxContentWidth = 920.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.loadDistributionSteps(widget.document);
    });
  }

  @override
  void didUpdateWidget(covariant DistributionPathWared oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document.documentId != widget.document.documentId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.controller.loadDistributionSteps(widget.document);
      });
    }
  }

  List<_ReceiverItem> _extractReceiverItems(DistributionStepModel step) {
    final receiverItems = <_ReceiverItem>[];
    for (final r in step.receivers) {
      var name = r.fullNameWithRank.isNotEmpty ? r.fullNameWithRank : r.name;
      if (!r.isBranch &&
          r.branchName != null &&
          r.branchName!.trim().isNotEmpty &&
          !name.contains(r.branchName!)) {
        name = '$name (${r.branchName!.trim()})';
      }
      final actionStatus = r.actionStatusLabel;
      final actionDetails = (r.actionDetails ?? '').trim();
      for (final part in name.split(RegExp(r'[\n،,]'))) {
        final clean = part.trim();
        if (clean.isEmpty) continue;
        final existingIdx =
            receiverItems.indexWhere((item) => item.name == clean);
        if (existingIdx == -1) {
          receiverItems.add((
            name: clean,
            isReceived: r.isReceived,
            hasActionTaken: r.hasActionTaken,
            actionStatus: actionStatus,
            actionDetails: actionDetails,
          ));
        } else {
          final existing = receiverItems[existingIdx];
          final hasAction = existing.hasActionTaken || r.hasActionTaken;
          receiverItems[existingIdx] = (
            name: clean,
            isReceived: existing.isReceived || r.isReceived,
            hasActionTaken: hasAction,
            actionStatus: existing.hasActionTaken
                ? existing.actionStatus
                : (r.hasActionTaken ? actionStatus : existing.actionStatus),
            actionDetails: existing.actionDetails.isNotEmpty
                ? existing.actionDetails
                : actionDetails,
          );
        }
      }
    }
    return receiverItems;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = widget.theme;
    final isDark = theme.brightness == Brightness.dark;

    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFD8E2EE);
    final stepCardBg = isDark ? const Color(0xFF123044) : Colors.white;
    final stepHeaderBg = isDark
        ? const Color(0xFF071B29)
        : AppColor.primaryColor;
    final receiverRowBg =
        isDark ? const Color(0xFF1A3C52) : const Color(0xFFF8FAFC);
    final accentColor =
        isDark ? const Color(0xFF7DD3FC) : AppColor.primaryColor;
    final mutedText = isDark ? Colors.white70 : const Color(0xFF526274);

    return LayoutBuilder(
      builder: (context, constraints) {
        final tabWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final isCompact = tabWidth < 600;
        final isWide = tabWidth >= 900;

        final listHorizontalPad = isCompact ? 10.0 : (isWide ? 28.0 : 18.0);
        final listVerticalPad = isCompact ? 12.0 : 18.0;
        final railWidth = isWide ? 50.0 : (isCompact ? 34.0 : 42.0);
        final railGap = isWide ? 14.0 : (isCompact ? 8.0 : 12.0);
        final cardInnerPad = isCompact ? 12.0 : 18.0;

        final availableListWidth = (tabWidth - listHorizontalPad * 2)
            .clamp(0.0, _maxContentWidth);
        final cardWidth = availableListWidth - railWidth - railGap;
        final cardBodyWidth = cardWidth - cardInnerPad * 2;
        final useHorizontalStepHeader = cardWidth >= 620;
        final useInlineReceiptStatus = cardBodyWidth >= 380;
        final useInlineActionDetails = cardBodyWidth >= 540;

        return Obx(() {
          if (controller.isDistributionStepsLoading.value) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text(
                      'جاري تحميل مسار التوزيع...',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14.5,
                        color: mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final steps = controller.distributionSteps;
          final error = controller.distributionStepsError.value;
          if (steps.isEmpty) {
            return _buildEmptyOrErrorState(
              error: error,
              isDark: isDark,
              accentColor: accentColor,
              mutedText: mutedText,
            );
          }

          return ListView.builder(
            padding: EdgeInsets.symmetric(
              horizontal: listHorizontalPad,
              vertical: listVerticalPad,
            ),
            itemCount: steps.length,
            itemBuilder: (context, index) {
              final step = steps[index];
              final isLast = index == steps.length - 1;
              final card = _buildStepCard(
                step: step,
                isLast: isLast,
                isCompact: isCompact,
                useHorizontalHeader: useHorizontalStepHeader,
                useInlineReceiptStatus: useInlineReceiptStatus,
                useInlineActionDetails: useInlineActionDetails,
                stepCardBg: stepCardBg,
                stepHeaderBg: stepHeaderBg,
                receiverRowBg: receiverRowBg,
                borderColor: borderColor,
                accentColor: accentColor,
                isDark: isDark,
                mutedText: mutedText,
                cardInnerPad: cardInnerPad,
              );

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: _maxContentWidth,
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildTimelineRail(
                          stepIndex: step.stepIndex,
                          isLast: isLast,
                          railWidth: railWidth,
                          isWide: isWide,
                          isCompact: isCompact,
                          isDark: isDark,
                          accentColor: accentColor,
                        ),
                        SizedBox(width: railGap),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: isLast ? 0 : (isCompact ? 14 : 20),
                            ),
                            child: card,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        });
      },
    );
  }

  Widget _buildEmptyOrErrorState({
    required String error,
    required bool isDark,
    required Color accentColor,
    required Color mutedText,
  }) {
    final hasError = error.isNotEmpty;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.14 : 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasError ? Icons.cloud_off_rounded : Icons.timeline_rounded,
                size: 44,
                color: hasError
                    ? (isDark ? Colors.orangeAccent : Colors.orange.shade700)
                    : accentColor.withValues(alpha: 0.75),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasError ? error : 'لم يتم توزيع المكاتبة بعد',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF1F2937),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasError
                  ? 'تأكد من الاتصال بالشبكة ثم أعد المحاولة'
                  : 'لا يوجد مسار توزيع مسجل لهذه المكاتبة',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13.5,
                color: mutedText,
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => widget.controller.loadDistributionSteps(
                  widget.document,
                  true,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 19),
                label: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineRail({
    required int stepIndex,
    required bool isLast,
    required double railWidth,
    required bool isWide,
    required bool isCompact,
    required bool isDark,
    required Color accentColor,
  }) {
    final badgeSize = isWide ? 38.0 : (isCompact ? 28.0 : 32.0);
    final badgeBg = isDark ? AppColor.secondaryColor : AppColor.primaryColor;

    return SizedBox(
      width: railWidth,
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: badgeSize,
            height: badgeSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: badgeBg,
              shape: BoxShape.circle,
              border: isLast
                  ? Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.7)
                          : AppColor.secondaryColor.withValues(alpha: 0.65),
                      width: 2.2,
                    )
                  : null,
              boxShadow: [
                BoxShadow(
                  color: badgeBg.withValues(alpha: isLast ? 0.38 : 0.22),
                  blurRadius: isLast ? 10 : 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              '$stepIndex',
              style: TextStyle(
                fontFamily: 'Cairo',
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: isWide ? 15 : (isCompact ? 12 : 13.5),
              ),
            ),
          ),
          if (!isLast) ...[
            const SizedBox(height: 6),
            Expanded(
              child: Container(
                width: 3,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      accentColor.withValues(alpha: 0.55),
                      accentColor.withValues(alpha: 0.22),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: isCompact ? 18 : 22,
              color: accentColor.withValues(alpha: 0.8),
            ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }

  Widget _buildStepCard({
    required DistributionStepModel step,
    required bool isLast,
    required bool isCompact,
    required bool useHorizontalHeader,
    required bool useInlineReceiptStatus,
    required bool useInlineActionDetails,
    required Color stepCardBg,
    required Color stepHeaderBg,
    required Color receiverRowBg,
    required Color borderColor,
    required Color accentColor,
    required bool isDark,
    required Color mutedText,
    required double cardInnerPad,
  }) {
    final dateStr = (step.date ?? '').trim();
    final timeStr = (step.time ?? '').trim();
    final dateTimeText =
        [dateStr, timeStr].where((s) => s.isNotEmpty).join('   ');
    final receiverItems = _extractReceiverItems(step);
    final headerLabelColor =
        isDark ? const Color(0xFF7DD3FC) : const Color(0xFFBAE6FD);

    final senderWidget = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'تم الإرسال من : ',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: isCompact ? 13 : 14.5,
              fontWeight: FontWeight.w700,
              color: headerLabelColor,
            ),
          ),
          TextSpan(
            text: step.senderName.isNotEmpty ? step.senderName : '-',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: isCompact ? 13.5 : 15.5,
              height: 1.4,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );

    final dateChip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 12,
        vertical: isCompact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: isDark ? 0.1 : 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.28),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.schedule_rounded,
            size: isCompact ? 14 : 15.5,
            color: headerLabelColor,
          ),
          const SizedBox(width: 6),
          Text(
            'في : ${dateTimeText.isNotEmpty ? dateTimeText : '-'}',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: isCompact ? 11.5 : 13,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: stepCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isLast
              ? (isDark
                  ? AppColor.secondaryColor.withValues(alpha: 0.55)
                  : AppColor.primaryColor.withValues(alpha: 0.42))
              : borderColor,
          width: isLast ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Card Header Strip (Sender + Date/Time) ──
            Container(
              key: ValueKey('step-card-header-${step.stepIndex}'),
              padding: EdgeInsets.symmetric(
                horizontal: cardInnerPad,
                vertical: isCompact ? 10 : 13,
              ),
              decoration: BoxDecoration(
                color: stepHeaderBg,
                border: Border(
                  bottom: BorderSide(
                    color: isDark
                        ? AppColor.secondaryColor.withValues(alpha: 0.3)
                        : AppColor.primaryColor,
                  ),
                ),
              ),
              child: useHorizontalHeader
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: senderWidget),
                        const SizedBox(width: 14),
                        dateChip,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        senderWidget,
                        const SizedBox(height: 8),
                        dateChip,
                      ],
                    ),
            ),

            // ── Receivers List (One Dedicated Row Per Person) ──
            Padding(
              padding: EdgeInsets.all(cardInnerPad),
              child: _buildReceiversBlock(
                receivers: receiverItems,
                useInlineReceiptStatus: useInlineReceiptStatus,
                useInlineActionDetails: useInlineActionDetails,
                isCompact: isCompact,
                isDark: isDark,
                accentColor: accentColor,
                receiverRowBg: receiverRowBg,
                mutedText: mutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReceiversBlock({
    required List<_ReceiverItem> receivers,
    required bool useInlineReceiptStatus,
    required bool useInlineActionDetails,
    required bool isCompact,
    required bool isDark,
    required Color accentColor,
    required Color receiverRowBg,
    required Color mutedText,
  }) {
    final valueColor = isDark ? Colors.white : const Color(0xFF0F172A);

    if (receivers.isEmpty) {
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'إلى : ',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: isCompact ? 13.5 : 14.5,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
            TextSpan(
              text: '-',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: isCompact ? 13.5 : 14.5,
                color: valueColor,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              receivers.length > 1
                  ? Icons.groups_outlined
                  : Icons.person_outline_rounded,
              size: isCompact ? 17 : 19,
              color: accentColor,
            ),
            const SizedBox(width: 6),
            Text(
              'إلى :',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: isCompact ? 13.5 : 14.5,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              key: ValueKey('receivers-count-${receivers.length}'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${receivers.length}',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: accentColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (int i = 0; i < receivers.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == receivers.length - 1 ? 0 : 10,
            ),
            child: _buildReceiverRow(
              receiver: receivers[i],
              useInlineReceiptStatus: useInlineReceiptStatus,
              useInlineActionDetails: useInlineActionDetails,
              isCompact: isCompact,
              isDark: isDark,
              receiverRowBg: receiverRowBg,
              mutedText: mutedText,
            ),
          ),
      ],
    );
  }

  Widget _buildReceiverRow({
    required _ReceiverItem receiver,
    required bool useInlineReceiptStatus,
    required bool useInlineActionDetails,
    required bool isCompact,
    required bool isDark,
    required Color receiverRowBg,
    required Color mutedText,
  }) {
    final valueColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final receivedColor =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final unreceivedColor =
        isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final statusColor = receiver.isReceived ? receivedColor : unreceivedColor;

    final showActionTaken = receiver.hasActionTaken &&
        receiver.actionStatus.trim().isNotEmpty &&
        !receiver.actionStatus.contains('لم يتم');

    final receiptBadge = Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 9 : 12,
        vertical: isCompact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.rtl,
        children: [
          Text(
            receiver.isReceived ? 'تم الاستلام' : 'لم يتم الاستلام',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: isCompact ? 11.5 : 12.5,
              height: 1.3,
              fontWeight: FontWeight.bold,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 5),
          Icon(
            receiver.isReceived
                ? Icons.done_all_rounded
                : Icons.done_rounded,
            size: receiver.isReceived ? 17 : 15.5,
            color: receiver.isReceived
                ? (isDark
                    ? const Color(0xFF38BDF8)
                    : const Color(0xFF0284C7))
                : (isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B)),
          ),
        ],
      ),
    );

    final statusAccentBar = Container(
      width: 4,
      height: isCompact ? 18 : 22,
      decoration: BoxDecoration(
        color: statusColor,
        borderRadius: BorderRadius.circular(4),
      ),
    );

    final receiverNameText = Text(
      receiver.name,
      style: TextStyle(
        fontFamily: 'Cairo',
        fontSize: isCompact ? 13.5 : 15,
        height: 1.4,
        fontWeight: FontWeight.bold,
        color: valueColor,
      ),
    );

    final actionLabelWidget = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.task_alt_rounded,
          size: isCompact ? 15 : 16.5,
          color: receivedColor,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'الإجراء المتخذ : ',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: isCompact ? 12 : 13,
                    height: 1.4,
                    fontWeight: FontWeight.bold,
                    color: mutedText,
                  ),
                ),
                TextSpan(
                  text: receiver.actionStatus,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: isCompact ? 12 : 13,
                    height: 1.4,
                    fontWeight: FontWeight.bold,
                    color: receivedColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    final actionDetailsWidget = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'تفاصيل الإجراء : ',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: isCompact ? 12 : 13,
              height: 1.45,
              fontWeight: FontWeight.bold,
              color: mutedText,
            ),
          ),
          TextSpan(
            text: receiver.actionDetails,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: isCompact ? 12 : 13,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: valueColor,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 11 : 14,
        vertical: isCompact ? 10 : 12,
      ),
      decoration: BoxDecoration(
        color: receiverRowBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Row 1: Receiver Name + Receipt Status beside it ──
          if (useInlineReceiptStatus)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                statusAccentBar,
                const SizedBox(width: 10),
                Expanded(child: receiverNameText),
                const SizedBox(width: 12),
                receiptBadge,
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    statusAccentBar,
                    const SizedBox(width: 8),
                    Expanded(child: receiverNameText),
                  ],
                ),
                const SizedBox(height: 8),
                receiptBadge,
              ],
            ),

          // ── Row 2: Action Taken + Action Details beside it (when present) ──
          if (showActionTaken) ...[
            const SizedBox(height: 10),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 10 : 12,
                vertical: isCompact ? 7 : 8,
              ),
              decoration: BoxDecoration(
                color: receivedColor.withValues(alpha: isDark ? 0.11 : 0.065),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: receivedColor.withValues(alpha: isDark ? 0.28 : 0.2),
                ),
              ),
              child: useInlineActionDetails && receiver.actionDetails.isNotEmpty
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        actionLabelWidget,
                        Container(
                          width: 1,
                          height: 18,
                          margin: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          color: receivedColor.withValues(
                            alpha: isDark ? 0.32 : 0.28,
                          ),
                        ),
                        Expanded(child: actionDetailsWidget),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        actionLabelWidget,
                        if (receiver.actionDetails.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          actionDetailsWidget,
                        ],
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
