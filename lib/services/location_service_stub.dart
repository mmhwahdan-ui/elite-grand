import 'location_service.dart';

String getPlatformNetworkType() => 'unknown';

Future<GeoLocationResult?> getPlatformLocation({
  double maxAccuracyMeters = GeoLocationResult.maxAllowedPreciseAccuracyMeters,
}) async {
  return null;
}

void openPlatformMap(String url) {}
