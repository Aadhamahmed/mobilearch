import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:signature/signature.dart';

class SignatureDialog extends StatefulWidget {
  final Function(Uint8List) onSignatureSelected;

  const SignatureDialog({
    super.key,
    required this.onSignatureSelected,
  });

  @override
  State<SignatureDialog> createState() => _SignatureDialogState();
}

class _SignatureDialogState extends State<SignatureDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ImportSignaturesController _signaturesController =
      Get.put(ImportSignaturesController());
  final SignatureController _signatureController = SignatureController(
    penStrokeWidth: 10,
    penColor: AppColor.pdfBurnRed,
    exportBackgroundColor: Colors.transparent,
  );
  Uint8List? _signatureImageBg;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _signaturesController.loadExistingSignatures();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _signatureController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        width: Get.width * 0.7,
        height: Get.height * 0.7,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Header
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

            // Tab bar
            TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: 'توقيعات محفوظة'),
                Tab(text: 'توقيع جديد'),
              ],
            ),

            // Tab content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Existing signatures tab
                  _buildExistingSignaturesTab(),

                  // Drawing pad tab
                  _buildSignatureDrawingTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Build the tab for selecting from existing signatures
  Widget _buildExistingSignaturesTab() {
    return Obx(() {
      if (_signaturesController.existingSignatures.isEmpty) {
        return const Center(
          child: Text('لا توجد توقيعات محفوظة'),
        );
      }

      return GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: _signaturesController.existingSignatures.length,
        itemBuilder: (context, index) {
          final signature = _signaturesController.existingSignatures[index];
          if (signature.signaturePath.isEmpty) {
            return const SizedBox.shrink();
          }

          return InkWell(
            onTap: () async {
              try {
                final file = File(signature.signaturePath);
                if (await file.exists()) {
                  final bytes = await file.readAsBytes();
                  widget.onSignatureSelected(bytes);
                  Navigator.of(context).pop();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('ملف التوقيع غير موجود')),
                  );
                }
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('حدث خطأ أثناء تحميل التوقيع')),
                );
              }
            },
            child: Card(
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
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
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(8),
                        bottomRight: Radius.circular(8),
                      ),
                    ),
                    child: Text(
                      signature.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.bold),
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

  // Build the tab for drawing a new signature
  Widget _buildSignatureDrawingTab() {
    return Column(
      children: [
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_signatureImageBg != null)
                    Image.memory(_signatureImageBg!, fit: BoxFit.contain),
                  Signature(
                    controller: _signatureController,
                    backgroundColor: Colors.transparent,
                  ),
                ],
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            ElevatedButton.icon(
              onPressed: () => setState(() {
                _signatureImageBg = null;
                _signatureController.clear();
              }),
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              label: const Text('مسح الكل'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _signatureController.undo(),
              icon: const Icon(Icons.undo, color: Colors.blue),
              label: const Text('تراجع'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.blue,
                side: const BorderSide(color: Colors.blue),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                final signatureData = _signatureController.isNotEmpty
                    ? await _signatureController.toPngBytes()
                    : _signatureImageBg;
                if (signatureData != null) {
                  widget.onSignatureSelected(signatureData);
                  Navigator.of(context).pop();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('الرجاء رسم التوقيع أولاً')),
                  );
                }
              },
              icon: const Icon(Icons.check),
              label: const Text('استخدام'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
