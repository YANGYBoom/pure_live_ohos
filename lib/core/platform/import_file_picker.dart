import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:pure_live/core/platform/platform_utils.dart';

/// 导入书签/密码时选择文件并读取文本内容。
///
/// 鸿蒙走原生 DocumentViewPicker 桥（见 FileImportBridge.ets），
/// 其他平台用 file_picker，取消或读取失败统一返回 null。
class ImportFilePicker {
  ImportFilePicker._();

  static const MethodChannel _channel = MethodChannel('pure_live/file_import');

  static Future<String?> pickText({required List<String> extensions}) async {
    if (PlatformUtils.isOhos) {
      try {
        final content = await _channel.invokeMethod<String>('pickText', jsonEncode({'extensions': extensions}));
        return (content == null || content.isEmpty) ? null : content;
      } catch (_) {
        return null;
      }
    }
    try {
      final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensions);
      if (picked.isEmpty) return null;
      final bytes = await picked.first.readAsBytes();
      if (bytes.isEmpty) return null;
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }
}
