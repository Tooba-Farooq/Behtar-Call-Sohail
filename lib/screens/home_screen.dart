import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import 'package:uuid/uuid.dart'; 
import '../services/chat_storage_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<Map<String, dynamic>> _messages = [];
  bool _isLoading = false;
  String? _attachedFileName;
  String? _sessionDocument;

  String _currentChatId = const Uuid().v4();  // unique ID for current chat
  Map<String, dynamic> _allChats = {};         // all saved chats for drawer



  // More relatable, Pakistan-specific example questions
  static const List<String> _exampleQuestions = [
    'My boss cut my salary without telling me — is that legal?',
    'Can I be fired on the spot with no reason given?',
    'How much overtime pay am I owed?',
  ];

  @override
  void initState() {
    super.initState();
    _loadChats();
  }

  Future<void> _loadChats() async {
    final chats = await ChatStorageService.loadAllChats();
    setState(() => _allChats = chats);
  }

  String _formatTime(String iso) {
  final dt = DateTime.parse(iso).toLocal();
  final now = DateTime.now();
  if (dt.day == now.day) {
    return 'Today ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}';
  }
  return '${dt.day}/${dt.month}/${dt.year}';
}

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage(String text) async {
  if (text.trim().isEmpty) return;

  final fileName = _attachedFileName;
  setState(() {
    _messages.add({'role': 'user', 'text': text.trim(), 'fileName': fileName});
    _attachedFileName = null;
    _isLoading = true;
  });
  
  _controller.clear();
  _scrollToBottom();

  try {
    final data = await ApiService.ask(text.trim(), sessionDocument: _sessionDocument);
    if (!mounted) return;

    final citations = (data['citations'] as List).map((c) => {
      'label': '${c['law_name']} § ${c['section_number']}',
      'statuteText': c['excerpt'],
      'expanded': false,
    }).toList();

    setState(() {
      _messages.add({
        'role': 'assistant',
        'text': data['answer'] as String,
        'citations': citations,
      });
      _isLoading = false;
    });
    final title = _messages.first['text'].toString().substring(0, _messages.first['text'].toString().length.clamp(0, 40));
    await ChatStorageService.saveChat(_currentChatId, title, _messages);
    await _loadChats();
  } catch (e) {
    if (mounted) _showError(
      e is ApiException ? e.message : 'Something went wrong. Please try again.',
    );
  }

  _scrollToBottom();
}

