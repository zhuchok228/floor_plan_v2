import 'dart:async';
import '../../domain/models/project_document.dart';
import '../../platform/platform_adapter.dart';
import 'project_serializer.dart';

typedef StorageSaveFn = Future<void> Function(String key, String value);
typedef StorageLoadFn = Future<String?> Function(String key);

class AutosaveLoadOutcome {
  final ProjectDocument? document;
  final int? sourceVersion;
  final bool migratedFromLegacy;

  const AutosaveLoadOutcome({
    required this.document,
    this.sourceVersion,
    this.migratedFromLegacy = false,
  });
}

class AutosaveService {
  static const String primaryKeyV6 = 'floor_plan_pro_autosave_v6';
  static const String legacyKeyV5 = 'floor_plan_pro_autosave_v5';
  static const String legacyBackupKeyV5 = 'floor_plan_pro_autosave_v5_backup';

  final Duration debounceDuration;
  final StorageSaveFn _saveFn;
  final StorageLoadFn _loadFn;

  Timer? _debounceTimer;
  ProjectDocument? _pendingDocument;
  bool _disposed = false;

  AutosaveService({
    this.debounceDuration = const Duration(milliseconds: 300),
    StorageSaveFn? saveFn,
    StorageLoadFn? loadFn,
  })  : _saveFn = saveFn ?? PlatformAdapter.saveLocalStorage,
        _loadFn = loadFn ?? PlatformAdapter.loadLocalStorage;

  bool get hasPendingSave => _debounceTimer?.isActive ?? false;

  void scheduleSave(ProjectDocument doc) {
    if (_disposed) return;
    _pendingDocument = doc.clone();
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      flush();
    });
  }

  Future<void> flush() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final pending = _pendingDocument;
    _pendingDocument = null;
    if (pending == null || _disposed) return;
    await saveNow(pending);
  }

  Future<void> saveNow(ProjectDocument doc) async {
    if (_disposed) return;
    final jsonStr = ProjectSerializer.encode(doc);
    // Keep v5 storage key mirrored alongside v6 so M1 contracts remain intact.
    await _saveFn(legacyKeyV5, jsonStr);
    await _saveFn(primaryKeyV6, jsonStr);
  }

  Future<AutosaveLoadOutcome> loadProject() async {
    final v6Raw = await _loadFn(primaryKeyV6);
    if (v6Raw != null && v6Raw.isNotEmpty) {
      final migration = ProjectSerializer.decodeToMigrationResult(v6Raw);
      final doc = ProjectSerializer.decodeDocument(v6Raw);
      return AutosaveLoadOutcome(
        document: doc,
        sourceVersion: migration.sourceVersion,
        migratedFromLegacy: migration.wasMigrated,
      );
    }

    final v5Raw = await _loadFn(legacyKeyV5);
    if (v5Raw != null && v5Raw.isNotEmpty) {
      final migration = ProjectSerializer.decodeToMigrationResult(v5Raw);
      if (migration.wasMigrated) {
        await _saveFn(legacyBackupKeyV5, v5Raw);
      }
      final doc = ProjectSerializer.decodeDocument(v5Raw);
      if (migration.wasMigrated) {
        await saveNow(doc);
      }
      return AutosaveLoadOutcome(
        document: doc,
        sourceVersion: migration.sourceVersion,
        migratedFromLegacy: migration.wasMigrated,
      );
    }

    return const AutosaveLoadOutcome(document: null);
  }

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _pendingDocument = null;
  }
}
