import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

class FileService {
  /// 고정된 기출문제 애셋 폴더 경로
  static const String assetFolderPath = 'assets/pdfs';

  /// 번들링된 애셋 파일 목록 중 PDF 파일들만 가져옵니다.
  Future<List<String>> getAssetPdfList() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      return manifest.listAssets()
          .where((String key) => key.startsWith(assetFolderPath) && key.toLowerCase().endsWith('.pdf'))
          .toList();
    } catch (e) {
      debugPrint('Error loading asset manifest: $e');
      return [];
    }
  }

  /// 기출문제 목록 중 무작위로 하나의 애셋 경로를 선택합니다.
  Future<String?> getRandomPdfAsset() async {
    final pdfList = await getAssetPdfList();
    if (pdfList.isEmpty) return null;

    final random = Random();
    return pdfList[random.nextInt(pdfList.length)];
  }
}
