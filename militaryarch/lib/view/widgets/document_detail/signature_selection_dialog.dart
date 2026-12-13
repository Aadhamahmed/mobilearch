// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/model/signature_model.dart' as model;
import 'package:signature/signature.dart';
import 'dart:ui' as ui;

class SignatureSelectionDialog extends StatefulWidget {
  final Function(Uint8List) onSignatureSelected;
  final String documentType; // 'wared' or 'sader'

  const SignatureSelectionDialog({
    super.key,
    required this.onSignatureSelected,
    required this.documentType,
  });

  @override
  State<SignatureSelectionDialog> createState() => _SignatureSelectionDialogState();
}

class _SignatureSelectionDialogState extends State<SignatureSelectionDialog> {
  late final ImportSignaturesController _signatureController;
  late final TabController _tabController;
  final _signaturePadKey = GlobalKey<SignaturePadState>();
  bool _hasDrawnSignature = false;

  @override
  void initState() {
    super.initState();
    // Get existing signatures controller
    _signatureController = Get.put(ImportSignaturesController());
    _tabController = TabController(length: 2, vsync: Scaffold.of(context));
    _signatureController.loadExistingSignatures();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.7,
        height: MediaQuery.of(context).size.height * 0.8,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header with title and close button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'اختر أو ارسم التوقيع',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Tab bar to switch between existing signatures and drawing pad
            TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: 'التوقيعات المحفوظة'),
                Tab(text: 'رسم توقيع جديد'),
              ],
              labelStyle: const TextStyle(fontWeight: FontWeight.bold),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal),
            ),
            
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Existing signatures
                  _buildExistingSignaturesTab(),
                  
                  // Tab 2: Signature pad
                  _buildSignaturePadTab(),
                ],
              ),
            ),
            
            // Action buttons at the bottom
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.cancel, color: Colors.red),
                  label: const Text('إلغاء'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                ),
                const SizedBox(width: 16),
                ElevatedButton.icon(
                  onPressed: _handleSignatureSelection,
                  icon: const Icon(Icons.check),
                  label: const Text('اختيار'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Build the tab with existing signatures from the database
  Widget _buildExistingSignaturesTab() {
    return Obx(() {
      if (_signatureController.existingSignatures
          .where((s) => s.isLocal && s.signaturePath.isNotEmpty)
          .isEmpty) {
        return const Center(
          child: Text(
            'لا توجد توقيعات محفوظة',
            style: TextStyle(fontSize: 16),
          ),
        );
      }

      final localSignatures = _signatureController.existingSignatures
          .where((s) => s.isLocal && s.signaturePath.isNotEmpty)
          .toList();

      return GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: 1.5,
        ),
        itemCount: localSignatures.length,
        itemBuilder: (context, index) {
          final signature = localSignatures[index];
          if (signature.signaturePath.isEmpty) {
            return const SizedBox(); // Skip signatures without a path
          }
          
          return GestureDetector(
            onTap: () => _selectExistingSignature(signature),
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: Colors.blue.withOpacity(0.5),
                  width: 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Image.file(
                        File(signature.signaturePath),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    color: Colors.blue.withOpacity(0.1),
                    child: Text(
                      signature.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    });
  }

  // Build the tab with signature pad for drawing new signatures
  Widget _buildSignaturePadTab() {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SignaturePad(
                  key: _signaturePadKey,
                  onChanged: (hasSignature) {
                    setState(() => _hasDrawnSignature = hasSignature);
                  },
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: () {
                  if (_signaturePadKey.currentState != null) {
                    _signaturePadKey.currentState!.clear();
                  }
                },
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                label: const Text('مسح'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
  // Handle selection of an existing signature
                void _selectExistingSignature(model.Signature signature) async {
                try {
                  final file = File(signature.signaturePath);
                  if (await file.exists()) {
                    final bytes = await file.readAsBytes();

                    // Update the last_used timestamp for this signature
                    if (signature.id != null) {
                      final importSignaturesController = Get.find<ImportSignaturesController>();
                      await importSignaturesController.updateSignatureLastUsed(signature.id!);
                      
                      // Store this as the last chosen signature for fast signature based on document type
                      if (widget.documentType == 'wared') {
                        importSignaturesController.lastChosenSignatureWared.value = signature;
                      } else if (widget.documentType == 'sader') {
                        importSignaturesController.lastChosenSignatureSader.value = signature;
                      }
                    }

                    widget.onSignatureSelected(bytes);
                    Navigator.of(context).pop();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('ملف التوقيع غير موجود')),
                    );
                  }
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('حدث خطأ أثناء تحميل التوقيع: $e')),
                  );
                }
              }

  // Handle signature selection (from either tab)
  void _handleSignatureSelection() async {
    // If we're on the signature pad tab and have a signature
    if (_tabController.index == 1 && _hasDrawnSignature) {
      if (_signaturePadKey.currentState != null) {
        final signatureImage = await _signaturePadKey.currentState!.toImage();
        if (signatureImage != null) {
          widget.onSignatureSelected(signatureImage);
          Navigator.of(context).pop();
        }
      }
    } else if (_tabController.index == 0) {
      // If we're on the existing signatures tab, show a message to select one
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء اختيار توقيع من القائمة')),
      );
    } else {
      // If we're on the signature pad tab but don't have a signature
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء رسم التوقيع أولا')),
      );
    }
  }
}

// Signature Pad Widget for drawing new signatures
class SignaturePad extends StatefulWidget {
  final Function(bool) onChanged;

  const SignaturePad({
    super.key,
    required this.onChanged,
  });

  @override
  SignaturePadState createState() => SignaturePadState();
}

class SignaturePadState extends State<SignaturePad> {
  late SignatureController _controller;
  bool _hasSignature = false;

  @override
  void initState() {
    super.initState();
    _controller = SignatureController(
      penStrokeWidth: 10,
      penColor: AppColor.pdfBurnRed,
      exportBackgroundColor: Colors.transparent,
    );
    
    _controller.addListener(() {
      final hasSignature = _controller.isNotEmpty;
      if (hasSignature != _hasSignature) {
        setState(() => _hasSignature = hasSignature);
        widget.onChanged(hasSignature);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void clear() {
    _controller.clear();
  }

  Future<Uint8List?> toImage() async {
    if (_controller.isEmpty) return null;
    
    final signature = await _controller.toPngBytes();
    if (signature == null) return null;
    
    // Convert the signature to have transparency
    final codec = await ui.instantiateImageCodec(signature);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }  @override
  Widget build(BuildContext context) {
    // Using the Signature widget from the signature package
    return Container(
      color: Colors.white,
      child: Signature(
        controller: _controller,
        backgroundColor: Colors.white,
        height: double.infinity,
        width: double.infinity,
      ),
    );
  }
}
