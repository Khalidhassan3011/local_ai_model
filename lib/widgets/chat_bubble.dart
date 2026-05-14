import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/chat_message.dart';

const List<String> _availableReactions = ['❤️', '😂', '😮', '😢', '👍', '👎'];

class ChatBubble extends StatefulWidget {
  final ChatMessage message;
  final bool showAvatar;
  final VoidCallback? onReply;
  final void Function(String emoji) onReact;

  const ChatBubble({
    super.key,
    required this.message,
    this.showAvatar = true,
    this.onReply,
    required this.onReact,
  });

  @override
  State<ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<ChatBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _slideController;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 350),
      vsync: this,
    );
    final isUser = widget.message.sender == MessageSender.user;
    _slideAnimation = Tween<Offset>(
      begin: Offset(isUser ? 0.3 : -0.3, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _slideController, curve: Curves.easeOut),
    );
    _slideController.forward();
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  void _showReactionPicker(BuildContext context) {
    final box = context.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(Offset.zero);
    final isUser = widget.message.sender == MessageSender.user;
    final screenWidth = MediaQuery.of(context).size.width;

    HapticFeedback.lightImpact();

    showDialog(
      context: context,
      barrierColor: Colors.transparent,
      builder: (ctx) => Stack(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(ctx),
            child: Container(color: Colors.transparent),
          ),
          Positioned(
            top: pos.dy - 60,
            left: isUser ? null : pos.dx,
            right: isUser
                ? screenWidth - pos.dx - box.size.width
                : null,
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF2A2A3E),
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.4),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: _availableReactions.map((emoji) {
                    return GestureDetector(
                      onTap: () {
                        Navigator.pop(ctx);
                        widget.onReact(emoji);
                        HapticFeedback.selectionClick();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(emoji,
                            style: const TextStyle(fontSize: 24)),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isUser = widget.message.sender == MessageSender.user;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Padding(
          padding: EdgeInsets.only(
            left: isUser ? 60 : 12,
            right: isUser ? 12 : 60,
            top: 4,
            bottom: 4,
          ),
          child: Row(
            mainAxisAlignment:
                isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isUser && widget.showAvatar) ...[
                _buildAiAvatar(),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: GestureDetector(
                  onLongPress: () => _showReactionPicker(context),
                  child: Column(
                    crossAxisAlignment: isUser
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      if (widget.message.replyToText != null)
                        _buildReplyContext(),
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          _buildBubble(isUser),
                          if (widget.message.reactions.isNotEmpty)
                            Positioned(
                              bottom: -12,
                              right: isUser ? 0 : null,
                              left: isUser ? null : 0,
                              child: _buildReactions(),
                            ),
                        ],
                      ),
                      if (widget.message.reactions.isNotEmpty)
                        const SizedBox(height: 14),
                      _buildTimestampRow(isUser),
                    ],
                  ),
                ),
              ),
              if (isUser) ...[
                const SizedBox(width: 8),
                _buildUserAvatar(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAiAvatar() {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFF6C63FF), Color(0xFF9B59B6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C63FF).withOpacity(0.4),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Center(
        child: Text('A',
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14)),
      ),
    );
  }

  Widget _buildUserAvatar() {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFF00C9FF), Color(0xFF92FE9D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00C9FF).withOpacity(0.4),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Center(
        child: Text('Y',
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14)),
      ),
    );
  }

  Widget _buildReplyContext() {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A3E),
        borderRadius: BorderRadius.circular(12),
        border: const Border(
          left: BorderSide(color: Color(0xFF6C63FF), width: 3),
        ),
      ),
      child: Text(
        widget.message.replyToText!,
        style: GoogleFonts.inter(fontSize: 12, color: Colors.white54),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildBubble(bool isUser) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: isUser
            ? const LinearGradient(
                colors: [Color(0xFF6C63FF), Color(0xFF8A84FF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: isUser ? null : const Color(0xFF1E1E30),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isUser ? 18 : 4),
          bottomRight: Radius.circular(isUser ? 4 : 18),
        ),
        boxShadow: [
          BoxShadow(
            color: isUser
                ? const Color(0xFF6C63FF).withOpacity(0.3)
                : Colors.black.withOpacity(0.2),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: widget.message.isStreaming
          ? _buildStreamingContent(isUser)
          : _buildMarkdownBody(isUser),
    );
  }

  MarkdownStyleSheet _markdownStyle(bool isUser) {
    final base = GoogleFonts.inter(
      fontSize: 15,
      color: Colors.white,
      height: 1.45,
    );
    return MarkdownStyleSheet(
      p: base,
      h1: base.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
      h2: base.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
      h3: base.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
      strong: base.copyWith(fontWeight: FontWeight.w700),
      em: base.copyWith(
        fontStyle: FontStyle.italic,
        color: isUser ? Colors.white : Colors.white.withOpacity(0.92),
      ),
      listBullet: base,
      listIndent: 20,
      blockSpacing: 6,
      blockquote: base.copyWith(
        color: isUser ? Colors.white70 : Colors.white60,
        fontStyle: FontStyle.italic,
      ),
      code: base.copyWith(
        fontFamily: 'monospace',
        backgroundColor: Colors.black26,
      ),
      codeblockDecoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }

  Widget _buildMarkdownBody(bool isUser) {
    final data =
        widget.message.text.isEmpty ? '\u200b' : widget.message.text;
    return MarkdownBody(
      data: data,
      selectable: true,
      shrinkWrap: true,
      styleSheet: _markdownStyle(isUser),
    );
  }

  Widget _buildStreamingContent(bool isUser) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (widget.message.text.isNotEmpty)
          Flexible(
            child: MarkdownBody(
              data: widget.message.text,
              selectable: true,
              shrinkWrap: true,
              styleSheet: _markdownStyle(isUser),
            ),
          ),
        const SizedBox(width: 6),
        const _TypingDots(),
      ],
    );
  }

  Widget _buildReactions() {
    final grouped = <String, int>{};
    for (final r in widget.message.reactions) {
      grouped[r.emoji] = (grouped[r.emoji] ?? 0) + 1;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A3E),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF3A3A5E), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: grouped.entries.map((e) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              e.value > 1 ? '${e.key} ${e.value}' : e.key,
              style: const TextStyle(fontSize: 13),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTimestampRow(bool isUser) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 2, right: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isUser)
            GestureDetector(
              onTap: widget.onReply,
              child: const Icon(Icons.reply_rounded,
                  size: 14, color: Colors.white38),
            ),
          if (!isUser) const SizedBox(width: 4),
          Text(
            _formatTime(widget.message.timestamp),
            style:
                GoogleFonts.inter(fontSize: 10, color: Colors.white38),
          ),
          if (isUser) const SizedBox(width: 4),
          if (isUser)
            GestureDetector(
              onTap: widget.onReply,
              child: const Icon(Icons.reply_rounded,
                  size: 14, color: Colors.white38),
            ),
        ],
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

// ──────────────────────────────────────────────────────────
// Typing indicator dots
// ──────────────────────────────────────────────────────────
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = ((_controller.value - i * 0.25) % 1.0);
            final opacity = math.sin(t * math.pi).clamp(0.2, 1.0);
            return Container(
              width: 5,
              height: 5,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(opacity),
                shape: BoxShape.circle,
              ),
            );
          }),
        );
      },
    );
  }
}
