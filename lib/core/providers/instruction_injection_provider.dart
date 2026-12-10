import 'package:flutter/foundation.dart';

import '../database/business_preferences.dart';
import '../models/instruction_injection.dart';
import '../services/instruction_injection_store.dart';

class InstructionInjectionProvider with ChangeNotifier {
  InstructionInjectionProvider({required BusinessPreferences preferences})
    : _store = InstructionInjectionStore(preferences);

  final InstructionInjectionStore _store;
  List<InstructionInjection> _items = const <InstructionInjection>[];
  bool _initialized = false;
  Future<void>? _initializationFuture;
  Map<String, List<String>> _activeIdsByAssistant =
      const <String, List<String>>{};

  String _normGroup(String g) => g.trim();

  List<InstructionInjection> get items =>
      List<InstructionInjection>.unmodifiable(_items);
  Iterable<String> bindingsUsing(String id) => _activeIdsByAssistant.entries
      .where((e) => e.value.contains(id))
      .map((e) => e.key);
  List<String> get activeIds => activeIdsFor(null);

  List<String> activeIdsFor(String? assistantId) {
    final key = InstructionInjectionStore.assistantKey(assistantId);
    if (_activeIdsByAssistant.containsKey(key)) {
      return List<String>.unmodifiable(_activeIdsByAssistant[key]!);
    }
    final fallback =
        _activeIdsByAssistant[InstructionInjectionStore.assistantKey(null)] ??
        const <String>[];
    return List<String>.unmodifiable(fallback);
  }

  bool isActive(String id, {String? assistantId}) =>
      activeIdsFor(assistantId).contains(id);

  List<InstructionInjection> get actives => activesFor(null);

  List<InstructionInjection> activesFor(String? assistantId) {
    final ids = activeIdsFor(assistantId).toSet();
    return _items.where((e) => ids.contains(e.id)).toList(growable: false);
  }

  String promptFor(String? assistantId, {List<String>? instructionIds}) {
    final ids = (instructionIds ?? activeIdsFor(assistantId)).toSet();
    return _items
        .where((item) => ids.contains(item.id))
        .map((item) => item.prompt.trim())
        .where((prompt) => prompt.isNotEmpty)
        .join('\n\n');
  }

  String? get activeId => activeIdFor(null);
  String? activeIdFor(String? assistantId) {
    final ids = activeIdsFor(assistantId);
    return ids.isEmpty ? null : ids.first;
  }

  InstructionInjection? get active => activeFor(null);
  InstructionInjection? activeFor(String? assistantId) {
    final list = activesFor(assistantId);
    if (list.isEmpty) return null;
    return list.first;
  }

  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    return _initializationFuture ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      await loadAll();
      _initialized = true;
    } finally {
      _initializationFuture = null;
    }
  }

  Future<void> loadAll() async {
    try {
      _items = await _store.getAll();
      _activeIdsByAssistant = await _store.getActiveIdsByAssistant();
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load instruction injections: $e');
      _items = const <InstructionInjection>[];
      _activeIdsByAssistant = const <String, List<String>>{};
      notifyListeners();
    }
  }

  Future<void> add(InstructionInjection item) async {
    await _store.add(item);
    await loadAll();
  }

  Future<void> addMany(List<InstructionInjection> items) async {
    if (items.isEmpty) return;
    await _store.addMany(items);
    await loadAll();
  }

  Future<void> update(InstructionInjection item) async {
    await _store.update(item);
    await loadAll();
  }

  Future<void> delete(String id) async {
    await _store.delete(id);
    await loadAll();
  }

  Future<void> clear() async {
    await _store.clear();
    _items = const <InstructionInjection>[];
    _activeIdsByAssistant = const <String, List<String>>{};
    notifyListeners();
  }

  Future<void> reorder({required int oldIndex, required int newIndex}) async {
    if (_items.isEmpty) return;
    if (oldIndex < 0 || oldIndex >= _items.length) return;
    if (newIndex < 0 || newIndex >= _items.length) return;
    final list = List<InstructionInjection>.from(_items);
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    _items = list;
    notifyListeners();
    await _store.save(_items);
  }

  Future<void> reorderWithinGroup({
    required String group,
    required int oldIndex,
    required int newIndex,
  }) async {
    if (_items.isEmpty) return;

    final targetGroup = _normGroup(group);
    final indices = <int>[];
    for (int i = 0; i < _items.length; i++) {
      if (_normGroup(_items[i].group) == targetGroup) indices.add(i);
    }
    if (indices.isEmpty) return;
    if (oldIndex < 0 || oldIndex >= indices.length) return;
    if (newIndex < 0 || newIndex > indices.length) return;

    final globalOld = indices[oldIndex];
    final list = List<InstructionInjection>.from(_items);
    final moved = list.removeAt(globalOld);

    // Recompute group indices after removal.
    final after = <int>[];
    for (int i = 0; i < list.length; i++) {
      if (_normGroup(list[i].group) == targetGroup) after.add(i);
    }

    int insertAt;
    if (newIndex >= after.length) {
      insertAt = after.isEmpty ? list.length : after.last + 1;
    } else {
      insertAt = after[newIndex];
    }
    list.insert(insertAt, moved);

    _items = list;
    notifyListeners();
    await _store.save(_items);
  }

  Future<void> setActiveId(String? id, {String? assistantId}) async {
    if (id == null || id.isEmpty) {
      await setActiveIds(const <String>[], assistantId: assistantId);
      return;
    }
    await setActiveIds(<String>[id], assistantId: assistantId);
  }

  Future<void> setActiveIds(List<String> ids, {String? assistantId}) async {
    final key = InstructionInjectionStore.assistantKey(assistantId);
    final nextMap = Map<String, List<String>>.from(_activeIdsByAssistant);
    nextMap[key] = ids.toSet().toList(growable: false);
    _activeIdsByAssistant = nextMap;
    notifyListeners();
    await _store.setActiveIds(ids, assistantId: assistantId);
  }

  Future<void> toggleActiveId(String id, {String? assistantId}) async {
    final set = activeIdsFor(assistantId).toSet();
    if (set.contains(id)) {
      set.remove(id);
    } else {
      set.add(id);
    }
    await setActiveIds(set.toList(growable: false), assistantId: assistantId);
  }

  Future<void> setActive(InstructionInjection? item, {String? assistantId}) =>
      setActiveId(item?.id, assistantId: assistantId);
}
