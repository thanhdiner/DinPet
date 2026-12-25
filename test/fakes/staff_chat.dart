import 'package:dinpet/dinpet.dart';
import 'package:dinpet/data/mock_chat.dart';

import 'staff_contracts.dart';

class StaffChatFake extends MockChatRepository implements StaffChat {
  @override
  List<ChatThread> staffThreads(Access access) {
    _requirePermission(access, 'customers.view');
    return List.unmodifiable(demoThreads.values.toList().reversed);
  }

  @override
  ChatThread reply(
    Access access,
    String threadId,
    String body, {
    String? replyTo,
  }) {
    _requirePermission(access, 'customers.edit');
    final thread = demoRequireThread(demoThreads[threadId]);
    if (thread.mode == ChatMode.closed) {
      throw const AppException('Cuộc trò chuyện đã kết thúc.');
    }
    return demoAdd(
      ChatThread(
        thread.id,
        ChatMode.staff,
        thread.messages,
        assigneeId: access.account!.id,
      ),
      ChatSender.staff,
      body,
      replyTo,
    );
  }

  @override
  ChatThread changeStaffMode(Access access, String threadId, ChatMode mode) {
    _requirePermission(access, 'customers.edit');
    final thread = demoRequireThread(demoThreads[threadId]);
    if (thread.mode == ChatMode.closed) {
      throw const AppException('Cuộc trò chuyện đã kết thúc.');
    }
    return demoThreads[thread.id] = ChatThread(
      thread.id,
      mode,
      thread.messages,
      assigneeId: mode == ChatMode.staff ? access.account!.id : null,
    );
  }

  void _requirePermission(Access access, String permission) {
    if (!access.allows(permission)) {
      throw const AppException('Bạn không có quyền quản lý hội thoại.');
    }
  }
}
