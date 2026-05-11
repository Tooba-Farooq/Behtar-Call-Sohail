import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart'; 
import 'dart:developer';


class ChatStorageService {
  static const String _chatsKey = 'saved_chats';

  // ── Save a full conversation ─────────────────────────────────────────
  static Future<void> saveChat(
    String id, String title, List<Map<String, dynamic>> messages) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadAllChats();
    all[id] = {
      'id': id,
      'title': title,
      'timestamp': DateTime.now().toIso8601String(),
      'messages': messages,
    };
    await prefs.setString(_chatsKey, jsonEncode(all));
  } catch (e, s) {
  log('❌ saveChat failed: $e', error: e, stackTrace: s);
}
}

  // ── Load all conversations ───────────────────────────────────────────
  static Future<Map<String, dynamic>> loadAllChats() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_chatsKey);
    if (raw == null) return {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  // ── Delete one conversation ──────────────────────────────────────────
  static Future<void> deleteChat(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadAllChats();
    all.remove(id);
    await prefs.setString(_chatsKey, jsonEncode(all));
  }

  // ── Clear all conversations ──────────────────────────────────────────
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_chatsKey);
  }
}