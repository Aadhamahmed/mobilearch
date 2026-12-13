import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:path_provider/path_provider.dart';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as path;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/controller/theme_controller.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/utils/signature_date_overlay.dart';
import 'package:newmsdcarcheive/view/widgets/common/page_heading.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/signature_library_card.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/signature_rename_dialog.dart';
import 'package:signature/signature.dart';

class SettingPage extends StatefulWidget {
  const SettingPage({super.key});

  @override
  State<SettingPage> createState() => _SettingPageState();
}

class _SettingPageState extends State<SettingPage> {
  final ImportSignaturesController controller =
      Get.find<ImportSignaturesController>();
  final ThemeController themeController = Get.find<ThemeController>();
  final TextEditingController nameController = TextEditingController();
  final RxBool isZipping = false.obs;
  final RxString zipStatus = ''.obs;
  final RxBool hasNewSignatures = false.obs;

  @override
  void initState() {
    super.initState();
    controller.loadExistingSignatures();
  }

  final SignatureController signatureController = SignatureController(
    penStrokeWidth: 10,
    penColor: AppColor.pdfBurnRed,
    exportBackgroundColor: Colors.white,
  );

  @override
  void dispose() {
    nameController.dispose();
    signatureController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor = isDark ? Colors.white : AppColor.primaryColor;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(30, 16, 30, 0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                const PageHeading(
                  icon: Icons.draw,
                  title: 'التوقيعات',
                  subtitle: 'التوقيعات المحفوظة ولوحة الرسم',
                ),
                const SizedBox(height: 24),
                // Signature cards horizontal scroll
                Obx(
                  () {
                    final listHeight = Get.height * 0.27;
                    const cardGap = 22.0;
                    const dateBadgeFontSize = 12.0;
                    const actionBadgeSize = 28.0;
                    final topInset = SignatureLibraryCard.listTopInset(
                      dateBadgeFontSize: dateBadgeFontSize,
                      actionBadgeSize: actionBadgeSize,
                      splitBottomActions: true,
                    );
                    final cardHeight = listHeight - topInset - 2;
                    final cardWidth = (Get.width * 0.105).clamp(135.0, 185.0);
                    return SizedBox(
                    height: listHeight,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.only(top: 0),
                      children: [
                        // Add New Signature Container
                        Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: cardGap),
                          child: Padding(
                            padding: EdgeInsets.only(top: topInset),
                            child: GestureDetector(
                              onTap: () async {
                                await _showAddSignatureDialog(context);
                              },
                              child: Container(
                                width: cardWidth,
                                height: cardHeight,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black,
                                      width: 2),
                                  borderRadius: BorderRadius.circular(8),
                                  color: isDark
                                      ? Colors.grey[800]
                                      : Colors.grey[200],
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_rounded,
                                        size: 32, color: labelColor),
                                    const SizedBox(height: 4),
                                    Text(
                                      "إضافة توقيع",
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: labelColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Existing signatures (local/offline only — server hidden)
                        ...controller.existingSignatures
                            .where((s) => s.isLocal)
                            .map((signature) {
                          return SignatureLibraryCard(
                            signature: signature,
                            width: cardWidth,
                            height: cardHeight,
                            horizontalGap: cardGap,
                            dateBadgeFontSize: dateBadgeFontSize,
                            actionBadgeSize: actionBadgeSize,
                            nameFontSize: 16,
                            dotSize: 18,
                            isDark: isDark,
                            splitBottomActions: true,
                            actionIconSize: 13.0,
                            dateBadgeColor: AppColor.primaryColor,
                            onTap: () {},
                            onEdit: () async {
                              await showRenameSignatureNameDialog(
                                context,
                                controller,
                                signature,
                                useRootNavigator: false,
                              );
                            },
                            onDelete: signature.canDelete
                                ? () {
                                    showDialog(
                                      context: context,
                                      builder: (BuildContext context) {
                                        return AlertDialog(
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(15),
                                          ),
                                          title: const Center(
                                              child: Icon(
                                            Icons.warning_amber_rounded,
                                            color: Colors.amber,
                                            size: 64,
                                          )),
                                          content: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text(
                                                'تأكيد الحذف',
                                                style: TextStyle(
                                                  color:
                                                      AppColor.primaryColor,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 24,
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Text(
                                                'هل تريد حذف توقيع (${signature.name}) ؟',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 18,
                                                ),
                                              ),
                                            ],
                                          ),
                                          actionsAlignment:
                                              MainAxisAlignment.center,
                                          actionsPadding:
                                              const EdgeInsets.symmetric(
                                                  horizontal: 20,
                                                  vertical: 16),
                                          actions: [
                                            SizedBox(
                                              width: 120,
                                              child: ElevatedButton(
                                                style:
                                                    ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      AppColor.primaryColor,
                                                  foregroundColor:
                                                      Colors.white,
                                                  shape:
                                                      RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      vertical: 12),
                                                ),
                                                onPressed: () {
                                                  controller.deleteSignature(
                                                      signature
                                                          .signaturePath);
                                                  Navigator.of(context)
                                                      .pop();
                                                },
                                                child: const Text(
                                                  'نعم',
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight:
                                                        FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 16),
                                            SizedBox(
                                              width: 120,
                                              child: ElevatedButton(
                                                style:
                                                    ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      Colors.grey,
                                                  foregroundColor:
                                                      Colors.black87,
                                                  shape:
                                                      RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      vertical: 12),
                                                ),
                                                onPressed: () {
                                                  Navigator.of(context)
                                                      .pop();
                                                },
                                                child: const Text(
                                                  'لا',
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight:
                                                        FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    );
                                  }
                                : null,
                          );
                        }),
                      ],
                    ),
                  );
                  },
                ),
                // const SizedBox(height: 40),
                // Row(
                //   children: [
                //     Image.asset("assets/icons/themeicon.png"),
                //     const SizedBox(width: 7),
                //     Text(
                //       "تغيير الوضع :",
                //       style: Theme.of(context).textTheme.titleLarge,
                //     ),
                //     const SizedBox(width: 24),
                //     const ThemeSwitcher(),
                //   ],
                // ),
                // const SizedBox(height: 32),
                // // Language section
                // Row(
                //   children: [
                //     Image.asset("assets/icons/langicon.png"),
                //     const SizedBox(width: 8),
                //     Text(
                //       "اللغة :",
                //       style: Theme.of(context).textTheme.titleLarge,
                //     ),
                //     const SizedBox(width: 24),
                //     Container(
                //       padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                //       decoration: BoxDecoration(
                //         color: isDark ? Colors.white : Colors.grey[200],
                //         borderRadius: BorderRadius.circular(12),
                //       ),
                //       child: DropdownButtonHideUnderline(
                //         child: DropdownButton<int>(
                //           value: 0,
                //           items: [
                //             DropdownMenuItem(
                //               value: 0,
                //               child: Row(
                //                 children: [
                //                   Image.asset(
                //                     "assets/icons/ar_img.png",
                //                     width: 30,
                //                     height: 30,
                //                   ),
                //                   const SizedBox(width: 8),
                //                   Text(
                //                     "العربية",
                //                     style: TextStyle(
                //                       fontWeight: FontWeight.bold,
                //                       color: isDark
                //                           ? AppColor.primaryColor
                //                           : Colors.black,
                //                     ),
                //                   ),
                //                 ],
                //               ),
                //             ),
                //             DropdownMenuItem(
                //               value: 1,
                //               child: Row(
                //                 children: [
                //                   Image.asset(
                //                     "assets/icons/ar_img.png",
                //                     width: 30,
                //                     height: 30,
                //                   ),
                //                   const SizedBox(width: 8),
                //                   const Text(
                //                     "English",
                //                     style: TextStyle(fontWeight: FontWeight.bold),
                //                   ),
                //                 ],
                //               ),
                //             ),
                //           ],
                //           onChanged: null,
                //         ),
                //       ),
                //     ),
                //   ],
                // ),
                // const SizedBox(height: 32),
                // ZIP Photos Button

                // const SizedBox(height: 48),
                // Obx(() {
                //   final hasPhotos = controller.existingSignatures.isNotEmpty;
                //   return GestureDetector(
                //     onTap: hasPhotos ? () => _zipPhotosInDownloads() : null,
                //     child: Container(
                //       width: Get.width * 0.2,
                //       height: Get.height * 0.08,
                //       padding: const EdgeInsets.symmetric(
                //           horizontal: 24, vertical: 16),
                //       decoration: BoxDecoration(
                //         color: hasPhotos ? AppColor.primaryColor : Colors.grey,
                //         borderRadius: BorderRadius.circular(12),
                //       ),
                //       child: isZipping.value
                //           ? const Center(
                //               child: CircularProgressIndicator(
                //                 color: Colors.white,
                //               ),
                //             )
                //           : Row(
                //               mainAxisAlignment: MainAxisAlignment.center,
                //               children: [
                //                 Icon(Icons.archive,
                //                     color: hasPhotos
                //                         ? Colors.white
                //                         : Colors.white70),
                //                 const SizedBox(width: 16),
                //                 Text(
                //                   "استخراج الصور",
                //                   style: TextStyle(
                //                     color: hasPhotos
                //                         ? Colors.white
                //                         : Colors.white70,
                //                     fontWeight: FontWeight.bold,
                //                   ),
                //                 ),
                //               ],
                //             ),
                //     ),
                //   );
                // }),
                const SizedBox(height: 48),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _zipPhotosInDownloads() async {
    try {
      isZipping.value = true;
      zipStatus.value = 'جاري جمع الصور من التوقيعات...';

      // Get all signature paths from the database
      final List<String> signaturePaths = controller.existingSignatures
          .where((signature) => signature.signaturePath.isNotEmpty)
          .map((signature) => signature.signaturePath)
          .toList();

      if (signaturePaths.isEmpty) {
        zipStatus.value = 'لا توجد صور توقيعات محفوظة';
        isZipping.value = false;
        return;
      }

      zipStatus.value = 'جاري التحقق من وجود الصور...';

      // Filter existing image files
      final List<File> imageFiles = [];
      for (String signaturePath in signaturePaths) {
        final file = File(signaturePath);
        if (await file.exists()) {
          final ext = path.extension(file.path).toLowerCase();
          if (['.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp']
              .contains(ext)) {
            imageFiles.add(file);
          }
        }
      }

      if (imageFiles.isEmpty) {
        zipStatus.value = 'لم يتم العثور على صور صالحة في التوقيعات';
        isZipping.value = false;
        return;
      }

      zipStatus.value = 'جاري تحديد مجلد التحميلات...';

      // Define download directory based on platform
      Directory? downloadsDir;
      if (Platform.isAndroid) {
        downloadsDir = Directory('/storage/emulated/0/Download');
        if (!downloadsDir.existsSync()) {
          // Fallback to external storage Downloads
          Directory? extStorage = await getExternalStorageDirectory();
          if (extStorage != null) {
            downloadsDir = Directory('${extStorage.path}/Download');
          }
        }
      } else {
        downloadsDir = await getDownloadsDirectory();
      }

      if (downloadsDir == null || !downloadsDir.existsSync()) {
        zipStatus.value = 'لم يتم العثور على مجلد التحميلات';
        isZipping.value = false;
        return;
      }

      zipStatus.value = 'جاري ضغط ${imageFiles.length} صورة...';

      // Create a zip file
      final zipFilePath =
          '${downloadsDir.path}/signatures_exported_${DateTime.now().millisecondsSinceEpoch}.zip';

      // Create an archive to hold the files
      final archive = Archive();

      int processedCount = 0;
      for (var file in imageFiles) {
        processedCount++;
        zipStatus.value =
            'جاري ضغط الصورة $processedCount من ${imageFiles.length}...';

        try {
          // Read file bytes
          final fileBytes = await file.readAsBytes();
          final fileName = path.basename(file.path);

          // Create archive file
          final archiveFile =
              ArchiveFile(fileName, fileBytes.length, fileBytes);
          archive.addFile(archiveFile);

          } catch (e) {
          }
      }

      // Encode the archive to zip format
      final zipBytes = ZipEncoder().encode(archive);

      // Write the zip file
      final zipFile = File(zipFilePath);
      await zipFile.writeAsBytes(zipBytes);

      // Verify zip file was created and has content

      zipStatus.value = 'تم ضغط ${imageFiles.length} صورة بنجاح';

      showStatusSnackbar(
        'تم الضغط بنجاح',
        'تم ضغط ${imageFiles.length} صورة توقيع في الملف: ${path.basename(zipFilePath)}',
        isSuccess: true,
      );

      // After successful export, set hasNewSignatures to false
      hasNewSignatures.value = false;
    } catch (e) {
      zipStatus.value = 'حدث خطأ أثناء ضغط الصور: $e';
      showStatusSnackbar(
        'خطأ',
        'حدث خطأ أثناء ضغط الصور: $e',
        isSuccess: false,
      );
    } finally {
      isZipping.value = false;
    }
  }

  Color _getSignatureColor(String colorHex) {
    try {
      if (colorHex.length == 6) {
        colorHex = 'FF$colorHex';
      }

      if (!colorHex.startsWith('0x')) {
        colorHex = '0x$colorHex';
      }

      return Color(int.parse(colorHex));
    } catch (e) {
      return Colors.grey;
    }
  }

  static const Color _signatureBlue = AppColor.pdfBurnBlue;

  Color _getDefaultSignatureColor() {
    try {
      if (Get.isRegistered<MainPageController>()) {
        final mainCtrl = Get.find<MainPageController>();
        if (mainCtrl.mgrLevel == '1') {
          return AppColor.pdfBurnRed;
        } else if (mainCtrl.mgrLevel == '2') {
          return AppColor.pdfBurnGreen;
        } else {
          return _signatureBlue;
        }
      }

      if (Get.isRegistered<MyServices>()) {
        final prefs = Get.find<MyServices>().sharedPreferences;
        final direct =
            RealApiMapper.normalizeNumericId(prefs.getString('mgr_level'));
        if (direct == '1') return AppColor.pdfBurnRed;
        if (direct == '2') return AppColor.pdfBurnGreen;

        final loginUserJson = prefs.getString('login_user');
        if (loginUserJson != null && loginUserJson.isNotEmpty) {
          final loginUser = json.decode(loginUserJson);
          if (loginUser is Map) {
            final lvl = RealApiMapper.normalizeNumericId(
              loginUser['mgr_level'] ?? loginUser['MGR_LEVEL'],
            );
            if (lvl == '1') return AppColor.pdfBurnRed;
            if (lvl == '2') return AppColor.pdfBurnGreen;
          }
        }

        final userDataJson = prefs.getString('user_data');
        if (userDataJson != null && userDataJson.isNotEmpty) {
          final userData = json.decode(userDataJson);
          if (userData is Map) {
            final lvl = RealApiMapper.normalizeNumericId(
              userData['mgr_level'] ?? userData['MGR_LEVEL'],
            );
            if (lvl == '1') return AppColor.pdfBurnRed;
            if (lvl == '2') return AppColor.pdfBurnGreen;
          }
        }
      }
    } catch (_) {}
    return _signatureBlue;
  }

  Future<void> _showAddSignatureDialog(BuildContext context) async {
    final TextEditingController nameController = TextEditingController();
    Color selectedColor = _getDefaultSignatureColor();
    final initialStrokeWidth = Get.isRegistered<MyServices>()
        ? (Get.find<MyServices>()
                .sharedPreferences
                .getDouble('wared_last_stroke_width') ??
            10.0)
        : 10.0;
    double selectedStrokeWidth = initialStrokeWidth;
    bool isImageMode = false;
    String? selectedImagePath;
    Uint8List? signatureImageBg;
    var attachDateWithDate = false;
    late SignatureController dialogSignatureController;
    // Capture scaffold context before entering the dialog
    final BuildContext scaffoldContext = context;

    // Initialize the signature controller
    dialogSignatureController = SignatureController(
      penStrokeWidth: selectedStrokeWidth,
      penColor: selectedColor,
      exportBackgroundColor: Colors.transparent,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final labelColor = isDark ? Colors.white : AppColor.primaryColor;
            final fieldTextColor = isDark ? Colors.white : Colors.black87;
            final hintColor = isDark ? Colors.white54 : Colors.grey;
            final unselectedTabColor =
                isDark ? Colors.grey[700]! : const Color(0xFFF5F7FB);
            final unselectedTabTextColor =
                isDark ? Colors.white70 : Colors.black;

            Future<Uint8List?> buildCurrentDrawSignatureBytes() async {
              if (signatureImageBg == null &&
                  dialogSignatureController.isEmpty) {
                return null;
              }
              if (signatureImageBg != null &&
                  dialogSignatureController.isEmpty) {
                return signatureImageBg;
              }
              final drawn = await dialogSignatureController.toPngBytes();
              if (drawn == null || drawn.isEmpty) {
                return signatureImageBg;
              }
              if (signatureImageBg == null) {
                return drawn;
              }
              return mergeTransparentSignatureLayers(
                backgroundBytes: signatureImageBg!,
                overlayBytes: drawn,
                width: 1200,
                height: 700,
              );
            }

            final canvasHeight =
                (MediaQuery.of(context).size.height * 0.36).clamp(200.0, 300.0);

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Container(
                width: Get.width > 960 ? 900 : Get.width * 0.94,
                constraints: BoxConstraints(
                  maxHeight: Get.height * 0.9,
                  maxWidth: 920,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      isDark ? Colors.grey[900]! : Colors.white,
                      isDark ? Colors.grey[800]! : Colors.grey[50]!,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Fixed Header
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 16),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: isDark
                                ? Colors.grey[800]!
                                : Colors.grey.shade200,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColor.secondaryColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.draw,
                              color: AppColor.secondaryColor,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            "إضافة توقيع جديد",
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: labelColor,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: "Cairo",
                                ),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(
                              Icons.close,
                              color: Colors.red,
                              size: 28,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Scrollable Body
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Controls Section 1: Mode Switcher & Name Input
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 16,
                              runSpacing: 12,
                              children: [
                                // Signature Mode Switcher (Draw vs Upload)
                                Container(
                                  height: 42,
                                  width: 250,
                                  decoration: BoxDecoration(
                                    color: unselectedTabColor,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.grey[700]!
                                          : Colors.grey.shade300,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          borderRadius:
                                              const BorderRadius.horizontal(
                                                  right: Radius.circular(11)),
                                          onTap: () {
                                            setState(() {
                                              isImageMode = false;
                                            });
                                          },
                                          child: Container(
                                            height: double.infinity,
                                            decoration: BoxDecoration(
                                              color: !isImageMode
                                                  ? const Color(0xFF003A63)
                                                  : Colors.transparent,
                                              borderRadius:
                                                  const BorderRadius.horizontal(
                                                      right:
                                                          Radius.circular(11)),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.draw,
                                                  color: !isImageMode
                                                      ? Colors.white
                                                      : unselectedTabTextColor,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  "رسم التوقيع",
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color: !isImageMode
                                                        ? Colors.white
                                                        : unselectedTabTextColor,
                                                    fontSize: 13,
                                                    fontFamily: "Cairo",
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: InkWell(
                                          borderRadius:
                                              const BorderRadius.horizontal(
                                                  left: Radius.circular(11)),
                                          onTap: () {
                                            setState(() {
                                              isImageMode = true;
                                            });
                                          },
                                          child: Container(
                                            height: double.infinity,
                                            decoration: BoxDecoration(
                                              color: isImageMode
                                                  ? const Color(0xFF003A63)
                                                  : Colors.transparent,
                                              borderRadius:
                                                  const BorderRadius.horizontal(
                                                      left:
                                                          Radius.circular(11)),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.image,
                                                  color: isImageMode
                                                      ? Colors.white
                                                      : unselectedTabTextColor,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  "تحميل صورة",
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color: isImageMode
                                                        ? Colors.white
                                                        : unselectedTabTextColor,
                                                    fontSize: 13,
                                                    fontFamily: "Cairo",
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

                                // Signature Name (Optional)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      "اسم التوقيع (اختياري) : ",
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: labelColor,
                                        fontSize: 14,
                                        fontFamily: "Cairo",
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      height: 42,
                                      width: 200,
                                      child: TextField(
                                        controller: nameController,
                                        style: TextStyle(
                                          color: fieldTextColor,
                                          fontSize: 14,
                                          fontFamily: "Cairo",
                                        ),
                                        decoration: InputDecoration(
                                          hintText: "اختياري",
                                          hintStyle: TextStyle(
                                            color: hintColor,
                                            fontSize: 13,
                                            fontFamily: "Cairo",
                                          ),
                                          filled: true,
                                          fillColor: isDark
                                              ? Colors.grey[800]
                                              : Colors.grey[100],
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 8,
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            borderSide: BorderSide(
                                              color: isDark
                                                  ? Colors.grey[700]!
                                                  : AppColor.primaryColor
                                                      .withOpacity(0.4),
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            borderSide: const BorderSide(
                                              color: AppColor.primaryColor,
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),

                            // Controls Section 2: Colors & Stroke Width (when drawing mode)
                            if (!isImageMode) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                alignment: WrapAlignment.start,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 24,
                                runSpacing: 10,
                                children: [
                                  // Color Picker
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        "اللون : ",
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: labelColor,
                                          fontSize: 14,
                                          fontFamily: "Cairo",
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          color: isDark
                                              ? Colors.grey[800]
                                              : Colors.grey[100],
                                          border: Border.all(
                                            color: isDark
                                                ? Colors.grey[700]!
                                                : Colors.grey.shade300,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            AppColor.pdfBurnRed,
                                            Colors.black,
                                            _signatureBlue,
                                            AppColor.pdfBurnGreen,
                                          ].map((color) {
                                            final isSelected =
                                                selectedColor == color;
                                            return Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 4),
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                                onTap: () {
                                                  setState(() {
                                                    selectedColor = color;
                                                    dialogSignatureController
                                                        .dispose();
                                                    dialogSignatureController =
                                                        SignatureController(
                                                      penStrokeWidth:
                                                          selectedStrokeWidth,
                                                      penColor: color,
                                                      exportBackgroundColor:
                                                          Colors.transparent,
                                                    );
                                                  });
                                                },
                                                child: Container(
                                                  width: 32,
                                                  height: 32,
                                                  decoration: BoxDecoration(
                                                    color: color,
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color: isSelected
                                                          ? Colors.white
                                                          : Colors.transparent,
                                                      width: 2.5,
                                                    ),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: color.withOpacity(
                                                            isSelected
                                                                ? 0.45
                                                                : 0.15),
                                                        blurRadius:
                                                            isSelected ? 6 : 2,
                                                        offset:
                                                            const Offset(0, 1),
                                                      ),
                                                    ],
                                                  ),
                                                  child: isSelected
                                                      ? const Icon(
                                                          Icons.check,
                                                          color: Colors.white,
                                                          size: 18,
                                                        )
                                                      : null,
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    ],
                                  ),

                                  // Stroke Width Dropdown
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        "سمك الخط : ",
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: labelColor,
                                          fontSize: 14,
                                          fontFamily: "Cairo",
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        height: 40,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? Colors.grey[800]
                                              : Colors.grey.shade100,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: isDark
                                                ? Colors.grey[700]!
                                                : Colors.grey.shade300,
                                          ),
                                        ),
                                        child: DropdownButtonHideUnderline(
                                          child: DropdownButton<double>(
                                            dropdownColor: isDark
                                                ? Colors.grey[850]
                                                : Colors.white,
                                            value: selectedStrokeWidth,
                                            items: [
                                              for (final width in [
                                                5.0,
                                                6.0,
                                                7.0,
                                                8.0,
                                                10.0
                                              ])
                                                DropdownMenuItem(
                                                  value: width,
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Container(
                                                        width: 20,
                                                        height: (width / 2)
                                                            .clamp(2.0, 6.0),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: isDark
                                                              ? Colors.white
                                                              : Colors.black87,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(2),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Text(
                                                        width.toInt().toString(),
                                                        style: TextStyle(
                                                          fontSize: 14,
                                                          fontFamily: "Cairo",
                                                          color: fieldTextColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                            onChanged:
                                                (double? newValue) async {
                                              if (newValue != null) {
                                                setState(() {
                                                  selectedStrokeWidth =
                                                      newValue;
                                                  dialogSignatureController
                                                      .dispose();
                                                  dialogSignatureController =
                                                      SignatureController(
                                                    penStrokeWidth:
                                                        selectedStrokeWidth,
                                                    penColor: selectedColor,
                                                    exportBackgroundColor:
                                                        Colors.transparent,
                                                  );
                                                });
                                                if (Get.isRegistered<
                                                    MyServices>()) {
                                                  await Get.find<MyServices>()
                                                      .sharedPreferences
                                                      .setDouble(
                                                          'wared_last_stroke_width',
                                                          selectedStrokeWidth);
                                                }
                                              }
                                            },
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],

                            const SizedBox(height: 16),

                            // Signature Canvas or Image Area
                            if (isImageMode) ...[
                              Center(
                                child: Container(
                                  height: canvasHeight,
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Theme.of(context)
                                          .primaryColor
                                          .withOpacity(0.3),
                                    ),
                                    color: isDark
                                        ? Colors.grey[800]
                                        : Colors.grey[100],
                                  ),
                                  child: selectedImagePath != null
                                      ? Stack(
                                          children: [
                                            Align(
                                              alignment: Alignment.center,
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                child: Image.file(
                                                  File(selectedImagePath!),
                                                  fit: BoxFit.contain,
                                                ),
                                              ),
                                            ),
                                            Positioned(
                                              top: 8,
                                              left: 8,
                                              child: InkWell(
                                                onTap: () {
                                                  setState(() {
                                                    selectedImagePath = null;
                                                  });
                                                },
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.all(8),
                                                  decoration:
                                                      const BoxDecoration(
                                                    color: Colors.red,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(
                                                    Icons.delete,
                                                    color: Colors.white,
                                                    size: 20,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        )
                                      : InkWell(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          onTap: () async {
                                            FilePickerResult? result =
                                                await FilePicker.platform
                                                    .pickFiles(
                                              type: FileType.image,
                                              allowMultiple: false,
                                            );
                                            if (result != null) {
                                              setState(() {
                                                selectedImagePath =
                                                    result.files.single.path;
                                              });
                                            }
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.all(16.0),
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                const Icon(
                                                  Icons
                                                      .add_photo_alternate_outlined,
                                                  size: 48,
                                                  color:
                                                      AppColor.secondaryColor,
                                                ),
                                                const SizedBox(height: 10),
                                                Text(
                                                  "اضغط لاختيار صورة التوقيع",
                                                  style: TextStyle(
                                                    color: labelColor,
                                                    fontSize: 15,
                                                    fontFamily: "Cairo",
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            ] else ...[
                              Stack(
                                children: [
                                  Container(
                                    height: canvasHeight,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: Theme.of(context)
                                            .primaryColor
                                            .withOpacity(0.3),
                                      ),
                                      color: Colors.white,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (signatureImageBg != null)
                                            Image.memory(signatureImageBg!,
                                                fit: BoxFit.contain),
                                          Signature(
                                            controller:
                                                dialogSignatureController,
                                            backgroundColor:
                                                Colors.transparent,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Bottom-left inside canvas: Undo & Clear buttons
                                  Positioned(
                                    bottom: 12,
                                    left: 12,
                                    child: Row(
                                      children: [
                                        Tooltip(
                                          message: 'تراجع',
                                          child: InkWell(
                                            onTap: () {
                                              dialogSignatureController.undo();
                                            },
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            child: Container(
                                              width: 38,
                                              height: 38,
                                              decoration: BoxDecoration(
                                                color: Colors.amber.shade600,
                                                shape: BoxShape.circle,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withOpacity(0.15),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: const Icon(
                                                Icons.undo_rounded,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Tooltip(
                                          message: 'مسح التوقيع',
                                          child: InkWell(
                                            onTap: () {
                                              setState(() {
                                                signatureImageBg = null;
                                                dialogSignatureController
                                                    .clear();
                                              });
                                            },
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            child: Container(
                                              width: 38,
                                              height: 38,
                                              decoration: BoxDecoration(
                                                color: Colors.red.shade600,
                                                shape: BoxShape.circle,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withOpacity(0.15),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: const Icon(
                                                Icons.delete_outline,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Bottom-right inside canvas: Today's date checkbox
                                  Positioned(
                                    bottom: 12,
                                    right: 12,
                                    child: Material(
                                      color: Colors.white.withOpacity(0.92),
                                      borderRadius: BorderRadius.circular(8),
                                      elevation: 2,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () {
                                          setState(() {
                                            attachDateWithDate =
                                                !attachDateWithDate;
                                          });
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SizedBox(
                                                width: 24,
                                                height: 24,
                                                child: Checkbox(
                                                  value: attachDateWithDate,
                                                  onChanged: (value) {
                                                    setState(() {
                                                      attachDateWithDate =
                                                          value ?? false;
                                                    });
                                                  },
                                                  materialTapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              Icon(
                                                Icons.calendar_today_rounded,
                                                size: 14,
                                                color: attachDateWithDate
                                                    ? AppColor.primaryColor
                                                    : Colors.grey.shade700,
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                'بتاريخ اليوم',
                                                style: TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13,
                                                  color: Colors.black87,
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
                            ],

                            const SizedBox(height: 20),

                            // Dialog Action Buttons: Save & Cancel
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 170,
                                  height: 46,
                                  child: ElevatedButton.icon(
                                    icon: const Icon(Icons.check_circle_outline,
                                        size: 20),
                                    label: const Text(
                                      "حفظ التوقيع",
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        fontFamily: "Cairo",
                                      ),
                                    ),
                                    onPressed: () async {
                                      final trimmedName =
                                          nameController.text.trim();
                                      final signatureName = trimmedName.isEmpty
                                          ? 'توقيع'
                                          : trimmedName;

                                      String? signaturePath;
                                      if (isImageMode) {
                                        if (selectedImagePath == null) {
                                          ScaffoldMessenger.of(scaffoldContext)
                                              .showSnackBar(const SnackBar(
                                                  content: Text(
                                                      'يرجى اختيار صورة التوقيع')));
                                          return;
                                        }
                                        signaturePath = selectedImagePath;
                                      } else {
                                        if (dialogSignatureController
                                                .isNotEmpty ||
                                            signatureImageBg != null) {
                                          final Uint8List? signatureData =
                                              await buildCurrentDrawSignatureBytes();
                                          if (signatureData != null) {
                                            final Directory appDir = Directory(
                                                "/storage/emulated/0/Download");
                                            final Directory imagesDir =
                                                Directory(
                                                    "${appDir.path}/Images");
                                            if (!await imagesDir.exists()) {
                                              await imagesDir.create(
                                                  recursive: true);
                                            }
                                            final String fileName =
                                                trimmedName.isEmpty
                                                    ? 'توقيع_${DateTime.now().millisecondsSinceEpoch}.png'
                                                    : '$signatureName.png';
                                            final File file = File(
                                                '${imagesDir.path}/$fileName');
                                            await file
                                                .writeAsBytes(signatureData);
                                            signaturePath = file.path;
                                          }
                                        } else {
                                          ScaffoldMessenger.of(scaffoldContext)
                                              .showSnackBar(const SnackBar(
                                                  content:
                                                      Text('يرجى رسم التوقيع')));
                                          return;
                                        }
                                      }

                                      // Save signature
                                      await controller
                                          .addSignature(
                                        name: signatureName,
                                        signaturePath: signaturePath!,
                                        color: selectedColor.value
                                            .toRadixString(16)
                                            .substring(2),
                                        withDate: !isImageMode &&
                                            attachDateWithDate,
                                        dateStrokeWidth: !isImageMode &&
                                                attachDateWithDate
                                            ? selectedStrokeWidth
                                            : null,
                                      )
                                          .then((_) {
                                        logSignatureDate(
                                          'signature_page saved',
                                          {
                                            'name': signatureName,
                                            'attachDateWithDate':
                                                attachDateWithDate,
                                            'isImageMode': isImageMode,
                                          },
                                        );
                                        hasNewSignatures.value = true;
                                        Navigator.of(context).pop();
                                        showStatusSnackbar(
                                          'نجح',
                                          'تم إضافة التوقيع بنجاح',
                                          isSuccess: true,
                                        );
                                      });
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColor.primaryColor,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12),
                                      ),
                                      elevation: 2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                SizedBox(
                                  width: 130,
                                  height: 46,
                                  child: OutlinedButton.icon(
                                    icon: const Icon(Icons.close, size: 20),
                                    label: const Text(
                                      "إلغاء",
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        fontFamily: "Cairo",
                                      ),
                                    ),
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                      side: BorderSide(
                                        color: isDark
                                            ? Colors.grey[700]!
                                            : Colors.grey.shade400,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).then((_) {
      dialogSignatureController.dispose();
      setState(() {});
    });
  }

  // Color _getSignatureColor(String signatureName) {
  //   switch (signatureName.toUpperCase()) {
  //     case 'Red':
  //       return Colors.red;
  //     case 'Black':
  //       return Colors.black;
  //     case 'GREEN':
  //       return Colors.green;
  //     case 'BLUE':
  //       return Colors.blue;
  //     default:
  //       return Colors.grey;
  //   }
  // }
}
