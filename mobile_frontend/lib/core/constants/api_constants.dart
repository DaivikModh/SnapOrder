import 'package:flutter/foundation.dart';

class ApiConstants {
  // Configurable base URL: Pass via --dart-define=API_URL=http://<host>:<port>/api
  // Defaults to 10.0.2.2 for Android emulator, 127.0.0.1 for web and desktop
  static const String _configuredBaseUrl = String.fromEnvironment('API_URL', defaultValue: '');

  static String get baseUrl {
    if (_configuredBaseUrl.isNotEmpty) {
      return _configuredBaseUrl.endsWith('/')
          ? _configuredBaseUrl.substring(0, _configuredBaseUrl.length - 1)
          : _configuredBaseUrl;
    }
    if (kIsWeb) {
      return 'http://127.0.0.1:3000/api';
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api';
    } else {
      return 'http://127.0.0.1:3000/api';
    }
  }

  // Auth endpoints
  static const String login = '/auth/login';
  static const String registerCustomer = '/auth/register';
  static const String registerOwner = '/auth/register-owner';
  static const String me = '/auth/me';
  static const String updateProfile = '/auth/profile';

  // Admin endpoints
  static const String adminRestaurants = '/admin/restaurants';
  static const String adminStats = '/admin/stats';

  // Owner endpoints
  static const String ownerRestaurant = '/owner/restaurant';
  static const String ownerCategories = '/owner/categories';
  static const String ownerCatalogue = '/owner/catalogue';
  static const String ownerTemplates = '/owner/templates';
  static const String ownerMenus = '/owner/menus';
  static const String ownerOrders = '/owner/orders';
  static const String ownerCustomers = '/owner/customers';
  static const String ownerManualOrder = '/owner/orders/manual';
  static const String ownerReports = '/owner/reports/daily';

  // Customer endpoints
  static const String customerRestaurant = '/customer/restaurant';
  static const String customerApprovedRestaurants = '/customer/approved-restaurants';
  static const String customerLinkRestaurant = '/customer/link-restaurant';
  static const String customerAddresses = '/customer/addresses';
  static const String customerTodayMenu = '/customer/menu/today';
  static const String customerOrders = '/customer/orders';

  // Notifications
  static const String notifications = '/notifications';
  static const String notificationsReadAll = '/notifications/read-all';
  static const String notificationsDeviceToken = '/notifications/device-token';
}
