import 'package:flutter/material.dart';
import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';

class AdminProvider extends ChangeNotifier {
  bool _isLoading = false;
  List<dynamic> _restaurants = [];
  Map<String, dynamic>? _stats;

  bool get isLoading => _isLoading;
  List<dynamic> get restaurants => _restaurants;
  Map<String, dynamic>? get stats => _stats;

  Future<void> loadInitialData() async {
    _isLoading = true;
    notifyListeners();
    try {
      await Future.wait([
        loadRestaurants(),
        loadStats(),
      ]);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadRestaurants([String? status]) async {
    try {
      final endpoint = status != null
          ? '${ApiConstants.adminRestaurants}?status=$status'
          : ApiConstants.adminRestaurants;
      final res = await ApiService.get(endpoint);
      if (res['success'] == true) {
        _restaurants = res['data'] ?? [];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadStats() async {
    try {
      final res = await ApiService.get(ApiConstants.adminStats);
      if (res['success'] == true) {
        _stats = res['stats'];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> approveRestaurant(int id, {bool verifyUpi = true}) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.adminRestaurants}/$id/approve',
        {'verify_upi': verifyUpi},
      );
      if (res['success'] == true) {
        await loadRestaurants();
        await loadStats();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateRestaurantStatus(int id, String status) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.adminRestaurants}/$id/status',
        {'status': status},
      );
      if (res['success'] == true) {
        await loadRestaurants();
        await loadStats();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> verifyUpi(int id, String status) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.adminRestaurants}/$id/verify-upi',
        {'status': status},
      );
      if (res['success'] == true) {
        await loadRestaurants();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
