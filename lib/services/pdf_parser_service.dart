import 'dart:io';
import 'dart:typed_data';
import 'package:cbt_app/models/question.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sync_pdf;
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';

class PdfParserService {
  /// PDF 데이터를 파싱하여 Question 리스트를 반환합니다.
  Future<List<Question>> parseCbtPdf(Uint8List bytes) async {
    final sync_pdf.PdfDocument syncDoc = sync_pdf.PdfDocument(inputBytes: bytes);
    final pdfx.PdfDocument pdfxDoc = await pdfx.PdfDocument.openData(bytes);
    
    final List<Question> questions = [];
    final Map<int, int> answerKey = {};

    try {
      // 1. 문서 전체 텍스트 추출 (정답표용)
      String fullText = '';
      for (int i = 0; i < syncDoc.pages.count; i++) {
        fullText += sync_pdf.PdfTextExtractor(syncDoc).extractText(startPageIndex: i, endPageIndex: i);
      }
      _parseAnswerKey(fullText, answerKey);

      // 2. 임시 디렉토리 준비
      final tempDir = await getTemporaryDirectory();
      final pdfId = DateTime.now().millisecondsSinceEpoch;
      final imageDir = Directory(p.join(tempDir.path, 'pdf_images_$pdfId'));
      if (!await imageDir.exists()) await imageDir.create(recursive: true);

      String currentSubject = '일반';
      final subjectRegex = RegExp(r'(\d+과목\s*:\s*.+)');

      // 3. 페이지별 영역 파싱
      for (int i = 0; i < syncDoc.pages.count; i++) {
        final syncPage = syncDoc.pages[i];
        final pdfxPage = await pdfxDoc.getPage(i + 1);
        final lines = sync_pdf.PdfTextExtractor(syncDoc).extractTextLines(startPageIndex: i, endPageIndex: i);
        
        if (lines.isEmpty) {
          await pdfxPage.close();
          continue;
        }

        final pageWidth = syncPage.size.width;
        final pageHeight = syncPage.size.height;
        final double columnThreshold = pageWidth / 2;

        // 마커(문제 번호, 보기 기호) 위치 찾기 - 단어 단위 정밀 검사
        List<_MarkerInfo> allMarkers = [];
        for (var line in lines) {
          final lineText = line.text.trim();
          
          // 과목 확인 (줄 단위)
          final subMatch = subjectRegex.firstMatch(lineText);
          if (subMatch != null) {
            currentSubject = subMatch.group(1)?.trim() ?? currentSubject;
          }

          // 줄 내의 단어들을 순회하며 마커 검사
          for (var word in line.wordCollection) {
            final text = word.text.trim();
            if (text.isEmpty) continue;

            // 문제 번호 (예: "1. ")
            final qMatch = RegExp(r'^(\d+)\.').firstMatch(text);
            if (qMatch != null) {
              allMarkers.add(_MarkerInfo(
                type: _MarkerType.question,
                id: int.parse(qMatch.group(1)!),
                bounds: word.bounds,
                text: text,
              ));
            }

            // 보기 기호 (원문자 ①, ②, ③, ④ 또는 (1), (2) 등 대응 가능하도록 확장)
            final optMatch = RegExp(r'^([①②③④])').firstMatch(text);
            if (optMatch != null) {
              final char = optMatch.group(1);
              int optId = 1;
              if (char == '②') optId = 2;
              else if (char == '③') optId = 3;
              else if (char == '④') optId = 4;
              
              allMarkers.add(_MarkerInfo(
                type: _MarkerType.option,
                id: optId,
                bounds: word.bounds,
                text: text,
              ));
            }

            // 해설 시작
            if (text.contains('<문제') || text.contains('[해설]')) {
               allMarkers.add(_MarkerInfo(
                type: _MarkerType.explanation,
                id: 0,
                bounds: word.bounds,
                text: text,
              ));
            }
          }
        }

        // 컬럼별로 마커 분리 (2단 구성 대응)
        List<_MarkerInfo> leftMarkers = allMarkers.where((m) => m.bounds.left < columnThreshold).toList();
        List<_MarkerInfo> rightMarkers = allMarkers.where((m) => m.bounds.left >= columnThreshold).toList();

        // 각 컬럼 내에서 Y축 순서로 정렬
        leftMarkers.sort((a, b) => a.bounds.top.compareTo(b.bounds.top));
        rightMarkers.sort((a, b) => a.bounds.top.compareTo(b.bounds.top));

        // 왼쪽 컬럼 먼저, 그 다음 오른쪽 컬럼 처리
        List<_MarkerInfo> markers = [...leftMarkers, ...rightMarkers];

        // 영역 렌더링 및 Question 생성
        for (int j = 0; j < markers.length; j++) {
          final marker = markers[j];
          if (marker.type == _MarkerType.question) {
            // 새 문제 발견
            final qId = marker.id;
            
            // 현재 문제가 속한 컬럼 범위 결정
            final bool isLeft = marker.bounds.left < columnThreshold;
            final double colX = isLeft ? 0 : columnThreshold;
            final double colW = isLeft ? columnThreshold : pageWidth - columnThreshold;

            // 1) 문제 본문 영역 및 텍스트 계산
            // 다음 마커(보기 또는 다음 문제) 찾기 (같은 컬럼 내에서)
            _MarkerInfo? nextMarker;
            for (int k = j + 1; k < markers.length; k++) {
              final m = markers[k];
              // 다른 컬럼으로 넘어가면 중단
              if ((m.bounds.left < columnThreshold) != isLeft) break;
              if ([_MarkerType.option, _MarkerType.question].contains(m.type)) {
                nextMarker = m;
                break;
              }
            }
            
            Rect bodyRect = _calculateRect(marker, nextMarker, pageWidth, pageHeight, colX, colX + colW);
            String bodyPath = await _renderAndSave(pdfxPage, bodyRect, imageDir, 'q_${qId}_body');

            // 문제 본문 텍스트 추출
            // 같은 컬럼 내의 라인들만 대상으로 함
            final columnLines = lines.where((l) => (l.bounds.left < columnThreshold) == isLeft).toList();
            String bodyText = _extractTextBetween(columnLines, marker.bounds.top, nextMarker?.bounds.top ?? pageHeight, 0, pageWidth);

            // 2) 보기 영역들 계산
            List<String?> optPaths = [null, null, null, null];
            List<String> optTexts = ['보기 1', '보기 2', '보기 3', '보기 4'];
            String explanation = '';

            for (int k = j + 1; k < markers.length; k++) {
              final m = markers[k];
              // 다른 컬럼으로 넘어가거나 다음 문제면 중단
              if ((m.bounds.left < columnThreshold) != isLeft) break;
              if (m.type == _MarkerType.question) break; 
              
              if (m.type == _MarkerType.option) {
                // 다음 중단 지점 찾기 (가로 또는 세로)
                _MarkerInfo? stopM;
                for (int l = k + 1; l < markers.length; l++) {
                   final sm = markers[l];
                   if ((sm.bounds.left < columnThreshold) != isLeft) break;
                   if ([_MarkerType.option, _MarkerType.question, _MarkerType.explanation].contains(sm.type)) {
                     stopM = sm;
                     break;
                   }
                }
                
                // 가로 배치가 있는지 확인 (본 마커와 다음 마커의 Y 좌표 차이가 작고 X 좌표 차이가 큰 경우)
                double xEnd = colX + colW;
                if (stopM != null && (stopM.bounds.top - m.bounds.top).abs() < 5 && stopM.bounds.left > m.bounds.left) {
                  // 같은 줄에 다음 보기가 있음 -> 가로로 자름
                  xEnd = stopM.bounds.left - 2;
                }

                Rect optRect = _calculateRect(m, stopM, pageWidth, pageHeight, m.bounds.left - 2, xEnd);
                optPaths[m.id - 1] = await _renderAndSave(pdfxPage, optRect, imageDir, 'q_${qId}_opt_${m.id}');
                
                // 보기 텍스트 추출
                optTexts[m.id - 1] = _extractTextBetween(columnLines, m.bounds.top, stopM?.bounds.top ?? pageHeight, m.bounds.left, xEnd);
              }
              
              if (m.type == _MarkerType.explanation) {
                 explanation = m.text; 
              }
            }

            questions.add(Question(
              id: qId,
              subject: currentSubject,
              text: bodyText.isNotEmpty ? bodyText : '문제 $qId',
              options: optTexts,
              explanation: explanation,
              correctAnswer: answerKey[qId] ?? 1,
              imagePaths: [bodyPath],
              optionImagePaths: optPaths,
            ));
          }
        }
        await pdfxPage.close();
      }
    } catch (e) {
      debugPrint('Parsing error: $e');
    } finally {
      syncDoc.dispose();
      await pdfxDoc.close();
    }

    return questions;
  }

