import 'package:flutter/material.dart';
import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/storage_service.dart';

class AuthProvider extends ChangeNotifier {
  bool _isLoading = false;
  String? _token;
  String? _role;
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _restaurant;
  Locale _locale = const Locale('en');
  bool _hasCompletedLanguageSetup = false;

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty;
  String? get role => _role;
  Map<String, dynamic>? get user => _user;
  Map<String, dynamic>? get restaurant => _restaurant;
  Locale get locale => _locale;
  bool get hasCompletedLanguageSetup => _hasCompletedLanguageSetup;

  void updateRestaurantLocally(Map<String, dynamic>? updatedRestaurant) {
    if (updatedRestaurant != null) {
      _restaurant = updatedRestaurant;
      notifyListeners();
    }
  }

  Future<void> initSession() async {
    _hasCompletedLanguageSetup = await StorageService.hasCompletedLanguageSetup();
    final lang = await StorageService.getLanguage();
    _locale = Locale(lang);

    final storedToken = await StorageService.getToken();
    final storedRole = await StorageService.getRole();
    if (storedToken != null && storedToken.isNotEmpty) {
      _hasCompletedLanguageSetup = true;
      _token = storedToken;
      _role = storedRole;
      try {
        final res = await ApiService.get(ApiConstants.me);
        if (res['success'] == true) {
          _user = res['user'];
          _restaurant = res['restaurant'];
          if (_user?['preferred_language'] != null) {
            _locale = Locale(_user!['preferred_language']);
            await StorageService.setLanguage(_locale.languageCode);
          }
          NotificationService.instance.startPolling();
        }
      } catch (_) {
        // Token might be expired, clear session
        await StorageService.clearAll();
        _token = null;
        _role = null;
        _user = null;
        _restaurant = null;
      }
    }
    notifyListeners();
  }

