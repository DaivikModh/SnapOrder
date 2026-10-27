import 'package:flutter/material.dart';
import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';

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
  List<dynamic> get catalogue => _catalogue;
  List<dynamic> get templates => _templates;
  List<dynamic> get menus => _menus;
  List<dynamic> get orders => _orders;
  List<dynamic> get reports => _reports;

  Future<void> loadInitialData() async {
    _isLoading = true;
    notifyListeners();
    try {
      await Future.wait([
        loadRestaurantProfile(),
        loadOrders('pending'),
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
      final endpoint = status != null ? '${ApiConstants.ownerOrders}?status=$status' : ApiConstants.ownerOrders;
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

  // Combined COD Delivered & Payment Received
  Future<void> deliverCodOrder(int orderId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post('${ApiConstants.ownerOrders}/$orderId/deliver-cod', {});
      if (res['success'] == true) {
        await loadOrders('pending');
        await loadDailyReports();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Deliver Online Order
  Future<void> deliverOnlineOrder(int orderId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post('${ApiConstants.ownerOrders}/$orderId/deliver', {});
      if (res['success'] == true) {
        await loadOrders('pending');
        await loadDailyReports();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Verify UPI Payment
  Future<void> verifyUpiPayment(int orderId, [String? note]) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.ownerOrders}/$orderId/verify-upi',
        {'note': note ?? 'Verified by restaurant owner'},
      );
      if (res['success'] == true) {
        await loadOrders('pending');
        await loadDailyReports();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Cancel Order
  Future<void> cancelOrder(int orderId, String reason) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.ownerOrders}/$orderId/cancel',
        {'reason': reason},
      );
      if (res['success'] == true) {
        await loadOrders('pending');
        await loadDailyReports();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Publish Daily Menu
  Future<void> publishDailyMenu(int menuId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post('${ApiConstants.ownerMenus}/$menuId/publish', {});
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
    int? templateId,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.ownerMenus}/draft',
        {
          'menu_date': menuDate,
          'copy_from_date': copyFromDate,
          'template_id': templateId,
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
}
