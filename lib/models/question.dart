class Question {
  final int id;
  final String subject; // 과목 (예: 전기자기학)
  final String text; // 문제 지문
  final List<String> options; // 보기 1~4
  final String explanation; // 해설
  final int correctAnswer; // 정답 번호 (1-4)
  final List<String> imagePaths; // 지문에 포함된 이미지 파일 경로 리스트
  final List<String?> optionImagePaths; // 보기에 포함된 이미지 파일 경로 리스트 (null 가능)
  
  int? userSelectedAnswer; // 사용자가 선택한 답

  Question({
    required this.id,
    required this.subject,
    required this.text,
    required this.options,
    this.explanation = '',
    required this.correctAnswer,
    this.imagePaths = const [],
    this.optionImagePaths = const [],
    this.userSelectedAnswer,
  });

  bool get isCorrect => userSelectedAnswer == correctAnswer;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'subject': subject,
      'text': text,
      'options': options,
      'explanation': explanation,
      'correctAnswer': correctAnswer,
      'imagePaths': imagePaths,
      'optionImagePaths': optionImagePaths,
    };
  }
}
