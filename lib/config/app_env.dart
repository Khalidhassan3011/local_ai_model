import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Hugging Face token from root `.env` only (bundled as a Flutter asset).
class AppEnv {
  AppEnv._();

  /// Strips whitespace, optional `Bearer ` prefix, and wrapping quotes.
  static String _normalizeHuggingFaceToken(String? raw) {
    if (raw == null) return '';
    var t = raw.trim();
    if (t.length >= 2) {
      if ((t.startsWith('"') && t.endsWith('"')) ||
          (t.startsWith("'") && t.endsWith("'"))) {
        t = t.substring(1, t.length - 1).trim();
      }
    }
    if (t.toLowerCase().startsWith('bearer ')) {
      t = t.substring(7).trim();
    }
    return t;
  }

  /// After [dotenv.load], reads `HUGGINGFACE_TOKEN` or `HF_TOKEN` from `.env`.
  static String huggingFaceToken() {
    for (final key in ['HUGGINGFACE_TOKEN', 'HF_TOKEN']) {
      final n = _normalizeHuggingFaceToken(dotenv.env[key]);
      if (n.isNotEmpty) return n;
    }
    return '';
  }
}
