import 'package:geolocator/geolocator.dart';

enum LocationStatus {
  /// A position was found.
  ok,

  /// The user said no to the permission prompt.
  denied,

  /// The user said no and asked not to be asked again; only phone settings can change it.
  deniedForever,

  /// Location is switched off on the phone.
  serviceOff,

  /// No position in time, or another failure.
  failed,
}

class LocationResult {
  const LocationResult(this.status, {this.latitude, this.longitude});
  final LocationStatus status;
  final double? latitude;
  final double? longitude;
}

/// Asks for permission (when needed) and reads the position once. It never keeps tracking.
abstract class LocationService {
  Future<LocationResult> locate();

  /// Opens the phone's settings for this app, for someone who chose "don't ask again".
  Future<void> openSettings();
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<LocationResult> locate() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.deniedForever) return const LocationResult(LocationStatus.deniedForever);
      if (permission == LocationPermission.denied) return const LocationResult(LocationStatus.denied);
      if (!await Geolocator.isLocationServiceEnabled()) return const LocationResult(LocationStatus.serviceOff);
      // Roughly town level is enough to pick a district, and it is quicker and kinder to the battery.
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
      );
      return LocationResult(LocationStatus.ok, latitude: p.latitude, longitude: p.longitude);
    } catch (_) {
      return const LocationResult(LocationStatus.failed);
    }
  }

  @override
  Future<void> openSettings() async {
    await Geolocator.openAppSettings();
  }
}
