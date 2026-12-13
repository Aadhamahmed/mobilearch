/// مكاتبات وارد رُفعت بنجاح ثم حُذفت محليًا.
/// تُستخدم لتصفية قائمة التنقل؛ المرآة عند التحديث/الـ poll تتجاهلها
/// حتى يتطابق العدد مع السيرفر (انظر [clear] قبل الجلب).
class WaredSyncedAway {
  WaredSyncedAway._();

  static final Set<String> _ids = <String>{};

  static void remember(String documentId) {
    final id = documentId.trim();
    if (id.isEmpty) return;
    _ids.add(id);
  }

  static bool contains(String documentId) {
    final id = documentId.trim();
    if (id.isEmpty) return false;
    return _ids.contains(id);
  }

  /// يُستدعى قبل جلب Wareddocs (تحديث / poll / لوجين) لمحاذاة العدد مع السيرفر.
  static void clear() {
    if (_ids.isEmpty) return;
    _ids.clear();
  }

  static Set<String> get ids => Set<String>.unmodifiable(_ids);
}
