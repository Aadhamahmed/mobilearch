import 'dart:async';

import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/notes/notes_store.dart';
import 'package:newmsdcarcheive/core/notes/notes_tour.dart';
import 'package:newmsdcarcheive/core/notes/user_note.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_card.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_editor.dart';

enum _NoteSort { newest, oldest, title }

/// تاب «ملاحظاتي» — ملاحظات خاصة بالمستخدم محفوظة محلياً (أونلاين وأوفلاين).
class MyNotesPage extends StatefulWidget {
  const MyNotesPage({super.key, this.active = true, this.tour});

  /// التاب ظاهرة حالياً — تُحدَّث القائمة عند فتحها.
  final bool active;

  /// مقابض دليل لوحة المعلومات. فاضية لو الصفحة مش جوه الدليل.
  final NotesTourHandles? tour;

  @override
  State<MyNotesPage> createState() => _MyNotesPageState();
}

class _MyNotesPageState extends State<MyNotesPage>
    with AutomaticKeepAliveClientMixin {
  static const _accent = Color(0xFF0D91E8);

  final TextEditingController _search = TextEditingController();
  String _owner = '';
  List<UserNote> _notes = const [];
  bool _loaded = false;
  bool _grid = true;
  String _query = '';
  _NoteSort _sort = _NoteSort.newest;

  UserNote? _editing;
  bool _editingPersisted = false;

  @override
  bool get wantKeepAlive => _editing != null;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _bindTour(widget.tour);
  }

  /// يربط دوال الدليل: فتح ملاحظة جديدة وإغلاق المحرر أثناء الجولة.
  void _bindTour(NotesTourHandles? tour) {
    if (tour == null) return;
    tour.isEditorOpen = _tourIsEditorOpen;
    tour.openNewNote = _tourOpenNew;
    tour.closeEditor = _tourCloseEditor;
  }

  void _unbindTour(NotesTourHandles? tour) {
    if (tour == null) return;
    if (tour.isEditorOpen == _tourIsEditorOpen) tour.isEditorOpen = null;
    if (tour.openNewNote == _tourOpenNew) tour.openNewNote = null;
    if (tour.closeEditor == _tourCloseEditor) tour.closeEditor = null;
  }

  bool _tourIsEditorOpen() => _editing != null;

  void _tourOpenNew() {
    if (_editing == null) _newNote();
  }

  void _tourCloseEditor() {
    if (_editing != null && mounted) unawaited(_onEditorClosed());
  }

  @override
  void didUpdateWidget(covariant MyNotesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tour != widget.tour) {
      _unbindTour(oldWidget.tour);
      _bindTour(widget.tour);
    }
    if (!oldWidget.active && widget.active && _editing == null) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _unbindTour(widget.tour);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final owner = NotesStore.currentOwnerId();
    final notes = await NotesStore.list(owner);
    if (!mounted) return;
    setState(() {
      _owner = owner;
      _notes = notes;
      _loaded = true;
    });
  }

  void _openEditor(UserNote note, {required bool persisted}) {
    setState(() {
      _editing = note;
      _editingPersisted = persisted;
    });
    updateKeepAlive();
  }

  void _newNote() {
    final owner = _owner.isNotEmpty ? _owner : NotesStore.currentOwnerId();
    if (owner.isEmpty) {
      showStatusSnackbar(
        'ملاحظاتي',
        'تعذّر تحديد المستخدم الحالي، سجّل الدخول وأعد المحاولة',
        isSuccess: false,
      );
      return;
    }
    _owner = owner;
    _openEditor(UserNote.create(owner), persisted: false);
  }

  Future<void> _onEditorClosed() async {
    setState(() => _editing = null);
    updateKeepAlive();
    await _load();
  }

  List<UserNote> get _visible {
    final q = _query.trim().toLowerCase();
    final list = _notes.where((n) {
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) ||
          n.plainText.toLowerCase().contains(q);
    }).toList();
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      switch (_sort) {
        case _NoteSort.newest:
          return b.updatedAt.compareTo(a.updatedAt);
        case _NoteSort.oldest:
          return a.updatedAt.compareTo(b.updatedAt);
        case _NoteSort.title:
          return a.displayTitle.compareTo(b.displayTitle);
      }
    });
    return list;
  }

  static String _sortLabel(_NoteSort sort) {
    switch (sort) {
      case _NoteSort.newest:
        return 'الأحدث أولاً';
      case _NoteSort.oldest:
        return 'الأقدم أولاً';
      case _NoteSort.title:
        return 'بالعنوان';
    }
  }

  Future<void> _replace(UserNote updated) async {
    await NotesStore.upsert(updated);
    if (!mounted) return;
    setState(() {
      _notes = [
        for (final n in _notes) n.id == updated.id ? updated : n,
      ];
    });
  }

  Future<void> _onMenu(UserNote note, NoteMenuAction action) async {
    switch (action) {
      case NoteMenuAction.pin:
        await _replace(note.copyWith(pinned: !note.pinned));
      case NoteMenuAction.color:
        final picked = await _pickColor(note.color);
        if (picked != null && picked != note.color) {
          await _replace(note.copyWith(color: picked));
        }
      case NoteMenuAction.delete:
        final ok = await _confirmDelete(note);
        if (ok != true) return;
        await NotesStore.delete(note);
        if (!mounted) return;
        setState(() => _notes = _notes.where((n) => n.id != note.id).toList());
    }
  }

  Future<bool?> _confirmDelete(UserNote note) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الملاحظة'),
        content: Text('هل تريد حذف «${note.displayTitle}» نهائياً؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
  }

  Future<int?> _pickColor(int current) {
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('لون الكرت'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < kNoteAccents.length; i++)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, i),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: kNoteAccents[i] ?? Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: current == i ? _accent : Colors.grey.shade400,
                      width: current == i ? 3 : 1.2,
                    ),
                  ),
                  child: kNoteAccents[i] == null
                      ? const Icon(Icons.format_color_reset_rounded, size: 20)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final editing = _editing;
    if (editing != null) {
      return NoteEditor(
        key: ValueKey(editing.id),
        note: editing,
        persisted: _editingPersisted,
        onClose: (_) => unawaited(_onEditorClosed()),
        tour: widget.tour,
      );
    }
    return _buildList(context);
  }

  Widget _buildList(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visible = _visible;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyedSubtree(
            key: widget.tour?.toolbarKey,
            child: _toolbar(isDark),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: KeyedSubtree(
              key: widget.tour?.listAreaKey,
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : visible.isEmpty
                      ? _emptyState(isDark)
                      : _grid
                          ? GridView.builder(
                              padding: const EdgeInsets.only(bottom: 12),
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 290,
                                mainAxisExtent: 190,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                              ),
                              itemCount: visible.length,
                              itemBuilder: (context, i) =>
                                  _card(visible[i], false),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.only(bottom: 12),
                              itemCount: visible.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, i) => SizedBox(
                                height: 84,
                                child: _card(visible[i], true),
                              ),
                            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(UserNote note, bool compact) {
    return NoteCard(
      key:
          ValueKey('${note.id}_${note.updatedAt}_${note.color}_${note.pinned}'),
      note: note,
      compact: compact,
      onOpen: () => _openEditor(note, persisted: true),
      onMenu: (a) => unawaited(_onMenu(note, a)),
      onToggleCheck: (index) {
        final updated = note.toggleChecklistLine(index);
        if (updated != null) unawaited(_replace(updated));
      },
    );
  }

  Widget _toolbar(bool isDark) {
    final fieldFill =
        isDark ? const Color(0xFF123B52) : const Color(0xFFF4F7FB);
    final border = isDark ? const Color(0xFF2A4559) : const Color(0xFFD5DEE8);
    final muted = isDark ? Colors.white70 : const Color(0xFF475569);

    Widget viewButton(IconData icon, bool selected, VoidCallback onTap) {
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 34,
          decoration: BoxDecoration(
            color: selected ? _accent : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 19, color: selected ? Colors.white : muted),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return Row(
          children: [
            FilledButton.icon(
              onPressed: _newNote,
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text(
                'ملاحظة جديدة',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 44,
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'بحث في الملاحظات',
                    prefixIcon: const Icon(Icons.search_rounded, size: 21),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          ),
                    filled: true,
                    fillColor: fieldFill,
                    contentPadding: EdgeInsets.zero,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _accent, width: 1.4),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: fieldFill,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              child: Row(
                children: [
                  viewButton(Icons.grid_view_rounded, _grid,
                      () => setState(() => _grid = true)),
                  viewButton(Icons.view_list_rounded, !_grid,
                      () => setState(() => _grid = false)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            PopupMenuButton<_NoteSort>(
              tooltip: 'ترتيب: ${_sortLabel(_sort)}',
              onSelected: (v) => setState(() => _sort = v),
              itemBuilder: (_) => [
                for (final s in _NoteSort.values)
                  PopupMenuItem(value: s, child: Text(_sortLabel(s))),
              ],
              child: Container(
                height: 44,
                width: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fieldFill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: Icon(Icons.swap_vert_rounded, size: 20, color: muted),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _emptyState(bool isDark) {
    final muted = isDark ? Colors.white54 : const Color(0xFF94A3B8);
    final searching = _query.trim().isNotEmpty;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            searching ? Icons.search_off_rounded : Icons.sticky_note_2_outlined,
            size: 64,
            color: muted,
          ),
          const SizedBox(height: 12),
          Text(
            searching ? 'لا توجد ملاحظات مطابقة للبحث' : 'لا توجد ملاحظات بعد',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: muted,
            ),
          ),
          if (!searching) ...[
            const SizedBox(height: 6),
            Text(
              'اضغط «ملاحظة جديدة» لتكتب بالكيبورد أو بالقلم على نفس الصفحة',
              style: TextStyle(fontSize: 13.5, color: muted),
            ),
          ],
        ],
      ),
    );
  }
}
