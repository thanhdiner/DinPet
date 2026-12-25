import 'dart:math';

import 'package:flutter/foundation.dart' show protected;

import '../domain/chat.dart';
import '../domain/models.dart';

class MockChatRepository implements ChatRepository {
  final _tokens = <String, String>{};
  @protected
  final demoThreads = <String, ChatThread>{};
  final _random = Random.secure();
  int _messageCount = 0;

  @override
  String startCustomerThread() {
    final token = List.generate(
      32,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final id = 'CHAT-${demoThreads.length + 1}';
    _tokens[token] = id;
    demoThreads[id] = ChatThread(id, ChatMode.ai, []);
    return token;
  }

  @override
  ChatThread? readCustomerThread(String sessionToken) =>
      demoThreads[_tokens[sessionToken]];

  @protected
  ChatThread demoRequireThread(ChatThread? thread) =>
      thread ?? (throw const AppException('Không tìm thấy cuộc trò chuyện.'));

  @override
  ChatThread sendCustomerMessage(
    String sessionToken,
    String body, {
    String? replyTo,
  }) => demoAdd(
    demoRequireThread(readCustomerThread(sessionToken)),
    ChatSender.customer,
    body,
    replyTo,
  );

  @override
  ChatThread changeCustomerMode(String sessionToken, ChatMode mode) {
    final thread = demoRequireThread(readCustomerThread(sessionToken));
    if (mode == ChatMode.closed || thread.mode == ChatMode.closed) {
      throw const AppException('Cuộc trò chuyện không hỗ trợ thao tác này.');
    }
    return demoThreads[thread.id] = ChatThread(
      thread.id,
      mode,
      thread.messages,
    );
  }

  @protected
  ChatThread demoAdd(
    ChatThread thread,
    ChatSender sender,
    String body,
    String? replyTo,
  ) {
    final message = body.trim();
    if (thread.mode == ChatMode.closed ||
        message.isEmpty ||
        message.length > 2000 ||
        (replyTo != null &&
            !thread.messages.any((item) => item.id == replyTo))) {
      throw const AppException(
        'Cuộc trò chuyện hoặc nội dung tin nhắn không hợp lệ.',
      );
    }
    final entry = ChatMessage(
      id: 'MSG-${++_messageCount}',
      sender: sender,
      body: message,
      sentAt: DateTime.now(),
      replyTo: replyTo,
    );
    return demoThreads[thread.id] = ChatThread(thread.id, thread.mode, [
      ...thread.messages,
      entry,
    ], assigneeId: thread.assigneeId);
  }
}
