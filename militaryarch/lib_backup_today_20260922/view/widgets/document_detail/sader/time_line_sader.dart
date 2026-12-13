// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/sync/sync_sql.dart';
import 'package:newmsdcarcheive/core/utils/sader_timeline_utils.dart';
import 'package:newmsdcarcheive/model/timeline_model.dart';

class TimeLineSader extends StatefulWidget {
  final DocumentDetailsControllerSader controller;

  const TimeLineSader({
    super.key,
    required this.controller,
  });

  @override
  State<TimeLineSader> createState() => _TimeLineSaderState();
}

class _TimeLineSaderState extends State<TimeLineSader> {
  final SqlDb _db = SqlDb();
  List<TimelineModel> timelineEntries = [];
  bool isLoading = true;
  Worker? _documentIndexWorker;
  Worker? _documentsWorker;
  String? _loadingDocId;

  @override
  void initState() {
    super.initState();
    _documentIndexWorker = ever(
      widget.controller.currentDocumentIndex,
      (_) => _loadTimelineData(),
    );
    _documentsWorker = ever(widget.controller.documents, (_) {
      if (widget.controller.documents.isNotEmpty) {
        _loadTimelineData();
      }
    });
    if (widget.controller.documents.isNotEmpty) {
      _loadTimelineData();
    }
  }

  @override
  void dispose() {
    _documentIndexWorker?.dispose();
    _documentsWorker?.dispose();
    super.dispose();
  }

  String? _currentDocumentId() {
    final docs = widget.controller.documents;
    if (docs.isEmpty) return null;
    final index = widget.controller.currentDocumentIndex.value;
    if (index < 0 || index >= docs.length) return null;
    final id = docs[index].documentId.trim();
    return id.isEmpty ? null : id;
  }