void _showError(String msg) {
  setState(() => _isLoading = false);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), backgroundColor: Colors.red.shade700),
  );
}
  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ── Attachment bottom sheet ──────────────────────────────────────────────
  void _showAttachmentOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                'Add a document',
                style: GoogleFonts.notoNastaliqUrdu(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Take a photo or pick a file from your phone',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _attachmentOption(
                    icon: Icons.camera_alt_outlined,
                    label: 'Take Photo',
                    sublabel: 'Snap your document',
                    onTap: () async {
                      Navigator.pop(context);
                      await _pickFromCamera();
                    },
                  ),
                  _attachmentOption(
                    icon: Icons.folder_open_outlined,
                    label: 'Upload File',
                    sublabel: 'PDF, DOC, DOCX',
                    onTap: () async {
                      Navigator.pop(context);
                      await _pickFile();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attachmentOption({
    required IconData icon,
    required String label,
    required String sublabel,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 140,
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.15)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppTheme.primary, size: 26),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sublabel,
              style: GoogleFonts.inter(
                fontSize: 11,
                color: AppTheme.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFile() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf'],
    withData: true,
  );
  if (result == null) return;

  final file = result.files.single;
  setState(() => _attachedFileName = file.name);

  try {
    _sessionDocument = await ApiService.uploadPdf(file.bytes!, file.name);
  } catch (e) {
    if (mounted) _showError('Upload failed. Please try again.');
  }
}

  Future<void> _pickFromCamera() async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: ImageSource.camera);
    if (photo != null) {
      setState(() {
        _attachedFileName = photo.name;
      });
    }
  }

  // ── Drawer (chat history) ────────────────────────────────────────────────
  Widget _buildDrawer() {
  return Drawer(
    backgroundColor: Colors.white,
    child: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.gavel_rounded,
                      color: AppTheme.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'QanoonAI',
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      'Labour Law Assistant',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(
              'Recent Chats',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
                letterSpacing: 0.6,
              ),
            ),
          ),
          Expanded(
            child: _allChats.isEmpty
                ? Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Text(
                      'No previous chats yet.\nStart asking a question!',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                        height: 1.6,
                      ),
                    ),
                  )
                : ListView(
                    children: (_allChats.values.toList()
                          ..sort((a, b) => (b['timestamp'] as String)
                              .compareTo(a['timestamp'] as String)))
                        .map((chat) => ListTile(
                              leading: const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  color: AppTheme.primary,
                                  size: 18),
                              title: Text(
                                chat['title'] ?? 'Chat',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                _formatTime(chat['timestamp']),
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),

                              // ── FIX 2 + 3: clear session doc & deep-copy citations ──
                              onTap: () {
                                Navigator.pop(context);
                                setState(() {
                                  _currentChatId = chat['id'];
                                  _sessionDocument = null; // FIX 2
                                  _attachedFileName = null;
                                  _messages.clear();
                                  _messages.addAll(
                                    (chat['messages'] as List).map((m) {
                                      // FIX 3: deep copy so citations are mutable
                                      final msg = Map<String, dynamic>.from(m as Map);
                                      if (msg['citations'] is List) {
                                        msg['citations'] =
                                            (msg['citations'] as List)
                                                .map((c) =>
                                                    Map<String, dynamic>.from(
                                                        c as Map))
                                                .toList();
                                      }
                                      return msg;
                                    }).toList(),
                                  );
                                });
                              },

                              // ── Delete with confirmation dialog ──
                              onLongPress: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(
                                      'Delete Chat',
                                      style: GoogleFonts.inter(
                                          fontWeight: FontWeight.w600),
                                    ),
                                    content: Text(
                                      'Are you sure you want to delete this chat?',
                                      style: GoogleFonts.inter(fontSize: 14),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: Text(
                                          'Cancel',
                                          style: GoogleFonts.inter(
                                              color: AppTheme.textSecondary),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: Text(
                                          'Delete',
                                          style: GoogleFonts.inter(
                                              color: Colors.red.shade600,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ),
                                );

                                if (confirm == true) {
                                  await ChatStorageService.deleteChat(
                                      chat['id']);
                                  // If user deleted the currently open chat,
                                  // reset to a fresh session
                                  if (chat['id'] == _currentChatId) {
                                    setState(() {
                                      _messages.clear();
                                      _attachedFileName = null;
                                      _sessionDocument = null;
                                      _currentChatId = const Uuid().v4();
                                    });
                                  }
                                  await _loadChats();
                                }
                              },
                            ))
                        .toList(),
                  ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.add_circle_outline_rounded,
                color: AppTheme.primary),
            title: Text(
              'New Chat',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppTheme.primary,
              ),
            ),
            onTap: () {
              Navigator.pop(context);
              setState(() {
                _messages.clear();
                _attachedFileName = null;
                _sessionDocument = null;
                _currentChatId = const Uuid().v4();
              });
            },
          ),
        ],
      ),
    ),
  );
}
  // ── Build ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      drawer: _buildDrawer(),
      appBar: _buildAppBar(),
      // resizeToAvoidBottomInset keeps the input bar above the keyboard
      // without the screen overflowing on small phones like LG V30
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty ? _buildEmptyState() : _buildMessageList(),
          ),
          // Attachment preview sits above input
          if (_attachedFileName != null) _buildAttachmentPreview(),
          // Example chips only on empty screen
          if (_messages.isEmpty) _buildExampleChips(),
          _buildInputBar(),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppTheme.primary,
      elevation: 0,
      // Builder gives us the Scaffold context for the drawer
      leading: Builder(
        builder: (ctx) => IconButton(
          icon: const Icon(Icons.menu_rounded, color: Colors.white),
          tooltip: 'Menu',
          onPressed: () => Scaffold.of(ctx).openDrawer(),
        ),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'QanoonAI',
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          Text(
            'Labour Law Assistant',
            style: GoogleFonts.inter(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }

  // ── Empty / home state ───────────────────────────────────────────────────
  Widget _buildEmptyState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hello 👋',
            style: GoogleFonts.inter(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'How can I help you today?',
            style: GoogleFonts.inter(
              fontSize: 15,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Message list ─────────────────────────────────────────────────────────
  Widget _buildMessageList() {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: _messages.length + (_isLoading ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _messages.length) return _buildTypingIndicator();
        final msg = _messages[index];
        final isUser = msg['role'] == 'user';
        return _buildMessageBubble(msg, isUser, index);
      },
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> msg, bool isUser, int index) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: Column(
          crossAxisAlignment:
              isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (msg['fileName'] != null)
              Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.attach_file_rounded,
                        size: 14, color: AppTheme.primary),
                    const SizedBox(width: 4),
                    Text(
                      msg['fileName'],
                      style: GoogleFonts.inter(
                          fontSize: 12, color: AppTheme.primary),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isUser ? AppTheme.primary : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                msg['text'],
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: isUser ? Colors.white : AppTheme.textPrimary,
                  height: 1.5,
                ),
              ),
            ),
            if (!isUser && (msg['citations'] is List))
              _buildCitationsSection(index, msg['citations'] as List),
          ],
        ),
      ),
    );
  }

  Widget _buildCitationsSection(int messageIndex, List citations) {
    if (citations.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(citations.length, (citationIndex) {
              final citation = citations[citationIndex];
              if (citation is! Map) return const SizedBox.shrink();
              final label = (citation['label'] ?? 'Citation').toString();
              final expanded = citation['expanded'] == true;

              return GestureDetector(
                onTap: () {
                  setState(() {
                    final msg = _messages[messageIndex];
                    final msgCitations = msg['citations'];
                    if (msgCitations is List &&
                        citationIndex >= 0 &&
                        citationIndex < msgCitations.length &&
                        msgCitations[citationIndex] is Map) {
                      (msgCitations[citationIndex] as Map)['expanded'] =
                          !(msgCitations[citationIndex]['expanded'] == true);
                    }
                  });
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppTheme.chipBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppTheme.chipText.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.menu_book_outlined,
                        size: 14,
                        color: AppTheme.chipText,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppTheme.chipText,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: AppTheme.chipText,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          ...List.generate(citations.length, (citationIndex) {
            final citation = citations[citationIndex];
            if (citation is! Map) return const SizedBox.shrink();
            if (citation['expanded'] != true) return const SizedBox.shrink();
            final statuteText =
                (citation['statuteText'] ?? '').toString().trim();
            if (statuteText.isEmpty) return const SizedBox.shrink();

            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.accent.withValues(alpha: 0.22),
                ),
              ),
              child: Text(
                statuteText,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AppTheme.textPrimary,
                  height: 1.5,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTypingIndicator() {
  return Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _AnimatedDot(delay: 0),
          const SizedBox(width: 4),
          _AnimatedDot(delay: 200),
          const SizedBox(width: 4),
          _AnimatedDot(delay: 400),
        ],
      ),
    ),
  );
}
  
  Widget _buildAttachmentPreview() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.description_outlined,
              size: 16, color: AppTheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _attachedFileName!,
              style:
                  GoogleFonts.inter(fontSize: 13, color: AppTheme.textPrimary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _attachedFileName = null),
            child: const Icon(Icons.close_rounded,
                size: 16, color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildExampleChips() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'People also ask',
            style: GoogleFonts.inter(
              fontSize: 11,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _exampleQuestions.map((q) {
              return GestureDetector(
                onTap: () => _sendMessage(q),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppTheme.chipBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: AppTheme.chipText.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.north_east_rounded,
                          size: 12, color: AppTheme.chipText),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          q,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppTheme.chipText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ── Input bar ────────────────────────────────────────────────────────────
  Widget _buildInputBar() {
    return Container(
      // padding bottom uses MediaQuery to respect soft keyboard + nav bar
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        12 + MediaQuery.of(context).viewPadding.bottom,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Attachment button → shows bottom sheet
          IconButton(
            onPressed: _showAttachmentOptions,
            icon: const Icon(Icons.add_circle_outline_rounded),
            color: AppTheme.primary,
            tooltip: 'Add document',
          ),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                    color: AppTheme.textSecondary.withValues(alpha: 0.2)),
              ),
              child: TextField(
                controller: _controller,
                maxLines: 4,
                minLines: 1,
                textInputAction: TextInputAction.send,
                onSubmitted: _sendMessage,
                style: GoogleFonts.inter(
                    fontSize: 14, color: AppTheme.textPrimary),
                decoration: InputDecoration(
                  // Friendlier, conversational hint
                  hintText: 'What\'s your situation?',
                  hintStyle: GoogleFonts.inter(
                      fontSize: 14, color: AppTheme.textSecondary),
                  border: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _sendMessage(_controller.text),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: AppTheme.primary,
                shape: BoxShape.circle,
              ),
              child:
                  const Icon(Icons.send_rounded, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedDot extends StatefulWidget {
  final int delay;
  const _AnimatedDot({required this.delay});

  @override
  State<_AnimatedDot> createState() => _AnimatedDotState();
}

class _AnimatedDotState extends State<_AnimatedDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _animation = Tween<double>(begin: 0, end: -6).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    // Start with delay so each dot bounces one after another
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) {
        _controller.repeat(reverse: true);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _animation.value),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.4),
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}
