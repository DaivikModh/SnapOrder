import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const String _keyToken = 'auth_token';
  static const String _keyRole = 'user_role';
  static const String _keyLanguage = 'app_language';
  static const String _keyLanguageSetup = 'has_completed_language_setup';
  static const String _keyUserId = 'user_id';
  static const String _keyUserName = 'user_name';
  static const String _keyUserPhone = 'user_phone';
  static const String _keyLastEmailReminderAt = 'last_email_reminder_at';

  static Future<void> saveAuthData({
    required String token,
    required String role,
    required int userId,
    required String name,
    required String phone,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyToken, token);
    await prefs.setString(_keyRole, role);
    await prefs.setInt(_keyUserId, userId);
    await prefs.setString(_keyUserName, name);
    await prefs.setString(_keyUserPhone, phone);
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyToken);
  }

  static Future<String?> getRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyRole);
  }

  static Future<String> getLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLanguage) ?? 'en';
  }

  static Future<void> setLanguage(String langCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLanguage, langCode);
  }

  static Future<bool> hasCompletedLanguageSetup() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyLanguageSetup) ?? false;
  }

  static Future<void> setCompletedLanguageSetup(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyLanguageSetup, value);
  }

  static Future<Map<String, dynamic>> getUserProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'token': prefs.getString(_keyToken),
      'role': prefs.getString(_keyRole),
      'id': prefs.getInt(_keyUserId),
      'name': prefs.getString(_keyUserName),
      'phone': prefs.getString(_keyUserPhone),
    };
  }

  static Future<int?> getLastEmailReminderAt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyLastEmailReminderAt);
  }

  static Future<void> setLastEmailReminderAt(int epochMs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyLastEmailReminderAt, epochMs);
  }

  static Future<void> clearLastEmailReminderAt() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLastEmailReminderAt);
  }

  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    final currentLang = prefs.getString(_keyLanguage) ?? 'en';
    await prefs.clear();
    // Preserve language preference across sign outs
    await prefs.setString(_keyLanguage, currentLang);
  }
}
