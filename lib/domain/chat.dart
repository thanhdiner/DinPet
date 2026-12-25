enum ChatMode { ai, staff, closed }

enum ChatSender { customer, staff }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.sender,
    required this.body,
    required this.sentAt,
    this.replyTo,
  });
  final String id, body;
  final ChatSender sender;
  final DateTime sentAt;
  final String? replyTo;
}

class ChatThread {
  ChatThread(this.id, this.mode, List<ChatMessage> messages, {this.assigneeId})
    : messages = List.unmodifiable(messages);
  final String id;
  final ChatMode mode;
  final List<ChatMessage> messages;
  final String? assigneeId;
}

abstract interface class ChatRepository {
  ChatThread? readCustomerThread(String sessionToken);
  String startCustomerThread();
  ChatThread sendCustomerMessage(
    String sessionToken,
    String body, {
    String? replyTo,
  });
  ChatThread changeCustomerMode(String sessionToken, ChatMode mode);
}
