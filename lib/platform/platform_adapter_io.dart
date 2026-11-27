import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class PlatformAdapterImpl {
  static final Map<String, String> _memStorage = {};
  static final Map<String, Timer> _pendingSaveTimers = {};
  static final Map<String, Future<void>> _pendingWrites = {};

  @visibleForTesting
  static Directory? storageDirOverrideForTest;

  @visibleForTesting
  static Directory? documentsDirOverrideForTest;

  @visibleForTesting
  static Future<void> Function(String filePath)? htmlLauncherOverrideForTest;

  @visibleForTesting
  static Future<String?> Function(String filename)? savePathOverrideForTest;

  @visibleForTesting
  static Future<void> Function(String filePath, String mimeType)?
      shareOverrideForTest;

  @visibleForTesting
  static Future<String?> Function()? jsonPickerOverrideForTest;

  @visibleForTesting
  static Future<Uint8List?> Function()? imagePickerOverrideForTest;

  static String _safeKey(String key) =>
      key.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  static Future<Directory?> _resolveSupportDir() async {
    if (storageDirOverrideForTest != null) return storageDirOverrideForTest;
    try {
      return await getApplicationSupportDirectory();
    } catch (_) {
      return null;
    }
  }

  static Future<Directory?> _resolveDocumentsDir() async {
    if (documentsDirOverrideForTest != null) return documentsDirOverrideForTest;
    try {
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeStorageKey(String key, String value) async {
    try {
      if (storageDirOverrideForTest != null) {
        final dir = storageDirOverrideForTest!;
        if (!dir.existsSync()) {
          dir.createSync(recursive: true);
        }
        final file =
            File('${dir.path}${Platform.pathSeparator}${_safeKey(key)}.json');
        file.writeAsStringSync(value);
        return;
      }
      final dir = await _resolveSupportDir();
      if (dir == null) return;
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final file = File('${dir.path}${Platform.pathSeparator}${_safeKey(key)}.json');
      await file.writeAsString(value);
    } catch (_) {}
  }

  static Future<void> saveLocalStorage(String key, String value) async {
    _memStorage[key] = value;
    _pendingSaveTimers[key]?.cancel();
    _pendingSaveTimers[key] = Timer(const Duration(milliseconds: 300), () {
      _pendingSaveTimers.remove(key);
      final writeFuture = _writeStorageKey(key, value);
      _pendingWrites[key] = writeFuture;
      writeFuture.whenComplete(() {
        if (_pendingWrites[key] == writeFuture) {
          _pendingWrites.remove(key);
        }
      });
    });
  }

  static Future<String?> loadLocalStorage(String key) async {
    if (_memStorage.containsKey(key)) return _memStorage[key];
    try {
      final dir = await _resolveSupportDir();
      if (dir == null) return null;
      final file = File('${dir.path}${Platform.pathSeparator}${_safeKey(key)}.json');
      if (await file.exists()) {
        final data = await file.readAsString();
        _memStorage[key] = data;
        return data;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> clearLocalStorage(String key) async {
    _memStorage.remove(key);
    _pendingSaveTimers.remove(key)?.cancel();
    try {
      final dir = await _resolveSupportDir();
      if (dir != null) {
        final file =
            File('${dir.path}${Platform.pathSeparator}${_safeKey(key)}.json');
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (_) {}
  }

  @visibleForTesting
  static Future<void> flushPendingSavesForTest() async {
    final keys = _pendingSaveTimers.keys.toList();
    for (final key in keys) {
      _pendingSaveTimers.remove(key)?.cancel();
      final value = _memStorage[key];
      if (value != null) {
        await _writeStorageKey(key, value);
      }
    }
    final inFlight = _pendingWrites.values.toList();
    if (inFlight.isNotEmpty) {
      await Future.wait(inFlight);
    }
  }

  @visibleForTesting
  static void clearMemoryStorageForTest() {
    for (final timer in _pendingSaveTimers.values) {
      timer.cancel();
    }
    _pendingSaveTimers.clear();
    _pendingWrites.clear();
    _memStorage.clear();
  }

  static Future<String?> downloadBytes(
    Uint8List bytes,
    String filename,
    String mimeType,
  ) async {
    final ext = filename.contains('.') ? filename.split('.').last.toLowerCase() : '';
    final isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    if (isDesktop) {
      try {
        String? savePath;
        if (savePathOverrideForTest != null) {
          savePath = await savePathOverrideForTest!(filename);
        } else {
          final location = await getSaveLocation(
            suggestedName: filename,
            acceptedTypeGroups: ext.isEmpty
                ? const []
                : [
                    XTypeGroup(
                      label: ext.toUpperCase(),
                      extensions: [ext],
                    ),
                  ],
          );
          savePath = location?.path;
        }
        if (savePath == null || savePath.isEmpty) return null;
        final outFile = File(savePath);
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(bytes, flush: true);
        return 'Сохранено: ${outFile.path}';
      } on UnimplementedError {
        // Fall through to Documents + Share fallback below.
      } catch (_) {
        return null;
      }
    }

    try {
      final docsDir = await _resolveDocumentsDir();
      if (docsDir == null) return null;
      final exportsDir =
          Directory('${docsDir.path}${Platform.pathSeparator}exports');
      await exportsDir.create(recursive: true);
      final outFile = File('${exportsDir.path}${Platform.pathSeparator}$filename');
      await outFile.writeAsBytes(bytes, flush: true);
      if (shareOverrideForTest != null) {
        await shareOverrideForTest!(outFile.path, mimeType);
      } else {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(outFile.path, mimeType: mimeType)],
            subject: filename,
            sharePositionOrigin: const Rect.fromLTWH(0, 0, 10, 10),
          ),
        );
      }
      return 'Сохранено в Файлы: exports/$filename';
    } catch (_) {
      return null;
    }
  }

  static Future<String?> openOrDownloadHtml(
    String filename,
    String htmlContent,
  ) async {
    try {
      final docsDir = await _resolveDocumentsDir();
      if (docsDir == null) return null;
      final exportsDir =
          Directory('${docsDir.path}${Platform.pathSeparator}exports');
      await exportsDir.create(recursive: true);
      final outFile = File('${exportsDir.path}${Platform.pathSeparator}$filename');
      await outFile.writeAsString(htmlContent, flush: true);

      if (htmlLauncherOverrideForTest != null) {
        await htmlLauncherOverrideForTest!(outFile.path);
        return 'Открыто в браузере: exports/$filename';
      }

      if (Platform.isWindows) {
        await Process.start('cmd', ['/c', 'start', '', outFile.path]);
        return 'Открыто в браузере: exports/$filename';
      }
      if (Platform.isMacOS) {
        await Process.start('open', [outFile.path]);
        return 'Открыто в браузере: exports/$filename';
      }
      if (Platform.isLinux) {
        await Process.start('xdg-open', [outFile.path]);
        return 'Открыто в браузере: exports/$filename';
      }

      if (shareOverrideForTest != null) {
        await shareOverrideForTest!(outFile.path, 'text/html');
      } else {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(outFile.path, mimeType: 'text/html')],
            subject: filename,
            sharePositionOrigin: const Rect.fromLTWH(0, 0, 10, 10),
          ),
        );
      }
      return 'Сохранено в Файлы: exports/$filename';
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pickAndReadJson() async {
    if (jsonPickerOverrideForTest != null) {
      return await jsonPickerOverrideForTest!();
    }
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'JSON',
            extensions: ['json'],
            uniformTypeIdentifiers: [
              'public.json',
              'public.text',
              'public.plain-text',
            ],
          ),
        ],
      );
      if (file == null) return null;
      final bytes = await file.readAsBytes();
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> pickImageBytes() async {
    if (imagePickerOverrideForTest != null) {
      return imagePickerOverrideForTest!();
    }
    // On iOS and Android, prefer native gallery image picker
    if (Platform.isIOS || Platform.isAndroid) {
      try {
        final picker = ImagePicker();
        final picked = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 4096,
          maxHeight: 4096,
          imageQuality: 95,
        );
        if (picked != null) {
          return await picked.readAsBytes();
        }
      } catch (_) {}
    }
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Images',
            extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
            uniformTypeIdentifiers: [
              'public.image',
              'public.png',
              'public.jpeg',
            ],
          ),
        ],
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }
}
