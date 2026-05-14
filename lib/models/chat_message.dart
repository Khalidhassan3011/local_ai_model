enum MessageSender { user, ai }

class ChatReaction {
  final String emoji;
  final bool isUser;

  const ChatReaction({required this.emoji, required this.isUser});
}

class ChatMessage {
  final String id;
  final String text;
  final MessageSender sender;
  final DateTime timestamp;
  final bool isStreaming;
  final String? replyToId;
  final String? replyToText;
  final List<ChatReaction> reactions;

  ChatMessage({
    required this.id,
    required this.text,
    required this.sender,
    required this.timestamp,
    this.isStreaming = false,
    this.replyToId,
    this.replyToText,
    List<ChatReaction>? reactions,
  }) : reactions = reactions ?? [];

  ChatMessage copyWith({
    String? text,
    bool? isStreaming,
    List<ChatReaction>? reactions,
  }) {
    return ChatMessage(
      id: id,
      text: text ?? this.text,
      sender: sender,
      timestamp: timestamp,
      isStreaming: isStreaming ?? this.isStreaming,
      replyToId: replyToId,
      replyToText: replyToText,
      reactions: reactions ?? List.from(this.reactions),
    );
  }
}
