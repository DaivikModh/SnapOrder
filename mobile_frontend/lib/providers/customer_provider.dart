import 'package:flutter/material.dart';
import '../core/constants/api_constants.dart';
import '../core/services/api_service.dart';
import '../core/services/location_service.dart';

/// Safely converts a dynamic JSON value to int.
/// Handles both String ("1") and int (1) forms that PostgreSQL JSON returns.
int _toInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  return int.tryParse(v.toString()) ?? 0;
}

class CustomerProvider extends ChangeNotifier {
  bool _isLoading = false;
  Map<String, dynamic>? _linkedRestaurant;
  List<dynamic> _approvedRestaurants = [];
  Map<String, dynamic>? _todayMenu;
  String? _menuMessage;
  List<dynamic> _todayMenus = []; // all published menus for today (Feature 4)
  List<dynamic> _addresses = [];
  List<dynamic> _orders = [];

  // Location state (Change 3 Feature 2)
  LocationPermissionState _locationState = LocationPermissionState.notDetermined;
  UserLocation? _userLocation;

  // Cart state
  final List<Map<String, dynamic>> _cartThalis = [];
  final Map<int, int> _cartAddons = {}; // food_item_id -> quantity
  final Map<int, Map<String, dynamic>> _addonDetails = {};

  bool get isLoading => _isLoading;
  Map<String, dynamic>? get linkedRestaurant => _linkedRestaurant;
  List<dynamic> get approvedRestaurants => _approvedRestaurants;
  Map<String, dynamic>? get todayMenu => _todayMenu;
  List<dynamic> get todayMenus => _todayMenus;
  String? get menuMessage => _menuMessage;
  List<dynamic> get addresses => _addresses;
  List<dynamic> get orders => _orders;
  List<dynamic> get activeOrders =>
      _orders.where((o) => o['order_status'] == 'pending').toList();
  Map<String, dynamic>? get latestActiveOrder =>
      activeOrders.isNotEmpty ? (activeOrders.first as Map<String, dynamic>) : null;
  bool get hasActiveOrder => activeOrders.isNotEmpty;
  LocationPermissionState get locationState => _locationState;
  bool get isLocationEnabled => _locationState == LocationPermissionState.granted;
  UserLocation? get userLocation => _userLocation;

  List<Map<String, dynamic>> get cartThalis => _cartThalis;
  Map<int, int> get cartAddons => _cartAddons;

  int get cartCount {
    int total = 0;
    for (var t in _cartThalis) {
      total += _toInt(t['quantity'] == 0 ? 1 : t['quantity']);
    }
    _cartAddons.forEach((k, v) => total += v);
    return total;
  }

  double get cartSubtotal {
    double total = 0;
    for (var t in _cartThalis) {
      final basePrice = double.tryParse('${t['item']['price']}') ?? 0;
      double adj = 0;
      if (t['adjustments'] != null) {
        for (var a in (t['adjustments'] as List)) {
          adj += (double.tryParse('${a['amount']}') ?? 0);
        }
      }
      final unitPrice = (basePrice + adj).clamp(0.0, 99999.0);
      final qty = _toInt(t['quantity']) == 0 ? 1 : _toInt(t['quantity']);
      total += unitPrice * qty;
    }

    _cartAddons.forEach((id, qty) {
      final item = _addonDetails[id];
      if (item != null) {
        final price = double.tryParse('${item['price']}') ?? 0;
        total += price * qty;
      }
    });

    return total;
  }

