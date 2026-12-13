import 'dart:io';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

class DocumentPdfFullscreenPage extends StatefulWidget {
  const DocumentPdfFullscreenPage({
    super.key,
    required this.filePath,
    required this.title,
    this.initialPage = 1,
  });

  final String filePath;
  final String title;
  final int initialPage;

  @override
  State<DocumentPdfFullscreenPage> createState() =>
      _DocumentPdfFullscreenPageState();
}

class _DocumentPdfFullscreenPageState extends State<DocumentPdfFullscreenPage> {
  final PdfViewerController _pdfController = PdfViewerController();
  static const double _fullscreenMaxZoom = 5.0;
  static const double _fullscreenInitialZoom = 2.0;

  int _currentPage = 1;
  int _pageCount = 0;
  double _lockedZoomLevel = _fullscreenInitialZoom;
  bool _initialZoomApplied = false;
  bool _isRestoringZoom = false;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage > 0 ? widget.initialPage : 1;
  }

  void _applyLockedZoom() {
    _isRestoringZoom = true;
    _pdfController.zoomLevel =
        _lockedZoomLevel.clamp(1.0, _fullscreenMaxZoom);
    _isRestoringZoom = false;
  }

  void _restoreLockedZoomIfNeeded() {
    if (!_initialZoomApplied || _isRestoringZoom) return;
    if ((_pdfController.zoomLevel - _lockedZoomLevel).abs() > 0.01) {
      _applyLockedZoom();
    }
  }

  void _onZoomLevelChanged(PdfZoomDetails details) {
    if (_isRestoringZoom || !_initialZoomApplied) return;
    _lockedZoomLevel =
        details.newZoomLevel.clamp(1.0, _fullscreenMaxZoom);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16),
          ),
        ),
        body: Stack(
          children: [
            SfPdfViewer.file(
              File(widget.filePath),
              controller: _pdfController,
              pageLayoutMode: PdfPageLayoutMode.single,
              scrollDirection: PdfScrollDirection.horizontal,
              maxZoomLevel: _fullscreenMaxZoom,
              canShowPaginationDialog: false,
              canShowScrollHead: false,
              enableDoubleTapZooming: true,
              onZoomLevelChanged: _onZoomLevelChanged,
              onDocumentLoaded: (details) {
                final pageCount = details.document.pages.count;
                final safePage =
                    widget.initialPage.clamp(1, pageCount > 0 ? pageCount : 1);
                _pageCount = pageCount;
                _currentPage = safePage;
                _lockedZoomLevel = _fullscreenInitialZoom;

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  if (safePage > 1) {
                    _pdfController.jumpToPage(safePage);
                  }
                  _applyLockedZoom();
                  _initialZoomApplied = true;
                  if (mounted) setState(() {});
                });
              },
              onPageChanged: (details) {
                _currentPage = details.newPageNumber;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  _restoreLockedZoomIfNeeded();
                });
                if (mounted) setState(() {});
              },
            ),
            Positioned(
              top: 12,
              left: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black)
                      .withOpacity(0.72),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    _pageCount > 0 ? '$_currentPage / $_pageCount' : '...',
                    style: TextStyle(
                      color: isDark ? Colors.black : Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
