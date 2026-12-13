import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/model/signature_model.dart';

/// زر تعديل اسم التوقيع (بدون Tooltip لتجنب تعارض Overlay).
Widget signatureEditNameButton({
  required VoidCallback onTap,
  double size = 28,
}) {
  return Semantics(
    label: 'تعديل اسم التوقيع',
    button: true,
    child: InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColor.primaryColor,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Icon(Icons.edit, color: Colors.white, size: size * 0.55),
      ),
    ),
  );
}

/// زر حذف التوقيع — نفس أسلوب أزرار حافة الكارد.
Widget signatureDeleteCardButton({
  required VoidCallback onTap,
  double size = 28,
}) {
  return Semantics(
    label: 'حذف التوقيع',
    button: true,
    child: InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.red,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Icon(Icons.delete, color: Colors.white, size: size * 0.55),
      ),
    ),
  );
}

/// حوار تعديل الاسم — StatefulWidget يدير دورة حياة الـ controller.
Future<String?> showRenameSignatureNameDialog(
  BuildContext context,
  ImportSignaturesController controller,
  Signature signature, {
  bool useRootNavigator = true,
}) async {
  if (signature.id == null) {
    showStatusSnackbar(
      'خطأ',
      'لا يمكن تعديل اسم هذا التوقيع',
      isSuccess: false,
    );
    return null;
  }

  if (!context.mounted) return null;

  return showDialog<String>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: true,
    builder: (dialogContext) {
      return _RenameSignatureDialog(
        controller: controller,
        signature: signature,
      );
    },
  );
}

class _RenameSignatureDialog extends StatefulWidget {
  const _RenameSignatureDialog({
    required this.controller,
    required this.signature,
  });

  final ImportSignaturesController controller;
  final Signature signature;

  @override
  State<_RenameSignatureDialog> createState() => _RenameSignatureDialogState();
}

class _RenameSignatureDialogState extends State<_RenameSignatureDialog> {
  late final TextEditingController _nameController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.signature.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    final trimmed = _nameController.text.trim();
    final ok = await widget.controller.renameSignature(
      signatureId: widget.signature.id!,
      oldName: widget.signature.name,
      newName: trimmed,
    );

    if (!mounted) return;

    setState(() => _saving = false);

    if (ok) {
      Navigator.of(context).pop(trimmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : AppColor.primaryColor;
    final fieldTextColor = isDark ? Colors.white : Colors.black87;
    final hintColor = isDark ? Colors.white54 : Colors.grey;

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1E3A4A) : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      title: Text(
        'تعديل اسم التوقيع',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: titleColor,
          fontWeight: FontWeight.bold,
          fontSize: 22,
        ),
      ),
      content: SizedBox(
        width: 320,
        child: TextField(
          controller: _nameController,
          autofocus: true,
          textAlign: TextAlign.center,
          enabled: !_saving,
          style: TextStyle(color: fieldTextColor),
          decoration: InputDecoration(
            hintText: 'اسم التوقيع',
            hintStyle: TextStyle(color: hintColor),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onSubmitted: (_) => _save(),
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        SizedBox(
          width: 120,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColor.primaryColor,
              foregroundColor: Colors.white,
            ),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('حفظ'),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 120,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.grey,
              foregroundColor: isDark ? Colors.white : Colors.black87,
            ),
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
        ),
      ],
    );
  }
}