  Future<void> loadInitialData() async {
    _isLoading = true;
    notifyListeners();
    try {
      await refreshLocationState();
      if (_locationState == LocationPermissionState.notDetermined) {
        await requestLocationPermission();
      }
      await Future.wait([
        loadLinkedRestaurant(),
        loadApprovedRestaurants(),
        loadAddresses(),
        loadOrders(),
      ]);
      if (_linkedRestaurant != null) {
        await loadTodayMenu();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshLocationState() async {
    try {
      _locationState = await LocationService.instance.checkPermission();
      if (_locationState == LocationPermissionState.granted) {
        _userLocation = await LocationService.instance.getCurrentLocation();
      } else {
        _userLocation = null;
      }
    } catch (_) {
      _locationState = LocationPermissionState.denied;
      _userLocation = null;
    }
    notifyListeners();
  }

  Future<LocationPermissionState> requestLocationPermission({bool simulateDenial = false}) async {
    try {
      _locationState = await LocationService.instance.requestPermission(simulateDenial: simulateDenial);
      if (_locationState == LocationPermissionState.granted) {
        _userLocation = await LocationService.instance.getCurrentLocation();
        await loadApprovedRestaurants();
      } else {
        _userLocation = null;
      }
    } catch (_) {
      _locationState = LocationPermissionState.denied;
      _userLocation = null;
    }
    notifyListeners();
    return _locationState;
  }

  Future<void> setLocationPermissionState(LocationPermissionState state) async {
    await LocationService.instance.setPermissionState(state);
    await refreshLocationState();
    await loadApprovedRestaurants();
  }

  Future<bool> openLocationSettings() async {
    return await LocationService.instance.openAppSettings();
  }

  Future<void> loadLinkedRestaurant() async {
    try {
      final res = await ApiService.get(ApiConstants.customerRestaurant);
      if (res['success'] == true) {
        _linkedRestaurant = res['restaurant'];
      }
    } catch (_) {}
  }

  Future<void> loadApprovedRestaurants() async {
    try {
      String endpoint = ApiConstants.customerApprovedRestaurants;
      if (_userLocation != null) {
        endpoint += '?latitude=${_userLocation!.latitude}&longitude=${_userLocation!.longitude}';
      }
      final res = await ApiService.get(endpoint);
      if (res['success'] == true) {
        _approvedRestaurants = res['restaurants'] ?? [];
      }
    } catch (_) {
      // In case of error with coordinates query, fallback to clean endpoint without coordinates
      try {
        final resFallback = await ApiService.get(ApiConstants.customerApprovedRestaurants);
        if (resFallback['success'] == true) {
          _approvedRestaurants = resFallback['restaurants'] ?? [];
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> linkRestaurant(dynamic restaurantId) async {
    final id = _toInt(restaurantId);
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.post(
        ApiConstants.customerLinkRestaurant,
        {'restaurant_id': id},
      );
      if (res['success'] == true) {
        clearCart();
        await loadLinkedRestaurant();
        await loadTodayMenu();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadTodayMenu() async {
    try {
      final res = await ApiService.get(ApiConstants.customerTodayMenu);
      if (res['success'] == true) {
        _todayMenu = res['menu'];
        _menuMessage = res['message'];
        _todayMenus = res['menus'] as List<dynamic>? ?? [];
        // Cache addon details
        if (_todayMenu?['addons'] != null) {
          for (var a in _todayMenu!['addons']) {
            final id = _toInt(a['id']);
            _addonDetails[id] = a;
          }
        }
      } else {
        _todayMenu = null;
        _todayMenus = [];
        _menuMessage = res['message'];
      }
    } catch (e) {
      _menuMessage = e.toString().replaceAll('Exception: ', '');
    }
    notifyListeners();
  }

  Future<void> loadAddresses() async {
    try {
      final res = await ApiService.get(ApiConstants.customerAddresses);
      if (res['success'] == true) {
        _addresses = res['addresses'] ?? [];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> addAddress({
    required String recipientName,
    required String phone,
    required String addressLine,
    String? landmark,
    bool isDefault = false,
  }) async {
    final res = await ApiService.post(
      ApiConstants.customerAddresses,
      {
        'recipient_name': recipientName,
        'phone': phone,
        'address_line': addressLine,
        'landmark': landmark,
        'is_default': isDefault,
      },
    );
    if (res['success'] == true) {
      await loadAddresses();
    }
  }

  Future<void> updateAddress({
    required dynamic id,
    required String recipientName,
    required String phone,
    required String addressLine,
    String? landmark,
    String? label,
    bool? isDefault,
  }) async {
    final res = await ApiService.put(
      '${ApiConstants.customerAddresses}/$id',
      {
        'recipient_name': recipientName,
        'phone': phone,
        'address_line': addressLine,
        'landmark': landmark,
        if (label != null) 'label': label,
        if (isDefault != null) 'is_default': isDefault,
      },
    );
    if (res['success'] == true) {
      await loadAddresses();
    }
  }

  Future<void> deleteAddress(dynamic id) async {
    final res = await ApiService.delete('${ApiConstants.customerAddresses}/$id');
    if (res['success'] == true) {
      await loadAddresses();
    }
  }

  // Cart operations
  void addThaliToCart(Map<String, dynamic> item, {List<Map<String, dynamic>>? adjustments}) {
    _cartThalis.add({
      'item': item,
      'quantity': 1,
      'adjustments': adjustments ?? [],
    });
    notifyListeners();
  }

  void removeThaliFromCart(int index) {
    if (index >= 0 && index < _cartThalis.length) {
      _cartThalis.removeAt(index);
      notifyListeners();
    }
  }

  void updateThaliQuantity(int index, int delta) {
    if (index >= 0 && index < _cartThalis.length) {
      final current = _toInt(_cartThalis[index]['quantity']);
      final next = current + delta;
      if (next <= 0) {
        _cartThalis.removeAt(index);
      } else {
        _cartThalis[index]['quantity'] = next;
      }
      notifyListeners();
    }
  }

  void setAddonQuantity(Map<String, dynamic> item, int quantity) {
    final id = _toInt(item['id']);
    _addonDetails[id] = item;
    if (quantity <= 0) {
      _cartAddons.remove(id);
    } else {
      _cartAddons[id] = quantity;
    }
    notifyListeners();
  }

  void clearCart() {
    _cartThalis.clear();
    _cartAddons.clear();
    notifyListeners();
  }

  // Place Order
  Future<Map<String, dynamic>> placeOrder({
    required Map<String, dynamic> deliveryAddress,
    required String paymentMethod,
    String? deliveryInstructions,
    String? transactionRef,
    double? orderLat,
    double? orderLng,
    String? locationSource,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final formattedItems = _cartThalis.map((t) {
        return {
          'daily_menu_item_id': t['item']['id'],
          'quantity': t['quantity'] ?? 1,
          'adjustments': t['adjustments'] ?? [],
        };
      }).toList();

      final formattedAddons = _cartAddons.entries.map((e) {
        return {
          'food_item_id': e.key,
          'quantity': e.value,
        };
      }).toList();

      final res = await ApiService.post(
        ApiConstants.customerOrders,
        {
          'items': formattedItems,
          'addons': formattedAddons,
          'delivery_address': deliveryAddress,
          'payment_method': paymentMethod,
          'delivery_instructions': deliveryInstructions,
          if (transactionRef != null && transactionRef.trim().isNotEmpty)
            'transaction_ref': transactionRef.trim(),
          if (orderLat != null) 'order_lat': orderLat,
          if (orderLng != null) 'order_lng': orderLng,
          if (locationSource != null) 'location_source': locationSource,
        },
      );

      if (res['success'] == true) {
        clearCart();
        await loadOrders();
        return res;
      } else {
        throw Exception(res['message'] ?? 'Failed to place order');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadOrders() async {
    try {
      final res = await ApiService.get(ApiConstants.customerOrders);
      if (res['success'] == true) {
        _orders = res['orders'] ?? [];
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<Map<String, dynamic>> confirmUpiPayment(dynamic orderId, {String? transactionRef}) async {
    final res = await ApiService.post(
      '${ApiConstants.customerOrders}/$orderId/verify-payment',
      {
        if (transactionRef != null && transactionRef.trim().isNotEmpty)
          'transaction_ref': transactionRef.trim(),
      },
    );
    await loadOrders();
    return res;
  }
}
