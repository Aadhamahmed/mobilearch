import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/sync/document_download_queue.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';

class DocumentDownloadStatusIcon extends StatefulWidget {
  const DocumentDownloadStatusIcon({
    super.key,
    required this.kind,
    required this.documentId,
    this.size = 22,
    this.compact = false,
  });

  final DocumentInboxKind kind;
  final String documentId;
  final double size;
  final bool compact;

  @override
  State<DocumentDownloadStatusIcon> createState() =>
      _DocumentDownloadStatusIconState();
}

class _DocumentDownloadStatusIconState
    extends State<DocumentDownloadStatusIcon> {
  @override
  void initState() {
    super.initState();
    // بعد إعادة فتح التطبيق الحالة في الذاكرة فاضية — حدّث من القرص.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.documentId.trim().isEmpty) return;
      if (!Get.isRegistered<DocumentDownloadQueue>()) return;
      Get.find<DocumentDownloadQueue>().refreshStatusFromDisk(
        widget.kind,
        widget.documentId,
      );
    });
  }

  @override
  void didUpdateWidget(covariant DocumentDownloadStatusIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.documentId != widget.documentId ||
        oldWidget.kind != widget.kind) {
      Get.find<DocumentDownloadQueue>().refreshStatusFromDisk(
        widget.kind,
        widget.documentId,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.documentId.trim().isEmpty) {
      return SizedBox(width: widget.size, height: widget.size);
    }

    final queue = Get.find<DocumentDownloadQueue>();

    return Obx(() {
      final status = queue.statusFor(widget.kind, widget.documentId);
      final looksDone = status == FileDownloadStatus.downloaded;
      // سحابة / خطأ / معلّق / سپينر — كلها قابلة لإعادة GETFILES
      final canRetry = status != FileDownloadStatus.downloaded;

      if (widget.compact) {
        final icon = _buildIcon(status, looksDone: looksDone);
        final child = SizedBox(
          width: widget.size,
          height: widget.size,
          child: Center(child: icon),
        );
        if (!canRetry) return child;
        return InkWell(
          onTap: () => _onTap(context, queue),
          borderRadius: BorderRadius.circular(widget.size / 2),
          child: child,
        );
      }

      return IconButton(
        padding: EdgeInsets.zero,
        visualDensity:
            widget.compact ? VisualDensity.compact : VisualDensity.standard,
        constraints: BoxConstraints(
          minWidth: widget.compact ? widget.size : widget.size + 12,
          minHeight: widget.compact ? widget.size : widget.size + 12,
        ),
        tooltip: canRetry ? 'تحميل / إعادة تحميل المكاتبة' : null,
        onPressed: canRetry ? () => _onTap(context, queue) : null,
        icon: _buildIcon(status, looksDone: looksDone),
      );
    });
  }

  Future<void> _onTap(
    BuildContext context,
    DocumentDownloadQueue queue,
  ) async {
    // إعادة GETFILES بأولوية حتى لو الحالة downloading/pending
    final ok = await queue.downloadNow(widget.kind, widget.documentId);
    if (!ok && context.mounted) {
      showStatusSnackbar(
        'تحميل المكاتبة',
        'تعذّر تحميل الملف — تحقق من الاتصال ثم اضغط مرة أخرى',
        isSuccess: false,
      );
    }
  }

  Widget _buildIcon(FileDownloadStatus status, {required bool looksDone}) {
    if (looksDone) {
      return Icon(
        Icons.check_circle,
        color: Colors.green.shade600,
        size: widget.size,
      );
    }

    switch (status) {
      case FileDownloadStatus.downloaded:
        return Icon(
          Icons.check_circle,
          color: Colors.green.shade600,
          size: widget.size,
        );
      case FileDownloadStatus.notStarted:
        return Icon(
          Icons.cloud_download_outlined,
          color: Colors.blueGrey.shade500,
          size: widget.size,
        );
      case FileDownloadStatus.downloading:
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.blue.shade600,
          ),
        );
      case FileDownloadStatus.pending:
        return Icon(
          Icons.hourglass_top,
          color: Colors.orange.shade700,
          size: widget.size,
        );
      case FileDownloadStatus.failed:
        return Icon(
          Icons.error_outline,
          color: Colors.red.shade600,
          size: widget.size,
        );
    }
  }
}
