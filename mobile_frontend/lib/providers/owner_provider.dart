import 'package:flutter/material.dart';
import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';

int _toInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  return int.tryParse(v.toString()) ?? 0;
}

class OwnerProvider extends ChangeNotifier {
  bool _isLoading = false;
  Map<String, dynamic>? _restaurant;
  List<dynamic> _catalogue = [];
  List<dynamic> _templates = [];
  List<dynamic> _menus = [];
  List<dynamic> _orders = [];
  List<dynamic> _reports = [];

  bool get isLoading => _isLoading;
  Map<String, dynamic>? get restaurant => _restaurant;
  bool get isAutoUpiVerificationEnabled =>
      _restaurant?['auto_upi_verification_enabled'] == true;
  List<dynamic> get catalogue => _catalogue;
  List<dynamic> get templates => _templates;
  List<dynamic> get menus => _menus;
  List<dynamic> get orders => _orders;
  List<dynamic> get reports => _reports;

  List<dynamic> get pendingOrders =>
      _orders.where((o) => (o['order_status'] ?? '').toString() == 'pending').toList();

  List<dynamic> get deliveredOrders =>
      _orders.where((o) => (o['order_status'] ?? '').toString() == 'delivered').toList();

  List<dynamic> get cancelledOrders =>
      _orders.where((o) => (o['order_status'] ?? '').toString() == 'cancelled').toList();

