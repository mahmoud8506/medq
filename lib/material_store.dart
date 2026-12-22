/// Where a material file lands on this device: a real folder on Android and
/// on desktop, browser storage on the web build.
export 'material_store_io.dart' if (dart.library.html) 'material_store_web.dart';
