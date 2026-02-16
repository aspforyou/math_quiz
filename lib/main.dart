import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:logging/logging.dart';
import 'package:opentelemetry/api.dart';


// Setup global logger
final Logger logger = Logger('MathQuizApp');

// Setup global tracer
late final Tracer tracer;

bool _globalsInitialized = false;

void initGlobals() {
  if (_globalsInitialized) return;
  _globalsInitialized = true;

  // Initialize Logging
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    debugPrint('${record.level.name}: ${record.time}: ${record.message}');
  });

  // Initialize OpenTelemetry (Using default/no-op provider since SDK is unavailable)
  tracer = globalTracerProvider.getTracer('math-quiz-tracer');
}

void main() {
  initGlobals();
  logger.info("App starting...");
  runApp(const MathQuizApp());
}

class MathQuizApp extends StatelessWidget {
  const MathQuizApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Math Quiz',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const QuizPage(),
    );
  }
}

class QuizPage extends StatefulWidget {
  const QuizPage({super.key});

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  // Parsing the JSON data embedded at the bottom of the file
  final List<dynamic> _questions = json.decode(quizDataJson);
  
  int _currentIndex = 0;
  int _secondsRemaining = 15;
  Timer? _timer;
  
  // State management for interactions
  bool _isAnswered = false;
  int? _selectedOptionIndex;
  bool _isCorrect = false;
  bool _showHelp = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
    logger.info("QuizPage initialized");
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _secondsRemaining = 15;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_secondsRemaining > 0) {
          _secondsRemaining--;
        } else {
          // Time is up! Treat as wrong answer logic or auto-move
          _timer?.cancel();
          _handleTimeUp();
        }
      });
    });
  }

  void _handleTimeUp() {
    final span = tracer.startSpan('handleTimeUp');
    logger.warning("Time is up for question $_currentIndex");
    setState(() {
      _isAnswered = true;
      _isCorrect = false;
      _showHelp = true; // Show help if they ran out of time
    });
    span.end();
  }

  void _handleAnswer(int selectedIndex) {
    if (_isAnswered) return; // Prevent multiple taps

    final span = tracer.startSpan('handleAnswer');
    try {
      _timer?.cancel();
      final currentQuestion = _questions[_currentIndex];
      final int correctIndex = currentQuestion['correct_index'];

      logger.info("User selected option $selectedIndex for question $_currentIndex");

      setState(() {
        _isAnswered = true;
        _selectedOptionIndex = selectedIndex;
        
        if (selectedIndex == correctIndex) {
          _isCorrect = true;
          _showHelp = false;
          logger.info("Answer is correct");
          
          // Move to next question after short delay
          Future.delayed(const Duration(seconds: 1), () {
            if (mounted) _nextQuestion();
          });
        } else {
          _isCorrect = false;
          _showHelp = true; // Show Help button
          logger.info("Answer is incorrect");
        }
      });
    } catch (e, stackTrace) {
      logger.severe("Error handling answer", e, stackTrace);
      span.recordException(e, stackTrace: stackTrace);
    } finally {
      span.end();
    }
  }

  void _nextQuestion() {
    final span = tracer.startSpan('nextQuestion');
    if (_currentIndex < _questions.length - 1) {
      setState(() {
        _currentIndex++;
        _isAnswered = false;
        _selectedOptionIndex = null;
        _isCorrect = false;
        _showHelp = false;
      });
      _startTimer();
      logger.info("Moved to next question: $_currentIndex");
    } else {
      // Quiz Finished
      logger.info("Quiz Finished");
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("Quiz Complete!"),
          content: const Text("You have finished all questions."),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() {
                  _currentIndex = 0;
                  _isAnswered = false;
                  _showHelp = false;
                });
                _startTimer();
                logger.info("Quiz Restarted");
              },
              child: const Text("Restart"),
            )
          ],
        ),
      );
    }
    span.end();
  }

  Future<void> _launchTutorial() async {
    final span = tracer.startSpan('launchTutorial');
    final currentQuestion = _questions[_currentIndex];
    final String query = currentQuestion['tutorial_query'];
    // Construct YouTube search URL
    final Uri url = Uri.parse('https://www.youtube.com/results?search_query=${Uri.encodeComponent(query)}');

    logger.info("Launching tutorial for query: $query");

    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not launch YouTube')),
        );
        logger.warning("Could not launch URL: $url");
      }
    }
    span.end();
  }

  @override
  Widget build(BuildContext context) {
    final question = _questions[_currentIndex];
    final List<dynamic> options = question['options'];
    final int correctIndex = question['correct_index'];

    return Scaffold(
      appBar: AppBar(
        title: Text('Question ${_currentIndex + 1}/${_questions.length}'),
        centerTitle: true,
        backgroundColor: Colors.blueAccent,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Timer Bar
            LinearProgressIndicator(
              value: _secondsRemaining / 15,
              color: _secondsRemaining < 5 ? Colors.red : Colors.green,
              backgroundColor: Colors.grey[300],
            ),
            const SizedBox(height: 10),
            Text(
              "Time: $_secondsRemaining s",
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const Spacer(),
            
            // Question Text
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Text(
                question['question_text'],
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            
            const Spacer(),

            // Options Grid
            ...List.generate(options.length, (index) {
              Color buttonColor = Colors.white;
              Color textColor = Colors.black;
              
              if (_isAnswered) {
                if (index == correctIndex) {
                  // Always show correct answer in green if answered
                  buttonColor = Colors.green.shade400;
                  textColor = Colors.white;
                } else if (index == _selectedOptionIndex && !_isCorrect) {
                  // Show selected wrong answer in red
                  buttonColor = Colors.red.shade400;
                  textColor = Colors.white;
                } else {
                  buttonColor = Colors.grey.shade200;
                  textColor = Colors.grey;
                }
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: SizedBox(
                  height: 60,
                  child: ElevatedButton(
                    onPressed: _isAnswered ? null : () => _handleAnswer(index),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: buttonColor,
                      foregroundColor: textColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Colors.grey.shade300),
                      ),
                      elevation: 2,
                    ),
                    child: Text(
                      options[index],
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
              );
            }),

            const Spacer(),

            // Need Help Button (Only visible if wrong)
            if (_showHelp)
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _launchTutorial,
                  icon: const Icon(Icons.video_library),
                  label: const Text("Need Help? Watch Tutorial"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
              
            // If they got it wrong, allow them to skip to next
            if (_showHelp)
               TextButton(
                 onPressed: _nextQuestion,
                 child: const Text("Next Question >"),
               )
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// EMBEDDED JSON DATA
// ---------------------------------------------------------------------------

const String quizDataJson = '''
[
  {
    "id": 1,
    "question_text": "WHAT IS THE VALUE OF (25 + 15) × 2?",
    "options": [
      "70",
      "80",
      "90",
      "100"
    ],
    "correct_index": 1,
    "tutorial_query": "order of operations parentheses multiplication"
  },
  {
    "id": 2,
    "question_text": "SOLVE: 180 ÷ 12 + 4 × 5",
    "options": [
      "25",
      "30",
      "35",
      "40"
    ],
    "correct_index": 2,
    "tutorial_query": "order of operations division multiplication addition"
  },
  {
    "id": 3,
    "question_text": "FIND THE SQUARE ROOT OF 196.",
    "options": [
      "12",
      "13",
      "14",
      "15"
    ],
    "correct_index": 2,
    "tutorial_query": "how to calculate square roots"
  },
  {
    "id": 4,
    "question_text": "IF X = 6, FIND THE VALUE OF 3X² - 2X + 5.",
    "options": [
      "99",
      "101",
      "103",
      "105"
    ],
    "correct_index": 1,
    "tutorial_query": "evaluating algebraic expressions with substitution"
  },
  {
    "id": 5,
    "question_text": "WHAT IS THE LCM OF 12 AND 18?",
    "options": [
      "24",
      "30",
      "36",
      "48"
    ],
    "correct_index": 2,
    "tutorial_query": "how to find least common multiple LCM"
  },
  {
    "id": 6,
    "question_text": "SOLVE: (20 - 10)² ÷ 5",
    "options": [
      "10",
      "20",
      "15",
      "25"
    ],
    "correct_index": 1,
    "tutorial_query": "order of operations PEMDAS exponents division"
  },
  {
    "id": 7,
    "question_text": "WHAT IS THE SUM OF THE FIRST 15 NATURAL NUMBERS?",
    "options": [
      "105",
      "110",
      "115",
      "120"
    ],
    "correct_index": 3,
    "tutorial_query": "sum of first n natural numbers formula"
  },
  {
    "id": 8,
    "question_text": "WHAT IS THE VALUE OF 7/3 × 9/7",
    "options": [
      "3",
      "4",
      "5",
      "6"
    ],
    "correct_index": 0,
    "tutorial_query": "multiplying fractions simplification"
  },
  {
    "id": 9,
    "question_text": "IF A TRIANGLE HAS ANGLES 50° AND 60°, WHAT IS THE THIRD ANGLE?",
    "options": [
      "60°",
      "70°",
      "80°",
      "90°"
    ],
    "correct_index": 1,
    "tutorial_query": "finding missing angle of triangle"
  },
  {
    "id": 10,
    "question_text": "WHAT IS THE VALUE OF 4³ + 5²?",
    "options": [
      "89",
      "81",
      "97",
      "105"
    ],
    "correct_index": 0,
    "tutorial_query": "evaluating powers and exponents addition"
  },
  {
    "id": 11,
    "question_text": "SOLVE: 15% OF 200",
    "options": [
      "25",
      "30",
      "35",
      "40"
    ],
    "correct_index": 1,
    "tutorial_query": "how to calculate percentage of a number"
  },
  {
    "id": 12,
    "question_text": "FIND THE AREA OF A RECTANGLE WITH LENGTH 12 CM AND WIDTH 8 CM.",
    "options": [
      "96 cm²",
      "92 cm²",
      "86 cm²",
      "80 cm²"
    ],
    "correct_index": 0,
    "tutorial_query": "area of a rectangle formula"
  },
  {
    "id": 13,
    "question_text": "IF 5X = 40, WHAT IS X?",
    "options": [
      "5",
      "6",
      "7",
      "8"
    ],
    "correct_index": 3,
    "tutorial_query": "solving one step linear equations"
  },
  {
    "id": 14,
    "question_text": "FIND THE PERIMETER OF A SQUARE WITH A SIDE LENGTH OF 9 CM.",
    "options": [
      "36 cm",
      "32 cm",
      "30 cm",
      "28 cm"
    ],
    "correct_index": 0,
    "tutorial_query": "perimeter of a square formula"
  },
  {
    "id": 15,
    "question_text": "WHAT IS THE CUBE ROOT OF 512?",
    "options": [
      "6",
      "7",
      "8",
      "9"
    ],
    "correct_index": 2,
    "tutorial_query": "calculating cube roots perfect cubes"
  },
  {
    "id": 16,
    "question_text": "IN 3(X - 2) = 12, WHAT IS X = ?",
    "options": [
      "4",
      "5",
      "6",
      "7"
    ],
    "correct_index": 2,
    "tutorial_query": "solving algebraic equations with parentheses"
  },
  {
    "id": 17,
    "question_text": "WHAT IS THE NEXT PRIME NUMBER AFTER 47?",
    "options": [
      "49",
      "51",
      "53",
      "59"
    ],
    "correct_index": 2,
    "tutorial_query": "identifying prime numbers"
  },
  {
    "id": 18,
    "question_text": "WHAT IS THE SUM OF THE ANGLES IN A QUADRILATERAL?",
    "options": [
      "180°",
      "270°",
      "360°",
      "450°"
    ],
    "correct_index": 2,
    "tutorial_query": "sum of angles in a quadrilateral"
  },
  {
    "id": 19,
    "question_text": "FIND THE VALUE OF 2⁵",
    "options": [
      "16",
      "32",
      "64",
      "128"
    ],
    "correct_index": 1,
    "tutorial_query": "calculating exponents powers of 2"
  },
  {
    "id": 20,
    "question_text": "SOLVE: 7² - 4²",
    "options": [
      "33",
      "35",
      "37",
      "39"
    ],
    "correct_index": 0,
    "tutorial_query": "difference of squares calculation"
  }
]
''';
