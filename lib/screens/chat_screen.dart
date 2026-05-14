import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../inference_models/app_inference_catalog.dart';
import '../models/chat_message.dart';
import '../services/gemma_service.dart';
import '../services/user_model_settings.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/message_input.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final GemmaService _gemmaService = GemmaService();
  final List<ChatMessage> _messages = [];
  final ScrollController _scrollController = ScrollController();

  ChatMessage? _replyingTo;
  bool _isGenerating = false;
  bool _isModelLoaded = false;
  bool _isInstalling = false;
  double _downloadProgress = 0.0;
  String? _errorMessage;

  final UserModelSettings _modelSettings = UserModelSettings();

  late AnimationController _headerPulseController;
  late Animation<double> _headerPulse;

  @override
  void initState() {
    super.initState();
    _headerPulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _headerPulse = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _headerPulseController, curve: Curves.easeInOut),
    );

    _bootstrap();
  }

  @override
  void dispose() {
    _headerPulseController.dispose();
    _scrollController.dispose();
    _gemmaService.dispose();
    super.dispose();
  }

  // ──────────────────────────────────────────────────────
  // Model lifecycle
  // ──────────────────────────────────────────────────────

  Future<void> _bootstrap() async {
    final id = await _modelSettings.getSelectedModelId();
    _gemmaService.configure(AppInferenceCatalog.byId(id));
    await _initializeModel();
  }

  Future<void> _switchModel(String modelId) async {
    await _gemmaService.dispose();
    await _modelSettings.setSelectedModelId(modelId);
    _gemmaService.configure(AppInferenceCatalog.byId(modelId));
    setState(() {
      _messages.clear();
      _replyingTo = null;
      _errorMessage = null;
      _isModelLoaded = false;
      _isInstalling = false;
      _downloadProgress = 0;
    });
    await _initializeModel();
  }

  Future<void> _initializeModel() async {
    try {
      await _installAndLoad();
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    }
  }

  /// Download selected model if missing, set it as the plugin active model, then
  /// open the inference session and show the welcome line.
  Future<void> _installAndLoad() async {
    final alreadyInstalled = await _gemmaService.isModelInstalled();
    setState(() {
      if (!alreadyInstalled) {
        _isInstalling = true;
        _downloadProgress = 0.0;
      }
      _errorMessage = null;
    });

    try {
      await _gemmaService.prepareForChat(
        onProgress: (p) => setState(() => _downloadProgress = p),
      );
      if (!mounted) return;
      setState(() {
        _isInstalling = false;
        _isModelLoaded = true;
      });
      await _sendWelcomeMessage();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isInstalling = false;
        _isModelLoaded = false;
      });
    }
  }

  // ──────────────────────────────────────────────────────
  // Messaging
  // ──────────────────────────────────────────────────────

  Future<void> _sendWelcomeMessage() async {
    // AI sends opening message without user prompting
    const opening = 'Hey there! 👋 So happy you stopped by! How are you doing today?';
    await _streamAiMessage(opening);
  }

  Future<void> _sendUserMessage(String text) async {
    if (!_isModelLoaded || _isGenerating) return;

    final userMsg = ChatMessage(
      id: _uniqueId(),
      text: text,
      sender: MessageSender.user,
      timestamp: DateTime.now(),
      replyToId: _replyingTo?.id,
      replyToText: _replyingTo?.text,
    );

    setState(() {
      _messages.add(userMsg);
      _replyingTo = null;
      _isGenerating = true;
    });
    _scrollToBottom();

    // Create a placeholder streaming message
    final aiMsgId = _uniqueId();
    final aiPlaceholder = ChatMessage(
      id: aiMsgId,
      text: '',
      sender: MessageSender.ai,
      timestamp: DateTime.now(),
      isStreaming: true,
    );
    setState(() => _messages.add(aiPlaceholder));
    _scrollToBottom();

    String accumulated = '';
    try {
      await for (final token in _gemmaService.generateResponse(text)) {
        accumulated += token;
        _updateMessage(aiMsgId, accumulated, isStreaming: true);
        _scrollToBottom(animated: false);
      }
      accumulated = GemmaService.polishAiOutput(accumulated);
    } catch (e) {
      accumulated = "Ugh, something went wrong on my end 😅 Try again?";
    }

    _updateMessage(aiMsgId, accumulated, isStreaming: false);
    setState(() => _isGenerating = false);
    _scrollToBottom();
  }

  /// Stream AI message token-by-token (used for proactive opener)
  Future<void> _streamAiMessage(String fullText) async {
    final msgId = _uniqueId();
    final msg = ChatMessage(
      id: msgId,
      text: '',
      sender: MessageSender.ai,
      timestamp: DateTime.now(),
      isStreaming: true,
    );
    setState(() => _messages.add(msg));
    _scrollToBottom();

    // Simulate typing word by word for the pre-canned greeting
    final words = fullText.split(' ');
    String built = '';
    for (final word in words) {
      built += (built.isEmpty ? '' : ' ') + word;
      _updateMessage(msgId, built, isStreaming: true);
      _scrollToBottom(animated: false);
      await Future.delayed(const Duration(milliseconds: 60));
    }
    _updateMessage(msgId, fullText, isStreaming: false);
    _scrollToBottom();
  }

  void _updateMessage(String id, String text, {required bool isStreaming}) {
    setState(() {
      final idx = _messages.indexWhere((m) => m.id == id);
      if (idx != -1) {
        _messages[idx] = _messages[idx].copyWith(
          text: text,
          isStreaming: isStreaming,
        );
        debugPrint(_messages[idx].text);
      }
    });
  }

  void _addReaction(String messageId, String emoji) {
    setState(() {
      final idx = _messages.indexWhere((m) => m.id == messageId);
      if (idx == -1) return;
      final msg = _messages[idx];
      // Toggle: remove if same user reaction exists, else add
      final existingIdx =
          msg.reactions.indexWhere((r) => r.emoji == emoji && r.isUser);
      final updated = List<ChatReaction>.from(msg.reactions);
      if (existingIdx >= 0) {
        updated.removeAt(existingIdx);
      } else {
        updated.add(ChatReaction(emoji: emoji, isUser: true));
      }
      _messages[idx] = msg.copyWith(reactions: updated);
    });
  }

  void _setReply(ChatMessage msg) {
    setState(() => _replyingTo = msg);
    // Focus input
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      if (animated) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      } else {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _openModelPicker() async {
    final currentId = await _modelSettings.getSelectedModelId();
    if (!mounted) return;

    final installed = <String, bool>{};
    for (final m in AppInferenceCatalog.all) {
      installed[m.id] = await _gemmaService.isCatalogModelInstalled(m);
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E30),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(
                      'On-device model',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ...AppInferenceCatalog.all.map((m) {
                    final isInstalled = installed[m.id] ?? false;
                    return RadioListTile<String>(
                      value: m.id,
                      groupValue: currentId,
                      activeColor: const Color(0xFF6C63FF),
                      title: Text(
                        m.displayName,
                        style:
                            GoogleFonts.inter(color: Colors.white, fontSize: 15),
                      ),
                      subtitle: Text(
                        '${m.sizeNote}${m.needsHuggingFaceAuth ? ' · Hugging Face gated' : ''}',
                        style: GoogleFonts.inter(
                            color: Colors.white54, fontSize: 12),
                      ),
                      secondary: IconButton(
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: isInstalled
                              ? const Color(0xFFE57373)
                              : Colors.white24,
                        ),
                        tooltip: isInstalled
                            ? 'Delete downloaded files'
                            : 'Not on device',
                        onPressed: isInstalled
                            ? () => _confirmDeleteCatalogModel(
                                  sheetContext,
                                  m,
                                  installed,
                                  setModalState,
                                  currentId,
                                )
                            : null,
                      ),
                      onChanged: (v) async {
                        Navigator.pop(sheetContext);
                        if (v != null && v != currentId) {
                          await _switchModel(v);
                        }
                      },
                    );
                  }),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDeleteCatalogModel(
    BuildContext sheetContext,
    AppInferenceModel m,
    Map<String, bool> installed,
    void Function(void Function()) setModalState,
    String currentSelectionId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: sheetContext,
      builder: (dCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E30),
        title: Text(
          'Delete model?',
          style: GoogleFonts.inter(color: Colors.white),
        ),
        content: Text(
          'Remove "${m.displayName}" from this device. You can download it again later.',
          style: GoogleFonts.inter(color: Colors.white70, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text('Cancel',
                style: GoogleFonts.inter(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(
              'Delete',
              style: GoogleFonts.inter(color: const Color(0xFFE57373)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    final isSelected = currentSelectionId == m.id;

    try {
      if (isSelected) {
        await _gemmaService.dispose();
      }
      await _gemmaService.uninstallCatalogModel(m);

      if (!context.mounted) return;

      if (isSelected) {
        if (sheetContext.mounted) {
          Navigator.pop(sheetContext);
        }
        setState(() {
          _messages.clear();
          _replyingTo = null;
          _errorMessage = null;
          _isModelLoaded = false;
          _isInstalling = false;
          _downloadProgress = 0;
        });
        await _initializeModel();
        if (!context.mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${m.displayName} removed',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF2A2A3E),
          ),
        );
      } else {
        setModalState(() => installed[m.id] = false);
        if (!context.mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${m.displayName} removed from storage',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF2A2A3E),
          ),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Could not delete: $e',
            style: GoogleFonts.inter(),
          ),
          backgroundColor: Colors.red.shade900,
        ),
      );
    }
  }

  String _uniqueId() => DateTime.now().microsecondsSinceEpoch.toString();

  // ──────────────────────────────────────────────────────
  // Build
  // ──────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0D0D1A),
        body: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildBody()),
            if (_isModelLoaded)
              MessageInput(
                replyingTo: _replyingTo,
                isEnabled: _isModelLoaded && !_isGenerating,
                onSend: _sendUserMessage,
                onCancelReply: () => setState(() => _replyingTo = null),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1A1A2E), Color(0xFF16213E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border(
          bottom: BorderSide(color: Color(0xFF2A2A45), width: 1),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              // Avatar with online indicator
              Stack(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6C63FF), Color(0xFF9B59B6)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6C63FF).withOpacity(0.5),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text('A',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18)),
                    ),
                  ),
                  if (_isModelLoaded)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: AnimatedBuilder(
                        animation: _headerPulse,
                        builder: (_, __) => Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: Color.lerp(
                              const Color(0xFF2ECC71),
                              const Color(0xFF00FF88),
                              _headerPulse.value,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: const Color(0xFF1A1A2E), width: 2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              // Name + status
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alex',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                    ),
                    Text(
                      _gemmaService.activeModel.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.white38,
                      ),
                    ),
                    const SizedBox(height: 2),
                    _buildStatusText(),
                  ],
                ),
              ),
              // Menu button
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: Colors.white60),
                color: const Color(0xFF1E1E30),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                onSelected: (val) async {
                  if (val == 'model') {
                    await _openModelPicker();
                  } else if (val == 'clear') {
                    setState(() {
                      _messages.clear();
                      _replyingTo = null;
                    });
                    _gemmaService.resetConversation().then((_) {
                      _sendWelcomeMessage();
                    });
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'model',
                    child: Row(
                      children: [
                        const Icon(Icons.psychology_rounded,
                            color: Colors.white70, size: 18),
                        const SizedBox(width: 10),
                        Text('AI model',
                            style: GoogleFonts.inter(color: Colors.white70)),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'clear',
                    child: Row(
                      children: [
                        const Icon(Icons.refresh_rounded,
                            color: Colors.white70, size: 18),
                        const SizedBox(width: 10),
                        Text('New chat',
                            style: GoogleFonts.inter(color: Colors.white70)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusText() {
    if (_isInstalling) {
      return Text(
        'Downloading model… ${(_downloadProgress * 100).toStringAsFixed(0)}%',
        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF6C63FF)),
      );
    }
    if (!_isModelLoaded && _errorMessage == null) {
      return Text(
        'Loading…',
        style: GoogleFonts.inter(fontSize: 12, color: Colors.white38),
      );
    }
    if (_errorMessage != null) {
      return Text(
        'Error loading model',
        style: GoogleFonts.inter(fontSize: 12, color: Colors.redAccent),
      );
    }
    if (_isGenerating) {
      return Text(
        'typing…',
        style: GoogleFonts.inter(
            fontSize: 12, color: const Color(0xFF6C63FF)),
      );
    }
    return Text(
      'online',
      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF2ECC71)),
    );
  }

  Widget _buildBody() {
    if (_errorMessage != null) {
      return _buildErrorState();
    }
    if (_isInstalling) {
      return _buildDownloadState();
    }
    if (!_isModelLoaded) {
      return _buildLoadingState();
    }
    if (_messages.isEmpty) {
      return const SizedBox.shrink();
    }
    return _buildMessageList();
  }

  Widget _buildMessageList() {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemCount: _messages.length,
      itemBuilder: (ctx, i) {
        final msg = _messages[i];
        return ChatBubble(
          key: ValueKey(msg.id),
          message: msg,
          onReply: () => _setReply(msg),
          onReact: (emoji) => _addReaction(msg.id, emoji),
        );
      },
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              valueColor: const AlwaysStoppedAnimation(Color(0xFF6C63FF)),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Getting Alex ready…',
            style: GoogleFonts.inter(color: Colors.white54, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Animated gradient icon
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF6C63FF), Color(0xFF9B59B6)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6C63FF).withOpacity(0.4),
                    blurRadius: 24,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.folder_special_rounded,
                  color: Colors.white, size: 36),
            ),
            const SizedBox(height: 28),
            Text(
              'Downloading Gemma 3n model',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'First launch only (~4+ GB). Wi‑Fi recommended.\n'
              'Gated models need a Hugging Face token in the project root `.env` '
              '(see `.env.example`), then rebuild the app.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(color: Colors.white54, fontSize: 14),
            ),
            const SizedBox(height: 32),
            // Progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: _downloadProgress,
                minHeight: 8,
                backgroundColor: const Color(0xFF2A2A3E),
                valueColor: const AlwaysStoppedAnimation(Color(0xFF6C63FF)),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${(_downloadProgress * 100).toStringAsFixed(1)}%',
              style: GoogleFonts.inter(
                color: const Color(0xFF6C63FF),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: Colors.redAccent, size: 60),
            const SizedBox(height: 20),
            Text(
              'Oops!',
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Text(
              _errorMessage ?? 'Something went wrong',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(color: Colors.white54, fontSize: 13),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: () {
                setState(() => _errorMessage = null);
                _initializeModel();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: Text('Try Again', style: GoogleFonts.inter()),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6C63FF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
