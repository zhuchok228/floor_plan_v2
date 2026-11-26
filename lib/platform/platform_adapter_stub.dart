import 'dart:typed_data';

class PlatformAdapterImpl {
  static final Map<String, String> _memStorage = {};

  static Future<void> saveLocalStorage(String key, String value) async {
    _memStorage[key] = value;
  }

  static Future<String?> loadLocalStorage(String key) async => _memStorage[key];

  static Future<void> clearLocalStorage(String key) async {
    _memStorage.remove(key);
  }

  static Future<String?> downloadBytes(
    Uint8List bytes,
    String filename,
    String mimeType,
  ) async =>
      null;

  static Future<String?> openOrDownloadHtml(
    String filename,
    String htmlContent,
  ) async =>
      null;

  static Future<String?> pickAndReadJson() async => null;

  static Future<Uint8List?> pickImageBytes() async => null;
}