  Future<void> _loadTimelineData() async {
    final documentId = _currentDocumentId();
    if (documentId == null) return;
    if (_loadingDocId == documentId && isLoading) return;

    _loadingDocId = documentId;
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final data = await _db.readData(
        "SELECT * FROM ${widget.controller.timelineTable} "
        "WHERE document_id = '${SyncSql.esc(documentId)}'",
      );
      if (!mounted || _currentDocumentId() != documentId) return;

      setState(() {
        timelineEntries = data
            .map((entry) =>
                TimelineModel.fromMap(Map<String, dynamic>.from(entry)))
            .toList()
          ..sort((a, b) => SaderTimelineUtils.compareStoredEntries(
                dateA: a.senderDate,
                timeA: a.senderTime,
                dateB: b.senderDate,
                timeB: b.senderTime,
              ));
        isLoading = false;
        _loadingDocId = null;
      });
    } catch (e, st) {
      debugPrint('[TimeLineSader] load failed for $documentId: $e\n$st');
      if (!mounted || _currentDocumentId() != documentId) return;
      setState(() {
        timelineEntries = [];
        isLoading = false;
        _loadingDocId = null;
      });
    }
  }

  String _formatDate(String dateString) {
    try {
      // Handle new format: "2025/04/15 (15:33 )"
      if (dateString.contains('(')) {
        final parts = dateString.split('(');
        return parts[0].trim(); // Return "2025/04/15"
      }
      // Fallback for old format: "YYYY-MM-DD HH:MM:SS"
      if (dateString.contains(' ')) {
        final parts = dateString.split(' ');
        return parts[0]; // Return just the date part
      }
      return dateString;
    } catch (e) {
      return dateString;
    }
  }

  String _formatTime(TimelineModel entry) =>
      SaderTimelineUtils.formatDisplayTime(entry.senderDate, entry.senderTime);

  DateTime? _entryDateTime(TimelineModel entry) =>
      SaderTimelineUtils.parseStoredEntry(
        senderDate: entry.senderDate,
        senderTime: entry.senderTime,
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor = isDark ? Colors.white : AppColor.primaryColor;
    final entryBg =
        isDark ? const Color(0xFF243B4D) : Colors.grey.shade50;
    final mutedText = isDark ? Colors.white70 : Colors.grey[800];

    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (timelineEntries.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Opacity(
              opacity: 0.13,
              child: Image.asset(
                'assets/images/timeline.png',
                width: 600,
                height: 400,
              ),
            ),
            Text(
              'لا توجد بيانات في المخطط الزمني',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: labelColor,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    // Group entries by date (already sorted chronologically)
    Map<String, List<TimelineModel>> groupedByDate = {};
    for (var entry in timelineEntries) {
      String date = _formatDate(entry.senderDate);
      groupedByDate.putIfAbsent(date, () => []).add(entry);
    }
    for (final entries in groupedByDate.values) {
      entries.sort((a, b) => SaderTimelineUtils.compareStoredEntries(
            dateA: a.senderDate,
            timeA: a.senderTime,
            dateB: b.senderDate,
            timeB: b.senderTime,
          ));
    }

    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.only(top: 20.0, bottom: 20.0, left: 20.0),
      child: ListView.builder(
        itemCount: groupedByDate.length,
        itemBuilder: (context, dateIndex) {
          String date = groupedByDate.keys.elementAt(dateIndex);
          List<TimelineModel> entries = groupedByDate[date]!;
          final isLastDate = dateIndex == groupedByDate.length - 1;

          // Build a flat list of all timeline entries for global time diff
          final allEntries = timelineEntries;

          return Padding(
            padding: EdgeInsets.only(bottom: isLastDate ? 0 : 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Timeline (right side)
                SizedBox(
                  width: 48,
                  height: (entries.isNotEmpty)
                      ? 29 + (entries.length * 44.0) + 30
                      : 29 + 29,
                  child: Stack(
                    children: [
                      // Vertical line (from center of blue circle to next circle)
                      if (!isLastDate)
                        Positioned(
                          left: 22,
                          top: 14, // center of blue circle
                          child: Container(
                            width: 4,
                            height: (entries.isNotEmpty)
                                ? 29 + (entries.length * 44.0) + 30 - 14
                                : 29 + 29 - 14,
                            decoration: BoxDecoration(
                              color: AppColor.primaryColor.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      // For the last group, optionally draw a short line down from the center
                      if (isLastDate)
                        Positioned(
                          left: 22,
                          top: 14,
                          child: Container(
                            width: 4,
                            height: (entries.isNotEmpty)
                                ? 28 + (entries.length * 44.0) + 28 - 14
                                : 28 + 28 - 14,
                            decoration: BoxDecoration(
                              color: AppColor.primaryColor.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      // Big date dot (no icon)
                      Positioned(
                        left: 10,
                        top: 0,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: AppColor.primaryColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppColor.primaryColor.withOpacity(0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Content (left side)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Date as header in a row with the big circle
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(width: 0, height: 28),
                          Text(
                            date,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Cairo',
                              color: labelColor,
                            ),
                          ),
                        ],
                      ),
                      if (entries.isNotEmpty) const SizedBox(height: 6),

                      ...entries.asMap().entries.map((entryMap) {
                        final i = entryMap.key;
                        final entry = entryMap.value;
                        final timeText = _formatTime(entry);
                        // Find this entry's index in the global timeline
                        final globalIndex = allEntries.indexOf(entry);
                        String? timeDiffText;
                        Color? diffBgColor;
                        Color? diffTextColor;
                        if (globalIndex > 0) {
                          final previousDate =
                              _entryDateTime(allEntries[globalIndex - 1]);
                          final currentDate = _entryDateTime(entry);
                          if (previousDate != null && currentDate != null) {
                            final diff = currentDate.difference(previousDate);
                            if (diff.inMinutes < 60) {
                              timeDiffText = '${diff.inMinutes} دقيقة';
                              diffBgColor = Colors.green.shade100;
                              diffTextColor = Colors.green.shade800;
                            } else if (diff.inHours < 24) {
                              final hours = diff.inHours;
                              final minutes = diff.inMinutes % 60;
                              if (minutes > 0) {
                                timeDiffText =
                                    '$hours.${minutes.toString().padLeft(2, '0')} ساعة';
                              } else {
                                timeDiffText = '$hours ساعة';
                              }
                              diffBgColor = Colors.yellow.shade200;
                              diffTextColor = Colors.orange.shade700;
                            } else {
                              final days = diff.inDays;
                              timeDiffText = '$days يوم';
                              diffBgColor = Colors.red.shade100;
                              diffTextColor = Colors.red.shade800;
                            }
                          }
                        }
                        return Column(
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.only(bottom: 4.0, left: 0.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: entryBg,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(
                                    vertical: 6, horizontal: 12),
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                      left: 16, top: 4, bottom: 4),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      // Black dot (beside the person's info, not on the timeline)
                                      Container(
                                        width: 12,
                                        height: 12,
                                        margin: const EdgeInsets.only(right: 4),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      // Time
                                      SizedBox(
                                        width: 50,
                                        child: AutoSizeText(
                                          timeText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 16,
                                            color: mutedText,
                                            fontFamily: 'Cairo',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      // Person name
                                      Expanded(
                                        child: Text(
                                          entry.sender,
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            fontFamily: 'Cairo',
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      // Time difference (if not last person)
                                      if (timeDiffText != null) ...[
                                        const SizedBox(width: 30),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: diffBgColor ??
                                                Colors.yellow.shade100,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            timeDiffText,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: diffTextColor ??
                                                  Colors.orange.shade600,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (i < entries.length - 1)
                              const SizedBox(height: 6),
                          ],
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TimelineLinePainter extends CustomPainter {
  final int itemCount;
  _TimelineLinePainter({required this.itemCount});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.grey[400]!
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    const double top = 0;
    final double bottom = size.height;
    final double x = size.width / 2;
    canvas.drawLine(Offset(x, top), Offset(x, bottom), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
