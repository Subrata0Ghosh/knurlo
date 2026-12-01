/// Centralized brand & product identity configuration for Knurlo.
///
/// Changing [appName] or [tagline] here updates visible in-app branding across
/// Flutter screens without touching package identifiers, MethodChannels, or
/// persisted preference keys.
class AppBranding {
  const AppBranding._();

  static const String appName = 'Knurlo';
  static const String tagline = 'Pocket Utility Studio';
  static const String designSystemName = 'Knurlo Studio Instrument';
  static const String version = '1.0.0';

  static const String shortDescription =
      'A tactile pocket utility studio combining virtual hardware keys, '
      'payment-safe overlay privacy, short-video limits, site & app blockers, '
      'wallpaper automation, and focus timers — running 100% on-device.';

  static const String namingVerificationNote =
      'Researched across Google Play, GitHub, and web search with no exact active '
      'Android/GitHub software conflicts surfaced; formal Class 9 & Class 42 trademark '
      'clearance requires legal screening on IP India / regional registries.';
}
