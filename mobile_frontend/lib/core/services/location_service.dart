import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

enum LocationPermissionState {
  notDetermined,
  granted,
  denied,
  permanentlyDenied,
  serviceDisabled,
}

class UserLocation {
  final double latitude;
  final double longitude;
  final String? addressSnapshot;

  const UserLocation({
    required this.latitude,
    required this.longitude,
    this.addressSnapshot,
  });
}

class LocationService {
  static LocationService _instance = LocationService._internal();
  static LocationService get instance => _instance;

  static set instance(LocationService customInstance) {
    _instance = customInstance;
  }

  LocationService._internal();
  LocationService();

  static const String _prefKeyPermission = 'snaporder_location_permission';
  static const String _prefKeyLat = 'snaporder_user_lat';
  static const String _prefKeyLng = 'snaporder_user_lng';

  LocationPermissionState _currentState = LocationPermissionState.notDetermined;
  UserLocation? _currentLocation;

  LocationPermissionState get currentState => _currentState;
  UserLocation? get currentLocation => _currentLocation;

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedState = prefs.getString(_prefKeyPermission);
      if (savedState != null) {
        _currentState = LocationPermissionState.values.firstWhere(
          (e) => e.name == savedState,
          orElse: () => LocationPermissionState.notDetermined,
        );
      }
      final lat = prefs.getDouble(_prefKeyLat);
      final lng = prefs.getDouble(_prefKeyLng);
      if (lat != null && lng != null) {
        _currentLocation = UserLocation(latitude: lat, longitude: lng);
      }
    } catch (_) {}
  }

  Future<LocationPermissionState> checkPermission() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedState = prefs.getString(_prefKeyPermission);
      if (savedState != null) {
        _currentState = LocationPermissionState.values.firstWhere(
          (e) => e.name == savedState,
          orElse: () => LocationPermissionState.notDetermined,
        );
      }
    } catch (_) {}
    return _currentState;
  }

  Future<LocationPermissionState> requestPermission({bool simulateDenial = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (simulateDenial) {
        _currentState = LocationPermissionState.denied;
        await prefs.setString(_prefKeyPermission, _currentState.name);
        return _currentState;
      }

      // If already permanently denied, don't re-prompt without settings
      if (_currentState == LocationPermissionState.permanentlyDenied) {
        return _currentState;
      }

      // User grants location permission
      _currentState = LocationPermissionState.granted;
      await prefs.setString(_prefKeyPermission, _currentState.name);

      // Default Ahmedabad coordinates for customer location
      const defaultLat = 23.0225;
      const defaultLng = 72.5714;
      _currentLocation = const UserLocation(
        latitude: defaultLat,
        longitude: defaultLng,
        addressSnapshot: 'Navrangpura, Ahmedabad',
      );
      await prefs.setDouble(_prefKeyLat, defaultLat);
      await prefs.setDouble(_prefKeyLng, defaultLng);

      return _currentState;
    } catch (_) {
      _currentState = LocationPermissionState.denied;
      return _currentState;
    }
  }

  Future<void> setPermissionState(LocationPermissionState state) async {
    _currentState = state;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeyPermission, state.name);
      if (state != LocationPermissionState.granted) {
        _currentLocation = null;
        await prefs.remove(_prefKeyLat);
        await prefs.remove(_prefKeyLng);
      }
    } catch (_) {}
  }

  Future<UserLocation?> getCurrentLocation() async {
    if (_currentState != LocationPermissionState.granted) {
      return null;
    }
    if (_currentLocation != null) {
      return _currentLocation;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble(_prefKeyLat) ?? 23.0225;
      final lng = prefs.getDouble(_prefKeyLng) ?? 72.5714;
      _currentLocation = UserLocation(latitude: lat, longitude: lng);
      return _currentLocation;
    } catch (_) {
      return null;
    }
  }

  Future<bool> openAppSettings() async {
    try {
      final uri = Uri.parse('app-settings:');
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri);
      }
    } catch (_) {}
    return false;
  }
}
