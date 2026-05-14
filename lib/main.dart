import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:google_fonts/google_fonts.dart';
import 'config/app_env.dart';
import 'screens/chat_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  // flutter_gemma logs every token via debugPrint — silence in debug builds only.
  if (kDebugMode) {
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      final m = message ?? '';
      if (m.startsWith('InferenceChat:') ||
          m.startsWith('[transformToChatPrompt]') ||
          m.startsWith('[MobileSession.') ||
          m == '--- Sending to Native ---' ||
          m.startsWith('History:') ||
          m.startsWith('Current Message:') ||
          m == '-------------------------') {
        return;
      }
      originalDebugPrint(message, wrapWidth: wrapWidth);
    };
  }

  // Lock to portrait
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  final hf = AppEnv.huggingFaceToken();
  await FlutterGemma.initialize(
    maxDownloadRetries: 5,
    huggingFaceToken: hf.isNotEmpty ? hf : null,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Alex — Your AI Friend',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0D0D1A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6C63FF),
          secondary: Color(0xFF9B59B6),
          surface: Color(0xFF1E1E30),
        ),
        textTheme: GoogleFonts.interTextTheme(
          ThemeData.dark().textTheme,
        ),
        useMaterial3: true,
      ),
      home: const ChatScreen(),
    );
  }
}
