class AppConfig {
  AppConfig._();

  /// When true, map sightings fetched from Firebase remain visible indefinitely
  /// without fading into silhouettes or expiring after 15 minutes.
  static bool keepMapSightingsAlive = true;
}
