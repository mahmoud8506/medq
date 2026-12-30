import 'package:flutter/widgets.dart';

/// One button a page wants in the bar at the top of a wide screen.
///
/// The page's own header row steps aside there and the bar carries its
/// buttons, so the path and the buttons sit on one line and the page starts
/// right under it.
class PageBarAction {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;
  final int badge;

  const PageBarAction({
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.active = false,
    this.badge = 0,
  });

  /// Two of these are the same button when they look the same and are enabled
  /// or disabled together. The callback is not compared: a page builds a new
  /// closure every time, and comparing those would register on every frame.
  bool sameAs(PageBarAction o) =>
      icon.codePoint == o.icon.codePoint &&
      tooltip == o.tooltip &&
      active == o.active &&
      badge == o.badge &&
      (onTap != null) == (o.onTap != null);
}

/// What the page on screen wants in the bar. The page writes it and the shell
/// reads it; one frame later, the same way the page title travels.
final ValueNotifier<List<PageBarAction>> pageBarActions =
    ValueNotifier<List<PageBarAction>>(const []);

bool samePageBarActions(List<PageBarAction> a, List<PageBarAction> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!a[i].sameAs(b[i])) return false;
  }
  return true;
}
