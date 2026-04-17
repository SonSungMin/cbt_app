import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cbt_app/providers/exam_provider.dart';
import 'package:cbt_app/screens/home_screen.dart';
import 'package:cbt_app/screens/exam_screen.dart';

class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExamProvider>();
    final score = provider.totalScore;
    final isPassed = provider.isPassed;
    final subjectResults = provider.subjectResults;
    
    final Color resultColor = isPassed ? Colors.greenAccent : Colors.redAccent;

    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      appBar: AppBar(
        title: const Text('시험 결과 리포트', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          children: [
            // Final Status Card
            Container(
              padding: const EdgeInsets.all(32),
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [resultColor.withOpacity(0.2), Colors.white.withOpacity(0.05)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: resultColor.withOpacity(0.3)),
              ),
              child: Column(
                children: [
                  Icon(
                    isPassed ? Icons.check_circle_outline : Icons.error_outline,
                    size: 64,
                    color: resultColor,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isPassed ? '최종 합격' : '최종 불합격',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: resultColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isPassed 
                      ? '축하합니다! 합격 기준을 통과하셨습니다.' 
                      : provider.hasGwarak ? '평균은 넘었으나 과락이 발생했습니다.' : '점수가 합격 기준에 미달했습니다.',
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Total Score Row
            Row(
              children: [
                _buildSummaryStat('평균 점수', '$score 점', resultColor),
                const SizedBox(width: 16),
                _buildSummaryStat('맞힌 문항', '${provider.questions.where((q) => q.isCorrect).length}/${provider.questions.length}', Colors.blueAccent),
              ],
            ),
            
            const SizedBox(height: 32),
            
            // Subject List
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '과목별 상세 점수',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 16),
            ...subjectResults.map((res) => _buildSubjectCard(res)),
            
            const SizedBox(height: 48),
            
            // Actions
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  provider.resetExam();
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => const ExamScreen()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withOpacity(0.05),
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Colors.white12)),
                ),
                child: const Text('다시 도전하기'),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const HomeScreen()), (route) => false);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigoAccent,
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: const Text('홈으로 이동', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryStat(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _buildSubjectCard(SubjectResult res) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: res.isGwarak ? Colors.redAccent.withOpacity(0.3) : Colors.white12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  res.subject,
                  style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Row(
                children: [
                  if (res.isGwarak)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(4)),
                      child: const Text('과락', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  Text(
                    '${res.score}점',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: res.isGwarak ? Colors.redAccent : Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: res.score / 100,
              backgroundColor: Colors.white10,
              valueColor: AlwaysStoppedAnimation<Color>(res.isGwarak ? Colors.redAccent : Colors.tealAccent),
              minHeight: 8,
            ),
          ),
        ],
      ),
    );
  }
}
