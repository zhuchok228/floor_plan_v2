target_path = r"C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart"

with open(target_path, "r", encoding="utf-8") as f:
    text = f.read()

# 1. Replace import
text = text.replace("import 'dart:html' as html;", "import 'platform_adapter.dart';")

# 2. Local storage
text = text.replace("html.window.localStorage[_kAutoSaveKey] = jsonStr;", "PlatformAdapter.saveLocalStorage(_kAutoSaveKey, jsonStr);")
text = text.replace("html.window.localStorage[_kAutoSaveKey] = _encodeCurrentStateToJson();", "PlatformAdapter.saveLocalStorage(_kAutoSaveKey, _encodeCurrentStateToJson());")
text = text.replace("final saved = html.window.localStorage[_kAutoSaveKey];", "final saved = PlatformAdapter.loadLocalStorage(_kAutoSaveKey);")

# 3. Export JSON
old_export_json = """  void _exportProjectJsonFile() {
    final jsonStr = const JsonEncoder.withIndent('  ').convert(jsonDecode(_encodeCurrentStateToJson()));
    final bytes = utf8.encode(jsonStr);
    final blob = html.Blob([bytes], 'application/json');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', 'floor_plan_${DateTime.now().millisecondsSinceEpoch}.json')
      ..click();
    html.Url.revokeObjectUrl(url);
  }"""

new_export_json = """  void _exportProjectJsonFile() {
    final jsonStr = const JsonEncoder.withIndent('  ').convert(jsonDecode(_encodeCurrentStateToJson()));
    final bytes = utf8.encode(jsonStr);
    PlatformAdapter.downloadFile('floor_plan_${DateTime.now().millisecondsSinceEpoch}.json', bytes, 'application/json');
  }"""

text = text.replace(old_export_json, new_export_json)

# 4. Import JSON
old_import_json = """  void _importProjectJsonFile() {
    final uploadInput = html.FileUploadInputElement()..accept = '.json';
    uploadInput.click();
    uploadInput.onChange.listen((_) {
      final files = uploadInput.files;
      if (files != null && files.isNotEmpty) {
        final reader = html.FileReader();
        reader.readAsText(files.first);
        reader.onLoadEnd.listen((_) {
          if (reader.result is String) {
            _restoreStateFromJson(reader.result as String);
          }
        });
      }
    });
  }"""

new_import_json = """  void _importProjectJsonFile() {
    PlatformAdapter.pickAndReadJson((content) {
      _restoreStateFromJson(content);
    });
  }"""

text = text.replace(old_import_json, new_import_json)

# 5. Export Estimate HTML
old_export_est = """    final blob = html.Blob([utf8.encode(htmlDoc)], 'text/html;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    final anchor = html.AnchorElement(href: url)
      ..target = '_blank'
      ..download = 'Plan_Kvartiry_PRO.html';
    html.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    html.window.open(url, '_blank');"""

new_export_est = """    PlatformAdapter.openOrDownloadHtml('Plan_Kvartiry_PRO.html', htmlDoc);"""

text = text.replace(old_export_est, new_export_est)

# 6. Export Tile Layout HTML
old_export_tile = """    final blob = html.Blob([utf8.encode(htmlDoc)], 'text/html;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    final anchor = html.AnchorElement(href: url)
      ..target = '_blank'
      ..download = 'Raskladka_${zone.name.replaceAll(RegExp(r'[^a-zA-Z0-9а-яА-Я_]'), '_')}.html';
    html.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    html.window.open(url, '_blank');"""

new_export_tile = """    PlatformAdapter.openOrDownloadHtml('Raskladka_${zone.name.replaceAll(RegExp(r'[^a-zA-Z0-9а-яА-Я_]'), '_')}.html', htmlDoc);"""

text = text.replace(old_export_tile, new_export_tile)

with open(target_path, "w", encoding="utf-8") as f:
    f.write(text)

print("Replacement complete. Checking for remaining 'html.' references:")
import re
matches = re.findall(r"html\.\w+", text)
print("Remaining html references:", matches)
