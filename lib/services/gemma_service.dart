import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:intl/intl.dart';

import '../config/app_env.dart';
import '../inference_models/app_inference_catalog.dart';

class GemmaService {
  /// Android background WorkManager runs hit ~9 min limits; foreground download
  /// avoids `TaskConnectionException: Task timed out` after progress reaches 100%.
  static bool get _androidForegroundNetworkInstall =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const String _systemInstruction =
      'You are Alex, a warm friend texting naturally. Keep replies concise. '
      'Never say you are an AI.';

  AppInferenceModel _entry = AppInferenceCatalog.defaultEntry;

  InferenceModel? _model;
  InferenceChat? _chat;
  bool _isModelLoaded = false;
  bool _isInstalling = false;

  bool get isModelLoaded => _isModelLoaded;
  bool get isInstalling => _isInstalling;

  AppInferenceModel get activeModel => _entry;

  static bool _looksLikeHfAuthFailure(Object e) {
    final s = e.toString().toLowerCase();
    return s.contains('401') ||
        s.contains('403') ||
        s.contains('unauthorized') ||
        s.contains('forbidden') ||
        s.contains('authentication required') ||
        s.contains('access forbidden');
  }

  /// Call before install/load (e.g. after changing model in settings).
  void configure(AppInferenceModel entry) {
    _entry = entry;
  }

  Future<bool> isModelInstalled() async {
    return FlutterGemma.isModelInstalled(_entry.installedFilename);
  }

  /// Whether [entry]'s file is present (any catalog row).
  Future<bool> isCatalogModelInstalled(AppInferenceModel entry) async {
    return FlutterGemma.isModelInstalled(entry.installedFilename);
  }

  /// Removes downloaded file + metadata for [entry] (plugin API).
  Future<void> uninstallCatalogModel(AppInferenceModel entry) async {
    await FlutterGemma.uninstallModel(entry.installedFilename);
  }

  String _huggingFaceGatedModelHint() {
    final buf = StringBuffer()
      ..writeln(
        'Gated models need a Hugging Face account that has accepted the '
        'model license (or been granted access), plus a valid read token.',
      );
    final u = _entry.licensePageUrl;
    if (u != null) buf.writeln('Model page: $u');
    buf
      ..writeln(
        'Add a read token to the project root `.env` file:',
      )
      ..writeln('  HUGGINGFACE_TOKEN=hf_…')
      ..writeln('Then stop the app and run a full rebuild (not hot restart).');
    return buf.toString();
  }

  Future<void> _installFromNetwork({
    required void Function(double progress) onProgress,
  }) async {
    final e = _entry;
    final bearer = AppEnv.huggingFaceToken();
    // `install()` downloads when missing and always sets this model as the
    // plugin active inference spec (required when switching from another model).
    await FlutterGemma.installModel(
      modelType: e.modelType,
      fileType: e.fileType,
    )
        .fromNetwork(
          e.downloadUrl,
          token: bearer.isNotEmpty ? bearer : null,
          foreground:
              _androidForegroundNetworkInstall ? true : e.effectiveForeground,
        )
        .withProgress((p) => onProgress((p.clamp(0, 100)) / 100.0))
        .install();
  }

  /// After [configure], downloads the model from HF if it is not on disk yet,
  /// registers it as the active inference model (`install()`), then opens
  /// the chat session on top of that active spec.
  ///
  /// Hugging Face auth: token comes from root `.env` (`HUGGINGFACE_TOKEN` or
  /// `HF_TOKEN`), bundled at build time. [FlutterGemma.initialize] receives the
  /// same value at startup; [prepareForChat] passes it explicitly on install.
  Future<void> prepareForChat({
    required void Function(double progress) onProgress,
  }) async {
    _isInstalling = true;
    try {
      try {
        await _installFromNetwork(onProgress: onProgress);
      } catch (e) {
        if (_entry.needsHuggingFaceAuth && _looksLikeHfAuthFailure(e)) {
          throw Exception('$e\n\n${_huggingFaceGatedModelHint()}');
        }
        rethrow;
      }
      try {
        _model = await _activateModel();
      } catch (_) {
        await _installFromNetwork(onProgress: (_) {});
        _model = await _activateModel();
      }
      if (_model == null) {
        throw Exception(
          'Could not initialize AI model. Please try restarting.',
        );
      }
      await _startChatSession();
      _isModelLoaded = true;
    } finally {
      _isInstalling = false;
    }
  }

  Future<InferenceModel> _activateModel() async {
    final e = _entry;
    if (e.preferredBackend == PreferredBackend.cpu) {
      return FlutterGemma.getActiveModel(
        maxTokens: e.maxTokens,
        preferredBackend: PreferredBackend.cpu,
      );
    }
    try {
      return await FlutterGemma.getActiveModel(
        maxTokens: e.maxTokens,
        preferredBackend: PreferredBackend.gpu,
      );
    } catch (_) {
      return await FlutterGemma.getActiveModel(
        maxTokens: e.maxTokens,
        preferredBackend: PreferredBackend.cpu,
      );
    }
  }

  Future<void> _startChatSession() async {
    final e = _entry;
    _chat = await _model!.createChat(
      systemInstruction: _systemInstruction,
      temperature: e.temperature,
      topK: e.topK,
      topP: e.topP,
    );
  }

  String _withDateHintIfNeeded(String userMessage) {
    final q = userMessage.toLowerCase();
    final asks =
        RegExp(r'\b(today|date|what\s+day|current\s+day)\b').hasMatch(q);
    if (!asks) return userMessage;
    final cal = DateFormat.yMMMMEEEEd().format(DateTime.now());
    return '$userMessage\n\n(Calendar context for your answer: $cal.)';
  }

  static String polishAiOutput(String raw) {
    if (raw.isEmpty) return raw;
    var s = raw.replaceAll('\\n', '\n').trim();

    for (final marker in ['\nuser\n', '\nassistant\n', '\n[System:', '[System:']) {
      final i = s.indexOf(marker);
      if (i > 0) s = s.substring(0, i).trim();
    }

    final alexIdx = s.indexOf('\nAlex:');
    if (alexIdx > 0) s = s.substring(0, alexIdx).trim();

    final sampleIdx = s.indexOf("Here's a sample sentence");
    if (sampleIdx > 0) s = s.substring(0, sampleIdx).trim();

    return s.trim();
  }

  Stream<String> generateResponse(String userMessage) async* {
    if (_model == null || _chat == null) {
      yield "Hey, I'm still warming up! Give me a sec 😅";
      return;
    }

    await _chat!.addQueryChunk(
      Message.text(text: _withDateHintIfNeeded(userMessage), isUser: true),
    );

    final stream = _chat!.generateChatResponseAsync();
    await for (final response in stream) {
      if (response is TextResponse) {
        yield response.token;
      }
    }
  }

  Future<void> resetConversation() async {
    if (_model == null) return;
    await _startChatSession();
  }

  Future<void> dispose() async {
    await _model?.close();
    _model = null;
    _chat = null;
    _isModelLoaded = false;
  }
}
