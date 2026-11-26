import 'dart:typed_data';

import 'platform_adapter_stub.dart'
    if (dart.library.js_interop) 'platform_adapter_web.dart'
    if (dart.library.io) 'platform_adapter_io.dart';

abstract final class PlatformAdapter {
  static Future<void> saveLocalStorage(String key, String value) =>
      PlatformAdapterImpl.saveLocalStorage(key, value);

  static Future<String?> loadLocalStorage(String key) =>
      PlatformAdapterImpl.loadLocalStorage(key);

  static Future<void> clearLocalStorage(String key) =>
      PlatformAdapterImpl.clearLocalStorage(key);

  static Future<String?> downloadBytes(
    Uint8List bytes,
    String filename,
    String mimeType,
  ) =>
      PlatformAdapterImpl.downloadBytes(bytes, filename, mimeType);

  static Future<String?> downloadFile(
    String filename,
    List<int> bytes,
    String mimeType,
  ) =>
      PlatformAdapterImpl.downloadBytes(
        bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
        filename,
        mimeType,
      );

  static Future<String?> openOrDownloadHtml(
    String filename,
    String htmlContent,
  ) =>
      PlatformAdapterImpl.openOrDownloadHtml(filename, htmlContent);

  static Future<String?> pickAndReadJson() =>
      PlatformAdapterImpl.pickAndReadJson();

  static Future<Uint8List?> pickImageBytes() =>
      PlatformAdapterImpl.pickImageBytes();
}
