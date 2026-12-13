/// مكاتبات وارد رُفعت بنجاح ثم حُذفت محليًا.
/// [clear] يُستدعى قبل التحديث/الـ poll لمحاذاة العدد مع السيرفر،
/// لكن المكاتبات المُثبَّتة (إرسال للمدير) تبقى مستبعدة حتى لا ترجع كوارد جديد.
class WaredSyncedAway {
  WaredSyncedAway._();

  static final Set<String> _ids = <String>{};
  static final Set<String> _pinned = <String>{};

  static void remember(String documentId, {bool pin = false}) {
    final id = documentId.trim();
    if (id.isEmpty) return;
    _ids.add(id);
    if (pin) _pinned.add(id);
  }

  static bool contains(String documentId) {
    final id = documentId.trim();
    if (id.isEmpty) return false;
    return _ids.contains(id) || _pinned.contains(id);
  }

  /// يُستدعى قبل جلب Wareddocs (تحديث / poll / لوجين) لمحاذاة العدد مع السيرفر.
  /// لا يمسح المكاتبات المُثبَّتة بعد إرسال للمدير.
  static void clear() {
    if (_ids.isEmpty) return;
    _ids
      ..clear()
      ..addAll(_pinned);
  }

  static Set<String> get ids => Set<String>.unmodifiable({..._ids, ..._pinned});
}
