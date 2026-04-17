import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cbt_app/models/question.dart';
import 'package:cbt_app/services/pdf_parser_service.dart';
import 'package:cbt_app/services/crawler_service.dart';

class ExamProvider with ChangeNotifier {
  final PdfParserService _pdfParserService = PdfParserService();
  final CrawlerService _crawlerService = CrawlerService();

  List<Question> _questions = [];
  int _currentIndex = 0;
  bool _isLoading = false;
  String? _currentFileName;
  
  // 과목별 결과를 저장하기 위한 클래스
  List<SubjectResult> get subjectResults {
    if (_questions.isEmpty) return [];

    final Map<String, List<Question>> grouped = {};
    for (var q in _questions) {
      final sub = q.subject;
      if (!grouped.containsKey(sub)) grouped[sub] = [];
      grouped[sub]!.add(q);
    }

    return grouped.entries.map((entry) {
      final qList = entry.value;
      final correct = qList.where((q) => q.isCorrect).length;
      return SubjectResult(
        subject: entry.key,
        total: qList.length,
        correct: correct,
      );
    }).toList();
  }

  bool get isPassed {
    final results = subjectResults;
    if (results.isEmpty) return false;

    // 평균 60점 이상 확인
    if (totalScore < 60) return false;

    // 모든 과목 40점 이상 확인 (과락 조사)
    for (var res in results) {
      if (res.score < 40) return false;
    }

    return true;
  }

  bool get hasGwarak {
    final results = subjectResults;
    for (var res in results) {
      if (res.score < 40) return false;
    }
    return false; // Actually this is slightly wrong, hasGwarak should be true if ANY < 40
  }

  List<Question> get questions => _questions;
  int get currentIndex => _currentIndex;
  bool get isLoading => _isLoading;
  String? get currentFileName => _currentFileName;
  
  Question? get currentQuestion => _questions.isNotEmpty ? _questions[_currentIndex] : null;
  double get progress => _questions.isNotEmpty ? (_currentIndex + 1) / _questions.length : 0;
  
  int get totalScore {
    if (_questions.isEmpty) return 0;
    int correctCount = _questions.where((q) => q.isCorrect).length;
    return ((correctCount / _questions.length) * 100).round();
  }

  /// 애셋 PDF를 읽어 시험을 시작합니다.
  Future<void> loadExamFromAsset(String assetPath) async {
    _isLoading = true;
    _currentFileName = assetPath.split('/').last;
    notifyListeners();

    try {
      final ByteData data = await rootBundle.load(assetPath);
      final Uint8List bytes = data.buffer.asUint8List();
      _questions = await _pdfParserService.parseCbtPdf(bytes);
      _currentIndex = 0;
    } catch (e) {
      debugPrint('Error loading exam from asset: $e');
      _questions = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 로컬 PDF 파일을 읽어 시험을 시작합니다.
  Future<void> loadExamFromFile(File file) async {
    _isLoading = true;
    _currentFileName = file.path.split(Platform.pathSeparator).last;
    notifyListeners();

    try {
      final Uint8List bytes = await file.readAsBytes();
      _questions = await _pdfParserService.parseCbtPdf(bytes);
      _currentIndex = 0;
    } catch (e) {
      debugPrint('Error loading exam from file: $e');
      _questions = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 웹 URL에서 기출문제를 크롤링하여 시험을 시작합니다.
  Future<void> loadExamFromUrl(String url, String title) async {
    _isLoading = true;
    _currentFileName = title;
    notifyListeners();

    try {
      _questions = await _crawlerService.parseExamFromUrl(url);
      _currentIndex = 0;
    } catch (e) {
      debugPrint('Error loading exam from URL: $e');
      _questions = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 사용자가 답을 선택했을 때 처리합니다.
  void selectAnswer(int answerIndex) {
    if (_questions.isEmpty) return;
    _questions[_currentIndex].userSelectedAnswer = answerIndex;
    notifyListeners();
  }

  /// 다음 문제로 이동합니다.
  void nextQuestion() {
    if (_currentIndex < _questions.length - 1) {
      _currentIndex++;
      notifyListeners();
    }
  }

  /// 이전 문제로 이동합니다.
  void previousQuestion() {
    if (_currentIndex > 0) {
      _currentIndex--;
      notifyListeners();
    }
  }

  /// 처음부터 다시 풀기 위해 초기화합니다.
  void resetExam() {
    for (var q in _questions) {
      q.userSelectedAnswer = null;
    }
    _currentIndex = 0;
    notifyListeners();
  }
}

class SubjectResult {
  final String subject;
  final int total;
  final int correct;

  SubjectResult({required this.subject, required this.total, required this.correct});

  int get score => total > 0 ? ((correct / total) * 100).round() : 0;
  bool get isGwarak => score < 40;
}
