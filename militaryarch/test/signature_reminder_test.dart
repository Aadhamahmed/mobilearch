import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/manual_signature_confirm_dialog.dart';

void main() {
  bool ask({
    bool enabled = false,
    bool toManager = false,
    bool pendingSignature = false,
    bool unsaved = false,
  }) =>
      shouldAskForSignature(
        reminderEnabled: enabled,
        isSendToManager: toManager,
        hasPendingSignature: pendingSignature,
        hasUnsavedChanges: unsaved,
      );

  group('حفظ وإرسال', () {
    test('الإعداد غير مفعّل: مفيش تنبيه خالص', () {
      expect(ask(), isFalse);
      expect(ask(unsaved: true), isFalse);
    });

    test('الإعداد مفعّل ومفيش توقيع: تنبيه حتى لو مفيش تعديلات', () {
      expect(ask(enabled: true), isTrue);
      expect(ask(enabled: true, unsaved: true), isTrue);
    });

    test('الإعداد مفعّل ومعاه توقيع سريع: مفيش تنبيه', () {
      expect(
        ask(enabled: true, pendingSignature: true, unsaved: true),
        isFalse,
      );
    });
  });

  group('إرسال للمدير (السلوك القديم)', () {
    test('تنبيه لو في تعديلات ومفيش توقيع، بغض النظر عن الإعداد', () {
      expect(ask(toManager: true, unsaved: true), isTrue);
      expect(ask(toManager: true, enabled: true, unsaved: true), isTrue);
      expect(ask(toManager: true), isFalse);
      expect(
        ask(toManager: true, pendingSignature: true, unsaved: true),
        isFalse,
      );
    });
  });
}
