import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

class PlatformAdapterImpl {
  static Future<void> saveLocalStorage(String key, String value) async {
    try {
      web.window.localStorage.setItem(key, value);
    } catch (_) {}
  }

  static Future<String?> loadLocalStorage(String key) async {
    try {
      return web.window.localStorage.getItem(key);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearLocalStorage(String key) async {
    try {
      web.window.localStorage.removeItem(key);
    } catch (_) {}
  }

  static Future<String?> downloadBytes(
    Uint8List bytes,
    String filename,
    String mimeType,
  ) async {
    try {
      final blob = web.Blob(
        <web.BlobPart>[bytes.toJS].toJS,
        web.BlobPropertyBag(type: mimeType),
      );
      final url = web.URL.createObjectURL(blob);
      final anchor = web.HTMLAnchorElement()
        ..href = url
        ..download = filename
        ..style.display = 'none';
      web.document.body?.appendChild(anchor);
      anchor.click();
      anchor.remove();
      Future<void>.delayed(
        const Duration(seconds: 2),
        () => web.URL.revokeObjectURL(url),
      );
      return 'Скачано: $filename';
    } catch (_) {
      return null;
    }
  }

  static Future<String?> openOrDownloadHtml(
    String filename,
    String htmlContent,
  ) async {
    try {
      final encoded = Uint8List.fromList(utf8.encode(htmlContent));
      final blob = web.Blob(
        <web.BlobPart>[encoded.toJS].toJS,
        web.BlobPropertyBag(type: 'text/html;charset=utf-8'),
      );
      final url = web.URL.createObjectURL(blob);
      final opened = web.window.open(url, '_blank');
      String status;
      if (opened != null) {
        status = 'Открыто в новой вкладке: $filename';
      } else {
        final anchor = web.HTMLAnchorElement()
          ..href = url
          ..download = filename
          ..style.display = 'none';
        web.document.body?.appendChild(anchor);
        anchor.click();
        anchor.remove();
        status = 'Скачано: $filename';
      }
      Future<void>.delayed(
        const Duration(seconds: 10),
        () => web.URL.revokeObjectURL(url),
      );
      return status;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pickAndReadJson() async {
    final bytes = await _pickFileBytes('.json,application/json');
    if (bytes == null) return null;
    return utf8.decode(bytes, allowMalformed: true);
  }

  static Future<Uint8List?> pickImageBytes() =>
      _pickFileBytes('image/*,.png,.jpg,.jpeg,.webp,.bmp');

  static Future<Uint8List?> _pickFileBytes(String accept) async {
    web.HTMLInputElement? input;
    StreamSubscription<web.Event>? changeSub;
    StreamSubscription<web.Event>? cancelSub;
    try {
      final completer = Completer<Uint8List?>();
      input = web.HTMLInputElement()
        ..type = 'file'
        ..accept = accept
        ..style.display = 'none';
      web.document.body?.appendChild(input);

      void finish(Uint8List? result) {
        if (!completer.isCompleted) {
          completer.complete(result);
        }
      }

      cancelSub = web.EventStreamProviders.cancelEvent
          .forElement(input)
          .listen((_) => finish(null));

      changeSub = input.onChange.listen((_) {
        final files = input?.files;
        if (files == null || files.length == 0) {
          finish(null);
          return;
        }
        final file = files.item(0);
        if (file == null) {
          finish(null);
          return;
        }
        final reader = web.FileReader();
        reader.onLoadEnd.listen((_) {
          final res = reader.result;
          if (res != null && res.isA<JSArrayBuffer>()) {
            finish((res as JSArrayBuffer).toDart.asUint8List());
          } else {
            finish(null);
          }
        });
        web.EventStreamProviders.errorEvent
            .forTarget(reader)
            .listen((_) => finish(null));
        reader.readAsArrayBuffer(file);
      });

      input.click();
      return await completer.future;
    } catch (_) {
      return null;
    } finally {
      await changeSub?.cancel();
      await cancelSub?.cancel();
      input?.remove();
    }
  }
}
