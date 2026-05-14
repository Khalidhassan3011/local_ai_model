import 'package:flutter_gemma/flutter_gemma.dart';

/// On-device models — MediaPipe-compatible `.task` only on Android.
/// [example `model.dart`](https://github.com/DenisovAV/flutter_gemma/blob/main/example/lib/models/model.dart).
class AppInferenceModel {
  const AppInferenceModel({
    required this.id,
    required this.displayName,
    required this.sizeNote,
    required this.downloadUrl,
    required this.installedFilename,
    required this.modelType,
    this.fileType = ModelFileType.task,
    required this.maxTokens,
    required this.preferredBackend,
    this.needsHuggingFaceAuth = false,
    this.licensePageUrl,
    this.foregroundDownload,
    required this.temperature,
    required this.topK,
    required this.topP,
  });

  final String id;
  final String displayName;
  final String sizeNote;

  /// Hugging Face `resolve/main/...` URL (mobile: `baseUrl` from the example).
  final String downloadUrl;

  final String installedFilename;
  final ModelType modelType;
  final ModelFileType fileType;
  final int maxTokens;
  final PreferredBackend preferredBackend;
  final bool needsHuggingFaceAuth;

  /// Hugging Face model page (accept license / request access for gated repos).
  final String? licensePageUrl;

  final bool? foregroundDownload;

  final double temperature;
  final int topK;
  final double topP;

  int get approxSizeMb {
    final s = sizeNote.toUpperCase();
    final m = RegExp(r'([\d.]+)').firstMatch(s);
    if (m == null) return 0;
    final n = double.parse(m.group(1)!);
    if (s.contains('GB')) return (n * 1024).round();
    if (s.contains('MB')) return n.round();
    return 0;
  }

  bool? get effectiveForeground =>
      foregroundDownload ?? (approxSizeMb > 500 ? true : null);
}

class AppInferenceCatalog {
  AppInferenceCatalog._();

  static const String defaultModelId = 'gemma3_1b';

  static AppInferenceModel byId(String id) {
    var resolved = id;
    if (resolved == 'qwen3_0_6b') resolved = 'qwen25_0_5b';
    // Gemma 4 `-web.task` is TFLite/LiteRT payload, not a MediaPipe zip `.task`.
    if (resolved == 'gemma4_e2b') resolved = 'gemma3n_e2b';
    for (final m in all) {
      if (m.id == resolved) return m;
    }
    return defaultEntry;
  }

  static AppInferenceModel get defaultEntry => byId(defaultModelId);

  static final List<AppInferenceModel> all = [
    const AppInferenceModel(
      id: 'gemma3_1b',
      displayName: 'Gemma 3 1B IT',
      sizeNote: '~0.5 GB',
      downloadUrl:
          'https://huggingface.co/litert-community/Gemma3-1B-IT/resolve/main/gemma3-1b-it-int4.task',
      installedFilename: 'gemma3-1b-it-int4.task',
      modelType: ModelType.gemmaIt,
      fileType: ModelFileType.task,
      maxTokens: 1024,
      preferredBackend: PreferredBackend.gpu,
      needsHuggingFaceAuth: true,
      licensePageUrl: 'https://huggingface.co/litert-community/Gemma3-1B-IT',
      temperature: 1.0,
      topK: 64,
      topP: 0.95,
    ),
    const AppInferenceModel(
      id: 'gemma3n_e2b',
      displayName: 'Gemma 3 Nano E2B IT',
      sizeNote: '~3.1 GB',
      // Replaces Gemma 4 here: `gemma-4-E2B-it-web.task` is not a MediaPipe
      // zip bundle (file starts with TFL3); Android LlmInference fails with
      // "Unable to open zip archive". Gemma 3n E2B uses a standard `.task`.
      //
      // Use a modest context and CPU: `maxTokens: 4096` + GPU often OOMs or
      // native-faults on phones (process kill, not a Dart exception).
      downloadUrl:
          'https://huggingface.co/google/gemma-3n-E2B-it-litert-preview/resolve/main/gemma-3n-E2B-it-int4.task',
      installedFilename: 'gemma-3n-E2B-it-int4.task',
      modelType: ModelType.gemmaIt,
      fileType: ModelFileType.task,
      maxTokens: 1024,
      preferredBackend: PreferredBackend.cpu,
      needsHuggingFaceAuth: true,
      licensePageUrl:
          'https://huggingface.co/google/gemma-3n-E2B-it-litert-preview',
      foregroundDownload: true,
      temperature: 1.0,
      topK: 64,
      topP: 0.95,
    ),
    const AppInferenceModel(
      id: 'qwen25_0_5b',
      displayName: 'Qwen 2.5 0.5B Instruct',
      sizeNote: '~0.5 GB',
      // litert-community/Qwen3-0.6B has no `.task` on HF — use Qwen2.5 0.5B
      // `.task` (flutter_gemma example) for MediaPipe on Android.
      downloadUrl:
          'https://huggingface.co/litert-community/Qwen2.5-0.5B-Instruct/resolve/main/Qwen2.5-0.5B-Instruct_multi-prefill-seq_q8_ekv1280.task',
      installedFilename:
          'Qwen2.5-0.5B-Instruct_multi-prefill-seq_q8_ekv1280.task',
      modelType: ModelType.qwen,
      fileType: ModelFileType.task,
      maxTokens: 1024,
      preferredBackend: PreferredBackend.cpu,
      needsHuggingFaceAuth: false,
      temperature: 1.0,
      topK: 40,
      topP: 0.95,
    ),
    const AppInferenceModel(
      id: 'gemma3n_e4b',
      displayName: 'Gemma 3 Nano E4B IT',
      sizeNote: '~6.5 GB',
      // Same stability constraints as E2B: very large weights; keep context
      // and backend conservative to avoid OOM / native GPU crashes.
      downloadUrl:
          'https://huggingface.co/google/gemma-3n-E4B-it-litert-preview/resolve/main/gemma-3n-E4B-it-int4.task',
      installedFilename: 'gemma-3n-E4B-it-int4.task',
      modelType: ModelType.gemmaIt,
      fileType: ModelFileType.task,
      maxTokens: 1024,
      preferredBackend: PreferredBackend.cpu,
      needsHuggingFaceAuth: true,
      licensePageUrl:
          'https://huggingface.co/google/gemma-3n-E4B-it-litert-preview',
      foregroundDownload: true,
      temperature: 1.0,
      topK: 64,
      topP: 0.95,
    ),
  ];
}
