import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cbt_app/providers/exam_provider.dart';
import 'package:cbt_app/services/file_service.dart';
import 'package:cbt_app/services/crawler_service.dart';
import 'package:cbt_app/screens/exam_screen.dart';
import 'package:file_picker/file_picker.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FileService _fileService = FileService();
  final CrawlerService _crawlerService = CrawlerService();
  bool _isSearching = false;
  String _statusMessage = '';

  @override
  void initState() {
    super.initState();
  }

  Future<void> _startRandomExam() async {
    setState(() {
      _isSearching = true;
      _statusMessage = '애셋 목록 분석 중...';
    });
    
    try {
      setState(() => _statusMessage = '무작위 애셋 선택 중...');
      final assetPath = await _fileService.getRandomPdfAsset();
      
      if (assetPath != null) {
        setState(() => _statusMessage = 'PDF 분석 및 문제 추출 중...\n(정답표 매핑 포함)');
        if (!mounted) return;
        
        // 애셋 데이터를 ExamProvider로 전달
        await context.read<ExamProvider>().loadExamFromAsset(assetPath);
        
        if (!mounted) return;
        
        final provider = context.read<ExamProvider>();
        if (provider.questions.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ExamScreen()),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('문제를 하나도 추출하지 못했습니다. PDF 형식을 확인해 주세요.')),
          );
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('assets/pdfs 폴더 내에 등록된 PDF 파일이 없습니다.'),
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e, stackTrace) {
      debugPrint('Error during random exam: $e');
      debugPrint(stackTrace.toString());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('오류 발생: $e'),
          action: SnackBarAction(
            label: '복사',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: '에러내용: $e\n\n스택트레이스:\n$stackTrace'));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('오류 내용이 클립보드에 복사되었습니다.')),
              );
            },
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _statusMessage = '';
        });
      }
    }
  }

  Future<void> _pickAndStartFile() async {
    FilePickerResult? result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (result != null && result.files.single.path != null) {
      setState(() {
        _isSearching = true;
        _statusMessage = '파일 분석 및 문제 추출 중...';
      });
      
      try {
        if (!mounted) return;
        await context.read<ExamProvider>().loadExamFromFile(File(result.files.single.path!));
        if (!mounted) return;
        
        final provider = context.read<ExamProvider>();
        if (provider.questions.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ExamScreen()),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('선택한 파일에서 문제를 파싱할 수 없습니다.')),
          );
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('파일 로드 중 오류 발생: $e')),
        );
      } finally {
        if (mounted) {
          setState(() {
            _isSearching = false;
            _statusMessage = '';
          });
        }
      }
    }
  }

  Future<void> _fetchAndShowExamList() async {
    setState(() {
      _isSearching = true;
      _statusMessage = '인터넷에서 기출 목록 불러오는 중...';
    });

    try {
      final exams = await _crawlerService.getExamList();
      
      if (!mounted) return;
      
      if (exams.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('기출문제 목록을 가져오지 못했습니다. 사이트 연결을 확인해 주세요.')),
        );
        return;
      }

      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (context) => Container(
          height: MediaQuery.of(context).size.height * 0.7,
          decoration: const BoxDecoration(
            color: Color(0xFF1A1A2E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(20.0),
                child: Text(
                  '인터넷 기출문제 선택',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: exams.length,
                  itemBuilder: (context, index) {
                    final exam = exams[index];
                    return ListTile(
                      title: Text(
                        exam.title,
                        style: const TextStyle(color: Colors.white70),
                      ),
                      leading: const Icon(Icons.language, color: Colors.blueAccent),
                      trailing: const Icon(Icons.arrow_forward_ios, color: Colors.white24, size: 16),
                      onTap: () async {
                        Navigator.pop(context);
                        await _startWebExam(exam.url, exam.title);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('목록 로드 중 오류 발생: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _statusMessage = '';
        });
      }
    }
  }

  Future<void> _startWebExam(String url, String title) async {
    setState(() {
      _isSearching = true;
      _statusMessage = '데이터 크롤링 및 분석 중...';
    });

    try {
      await context.read<ExamProvider>().loadExamFromUrl(url, title);
      
      if (!mounted) return;
      
      final provider = context.read<ExamProvider>();
      if (provider.questions.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ExamScreen()),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('문제를 추출하지 못했습니다. 사이트 구조를 확인해 주세요.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('크롤링 중 오류 발생: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _statusMessage = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Background Gradient
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0F0F1A), Color(0xFF1A1A2E)],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 40),
                  Text(
                    'CBT HUB',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      color: Colors.white.withOpacity(0.9),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '오늘의 기출문제를 풀어보세요.',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white.withOpacity(0.5),
                    ),
                  ),
                  const SizedBox(height: 60),
                  
                  // Main Action Card (Random Start)
                  _buildGlassCard(
                    title: '랜덤 기출 시작',
                    subtitle: 'assets/pdfs 폴더에서 무작위 출제',
                    icon: _isSearching ? Icons.hourglass_empty : Icons.auto_awesome,
                    color: _isSearching ? Colors.grey : Colors.deepPurpleAccent,
                    onTap: _isSearching ? () {} : _startRandomExam,
                  ),
                  const SizedBox(height: 20),
                  
                  if (_isSearching)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Column(
                        children: [
                          const CircularProgressIndicator(color: Colors.deepPurpleAccent),
                          const SizedBox(height: 16),
                          Text(
                            _statusMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  
                  // Secondary Actions
                  Row(
                    children: [
                      Expanded(
                        child: _buildGlassCard(
                          title: '파일 선택',
                          subtitle: '기기 PDF',
                          icon: Icons.picture_as_pdf,
                          color: Colors.blueAccent,
                          onTap: _pickAndStartFile,
                          isSmall: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildGlassCard(
                          title: '인터넷 기출',
                          subtitle: 'ComCBT 웹',
                          icon: Icons.cloud_download,
                          color: Colors.orangeAccent,
                          onTap: _fetchAndShowExamList,
                          isSmall: true,
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 40),
                  Text(
                    '기출문제 모드: 앱 번들(Assets)',
                    style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'assets/pdfs 폴더 내의 파일을 사용합니다.',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGlassCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool isSmall = false,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withOpacity(0.2),
                  Colors.white.withOpacity(0.02),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: isSmall ? 24 : 32),
                ),
                SizedBox(height: isSmall ? 16 : 24),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: isSmall ? 18 : 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: isSmall ? 12 : 14,
                    color: Colors.white.withOpacity(0.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
