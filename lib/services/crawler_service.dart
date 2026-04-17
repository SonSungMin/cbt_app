import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:html/dom.dart' as dom;
import 'package:cbt_app/models/question.dart';

class ExamInfo {
  final String title;
  final String url;

  ExamInfo({required this.title, required this.url});
}

class CrawlerService {
  static const String baseUrl = 'https://www.comcbt.com';
  static const String listUrl = '$baseUrl/xe/kt';

  /// 게시판 목록에서 기출문제 리스트를 가져옵니다.
  Future<List<ExamInfo>> getExamList() async {
    try {
      final response = await http.get(Uri.parse(listUrl));
      if (response.statusCode != 200) return [];

      final document = html_parser.parse(response.body);
      final List<ExamInfo> exams = [];

      // XE 게시판 리스트 패턴 대응 (Sketchbook 스킨 등 지원)
      final rows = document.querySelectorAll('table.board_list tbody tr, .board_list .list_item');
      for (var row in rows) {
        final titleElement = row.querySelector('td.title a, a.hx, .title a');
        if (titleElement != null) {
          String title = titleElement.text.trim();
          // "[ID] 제목" 형식에서 ID 제거 시도
          title = title.replaceFirst(RegExp(r'^\[\d+\]\s*'), '');
          
          final link = titleElement.attributes['href'];
          if (link != null) {
            final fullUrl = link.startsWith('http') ? link : baseUrl + link;
            exams.add(ExamInfo(title: title, url: fullUrl));
          }
        }
      }

      return exams;
    } catch (e) {
      print('Error fetching exam list: $e');
      return [];
    }
  }

  /// 특정 URL에서 기출문제를 파싱합니다.
  Future<List<Question>> parseExamFromUrl(String url) async {
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) return [];

      final document = html_parser.parse(response.body);
      
      // 1. 정답표(Answer Table) 먼저 추출 시도
      final answerMap = _parseAnswerTable(document);

      // 2. 본문 영역 선택 (Sketchbook: .rd_body, 기본: .read_body)
      final contentElement = document.querySelector('.rd_body, .read_body, #read_body');
      if (contentElement == null) return [];

      // 이미지 태그를 플레이스홀더로 변환
      contentElement.querySelectorAll('img').forEach((img) {
        final src = img.attributes['src'];
        if (src != null) {
          final fullUrl = src.startsWith('http') ? src : baseUrl + (src.startsWith('/') ? src : '/$src');
          img.replaceWith(dom.Text('\n[[IMG:$fullUrl]]\n'));
        }
      });

      final content = contentElement.text;
      if (content.isEmpty) return [];

      return _parseContent(content, answerMap);
    } catch (e) {
      print('Error parsing exam from URL: $e');
      return [];
    }
  }

  /// 정답표 테이블을 찾아 문제번호별 정답 Map을 생성합니다.
  Map<int, int> _parseAnswerTable(dom.Document document) {
    final Map<int, int> answers = {};
    final tables = document.querySelectorAll('table');
    
    for (var table in tables) {
      final text = table.text;
      if (text.contains('정 답 지') || text.contains('정답표')) {
        final cells = table.querySelectorAll('td');
        int? currentQ;
        
        for (var cell in cells) {
          final cellText = cell.text.trim();
          if (cellText.isEmpty) continue;

          // 숫자만 있으면 문제 번호로 가정
          final numMatch = RegExp(r'^(\d+)$').firstMatch(cellText);
          if (numMatch != null) {
            currentQ = int.parse(numMatch.group(1)!);
          } else {
            // 1~4 사이의 숫자면 현재 문항의 정답으로 가정
            final ansMatch = RegExp(r'^([1-4])$').firstMatch(cellText);
            if (ansMatch != null && currentQ != null) {
              answers[currentQ] = int.parse(ansMatch.group(1)!);
              currentQ = null;
            }
          }
        }
      }
    }
    return answers;
  }

  /// 텍스트 본문을 분석하여 Question 모델 리스트로 변환합니다.
  List<Question> _parseContent(String content, Map<int, int> staticAnswers) {
    final List<Question> questions = [];
    final lines = content.split('\n');
    
    int internalId = 1;
    String currentSubject = '일반';
    String currentText = '';
    List<String> currentOptions = [];
    int? currentAnswer;
    String currentExplanation = '';

    bool parsingOptions = false;
    bool parsingExplanation = false;

    String clean(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

    void addQuestion() {
      if (currentText.isNotEmpty && currentOptions.isNotEmpty) {
        // staticAnswers에서 정답을 찾지 못했다면 파싱된 정답 사용
        final finalAnswer = staticAnswers[internalId] ?? currentAnswer ?? 1;
        
        questions.add(Question(
          id: internalId++,
          subject: currentSubject,
          text: clean(currentText),
          options: currentOptions.map((o) => clean(o)).toList(),
          correctAnswer: finalAnswer,
          explanation: clean(currentExplanation),
        ));
      }
    }

    final subjectRegex = RegExp(r'(\d+과목\s*:\s*.+)');

    for (var line in lines) {
      final trimmedLine = line.trim();
      if (trimmedLine.isEmpty) continue;

      // 과목 변경 감지
      final subMatch = subjectRegex.firstMatch(trimmedLine);
      if (subMatch != null) {
        currentSubject = subMatch.group(1)!.trim();
        continue;
      }

      // 1. 문제 번호 (예: "1. ", "100. ", "1.")
      final qMatch = RegExp(r'^(\d+)[\.\s]').firstMatch(trimmedLine);
      if (qMatch != null) {
        addQuestion();
        
        currentText = trimmedLine.replaceFirst(RegExp(r'^\d+[\.\s]'), '').trim();
        currentOptions = [];
        currentAnswer = null;
        currentExplanation = '';
        parsingOptions = false;
        parsingExplanation = false;
        continue;
      } 
      
      // 2. 보기 체크 (지원 형식: [1], (1), ①, 1.)
      final optMatch = RegExp(r'^\[([1-4])\]|^\(([1-4])\)|^(①|②|③|④)|^([1-4])[\.\s]').firstMatch(trimmedLine);
      if (optMatch != null) {
        parsingOptions = true;
        parsingExplanation = false;
        
        String optText = trimmedLine.replaceFirst(RegExp(r'^\[[1-4]\]|^\([1-4]\)|^[①-④]|^[1-4][\.\s]'), '').trim();
        currentOptions.add(optText);
        continue;
      }

      // 3. 정답 키워드 (보조용)
      if (trimmedLine.contains('정답 :') || (trimmedLine.contains('정답') && trimmedLine.length < 10)) {
        final aMatch = RegExp(r'[1-4]').firstMatch(trimmedLine);
        if (aMatch != null) {
          currentAnswer = int.tryParse(aMatch.group(0)!);
        }
        continue;
      }

      if (trimmedLine.contains('<문제 해설>') || trimmedLine.contains('[해설]')) {
        parsingExplanation = true;
        parsingOptions = false;
        currentExplanation += ' ' + trimmedLine.replaceFirst(RegExp(r'<문제 해설>|\[해설\]'), '').trim();
        continue;
      }

      // 4. 내용 연산
      if (parsingExplanation) {
        currentExplanation += ' $trimmedLine';
      } else if (parsingOptions && currentOptions.isNotEmpty) {
        currentOptions[currentOptions.length - 1] += ' $trimmedLine';
      } else {
        currentText += ' $trimmedLine';
      }
    }

    addQuestion();
    return questions;
  }
}
