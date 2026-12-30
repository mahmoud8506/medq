import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';

/// System A — the one icon-and-button system the whole app is built from.
///
/// Rules this file enforces:
///  * every action is a 40 dp tile on a 44 dp target, 21 dp icon;
///  * a page shows at most three tiles plus one "···" overflow;
///  * exactly one filled button per page, and it is the only solid accent;
///  * card actions are 36 dp tiles in the bottom-right corner of every card;
///  * tabs live on their own row, never beside the page title.

const double kTile = 40;
const double kTileTarget = 44;
const double kTileIcon = 21;
const double kCardTile = 36;
const double kCardIcon = 19;
const double kPrimaryHeight = 52;

/// Opens a chapter from a page that sits on top of the shell as its own route
/// (the book search opened from a chapter, a contents page). The reader is a
/// shell page, so the route is closed first, or the chapter opens underneath
/// it and the tap looks as if it did nothing.
void openTopicFrom(BuildContext context, int id) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  AppState.I.openTopic(id);
}

/// Opens a question from a list that sits on top of the shell as its own
/// route (the questions of a book, the weakest ten, a quiz result). The editor
/// is a shell page, so the route is closed first: without that, the editor
/// opens underneath the list and the tap looks as if it did nothing.
void openQuestionFrom(BuildContext context, int id) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  AppState.I.openQuestion(id);
}

/// "1 question" / "2 questions": a count never reads as a plural when it is one.
String count(int n, String singular, [String? plural]) =>
    '$n ${n == 1 ? singular : (plural ?? '${singular}s')}';

/// [count] for a number that is already written out, such as one with
/// thousands separators.
String countFormatted(String number, int n, String singular, [String? plural]) =>
    '$number ${n == 1 ? singular : (plural ?? '${singular}s')}';

/// The papers a question already sits in, named on the question itself:
/// "in Midterm", "in Midterm · Mock final", or two names and a count when
/// there are more.
String paperMark(List<(int, String, String)> papers) {
  if (papers.isEmpty) return '';
  final names = [for (final p in papers) p.$2];
  if (names.length <= 2) return 'in ${names.join(' · ')}';
  return 'in ${names.take(2).join(' · ')} +${names.length - 2}';
}

/// How a question is framed wherever it is shown. Three states, and one frame
/// per question however many papers hold it - the names are written on the
/// card, not shown by a second colour:
///  * an ordinary question keeps the pale hairline every card has;
///  * one that already sits in an exam or a mock exam wears a copper frame,
///    T.indigoDeep, so it stands out while he scrolls;
///  * one that is picked is tinted with T.indigoSoft - a working state, not a
///    property of the question - and keeps the copper frame when it has one.
({Color border, double width, Color? fill}) questionFrame(
    {required bool inPaper, required bool selected}) {
  return (
    border: inPaper ? T.indigoDeep : (selected ? T.indigo : T.border),
    width: (inPaper || selected) ? 1.6 : 1,
    fill: selected ? T.indigoSoft : null,
  );
}

/// The 40 dp tile look, for menus and buttons that supply their own child.
Widget tileVisual(IconData icon, {bool active = false}) {
  return SizedBox(
    width: kTileTarget,
    height: kTileTarget,
    child: Center(
      child: Container(
        width: kTile,
        height: kTile,
        decoration: BoxDecoration(
          color: active ? T.indigo : T.indigoSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon,
            size: kTileIcon, color: active ? Colors.white : T.indigo),
      ),
    ),
  );
}

/// One secondary action: a soft tile with a single icon.
class ActionTile extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;
  final int badge;

  const ActionTile(this.icon,
      {super.key,
      required this.tooltip,
      this.onTap,
      this.active = false,
      this.badge = 0});

  @override
  Widget build(BuildContext context) {
    final on = active;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: SizedBox(
            width: kTileTarget,
            height: kTileTarget,
            child: Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: kTile,
                    height: kTile,
                    decoration: BoxDecoration(
                      color: on ? T.indigo : T.indigoSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon,
                        size: kTileIcon, color: on ? Colors.white : T.indigo),
                  ),
                  if (badge > 0)
                    Positioned(
                      right: -3,
                      top: -3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 1),
                        constraints: const BoxConstraints(minWidth: 15),
                        decoration: BoxDecoration(
                          color: T.red,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: T.canvas, width: 1.5),
                        ),
                        child: Text('$badge',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                height: 1.3)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One entry of a page's "···" menu.
class PageMenuItem {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  const PageMenuItem(this.label, this.icon, this.onTap, {this.danger = false});
}

/// The "···" tile. Everything that does not fit the three-tile row goes here.
class ActionMenu extends StatelessWidget {
  final List<PageMenuItem> items;
  const ActionMenu(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<int>(
      tooltip: 'More actions',
      position: PopupMenuPosition.under,
      onSelected: (i) => items[i].onTap(),
      itemBuilder: (_) => [
        for (var i = 0; i < items.length; i++)
          PopupMenuItem<int>(
            value: i,
            child: Row(
              children: [
                Icon(items[i].icon,
                    size: 17, color: items[i].danger ? T.red : T.muted),
                const SizedBox(width: 10),
                Text(items[i].label,
                    style: TextStyle(
                        fontSize: 13,
                        color: items[i].danger ? T.red : T.inkSoft)),
              ],
            ),
          ),
      ],
      child: SizedBox(
        width: kTileTarget,
        height: kTileTarget,
        child: Center(
          child: Container(
            width: kTile,
            height: kTile,
            decoration: BoxDecoration(
                color: T.indigoSoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.more_horiz_rounded,
                size: kTileIcon, color: T.indigo),
          ),
        ),
      ),
    );
  }
}

