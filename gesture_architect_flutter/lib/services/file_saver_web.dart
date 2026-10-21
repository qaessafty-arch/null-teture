// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:convert';

void saveTextFile(String filename, String content) {
  final bytes = utf8.encode(content);
  final blob = html.Blob([bytes], 'text/plain;charset=utf-8');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
}

Future<String?> pickImageAsBase64() async {
  final uploadInput = html.FileUploadInputElement()..accept = 'image/*';
  uploadInput.click();
  await uploadInput.onChange.first;
  final files = uploadInput.files;
  if (files == null || files.isEmpty) return null;
  final file = files[0];
  final reader = html.FileReader();
  reader.readAsDataUrl(file);
  await reader.onLoadEnd.first;
  return reader.result as String?;
}
