class ApiConstants {
  // Local backend for testing (previously: https://api-snaporder.onrender.com)
  static const String defaultHost = 'http://localhost:3000';
  static const String defaultBaseUrl = '$defaultHost/api';

  // Configurable base URL: Defaults to Render production backend.
  // Can be overridden if needed via --dart-define=API_URL=http://<host>:<port>/api
  static const String _configuredBaseUrl = String.fromEnvironment('API_URL', defaultValue: defaultBaseUrl);

  static String get baseUrl {
    final url = _configuredBaseUrl.isNotEmpty ? _configuredBaseUrl : defaultBaseUrl;
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  // Root host for static assets like /uploads
  static String get serverHost {
    final base = baseUrl;
    if (base.endsWith('/api')) {
      return base.substring(0, base.length - 4);
    }
    return base;
  }

  // Helper to format full image/asset URL from relative path
  static String formatImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final base = serverHost;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return '$base$cleanPath';
  }

  // Auth endpoints
  static const String login = '/auth/login';
  static const String registerCustomer = '/auth/register';
  static const String registerOwner = '/auth/register-owner';
  static const String me = '/auth/me';
  static const String updateProfile = '/auth/profile';
  static const String profileAvatar = '/auth/profile/avatar';
  static const String forgotPassword = '/auth/forgot-password';
  static const String resetPassword = '/auth/reset-password';
  static const String emailSendOtp = '/auth/email/send-otp';
  static const String emailVerifyOtp = '/auth/email/verify-otp';

  // Admin endpoints
  static const String adminRestaurants = '/admin/restaurants';
  static const String adminStats = '/admin/stats';

  // Owner endpoints
  static const String ownerRestaurant = '/owner/restaurant';
  static const String ownerRestaurantPhoto = '/owner/restaurant/photo';
  static const String ownerAddonCategories = '/owner/addon-categories';
  static const String ownerCategories = '/owner/categories';
  static const String ownerCatalogue = '/owner/catalogue';
  static const String ownerTemplates = '/owner/templates';
  static const String ownerMenus = '/owner/menus';
  static const String ownerOrders = '/owner/orders';
  static const String ownerCustomers = '/owner/customers';
  static const String ownerManualOrder = '/owner/orders/manual';
  static const String ownerReports = '/owner/reports/daily';
  static const String ownerUpiNotificationEvent = '/owner/upi-notification-event';
  static const String ownerStaff = '/owner/staff';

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