  Future<void> setLanguage(String langCode) async {
    _locale = Locale(langCode);
    await StorageService.setLanguage(langCode);
    if (isAuthenticated) {
      try {
        await ApiService.put(ApiConstants.updateProfile, {'preferred_language': langCode});
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> completeLanguageSetup(String langCode) async {
    await setLanguage(langCode);
    _hasCompletedLanguageSetup = true;
    await StorageService.setCompletedLanguageSetup(true);
    notifyListeners();
  }

  Future<void> login(String phone, String password) async {
    _isLoading = true;
    notifyListeners();

    try {
      final res = await ApiService.post(
        ApiConstants.login,
        {'phone': phone, 'password': password},
        withAuth: false,
      );

      if (res['success'] == true) {
        _token = res['token'];
        _user = res['user'];
        _role = _user?['role'];
        _restaurant = res['restaurant'];

        final userId = int.tryParse('${_user?['id']}') ?? 0;
        await StorageService.saveAuthData(
          token: _token!,
          role: _role!,
          userId: userId,
          name: _user?['name'] ?? '',
          phone: _user?['phone'] ?? '',
        );

        if (_user?['preferred_language'] != null) {
          _locale = Locale(_user!['preferred_language']);
          await StorageService.setLanguage(_locale.languageCode);
        }
        NotificationService.instance.startPolling();
      } else {
        throw Exception(res['message'] ?? 'Login failed');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Pre-registration avatar upload (used during customer sign up).
  Future<String?> uploadAvatar(List<int> bytes, String filename) async {
    try {
      final res = await ApiService.uploadFile('/auth/avatar', 'avatar', bytes, filename, withAuth: false);
      if (res['success'] == true) {
        return res['avatar_url'] as String?;
      }
      throw Exception(res['message'] ?? 'Failed to upload profile photo');
    } catch (e) {
      debugPrint('Avatar upload error: $e');
      rethrow;
    }
  }

  /// Authenticated profile avatar upload for signed-in users (Customer, Owner, Staff, Admin).
  Future<String?> uploadProfileAvatar(List<int> bytes, String filename) async {
    final res = await ApiService.uploadFile(
      ApiConstants.profileAvatar,
      'avatar',
      bytes,
      filename,
      withAuth: true,
    );
    if (res['success'] == true) {
      if (res['user'] is Map<String, dynamic>) {
        _user = res['user'];
      } else if (_user != null) {
        _user = {..._user!, 'avatar_url': res['avatar_url']};
      }
      notifyListeners();
      return res['avatar_url'] as String?;
    }
    throw Exception(res['message'] ?? 'Failed to upload profile photo');
  }

  /// Authenticated profile avatar removal (restores initials fallback).
  Future<void> deleteProfileAvatar() async {
    final res = await ApiService.delete(ApiConstants.profileAvatar, withAuth: true);
    if (res['success'] == true) {
      if (res['user'] is Map<String, dynamic>) {
        _user = res['user'];
      } else if (_user != null) {
        _user = {..._user!, 'avatar_url': null};
      }
      notifyListeners();
    } else {
      throw Exception(res['message'] ?? 'Failed to remove profile photo');
    }
  }

  Future<void> updateUserProfile({
    String? name,
    String? preferredLanguage,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final body = <String, dynamic>{};
      if (name != null) body['name'] = name;
      if (preferredLanguage != null) body['preferred_language'] = preferredLanguage;
      if (clearAvatar) {
        body['avatar_url'] = null;
      } else if (avatarUrl != null) {
        body['avatar_url'] = avatarUrl;
      }

      final res = await ApiService.put(ApiConstants.updateProfile, body);
      if (res['success'] == true) {
        _user = res['user'];
        if (_user?['name'] != null) {
          await StorageService.saveAuthData(
            token: _token ?? '',
            role: _role ?? '',
            userId: int.tryParse('${_user?['id']}') ?? 0,
            name: _user?['name'] ?? '',
            phone: _user?['phone'] ?? '',
          );
        }
        if (preferredLanguage != null) {
          _locale = Locale(preferredLanguage);
          await StorageService.setLanguage(preferredLanguage);
        }
      } else {
        throw Exception(res['message'] ?? 'Failed to update profile');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> registerCustomer({
    required String name,
    required String phone,
    required String password,
    String? addressLine,
    String? landmark,
    int? restaurantId,
    String? avatarUrl,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final res = await ApiService.post(
        ApiConstants.registerCustomer,
        {
          'name': name,
          'phone': phone,
          'password': password,
          'preferred_language': _locale.languageCode,
          'address_line': addressLine,
          'landmark': landmark,
          'restaurant_id': restaurantId,
          if (avatarUrl != null) 'avatar_url': avatarUrl,
        },
        withAuth: false,
      );

      if (res['success'] == true) {
        _token = res['token'];
        _user = res['user'];
        _role = 'customer';

        final userId = int.tryParse('${_user?['id']}') ?? 0;
        await StorageService.saveAuthData(
          token: _token!,
          role: _role!,
          userId: userId,
          name: _user?['name'] ?? '',
          phone: _user?['phone'] ?? '',
        );
      } else {
        throw Exception(res['message'] ?? 'Registration failed');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> registerOwner({
    required String name,
    required String phone,
    required String password,
    required String restaurantName,
    required String restaurantPhone,
    String? restaurantAddress,
    String? upiId,
    String? upiAccountType,
    bool autoUpiVerificationEnabled = false,
    String? avatarUrl,
    List<int>? avatarBytes,
    String? avatarFilename,
    List<int>? restaurantPhotoBytes,
    String? restaurantPhotoFilename,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final hasMultipartFiles = avatarBytes != null || restaurantPhotoBytes != null;
      late Map<String, dynamic> res;

      if (hasMultipartFiles) {
        final fields = <String, String>{
          'name': name,
          'phone': phone,
          'password': password,
          'preferred_language': _locale.languageCode,
          'restaurant_name': restaurantName,
          'restaurant_phone': restaurantPhone,
          if (restaurantAddress != null && restaurantAddress.isNotEmpty)
            'restaurant_address': restaurantAddress,
          if (upiId != null && upiId.isNotEmpty) 'upi_id': upiId,
          if (upiId != null && upiId.isNotEmpty && upiAccountType != null)
            'upi_account_type': upiAccountType,
          'auto_upi_verification_enabled': autoUpiVerificationEnabled.toString(),
          if (avatarUrl != null) 'avatar_url': avatarUrl,
        };

        final files = <MultipartImagePart>[
          if (avatarBytes != null)
            MultipartImagePart(
              fieldName: 'avatar',
              bytes: avatarBytes,
              filename: avatarFilename ?? 'owner_avatar.jpg',
            ),
          if (restaurantPhotoBytes != null)
            MultipartImagePart(
              fieldName: 'restaurant_photo',
              bytes: restaurantPhotoBytes,
              filename: restaurantPhotoFilename ?? 'restaurant_photo.jpg',
            ),
        ];

        res = await ApiService.postMultipart(
          ApiConstants.registerOwner,
          fields: fields,
          files: files,
          withAuth: false,
        );
      } else {
        res = await ApiService.post(
          ApiConstants.registerOwner,
          {
            'name': name,
            'phone': phone,
            'password': password,
            'preferred_language': _locale.languageCode,
            'restaurant_name': restaurantName,
            'restaurant_phone': restaurantPhone,
            'restaurant_address': restaurantAddress,
            'upi_id': upiId,
            'upi_account_type': upiAccountType,
            'auto_upi_verification_enabled': autoUpiVerificationEnabled,
            if (avatarUrl != null) 'avatar_url': avatarUrl,
          },
          withAuth: false,
        );
      }

      if (res['success'] == true) {
        _token = res['token'];
        _user = res['user'];
        _role = 'owner';
        _restaurant = res['restaurant'];

        final userId = int.tryParse('${_user?['id']}') ?? 0;
        await StorageService.saveAuthData(
          token: _token!,
          role: _role!,
          userId: userId,
          name: _user?['name'] ?? '',
          phone: _user?['phone'] ?? '',
        );
        NotificationService.instance.startPolling();
      } else {
        throw Exception(res['message'] ?? 'Registration failed');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    NotificationService.instance.stopPolling();
    await StorageService.clearAll();
    _token = null;
    _role = null;
    _user = null;
    _restaurant = null;
    notifyListeners();
  }
}