  /// 두 지점 사이의 텍스트를 추출합니다.
  String _extractTextBetween(List<sync_pdf.TextLine> lines, double top, double bottom, double left, double right) {
    return lines
        .where((l) => l.bounds.top >= top - 2 && l.bounds.top < bottom - 1)
        .where((l) => l.bounds.left >= left - 10 && l.bounds.left < right + 5)
        .map((l) => l.text)
        .join(' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// 렌더링할 영역 Rect를 계산합니다 (경계값 체크 포함).
  Rect _calculateRect(_MarkerInfo start, _MarkerInfo? end, double pageWidth, double pageHeight, double xStart, double xEnd) {
    double topFromTop = (start.bounds.top - 2).clamp(0, pageHeight);
    
    // 다음 마커가 같은 줄에 있는지 확인
    bool isSameRow = end != null && (end.bounds.top - start.bounds.top).abs() < 5;
    
    double bottomFromTop;
    if (isSameRow) {
      // 같은 줄에 다음 보기가 있다면, 높이는 현재 줄의 높이 정도로 제한
      bottomFromTop = (start.bounds.bottom + 2).clamp(0, pageHeight);
    } else {
      // 다음 줄에 마커가 있다면 거기까지
      bottomFromTop = (end != null ? end.bounds.top - 1 : start.bounds.bottom + 100).clamp(0, pageHeight);
    }
    
    if (bottomFromTop <= topFromTop) bottomFromTop = (topFromTop + 20).clamp(0, pageHeight);
    
    // PDF 좌표계로 변환 (0,0이 왼쪽 하단)
    double pdfBottom = (pageHeight - bottomFromTop).clamp(0, pageHeight);
    double pdfTop = (pageHeight - topFromTop).clamp(0, pageHeight);
    
    return Rect.fromLTRB(
      xStart.clamp(0, pageWidth), 
      pdfBottom, 
      xEnd.clamp(0, pageWidth), 
      pdfTop
    );
  }

  /// PDF 영역을 렌더링하고 이미지 파일로 저장합니다.
  Future<String> _renderAndSave(pdfx.PdfPage page, Rect rect, Directory dir, String fileName) async {
    try {
      final image = await page.render(
        width: page.width * 2, // 2배 해상도
        height: page.height * 2,
        format: pdfx.PdfPageImageFormat.png,
        cropRect: rect,
      );
      
      if (image != null) {
        final file = File(p.join(dir.path, '$fileName.png'));
        await file.writeAsBytes(image.bytes);
        return file.path;
      }
    } catch (e) {
      debugPrint('Render error for $fileName: $e');
    }
    return '';
  }


  /// 정답표를 파싱하여 answerKey 맵을 채웁니다 (구조적 파싱).
  void _parseAnswerKey(String fullText, Map<int, int> answerKey) {
    // 모든 숫자와 모든 원문자를 리스트로 추출
    final numPattern = RegExp(r'(?:\n|\s)(\d+)(?:\s|\n)');
    final ansPattern = RegExp(r'[①②③④]');
    
    // 문서 하단(정답표 영역) 근처의 텍스트 집중 분석
    final int footerStart = fullText.lastIndexOf('정답');
    final String footerText = footerStart != -1 ? fullText.substring(footerStart) : fullText;

    final List<int> numbers = [];
    final List<int> answers = [];

    // 숫자 리스트 생성
    for (final m in numPattern.allMatches(footerText)) {
      final val = int.tryParse(m.group(1) ?? '');
      if (val != null) numbers.add(val);
    }
    
    // 정답 기호 리스트 생성
    for (final m in ansPattern.allMatches(footerText)) {
      final char = m.group(0);
      if (char == '①') answers.add(1);
      else if (char == '②') answers.add(2);
      else if (char == '③') answers.add(3);
      else if (char == '④') answers.add(4);
    }

    // 숫자와 정답의 쌍을 순서대로 매칭 (ComCBT 정답표 구조 대응)
    // 보통 1~10번 숫자 행 이후 ①~② 정답 행이 오는 구조임
    if (numbers.isNotEmpty && answers.isNotEmpty) {
      // 실제 데이터가 충분할 경우 인덱스로 매핑 시도
      // 간단한 버전: 발견된 정답 순서대로 매핑 (이슈 발생 시 번호 매칭 고도화 필요)
      for (int i = 0; i < numbers.length && i < answers.length; i++) {
        if (numbers[i] > 0 && numbers[i] <= 100) {
          answerKey[numbers[i]] = answers[i];
        }
      }
    }
    
    // 보조 패턴: 숫자와 정답이 붙어 있는 경우 (예: "1 ①")
    final sideBySide = RegExp(r'(\d+)\s*([①②③④])');
    for (final m in sideBySide.allMatches(footerText)) {
      final q = int.tryParse(m.group(1) ?? '') ?? 0;
      final aChar = m.group(2);
      int a = 1;
      if (aChar == '①') a = 1;
      if (aChar == '②') a = 2;
      if (aChar == '③') a = 3;
      if (aChar == '④') a = 4;
      answerKey[q] = a;
    }
  }
}
enum _MarkerType { question, option, explanation }

class _MarkerInfo {
  final _MarkerType type;
  final int id;
  final Rect bounds;
  final String text;

  _MarkerInfo({required this.type, required this.id, required this.bounds, required this.text});
}
