/// Centralized brand & product identity configuration for the application.
///
/// Changing [appName] or [tagline] here updates visible in-app branding across
/// Flutter screens without touching package identifiers, MethodChannels, or
/// persisted preference keys.
class AppBranding {
  const AppBranding._();

  static const String appName = 'Azovyn';
  static const String tagline = 'One app. More control.';
  static const String designSystemName = 'Midnight Aurora';
  static const String version = '1.0.0';

  static const String shortDescription =
      'One app combining virtual hardware keys, payment-mode overlay privacy, '
      'all-app short-video guard, website & app blockers, smart modes, '
      'auto wallpaper, and digital wellbeing — running 100% locally on-device.';

  static const String namingVerificationNote =
      'Researched across Google Play, GitHub, domains, and Indian trademark '
      'queries; formal trademark clearance requires counsel verification on IP India.';
}
