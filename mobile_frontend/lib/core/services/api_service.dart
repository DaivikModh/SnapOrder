import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../constants/api_constants.dart';
import 'storage_service.dart';

class MultipartImagePart {
  final String fieldName;
  final List<int> bytes;
  final String filename;

  const MultipartImagePart({
    required this.fieldName,
    required this.bytes,
    required this.filename,
  });
}

class ApiService {
  static const int maxImageBytes = 5 * 1024 * 1024; // 5 MB
  static const Duration requestTimeout = Duration(seconds: 60);

  /// Detects actual image MIME type from magic bytes (JPEG, PNG, WebP).
  static String? detectImageMimeType(List<int> bytes) {
    if (bytes.length < 3) return null;

    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'image/jpeg';
    }

    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }

    // WebP: RIFF .... WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }

    return null;
  }

  /// Validates an image byte buffer for size and supported format (JPEG, PNG, WebP).
  /// Returns an error message if invalid, or null if valid.
  static String? validateImageBytes(List<int> bytes) {
    if (bytes.isEmpty) {
      return 'Selected image file is empty.';
    }
    if (bytes.length > maxImageBytes) {
      return 'Image is too large. Maximum allowed size is 5 MB.';
    }
    if (detectImageMimeType(bytes) == null) {
      return 'Unsupported image format. Please choose a JPEG, PNG, or WebP image.';
    }
    return null;
  }

  static String _normalizedFilename(String filename, String mimeType) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp')) {
      return filename;
    }
    switch (mimeType) {
      case 'image/png':
        return '$filename.png';
      case 'image/webp':
        return '$filename.webp';
      default:
        return '$filename.jpg';
    }
  }

  static Future<Map<String, String>> _getHeaders({bool withAuth = true}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final lang = await StorageService.getLanguage();
    if (lang.isNotEmpty) {
      headers['Accept-Language'] = lang;
    }
    if (withAuth) {
      final token = await StorageService.getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  static Future<Map<String, dynamic>> get(String endpoint, {bool withAuth = true}) async {
    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    final headers = await _getHeaders(withAuth: withAuth);
    final response = await http.get(url, headers: headers).timeout(requestTimeout);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> post(
    String endpoint,
    dynamic body, {
    bool withAuth = true,
    Map<String, String>? extraHeaders,
    Duration? timeout,
  }) async {
    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    final headers = await _getHeaders(withAuth: withAuth);
    if (extraHeaders != null) {
      headers.addAll(extraHeaders);
    }
    final response = await http
        .post(url, headers: headers, body: jsonEncode(body))
        .timeout(timeout ?? requestTimeout);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> put(
    String endpoint,
    dynamic body, {
    bool withAuth = true,
  }) async {
    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    final headers = await _getHeaders(withAuth: withAuth);
    final response = await http
        .put(url, headers: headers, body: jsonEncode(body))
        .timeout(requestTimeout);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> patch(
    String endpoint,
    dynamic body, {
    bool withAuth = true,
  }) async {
    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    final headers = await _getHeaders(withAuth: withAuth);
    final response = await http
        .patch(url, headers: headers, body: jsonEncode(body))
        .timeout(requestTimeout);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> delete(
    String endpoint, {
    bool withAuth = true,
  }) async {
    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    final headers = await _getHeaders(withAuth: withAuth);
    final response = await http.delete(url, headers: headers).timeout(requestTimeout);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> uploadFile(
    String endpoint,
    String fieldName,
    List<int> bytes,
    String filename, {
    bool withAuth = true,
  }) async {
    return postMultipart(
      endpoint,
      files: [MultipartImagePart(fieldName: fieldName, bytes: bytes, filename: filename)],
      withAuth: withAuth,
    );
  }

  static Future<Map<String, dynamic>> postMultipart(
    String endpoint, {
    Map<String, String>? fields,
    List<MultipartImagePart> files = const [],
    bool withAuth = true,
  }) async {
    for (final file in files) {
      final err = validateImageBytes(file.bytes);
      if (err != null) {
        throw Exception(err);
      }
    }

    final url = Uri.parse('${ApiConstants.baseUrl}$endpoint');
    final request = http.MultipartRequest('POST', url);
    final headers = await _getHeaders(withAuth: withAuth);
    headers.remove('Content-Type');
    request.headers.addAll(headers);

    if (fields != null) {
      request.fields.addAll(fields);
    }

    for (final file in files) {
      final mimeType = detectImageMimeType(file.bytes) ?? 'image/jpeg';
      final safeName = _normalizedFilename(file.filename, mimeType);
      request.files.add(
        http.MultipartFile.fromBytes(
          file.fieldName,
          file.bytes,
          filename: safeName,
          contentType: MediaType.parse(mimeType),
        ),
      );
    }

    final streamedRes = await request.send().timeout(requestTimeout);
    final response = await http.Response.fromStream(streamedRes).timeout(requestTimeout);
    return _handleResponse(response);
  }

  static Map<String, dynamic> _handleResponse(http.Response response) {
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      decoded = {'message': response.body};
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return {'success': true, 'data': decoded};
    } else {
      if (kDebugMode) {
        debugPrint('API error ${response.statusCode}: ${decoded is Map ? decoded['message'] : response.statusCode}');
      }
      final errorMsg = decoded is Map && decoded['message'] != null
          ? decoded['message']
          : 'Request failed with code ${response.statusCode}';
      throw Exception(errorMsg);
    }
  }
}