/// The semester selector. Sits first in the action row on every page.
class TermChip extends StatelessWidget {
  const TermChip({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        final current = s.currentTerm;
        final label = current?.name ?? 'No semester';
        return PopupMenuButton<String>(
          tooltip: 'Semester',
          position: PopupMenuPosition.under,
          onSelected: (v) async {
            if (v == 'manage') {
              s.go(13);
            } else if (v.startsWith('term:')) {
              await s.setTerm(int.parse(v.substring(5)));
            }
          },
          itemBuilder: (_) => [
            for (final t in s.terms)
              PopupMenuItem<String>(
                value: 'term:${t.id}',
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        t.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: t.id == current?.id ? T.indigo : T.inkSoft,
                          fontWeight: t.id == current?.id
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (t.id == current?.id)
                      Icon(Icons.check, size: 16, color: T.indigo),
                  ],
                ),
              ),
            const PopupMenuDivider(),
            PopupMenuItem<String>(
              value: 'manage',
              child: Row(
                children: [
                  Icon(Icons.tune, size: 17, color: T.muted),
                  const SizedBox(width: 10),
                  Text('Manage semesters',
                      style: TextStyle(fontSize: 13, color: T.inkSoft)),
                ],
              ),
            ),
          ],
          child: Container(
            height: 28,
            constraints: const BoxConstraints(maxWidth: 190),
            padding: const EdgeInsets.only(left: 12, right: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: T.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: T.indigoDeep)),
                ),
                const SizedBox(width: 2),
                Icon(Icons.keyboard_arrow_down_rounded,
                    size: 16, color: T.indigo),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Tabs on their own row: 13 / w600, a 2.4 dp underline on the active one.
class TabRow extends StatelessWidget {
  final List<String> tabs;
  final int index;
  final ValueChanged<int>? onChanged;
  const TabRow(
      {super.key, required this.tabs, required this.index, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Padding(
              padding: EdgeInsets.only(right: i == tabs.length - 1 ? 0 : 24),
              child: InkWell(
                onTap: onChanged == null ? null : () => onChanged!(i),
                child: Container(
                  padding: const EdgeInsets.only(top: 8, bottom: 7),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                          color: i == index ? T.indigo : Colors.transparent,
                          width: 2.4),
                    ),
                  ),
                  child: Text(
                    tabs[i],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: i == index ? T.indigo : T.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The single filled button a page is allowed. Full width, 52 dp, radius 14.
class PrimaryAction extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  const PrimaryAction({super.key, required this.label, this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return SizedBox(
      height: kPrimaryHeight,
      child: Material(
        color: enabled ? T.indigo : T.faint,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 19, color: Colors.white),
                const SizedBox(width: 8),
              ],
              // A long label shrinks to the width the bar leaves it instead
              // of running past the button's edge and being cut off, so every
              // page with this bar reads whole on a narrow screen.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: Text(label,
                      maxLines: 1,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.1)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pins a page's single primary action above the tab bar, over the content.
class PrimaryBar extends StatelessWidget {
  final Widget child;
  const PrimaryBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      decoration: BoxDecoration(
        color: T.canvas,
        border: Border(top: BorderSide(color: T.borderSoft)),
      ),
      child: SafeArea(top: false, child: child),
    );
  }
}

/// One card action: 36 dp tile, 19 dp icon, always bottom-right of the card.
class CardAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool danger;
  const CardAction(this.icon,
      {super.key, required this.tooltip, this.onTap, this.danger = false});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: InkResponse(
          onTap: onTap,
          radius: 20,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: kCardTile,
                height: kCardTile,
                decoration: BoxDecoration(
                  color: danger ? T.redSoft : T.indigoSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon,
                    size: kCardIcon, color: danger ? T.red : T.indigo),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bottom-right action row shared by every card that has actions.
class CardActionRow extends StatelessWidget {
  final List<Widget> children;
  const CardActionRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: children);
  }
}

/// The one save bar every editor ends with: Cancel on the left, the page's
/// single filled action on the right.
class EditorSaveBar extends StatelessWidget {
  final String saveLabel;
  final VoidCallback? onSave;
  final VoidCallback? onCancel;
  final String cancelLabel;
  final bool busy;

  /// Icon-sized actions that sit beside the save button, such as the question
  /// editor's preview.
  final List<Widget> extraActions;

  const EditorSaveBar({
    super.key,
    required this.saveLabel,
    this.onSave,
    this.onCancel,
    this.cancelLabel = 'Cancel',
    this.busy = false,
    this.extraActions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return PrimaryBar(
      child: Row(
        children: [
          if (onCancel != null) ...[
            Expanded(
              flex: 2,
              child: SizedBox(
                height: kPrimaryHeight,
                child: TextButton(
                  onPressed: onCancel,
                  child: Text(cancelLabel, style: TextStyle(fontSize: 14, color: T.muted)),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          for (final action in extraActions) ...[action, const SizedBox(width: 8)],
          Expanded(
            flex: 5,
            child: PrimaryAction(
              label: busy ? 'Saving...' : saveLabel,
              icon: Icons.check_rounded,
              onTap: busy ? null : onSave,
            ),
          ),
        ],
      ),
    );
  }
}
