/// The build MedQ says it is, written into every crash report so a file read
/// weeks later still names the build it came from.
///
/// Kept in step with `version:` in pubspec.yaml by hand, and checked with it in
/// the release workflow: the two must never drift.
const String appVersion = '0.3.28+40';
