import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);

  @override
  String toString() => message;
}

class ApiService {
  static const String _base = 'http://192.168.18.152:8000';
  static const Duration _timeout = Duration(seconds: 15);

  // ── POST /ask ────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> ask(
    String question, {
    String? sessionDocument,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_base/ask'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'question': question,
              if (sessionDocument != null) 'session_document': sessionDocument,
            }),
          )
          .timeout(_timeout);

      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
      if (res.statusCode == 422) {
        throw const ApiException('Invalid request. Please rephrase your question.');
      }
      if (res.statusCode == 500) {
        throw const ApiException('Server error. Please try again in a moment.');
      }
      throw ApiException('Unexpected error (${res.statusCode}). Please try again.');
    } on SocketException {
      throw const ApiException(
          'No internet connection. Please check your network and try again.');
    } on TimeoutException {
      throw const ApiException(
          'Request timed out. The server may be busy — please try again.');
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(
          'Could not reach the server. Make sure the backend is running.');
    }
  }

  // ── POST /upload ─────────────────────────────────────────────────────────
  static Future<String> uploadPdf(List<int> bytes, String filename) async {
    try {
      final req = http.MultipartRequest('POST', Uri.parse('$_base/upload'));
      req.files.add(
          http.MultipartFile.fromBytes('file', bytes, filename: filename));

      final streamed = await req.send().timeout(_timeout);
      final res = await http.Response.fromStream(streamed);

      if (res.statusCode == 200) {
        return jsonDecode(res.body)['extracted_text'] as String;
      }
      if (res.statusCode == 400) {
        throw const ApiException('Invalid file. Only PDF files are accepted.');
      }
      if (res.statusCode == 413) {
        throw const ApiException('File too large. Maximum allowed size is 5 MB.');
      }
      if (res.statusCode == 422) {
        throw const ApiException(
            'Could not read this PDF — it may be scanned or image-based.');
      }
      throw ApiException('Upload failed (${res.statusCode}). Please try again.');
    } on SocketException {
      throw const ApiException(
          'No internet connection. Please check your network and try again.');
    } on TimeoutException {
      throw const ApiException(
          'Upload timed out. Try a smaller file or check your connection.');
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(
          'Upload failed. Make sure the backend is running.');
    }
  }

  // ── GET /health ──────────────────────────────────────────────────────────
  static Future<bool> isHealthy() async {
    try {
      final res =
          await http.get(Uri.parse('$_base/health')).timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}