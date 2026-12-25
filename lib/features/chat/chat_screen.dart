import 'dart:async';

import 'package:dinpet/dinpet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../contact/contact_screen.dart';
import '../shared/dinpet_ui.dart';

typedef _ChatMsgView = ({
  String id,
  String sender,
  String body,
  bool isCustomer,
  List<String> imageIds,
  String? replyPreview,
  Map<String, int> reactions,
});

/// Màn hình Chat khách hàng – nhân viên/AI (`loadJavaChat` / `sendJavaChat` khi live, `customerChat` khi mock).
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgCtrl = TextEditingController();
  final _picker = ImagePicker();
  Timer? _pollTimer;
  DateTime? _lastTypingSent;

  bool _loading = false;
  bool _sending = false;
  String? _error;

  String _modeLabel = 'AI / Tự động';
  bool _staffTyping = false;
  bool _aiWaiting = false;
  List<_ChatMsgView> _messages = const [];
  int _lastId = 0;
  bool _initialized = false;

  String? _replyToId;
  final Map<String, Future<Uint8List>> _imageCache = {};

  Future<Uint8List> _loadChatImage(AppController controller, String id) {
    return _imageCache.putIfAbsent(id, () => controller.loadJavaChatImage(id));
  }
  String? _replyToPreview;
  final List<JavaImage> _pendingImages = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final controller = DinPetScope.read(context);
      if (controller.liveMode) {
        _loadJavaMessages(initial: true);
        _pollTimer = Timer.periodic(
          const Duration(seconds: 4),
          (_) => _loadJavaMessages(),
        );
      }
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadJavaMessages({bool initial = false}) async {
    final controller = DinPetScope.read(context);
    if (!controller.liveMode) return;
    if (initial) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await controller.loadJavaChat(afterId: _lastId);
      if (!mounted) return;
      final rawMessages = (data['messages'] as List?) ?? const [];
      final parsed = rawMessages.whereType<Map>().map((m) {
        final id = (m['id'] ?? '').toString();
        final idNum = int.tryParse(id) ?? 0;
        if (idNum > _lastId) _lastId = idNum;
        final senderType =
            (m['senderType'] ?? m['sender'] ?? '').toString().toUpperCase();
        final isCust = senderType == 'USER' || senderType == 'CUSTOMER';

        final rawImages = m['imageIds'] ?? m['images'];
        final imgIds = <String>[];
        if (rawImages is List) {
          for (final item in rawImages) {
            if (item is Map && item['id'] != null) {
              imgIds.add(item['id'].toString());
            } else if (item != null) {
              final s = item.toString().trim();
              if (s.isNotEmpty) imgIds.add(s);
            }
          }
        }

        final replyObj = m['replyTo'];
        String? replyPreview;
        if (replyObj is Map) {
          final txt = (replyObj['content'] ?? replyObj['message'] ?? '')
              .toString()
              .trim();
          if (txt.isNotEmpty) replyPreview = txt;
        }

        final rxMap = <String, int>{};
        final rawRx = m['reactions'];
        if (rawRx is Map) {
          rawRx.forEach((k, v) {
            final count = v is num ? v.toInt() : (v is List ? v.length : 1);
            if (count > 0) rxMap[k.toString()] = count;
          });
        } else if (rawRx is List) {
          for (final r in rawRx.whereType<Map>()) {
            final emoji = (r['emoji'] ?? '').toString();
            if (emoji.isNotEmpty) rxMap[emoji] = (rxMap[emoji] ?? 0) + 1;
          }
        }

        return (
          id: id,
          sender: isCust ? 'Bạn' : (m['senderName'] ?? 'DinPet').toString(),
          body: (m['content'] ?? m['body'] ?? m['message'] ?? '').toString(),
          isCustomer: isCust,
          imageIds: imgIds,
          replyPreview: replyPreview,
          reactions: rxMap,
        );
      }).toList();

      setState(() {
        if (initial) {
          _messages = parsed;
        } else if (parsed.isNotEmpty) {
          final existingIds = _messages.map((e) => e.id).toSet();
          _messages = [
            ..._messages,
            ...parsed.where((e) => !existingIds.contains(e.id)),
          ];
        }
        final mode = (data['mode'] ?? '').toString().toUpperCase();
        if (mode == 'STAFF' || mode == 'HUMAN') {
          _modeLabel = 'Nhân viên hỗ trợ';
        }
        if (mode == 'AI') _modeLabel = 'AI / Tự động';
        if (mode == 'CLOSED') _modeLabel = 'Đã đóng';
        _staffTyping = data['staffTyping'] == true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (initial) _error = dinPetErrorMessage(e);
        _loading = false;
      });
    }
  }

  void _onTypingChanged(String value) {
    final controller = DinPetScope.read(context);
    if (!controller.liveMode || value.trim().isEmpty) return;
    final now = DateTime.now();
    if (_lastTypingSent != null &&
        now.difference(_lastTypingSent!) < const Duration(seconds: 4)) {
      return;
    }
    _lastTypingSent = now;
    controller.sendJavaChatTyping().catchError((_) => <String, dynamic>{});
  }

  Future<void> _pickImages() async {
    final remaining = 4 - _pendingImages.length;
    if (remaining <= 0) return;
    try {
      final files = await _picker.pickMultiImage(imageQuality: 85);
      if (files.isEmpty || !mounted) return;
      final loaded = <JavaImage>[];
      for (final file in files.take(remaining)) {
        loaded.add(await JavaImage.fromPicker(file));
      }
      if (!mounted) return;
      setState(() => _pendingImages.addAll(loaded));
    } catch (e) {
      if (mounted) {
        showDinPetToast(context, dinPetErrorMessage(e), isError: true);
      }
    }
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty && _pendingImages.isEmpty) return;
    final controller = DinPetScope.read(context);
    setState(() => _sending = true);
    try {
      if (controller.liveMode) {
        await controller.sendJavaChat(
          text,
          replyToId: _replyToId,
          images: List.unmodifiable(_pendingImages),
        );
        _msgCtrl.clear();
        setState(() {
          _replyToId = null;
          _replyToPreview = null;
          _pendingImages.clear();
        });
        if (_modeLabel == 'AI / Tự động') {
          if (mounted) setState(() => _aiWaiting = true);
          try {
            if (controller.javaAiFixtureEnabled) {
              await controller.processJavaChatAi();
            } else {
              await controller.processJavaLiveChatAi();
            }
          } catch (e) {
            if (mounted) {
              showDinPetToast(context, dinPetErrorMessage(e), isError: true);
            }
          } finally {
            if (mounted) setState(() => _aiWaiting = false);
          }
        }
        await _loadJavaMessages();
      } else {
        controller.sendChat(text, replyTo: _replyToId);
        _msgCtrl.clear();
        setState(() {
          _replyToId = null;
          _replyToPreview = null;
        });
      }
    } catch (e) {
      if (mounted) {
        showDinPetToast(context, dinPetErrorMessage(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _switchToHuman() async {
    final controller = DinPetScope.read(context);
    try {
      if (controller.liveMode) {
        await controller.changeJavaChatMode(ChatMode.staff);
        await _loadJavaMessages();
      } else {
        controller.changeChatMode(ChatMode.staff);
      }
      if (mounted) {
        showDinPetToast(context, 'Đã chuyển sang hỗ trợ nhân viên.');
      }
    } catch (e) {
      if (mounted) {
        showDinPetToast(context, dinPetErrorMessage(e), isError: true);
      }
    }
  }

  Future<void> _confirmEndHuman() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DinPetPalette.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Kết thúc gặp nhân viên?'),
        content: const Text(
          'Bạn sẽ quay lại chế độ trợ lý AI / Tự động. Lịch sử trò chuyện vẫn được giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: DinPetPalette.ink,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: const Text('Kết thúc'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final controller = DinPetScope.read(context);
    try {
      if (controller.liveMode) {
        await controller.changeJavaChatMode(ChatMode.ai);
        await _loadJavaMessages();
      } else {
        controller.changeChatMode(ChatMode.ai);
      }
      if (mounted) {
        showDinPetToast(context, 'Đã quay lại trợ lý AI / Tự động.');
      }
    } catch (e) {
      if (mounted) {
        showDinPetToast(context, dinPetErrorMessage(e), isError: true);
      }
    }
  }

  Future<void> _openMessageActions(_ChatMsgView msg) async {
    final controller = DinPetScope.read(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: DinPetPalette.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (controller.liveMode && msg.id.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final emoji in const ['👍', '❤️', '😂', '😮'])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () async {
                          Navigator.pop(ctx);
                          try {
                            await controller.toggleJavaChatReaction(
                              msg.id,
                              emoji,
                            );
                            await _loadJavaMessages();
                          } catch (e) {
                            if (mounted) {
                              showDinPetToast(
                                context,
                                dinPetErrorMessage(e),
                                isError: true,
                              );
                            }
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            color: DinPetPalette.softSurface,
                            shape: BoxShape.circle,
                          ),
                          child: Text(emoji, style: const TextStyle(fontSize: 20)),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: const Text('Trả lời tin nhắn này'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() {
                  _replyToId = msg.id;
                  _replyToPreview = msg.body.isNotEmpty ? msg.body : '[Hình ảnh]';
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    final mockThread = controller.liveMode ? null : controller.customerChat;
    final displayMessages = controller.liveMode
        ? _messages
        : (mockThread?.messages ?? const [])
            .map<_ChatMsgView>(
              (m) => (
                id: m.id,
                sender: m.sender == ChatSender.customer ? 'Bạn' : 'Nhân viên',
                body: m.body,
                isCustomer: m.sender == ChatSender.customer,
                imageIds: const [],
                replyPreview: null,
                reactions: const {},
              ),
            )
            .toList();

    return Scaffold(
      backgroundColor: DinPetPalette.canvas,
      appBar: AppBar(
        backgroundColor: DinPetPalette.canvas,
        foregroundColor: DinPetPalette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leadingWidth: 64,
        leading: Center(
          child: Material(
            color: DinPetPalette.softSurface,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.maybePop(context),
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: DinPetPalette.ink,
                ),
              ),
            ),
          ),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Text(
              'Hỗ trợ DinPet',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            Text(
              _aiWaiting
                  ? 'AI đang soạn...'
                  : _staffTyping
                      ? 'Đang nhập...'
                      : controller.liveMode
                          ? _modeLabel
                          : switch (mockThread?.mode.name) {
                              'staff' => 'Nhân viên hỗ trợ',
                              'closed' => 'Đã đóng',
                              _ => 'AI / Tự động',
                            },
              style: const TextStyle(
                fontSize: 11.5,
                color: DinPetPalette.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Gửi liên hệ cửa hàng',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const ContactScreen(),
              ),
            ),
            icon: const Icon(
              Icons.mail_outline_rounded,
              color: DinPetPalette.ink,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Builder(
              builder: (_) {
                final inStaffMode = controller.liveMode
                    ? _modeLabel == 'Nhân viên hỗ trợ'
                    : mockThread?.mode == ChatMode.staff;
                return TextButton.icon(
                  onPressed: inStaffMode ? _confirmEndHuman : _switchToHuman,
                  style: TextButton.styleFrom(
                    backgroundColor: inStaffMode
                        ? DinPetPalette.roseTint
                        : DinPetPalette.softSurface,
                    foregroundColor: inStaffMode
                        ? DinPetPalette.ctaRed
                        : DinPetPalette.ink,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  icon: Icon(
                    inStaffMode
                        ? Icons.close_rounded
                        : Icons.support_agent_rounded,
                    size: 17,
                  ),
                  label: Text(
                    inStaffMode ? 'Kết thúc' : 'Gặp NV',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_loading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Expanded(
              child: DinPetErrorState(
                message: _error!,
                onRetry: () => _loadJavaMessages(initial: true),
              ),
            )
          else
            Expanded(
              child: displayMessages.isEmpty
                  ? const DinPetEmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'Bắt đầu trò chuyện với DinPet',
                      subtitle:
                          'Hỏi về dịch vụ spa, khung giờ trống hoặc sản phẩm cho bé.',
                    )
                  : ListView.builder(
                      padding: EdgeInsets.all(AppTheme.spacing),
                      itemCount: displayMessages.length,
                      itemBuilder: (context, i) {
                        final msg = displayMessages[i];
                        return Align(
                          alignment: msg.isCustomer
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: GestureDetector(
                            onLongPress: () => _openMessageActions(msg),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              constraints: const BoxConstraints(maxWidth: 290),
                              decoration: BoxDecoration(
                                color: msg.isCustomer
                                    ? DinPetPalette.ink
                                    : DinPetPalette.paper,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    msg.sender,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: msg.isCustomer
                                          ? Colors.white70
                                          : DinPetPalette.muted,
                                    ),
                                  ),
                                  if (msg.replyPreview != null) ...[
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: msg.isCustomer
                                            ? Colors.white12
                                            : DinPetPalette.softSurface,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        msg.replyPreview!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: msg.isCustomer
                                              ? Colors.white70
                                              : DinPetPalette.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (msg.imageIds.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final id in msg.imageIds)
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            child: _AuthenticatedChatImage(
                                              key: ValueKey('chat-img-$id'),
                                              load: () => _loadChatImage(
                                                controller,
                                                id,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                  if (msg.body.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    if (msg.isCustomer)
                                      Text(
                                        msg.body,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          height: 1.35,
                                        ),
                                      )
                                    else
                                      ChatMarkdownText(
                                        text: msg.body,
                                        style: const TextStyle(
                                          color: DinPetPalette.ink,
                                          height: 1.38,
                                        ),
                                      ),
                                  ],
                                  if (msg.reactions.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 4,
                                      children: [
                                        for (final rx in msg.reactions.entries)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: msg.isCustomer
                                                  ? Colors.white24
                                                  : DinPetPalette.softSurface,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              rx.value > 1
                                                  ? '${rx.key} ${rx.value}'
                                                  : rx.key,
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          if (_replyToPreview != null)
            Container(
              color: DinPetPalette.paper,
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 0),
              child: Row(
                children: [
                  const Icon(
                    Icons.reply_rounded,
                    size: 16,
                    color: DinPetPalette.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Trả lời: $_replyToPreview',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: DinPetPalette.muted,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _replyToId = null;
                      _replyToPreview = null;
                    }),
                    icon: const Icon(Icons.close_rounded, size: 16),
                  ),
                ],
              ),
            ),
          if (_pendingImages.isNotEmpty)
            Container(
              color: DinPetPalette.paper,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              height: 68,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _pendingImages.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        _pendingImages[i].bytes,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: GestureDetector(
                        onTap: () => setState(() => _pendingImages.removeAt(i)),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Container(
            padding: EdgeInsets.fromLTRB(
              10,
              10,
              14,
              10 + MediaQuery.of(context).padding.bottom,
            ),
            color: DinPetPalette.paper,
            child: Row(
              children: [
                if (controller.liveMode)
                  IconButton(
                    tooltip: 'Gửi ảnh',
                    onPressed: _sending ? null : _pickImages,
                    icon: const Icon(
                      Icons.image_outlined,
                      color: DinPetPalette.muted,
                    ),
                  ),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    textInputAction: TextInputAction.send,
                    onChanged: _onTypingChanged,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: 'Nhập tin nhắn...',
                      hintStyle: const TextStyle(color: DinPetPalette.muted),
                      filled: true,
                      fillColor: DinPetPalette.softSurface,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  style: IconButton.styleFrom(
                    backgroundColor: DinPetPalette.ink,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: DinPetPalette.softSurface,
                    disabledForegroundColor: DinPetPalette.muted,
                    fixedSize: const Size(44, 44),
                    shape: const CircleBorder(),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.send_rounded, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Renderer Markdown gọn nhẹ không phụ thuộc package ngoài cho bong bóng DinPet AI.
/// Hỗ trợ: **in đậm**, `code`, danh sách bullet (`* ` / `- `) và xuống dòng.
class ChatMarkdownText extends StatelessWidget {
  const ChatMarkdownText({super.key, required this.text, required this.style});

  final String text;
  final TextStyle style;

  static final RegExp _inlinePattern = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
  static final RegExp _bulletPattern = RegExp(r'^\s*[-*•]\s+(.*)$');

  List<InlineSpan> _parseInline(String line) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _inlinePattern.allMatches(line)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: line.substring(cursor, match.start)));
      }
      final bold = match.group(1);
      final code = match.group(2);
      if (bold != null) {
        spans.add(
          TextSpan(
            text: bold,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (code != null) {
        spans.add(
          TextSpan(
            text: code,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.5,
              backgroundColor: DinPetPalette.softSurface,
            ),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < line.length) {
      spans.add(TextSpan(text: line.substring(cursor)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < lines.length; i++) ...[
          if (lines[i].trim().isEmpty)
            const SizedBox(height: 6)
          else if (_bulletPattern.firstMatch(lines[i]) case final m?)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: style.copyWith(fontWeight: FontWeight.w700)),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: style,
                        children: _parseInline(m.group(1) ?? ''),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            RichText(
              text: TextSpan(
                style: style,
                children: _parseInline(lines[i]),
              ),
            ),
        ],
      ],
    );
  }
}

class _AuthenticatedChatImage extends StatefulWidget {
  const _AuthenticatedChatImage({super.key, required this.load});

  final Future<Uint8List> Function() load;

  @override
  State<_AuthenticatedChatImage> createState() =>
      _AuthenticatedChatImageState();
}

class _AuthenticatedChatImageState extends State<_AuthenticatedChatImage> {
  late final Future<Uint8List> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: 110,
            height: 110,
            color: DinPetPalette.softSurface,
            alignment: Alignment.center,
            child: const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        final bytes = snapshot.data;
        if (snapshot.hasError || bytes == null || bytes.isEmpty) {
          return Container(
            width: 110,
            height: 70,
            color: DinPetPalette.softSurface,
            alignment: Alignment.center,
            child: const Icon(
              Icons.broken_image_outlined,
              color: DinPetPalette.muted,
            ),
          );
        }
        return Image.memory(
          bytes,
          width: 110,
          height: 110,
          fit: BoxFit.cover,
        );
      },
    );
  }
}
