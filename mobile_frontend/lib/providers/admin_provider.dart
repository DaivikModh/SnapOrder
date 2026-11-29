import 'package:flutter/material.dart';
import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';

int _toInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  return int.tryParse(v.toString()) ?? 0;
}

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

  Future<void> approveRestaurant(dynamic id, {bool verifyUpi = true}) async {
    final parsedId = _toInt(id);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.adminRestaurants}/$parsedId/approve',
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

  Future<void> updateRestaurantStatus(dynamic id, String status) async {
    final parsedId = _toInt(id);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.adminRestaurants}/$parsedId/status',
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

  Future<void> verifyUpi(dynamic id, String status) async {
    final parsedId = _toInt(id);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        '${ApiConstants.adminRestaurants}/$parsedId/verify-upi',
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