  Future<void> loadInitialData() async {
    _isLoading = true;
    notifyListeners();
    try {
      await Future.wait([
        loadRestaurantProfile(),
        loadOrders(),
        loadMenus(),
        loadTemplates(),
        loadCatalogue(),
        loadDailyReports(),
      ]);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadRestaurantProfile() async {
    try {
      final res = await ApiService.get(ApiConstants.ownerRestaurant);
      if (res['success'] == true) {
        _restaurant = res['restaurant'];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadOrders([String? status]) async {
    try {
      final endpoint = (status != null && status.isNotEmpty)
          ? '${ApiConstants.ownerOrders}?status=$status'
          : ApiConstants.ownerOrders;
      final res = await ApiService.get(endpoint);
      if (res['success'] == true) {
        _orders = res['orders'] ?? [];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadMenus() async {
    try {
      final res = await ApiService.get(ApiConstants.ownerMenus);
      if (res['success'] == true) {
        _menus = res['menus'] ?? [];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadTemplates() async {
    try {
      final res = await ApiService.get(ApiConstants.ownerTemplates);
      if (res['success'] == true) {
        _templates = res['templates'] ?? [];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadCatalogue() async {
    try {
      final res = await ApiService.get(ApiConstants.ownerCatalogue);
      if (res['success'] == true) {
        _catalogue = res['items'] ?? [];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadDailyReports() async {
    try {
      final res = await ApiService.get(ApiConstants.ownerReports);
      if (res['success'] == true) {
        _reports = res['reports'] ?? [];
      }
    } catch (_) {}
    notifyListeners();
  }

  // Fetch all orders for a specific local business date (Change 4 Feature 2)
  Future<List<dynamic>> getOrdersByDate(String date) async {
    try {
      final res = await ApiService.get('${ApiConstants.ownerOrders}?date=$date');
      if (res['success'] == true) {
        return res['orders'] ?? [];
      }
    } catch (_) {}
    return [];
  }

  // Combined COD Delivered & Payment Received
  Future<void> deliverCodOrder(dynamic orderId) async {
    final id = _toInt(orderId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post('${ApiConstants.ownerOrders}/$id/deliver-cod', {});
      if (res['success'] == true) {
        await loadOrders();
        await loadDailyReports();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Deliver Online Order
  Future<void> deliverOnlineOrder(dynamic orderId) async {
    final id = _toInt(orderId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post('${ApiConstants.ownerOrders}/$id/deliver', {});
      if (res['success'] == true) {
        await loadOrders();
        await loadDailyReports();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Verify UPI Payment
  Future<void> verifyUpiPayment(dynamic orderId, [String? note]) async {
    final id = _toInt(orderId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.ownerOrders}/$id/verify-upi',
        {'note': note ?? 'Verified by restaurant owner'},
      );
      if (res['success'] == true) {
        await loadOrders();
        await loadDailyReports();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Cancel Order
  Future<void> cancelOrder(dynamic orderId, String reason) async {
    final id = _toInt(orderId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.ownerOrders}/$id/cancel',
        {'reason': reason},
      );
      if (res['success'] == true) {
        await loadOrders();
        await loadDailyReports();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Publish Daily Menu
  Future<void> publishDailyMenu(dynamic menuId) async {
    final id = _toInt(menuId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post('${ApiConstants.ownerMenus}/$id/publish', {});
      if (res['success'] == true) {
        await loadMenus();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Create or copy draft
  Future<void> createDailyMenuDraft({
    required String menuDate,
    String? copyFromDate,
    dynamic templateId,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.ownerMenus}/draft',
        {
          'menu_date': menuDate,
          'copy_from_date': copyFromDate,
          'template_id': templateId != null ? _toInt(templateId) : null,
        },
      );
      if (res['success'] == true) {
        await loadMenus();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Create Thali Template
  Future<void> createTemplate({
    required String name,
    required double price,
    String? description,
    List<Map<String, dynamic>>? components,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        ApiConstants.ownerTemplates,
        {
          'name_en': name,
          'standard_price': price,
          'description': description,
          'components': components,
        },
      );
      if (res['success'] == true) {
        await loadTemplates();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Update Thali Template
  Future<void> updateTemplate(
    dynamic templateId, {
    required String name,
    required double price,
    String? description,
    List<Map<String, dynamic>>? components,
  }) async {
    final id = _toInt(templateId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.put(
        '${ApiConstants.ownerTemplates}/$id',
        {
          'name_en': name,
          'standard_price': price,
          'description': description,
          'components': components,
        },
      );
      if (res['success'] == true) {
        await loadTemplates();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Unpublish Daily Menu
  Future<void> unpublishDailyMenu(dynamic menuId) async {
    final id = _toInt(menuId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post('${ApiConstants.ownerMenus}/$id/unpublish', {});
      if (res['success'] == true) {
        await loadMenus();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Delete Draft Daily Menu
  Future<bool> deleteDailyMenuDraft(dynamic menuId) async {
    final id = _toInt(menuId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.delete('${ApiConstants.ownerMenus}/$id');
      if (res['success'] == true) {
        _menus.removeWhere((m) => _toInt(m['id']) == id);
        await loadMenus();
        return true;
      }
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Update Daily Menu
  Future<void> updateDailyMenu(
    dynamic menuId, {
    dynamic templateId,
    double? price,
    String? nameSnapshot,
    List<Map<String, dynamic>>? components,
  }) async {
    final id = _toInt(menuId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.put(
        '${ApiConstants.ownerMenus}/$id',
        {
          if (templateId != null) 'thali_template_id': _toInt(templateId),
          if (price != null) 'price': price,
          if (nameSnapshot != null) 'name_en_snapshot': nameSnapshot,
          if (components != null) 'components': components,
        },
      );
      if (res['success'] == true) {
        await loadMenus();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Fetch full details of daily menu by ID
  Future<Map<String, dynamic>?> getDailyMenuById(dynamic menuId) async {
    final id = _toInt(menuId);
    try {
      final res = await ApiService.get('${ApiConstants.ownerMenus}/$id');
      if (res['success'] == true) {
        return res['menu'];
      }
    } catch (_) {}
    return null;
  }

  // Create a new food item / add-on
  Future<void> createFoodItem({
    required String name,
    required double price,
    int pieces = 1,
    String? description,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        ApiConstants.ownerCatalogue,
        {
          'name_en': name,
          'price': price,
          'pieces': pieces > 0 ? pieces : 1,
          if (description != null) 'description_en': description,
        },
      );
      if (res['success'] == true) {
        await loadCatalogue();
      } else {
        throw Exception(res['message'] ?? 'Failed to create item');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Update an existing food item / add-on
  Future<void> updateFoodItem(
    dynamic itemId, {
    String? name,
    double? price,
    int? pieces,
    String? description,
  }) async {
    final id = _toInt(itemId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.put(
        '${ApiConstants.ownerCatalogue}/$id',
        {
          if (name != null) 'name_en': name,
          if (price != null) 'price': price,
          if (pieces != null) 'pieces': pieces > 0 ? pieces : 1,
          if (description != null) 'description_en': description,
        },
      );
      if (res['success'] == true) {
        await loadCatalogue();
      } else {
        throw Exception(res['message'] ?? 'Failed to update item');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Delete (soft-delete) a food item / add-on
  Future<void> deleteFoodItem(dynamic itemId) async {
    final id = _toInt(itemId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.delete('${ApiConstants.ownerCatalogue}/$id');
      if (res['success'] == true) {
        await loadCatalogue();
      } else {
        throw Exception(res['message'] ?? 'Failed to delete item');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Toggle visibility of a food item / add-on
  Future<void> toggleAddonVisibility(dynamic itemId, bool visible) async {
    final id = _toInt(itemId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.patch(
        '${ApiConstants.ownerCatalogue}/$id/visibility',
        {'is_visible': visible},
      );
      if (res['success'] == true) {
        await loadCatalogue();
      } else {
        throw Exception(res['message'] ?? 'Failed to update visibility');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Fetch paginated menu history
  Future<Map<String, dynamic>> getMenuHistory({int page = 1}) async {
    try {
      final res = await ApiService.get('${ApiConstants.ownerMenus}/history?page=$page&limit=30');
      if (res['success'] == true) {
        return res;
      }
    } catch (_) {}
    return {'menus': [], 'pagination': {'total': 0, 'pages': 1, 'page': 1}};
  }

  List<dynamic> _customers = [];
  List<dynamic> get customers => _customers;

  // Fetch customers with optional search
  Future<List<dynamic>> loadCustomers({String? search}) async {
    try {
      String endpoint = ApiConstants.ownerCustomers;
      if (search != null && search.trim().isNotEmpty) {
        endpoint += '?search=${Uri.encodeComponent(search.trim())}';
      }
      final res = await ApiService.get(endpoint);
      if (res['success'] == true && res['customers'] != null) {
        _customers = res['customers'];
        notifyListeners();
        return _customers;
      }
    } catch (e) {
      debugPrint('Error loading customers: $e');
    }
    return [];
  }

  @visibleForTesting
  void setMenusForTesting(List<dynamic> menus) {
    _menus = menus;
    notifyListeners();
  }

  // Create manual order
  Future<Map<String, dynamic>> createManualOrder({
    required bool isNewCustomer,
    dynamic customerId,
    String? guestName,
    String? guestPhone,
    required List<Map<String, dynamic>> items,
    required List<Map<String, dynamic>> addons,
    String paymentMethod = 'cash',
    String paymentStatus = 'pending',
    Map<String, dynamic>? deliveryAddress,
    String? deliveryInstructions,
  }) async {
    final body = {
      'is_new_customer': isNewCustomer,
      if (!isNewCustomer && customerId != null) 'customer_id': customerId,
      if (isNewCustomer && guestName != null && guestName.isNotEmpty) 'guest_name': guestName,
      if (isNewCustomer && guestPhone != null && guestPhone.isNotEmpty) 'guest_phone': guestPhone,
      'items': items,
      'addons': addons,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      if (deliveryAddress != null) 'delivery_address': deliveryAddress,
      if (deliveryInstructions != null && deliveryInstructions.isNotEmpty) 'delivery_instructions': deliveryInstructions,
    };

    final res = await ApiService.post(ApiConstants.ownerManualOrder, body);
    if (res['success'] == true) {
      await loadOrders();
      await loadDailyReports();
    }
    return res;
  }

  // Toggle Auto UPI verification setting
  Future<void> setAutoUpiVerification(bool enabled) async {
    final res = await ApiService.put(ApiConstants.ownerRestaurant, {
      'auto_upi_verification_enabled': enabled,
    });
    if (res['success'] == true) {
      final base = res['restaurant'] is Map<String, dynamic>
          ? res['restaurant'] as Map<String, dynamic>
          : (_restaurant ?? {});
      _restaurant = Map<String, dynamic>.from(base);
      _restaurant!['auto_upi_verification_enabled'] = enabled;
      notifyListeners();
    } else {
      throw Exception(res['message'] ?? 'Failed to update auto verification setting');
    }
  }

  // Process incoming UPI payment notification event
  Future<Map<String, dynamic>> sendUpiNotificationEvent({
    required double amount,
    String? transactionRef,
    String? senderName,
    String? rawText,
  }) async {
    final res = await ApiService.post(ApiConstants.ownerUpiNotificationEvent, {
      'amount': amount,
      if (transactionRef != null) 'transaction_ref': transactionRef,
      if (senderName != null) 'sender_name': senderName,
      if (rawText != null) 'raw_text': rawText,
    });
    if (res['success'] == true && res['matched'] == true) {
      await loadOrders();
    }
    return res;
  }
}
