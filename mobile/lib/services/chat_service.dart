import '../core/config/api_config.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/conversation.dart';
import '../models/message.dart';
import 'api_service.dart';

class ChatService {
  static const String _baseUrl = ApiConfig.baseUrl;

  static const Duration _timeout = Duration(seconds: 30);

  // 1. Search for users.
  static Future<ChatUserSearchResult> searchUsers({
    required String search,
    int page = 1,
    int limit = 20,
  }) async {
    final query = search.trim();

    if (query.isEmpty) {
      throw Exception('Search text is required');
    }

    if (query.length > 100) {
      throw Exception('Search text cannot exceed 100 characters');
    }

    final uri = Uri.parse('$_baseUrl/chat/users').replace(
      queryParameters: {
        'search': query,
        'page': page.toString(),
        'limit': limit.toString(),
      },
    );

    final response = await http
        .get(uri, headers: await ApiService.getAuthHeaders())
        .timeout(_timeout);

    final data = _handleResponse(response);

    return ChatUserSearchResult.fromJson(data);
  }

  // 2. Create or retrieve a private conversation.
  static Future<Conversation> createConversation({
    required String recipientId,
  }) async {
    final id = recipientId.trim();

    if (id.isEmpty) {
      throw Exception('Recipient ID is required');
    }

    final response = await http
        .post(
          Uri.parse('$_baseUrl/chat/conversations'),
          headers: await ApiService.getAuthHeaders(),
          body: jsonEncode({'recipientId': id}),
        )
        .timeout(_timeout);

    final data = _handleResponse(response);

    return Conversation.fromJson(
      Map<String, dynamic>.from(data['conversation'] as Map),
    );
  }

  // 3. Retrieve the current user's conversations.
  static Future<ConversationListResult> getConversations({
    int page = 1,
    int limit = 20,
  }) async {
    final uri = Uri.parse('$_baseUrl/chat/conversations').replace(
      queryParameters: {'page': page.toString(), 'limit': limit.toString()},
    );

    final response = await http
        .get(uri, headers: await ApiService.getAuthHeaders())
        .timeout(_timeout);

    final data = _handleResponse(response);

    return ConversationListResult.fromJson(data);
  }

  // 4. Retrieve the total unread message count.
  static Future<int> getUnreadCount() async {
    final response = await http
        .get(
          Uri.parse('$_baseUrl/chat/unread-count'),
          headers: await ApiService.getAuthHeaders(),
        )
        .timeout(_timeout);

    final data = _handleResponse(response);

    return (data['unreadCount'] as num).toInt();
  }

  // 5. Retrieve conversation message history.
  static Future<MessageListResult> getMessages({
    required String conversationId,
    int page = 1,
    int limit = 20,
  }) async {
    final id = _encodeId(conversationId);

    final uri = Uri.parse('$_baseUrl/chat/conversations/$id/messages').replace(
      queryParameters: {'page': page.toString(), 'limit': limit.toString()},
    );

    final response = await http
        .get(uri, headers: await ApiService.getAuthHeaders())
        .timeout(_timeout);

    final data = _handleResponse(response);

    return MessageListResult.fromJson(data);
  }

  // 6. Send a private text message.
  static Future<ChatMessage> sendMessage({
    required String conversationId,
    required String content,
  }) async {
    final id = _encodeId(conversationId);
    final message = content.trim();

    if (message.isEmpty) {
      throw Exception('Message cannot be empty');
    }

    if (message.length > 5000) {
      throw Exception('Message cannot exceed 5000 characters');
    }

    final response = await http
        .post(
          Uri.parse('$_baseUrl/chat/conversations/$id/messages'),
          headers: await ApiService.getAuthHeaders(),
          body: jsonEncode({'content': message}),
        )
        .timeout(_timeout);

    final data = _handleResponse(response);

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(data['message'] as Map),
    );
  }

  // 7. Mark received messages as read.
  static Future<MessageReadResult> markMessagesRead({
    required String conversationId,
    required String messageId,
  }) async {
    final id = _encodeId(conversationId);

    if (messageId.trim().isEmpty) {
      throw Exception('Message ID is required');
    }

    final response = await http
        .patch(
          Uri.parse('$_baseUrl/chat/conversations/$id/read'),
          headers: await ApiService.getAuthHeaders(),
          body: jsonEncode({'messageId': messageId.trim()}),
        )
        .timeout(_timeout);

    final data = _handleResponse(response);

    return MessageReadResult.fromJson(data);
  }

  // Safely encode identifiers used in URL paths.
  static String _encodeId(String value) {
    final id = value.trim();

    if (id.isEmpty || id.length > 191) {
      throw Exception('Invalid conversation ID');
    }

    return Uri.encodeComponent(id);
  }

  // Handle the standard backend response structure.
  static Map<String, dynamic> _handleResponse(http.Response response) {
    dynamic decoded;

    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw Exception('Invalid server response (${response.statusCode})');
    }

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid server response');
    }

    final successful =
        response.statusCode >= 200 &&
        response.statusCode < 300 &&
        decoded['success'] == true;

    if (!successful) {
      final message = decoded['message'];

      throw Exception(
        message is String ? message : 'Request failed (${response.statusCode})',
      );
    }

    final data = decoded['data'];

    if (data is! Map) {
      throw Exception('Invalid response data');
    }

    return Map<String, dynamic>.from(data);
  }
}
