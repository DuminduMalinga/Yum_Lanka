import 'dart:math' as math;

import '../../data/models.dart';

/// Straight-line distance in kilometres between two points.
double distanceKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final a = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// The district of the kitchen nearest to the point, or null when no kitchen is within [maxKm]
/// (for example, the phone is outside Sri Lanka).
String? nearestDistrict(Iterable<Restaurant> restaurants, double latitude, double longitude, {double maxKm = 120}) {
  String? best;
  var bestKm = double.infinity;
  for (final r in restaurants) {
    final lat = r.latitude;
    final lon = r.longitude;
    if (lat == null || lon == null || r.district.isEmpty) continue;
    final km = distanceKm(latitude, longitude, lat, lon);
    if (km < bestKm) {
      bestKm = km;
      best = r.district;
    }
  }
  return bestKm <= maxKm ? best : null;
}
