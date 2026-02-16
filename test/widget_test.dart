import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:math_quiz/main.dart';

void main() {
  setUp(() {
    initGlobals();
  });

  testWidgets('Quiz loads and displays first question', (WidgetTester tester) async {
    await tester.pumpWidget(const MathQuizApp());
    await tester.pumpAndSettle(); // Wait for any animations

    // Check AppBar title
    expect(find.text('Question 1/20'), findsOneWidget);

    // Check Timer
    expect(find.textContaining('Time: 15 s'), findsOneWidget);

    // Check Question Text
    expect(find.text('WHAT IS THE VALUE OF (25 + 15) × 2?'), findsOneWidget);

    // Check Options
    expect(find.text('70'), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(find.text('90'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
  });

  testWidgets('Correct answer advances to next question', (WidgetTester tester) async {
    await tester.pumpWidget(const MathQuizApp());
    await tester.pumpAndSettle();

    // Correct answer is "80" (index 1) which is "80" in options list for Q1
    // The options are strings in the json.
    // "options": ["70", "80", "90", "100"], correct_index: 1 -> "80"
    
    // Tap correct option
    await tester.tap(find.text('80'));
    await tester.pump(); // Rebuild for state change

    // Check feedback (button color or checkmark, here handled by color)
    // We can't easily check color without finding the specific widget instance, 
    // but we can check code logic via side effects if we had them or strict checks.
    // Instead, let's wait 1 second and see if question changes.
    
    // Wait for the 1 second delay
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    // Should be on Q2
    expect(find.text('Question 2/20'), findsOneWidget);
    expect(find.text('SOLVE: 180 ÷ 12 + 4 × 5'), findsOneWidget);
  });

  testWidgets('Wrong answer shows help button', (WidgetTester tester) async {
    await tester.pumpWidget(const MathQuizApp());
    await tester.pumpAndSettle();

    // Wrong answer "70"
    await tester.tap(find.text('70'));
    await tester.pump();

    // Should see help button
    expect(find.text('Need Help? Watch Tutorial'), findsOneWidget);
    expect(find.text('Next Question >'), findsOneWidget);
    
    // Should NOT have advanced automatically
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Question 1/20'), findsOneWidget);
  });

  testWidgets('Timer runs down and triggers help on timeout', (WidgetTester tester) async {
    await tester.pumpWidget(const MathQuizApp());
    await tester.pumpAndSettle();

    // Verify initial time
    expect(find.text('Time: 15 s'), findsOneWidget);

    // Advance 5 seconds
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Time: 10 s'), findsOneWidget);

    // Advance remaining 10 seconds -> 0
    await tester.pump(const Duration(seconds: 11)); // +1 to be sure
    
    // Should trigger timeout -> help button
    expect(find.text('Need Help? Watch Tutorial'), findsOneWidget);
  });

  testWidgets('Launch tutorial calls url_launcher', (WidgetTester tester) async {
    // Mock platform channel
    const MethodChannel channel = MethodChannel('plugins.flutter.io/url_launcher');
    final List<MethodCall> log = <MethodCall>[];

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      log.add(methodCall);
      if (methodCall.method == 'canLaunch') {
        return true;
      }
      return true;
    });

    await tester.pumpWidget(const MathQuizApp());
    await tester.pumpAndSettle();

    // Wrong answer to show help
    await tester.tap(find.text('70'));
    await tester.pump();

    // Tap help
    await tester.tap(find.text('Need Help? Watch Tutorial'));
    await tester.pump();

    // Verify call
    expect(log, isNotEmpty);
    // Depending on url_launcher implementation, it might call launch or launchUrl
    // Recent versions use `launchUrl` which might map to `launch` on Android
    // The query for Q1 is "order of operations parentheses multiplication"
    // URL content Check
    final call = log.firstWhere((c) => c.method == 'launch' || c.method == 'launchUrl');
    expect(call.arguments['url'], contains('youtube.com'));
    expect(call.arguments['url'], contains('order%20of%20operations'));
  });
}
