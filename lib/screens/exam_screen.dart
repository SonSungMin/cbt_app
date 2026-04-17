import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cbt_app/models/question.dart';
import 'package:cbt_app/providers/exam_provider.dart';
import 'package:cbt_app/screens/result_screen.dart';
import 'package:url_launcher/url_launcher.dart';

class ExamScreen extends StatefulWidget {
  const ExamScreen({super.key});

  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> {
  bool _showExplanation = false;

  /// 텍스트 내의 [[IMG:url]] 패턴을 찾아 텍스트와 이미지 위젯 리스트로 변환합니다.
  Widget _buildContentWithImages(String content, {TextStyle? textStyle}) {
    final List<Widget> widgets = [];
    final regex = RegExp(r'\[\[IMG:(.*?)\]\]');
    
    int lastIndex = 0;
    for (final match in regex.allMatches(content)) {
      // 매치 이전의 텍스트 추가
      if (match.start > lastIndex) {
        widgets.add(Text(
          content.substring(lastIndex, match.start).trim(),
          style: textStyle ?? const TextStyle(fontSize: 18, height: 1.6),
        ));
      }
      
      // 이미지 추가
      final imageUrl = match.group(1);
      if (imageUrl != null) {
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: imageUrl.startsWith('http') 
                ? Image.network(
                    imageUrl,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)));
                    },
                    errorBuilder: (context, error, stackTrace) => _buildErrorImage(),
                  )
                : Image.file(
                    File(imageUrl),
                    errorBuilder: (context, error, stackTrace) => _buildErrorImage(),
                  ),
          ),
        ));
      }
      lastIndex = match.end;
    }
    
    // 남은 텍스트 추가
    if (lastIndex < content.length) {
      widgets.add(Text(
        content.substring(lastIndex).trim(),
        style: textStyle ?? const TextStyle(fontSize: 18, height: 1.6),
      ));
    }
    
    // Question 모델의 imagePaths에 있는 이미지들도 추가 (플레이스홀더 외)
    // 인라인이 아닌 경우 하단에 추가됨
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  void _copyPromptToClipboard(Question question) {
    final prompt = """
이 문제는 국가기술자격시험 CBT 기출문제입니다. 다음 문제에 대해 초보자도 이해하기 쉽게 한국어로 상세히 해설해주세요.

[문제]
${question.text}

[보기]
1. ${question.options[0]}
2. ${question.options[1]}
3. ${question.options[2]}
4. ${question.options[3]}

[정답]
${question.correctAnswer}번

[요청]
핵심 개념 설명과 오답들이 왜 틀렸는지에 대한 이유를 포함해주세요.
""";

    Clipboard.setData(ClipboardData(text: prompt)).then((_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('AI용 프롬프트가 복사되었습니다. AI 앱에 붙여넣으세요!'),
          action: SnackBarAction(
            label: 'Gemini 열기',
            onPressed: () => launchUrl(Uri.parse('https://gemini.google.com/')),
          ),
        ),
      );
    });
  }

  Widget _buildErrorImage() {
    return Container(
      padding: const EdgeInsets.all(8),
      color: Colors.white10,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(Icons.broken_image, size: 16, color: Colors.white24), SizedBox(width: 8), Text('이미지 로드 실패', style: TextStyle(fontSize: 12, color: Colors.white24))],
      ),
    );
  }

  Widget _buildLocalOrNetworkImage(String path) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: path.startsWith('http')
            ? Image.network(path, errorBuilder: (context, error, stackTrace) => _buildErrorImage())
            : Image.file(File(path), errorBuilder: (context, error, stackTrace) => _buildErrorImage()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Consumer<ExamProvider>(
          builder: (context, provider, _) => Text(
            provider.currentFileName ?? '시험 진행 중',
            style: const TextStyle(fontSize: 16, color: Colors.white70),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: Consumer<ExamProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.questions.isEmpty) {
            return const Center(child: Text('문제를 파싱하지 못했습니다.'));
          }

          final question = provider.currentQuestion!;

          return Column(
            children: [
              // Progress Bar
              LinearProgressIndicator(
                value: provider.progress,
                backgroundColor: Colors.white10,
                color: Colors.deepPurpleAccent,
                minHeight: 2,
              ),
              
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Question Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.deepPurpleAccent.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Q${provider.currentIndex + 1}',
                              style: const TextStyle(
                                color: Colors.deepPurpleAccent,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Text(
                            question.subject,
                            style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 13),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      
                      // Question Text & Images
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildContentWithImages(
                            question.text,
                            textStyle: const TextStyle(
                              fontSize: 18,
                              height: 1.6,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          // 리전 캡처 방식으로 가져온 이미지들 추가
                          ...question.imagePaths.map((path) {
                            if (question.text.contains(path)) return const SizedBox.shrink(); // 이미 인라인으로 처리됨
                            return _buildLocalOrNetworkImage(path);
                          }),
                        ],
                      ),
                      const SizedBox(height: 32),
                      
                      // Options
                      ...List.generate(4, (index) {
                        final optionNum = index + 1;
                        final isSelected = question.userSelectedAnswer == optionNum;
                        final isCorrect = question.correctAnswer == optionNum;
                        final isWrongSelection = isSelected && !isCorrect;
                        final hasAnswered = question.userSelectedAnswer != null;

                        Color getCardColor() {
                          if (!hasAnswered) {
                            return isSelected ? Colors.deepPurpleAccent.withOpacity(0.1) : Colors.white.withOpacity(0.03);
                          }
                          if (isCorrect) return Colors.greenAccent.withOpacity(0.15);
                          if (isWrongSelection) return Colors.redAccent.withOpacity(0.15);
                          return Colors.white.withOpacity(0.03);
                        }

                        Color getBorderColor() {
                          if (!hasAnswered) {
                            return isSelected ? Colors.deepPurpleAccent.withOpacity(0.5) : Colors.white.withOpacity(0.05);
                          }
                          if (isCorrect) return Colors.greenAccent.withOpacity(0.5);
                          if (isWrongSelection) return Colors.redAccent.withOpacity(0.5);
                          return Colors.white.withOpacity(0.05);
                        }
                        
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: InkWell(
                            onTap: hasAnswered ? null : () {
                              provider.selectAnswer(optionNum);
                              if (question.explanation.isNotEmpty) {
                                setState(() => _showExplanation = true);
                              }
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: getCardColor(),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: getBorderColor()),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor: !hasAnswered 
                                        ? (isSelected ? Colors.deepPurpleAccent : Colors.white10)
                                        : (isCorrect ? Colors.greenAccent : (isWrongSelection ? Colors.redAccent : Colors.white10)),
                                    child: hasAnswered && isCorrect 
                                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                                        : (hasAnswered && isWrongSelection 
                                            ? const Icon(Icons.close, size: 14, color: Colors.white)
                                            : Text(
                                                '$optionNum',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: (isSelected || (hasAnswered && isCorrect)) ? Colors.white : Colors.white60,
                                                ),
                                              )),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _buildContentWithImages(
                                          question.options[index],
                                          textStyle: TextStyle(
                                            color: isSelected || (hasAnswered && isCorrect) ? Colors.white : Colors.white70,
                                          ),
                                        ),
                                        // 선택지 이미지 (리전 캡처 방식)
                                        if (index < question.optionImagePaths.length && question.optionImagePaths[index] != null)
                                          _buildLocalOrNetworkImage(question.optionImagePaths[index]!),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      
                      const SizedBox(height: 20),
                      
                      // Explanation Toggle & AI Copy
                      Row(
                        children: [
                          if (question.explanation.isNotEmpty)
                            TextButton.icon(
                              onPressed: () => setState(() => _showExplanation = !_showExplanation),
                              icon: Icon(_showExplanation ? Icons.visibility_off : Icons.visibility),
                              label: Text(_showExplanation ? '해설 닫기' : '해설 보기'),
                              style: TextButton.styleFrom(foregroundColor: Colors.white54),
                            ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => _copyPromptToClipboard(question),
                            icon: const Icon(Icons.auto_awesome, color: Colors.amberAccent, size: 20),
                            label: const Text('AI 해설용 복사', style: TextStyle(color: Colors.amberAccent)),
                            style: TextButton.styleFrom(
                              backgroundColor: Colors.amberAccent.withOpacity(0.1),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ],
                      ),
                      
                      if (_showExplanation && question.explanation.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 16),
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.greenAccent.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.greenAccent.withOpacity(0.1)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '전략 및 해설',
                                style: TextStyle(
                                  color: Colors.greenAccent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _buildContentWithImages(
                                question.explanation,
                                textStyle: const TextStyle(color: Colors.white70, height: 1.6),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              
              // Bottom Navigation
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF161625),
                  border: Border(top: BorderSide(color: Colors.white.withOpacity(0.05))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new),
                      onPressed: provider.currentIndex > 0 ? () {
                        provider.previousQuestion();
                        setState(() => _showExplanation = false);
                      } : null,
                    ),
                    
                    if (provider.currentIndex == provider.questions.length - 1)
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(builder: (_) => const ResultScreen()),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.deepPurpleAccent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: const Text('시험 종료 및 결과'),
                      )
                    else
                      ElevatedButton(
                        onPressed: () {
                          provider.nextQuestion();
                          setState(() => _showExplanation = false);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white10,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: const Text('다음 문제'),
                      ),
                      
                    IconButton(
                      icon: const Icon(Icons.arrow_forward_ios),
                      onPressed: provider.currentIndex < provider.questions.length - 1 ? () {
                        provider.nextQuestion();
                        setState(() => _showExplanation = false);
                      } : null,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
