import 'package:flutter/material.dart';

import '../theme.dart';

/// The one dialog frame the app uses, so every modal reads the same way:
/// a title, an optional strip of choices at the top, the fields below it, and
/// a Cancel / Save bar at the foot with Save as the primary action.
///
/// It only draws the frame. Each caller keeps its own fields and its own save,
/// so moving a dialog onto this frame never changes what it does.
class MedqDialog extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// Choices that belong above the fields: day chips, a type strip, and so on.
  final List<Widget> choices;

  /// The fields, exactly as the dialog had them.
  final Widget child;

  final String saveLabel;
  final String cancelLabel;
  final VoidCallback? onSave;
  final VoidCallback? onCancel;
  final bool busy;

  /// One more action beside Cancel and Save, such as "Add a picture" in the
  /// chapter text editor.
  final Widget? extraAction;

  /// Save is the primary action; a dialog that only reports something passes
  /// no [onSave] and gets a single full-width close button instead.
  const MedqDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.choices = const [],
    required this.child,
    this.saveLabel = 'Save',
    this.cancelLabel = 'Cancel',
    this.onSave,
    this.onCancel,
    this.busy = false,
    this.extraAction,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      backgroundColor: T.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(context),
            if (choices.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
                child: SizedBox(
                  width: double.infinity,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < choices.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          choices[i],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                child: child,
              ),
            ),
            _footer(context),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 8, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: T.ink, height: 1.25)),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: TextStyle(fontSize: 11.5, color: T.muted, height: 1.45)),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close',
            visualDensity: VisualDensity.compact,
            onPressed: onCancel ?? () => Navigator.pop(context),
            icon: Icon(Icons.close, size: 18, color: T.muted),
          ),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context) {
    final save = onSave;
    if (save == null) {
      return Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: T.border)),
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: SizedBox(
          width: double.infinity,
          height: 44,
          child: FilledButton(
            onPressed: onCancel ?? () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              backgroundColor: T.indigo,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11)),
            ),
            child: _label(cancelLabel),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: T.border)),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
      child: LayoutBuilder(builder: (context, c) {
        final buttons = Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed:
                      busy ? null : (onCancel ?? () => Navigator.pop(context)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: T.inkSoft,
                    side: BorderSide(color: T.border),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11)),
                  ),
                  child: _label(cancelLabel, colour: T.inkSoft),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: busy ? null : save,
                  style: FilledButton.styleFrom(
                    backgroundColor: T.indigo,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11)),
                  ),
                  child: _label(busy ? 'Saving...' : saveLabel),
                ),
              ),
            ),
          ],
        );
        // A third action beside two buttons squeezes the labels until one of
        // them breaks mid-word on a narrow phone, so it gets its own row.
        final extra = extraAction;
        if (extra == null || c.maxWidth >= 400) {
          return extra == null
              ? buttons
              : Row(children: [
                  extra,
                  const SizedBox(width: 8),
                  Expanded(child: buttons),
                ]);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: 40, child: Center(child: extra)),
            const SizedBox(height: 6),
            buttons,
          ],
        );
      }),
    );
  }

  /// A button label that never wraps and never breaks a word.
  Widget _label(String text, {Color? colour}) {
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: colour),
    );
  }
}

/// The same frame as [MedqDialog], for every dialog that was written as a plain
/// AlertDialog: a serif title, a scrolling body, and a Cancel / primary bar at
/// the foot.
///
/// It only draws the frame. Fields, labels and what each button does stay
/// exactly as the caller wrote them, so moving a dialog onto this frame never
/// changes its behaviour.
class MedqAlertDialog extends StatelessWidget {
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final bool scrollable;
  final EdgeInsets? insetPadding;
  final EdgeInsetsGeometry? contentPadding;
  final EdgeInsetsGeometry? titlePadding;
  final EdgeInsetsGeometry? actionsPadding;
  final ShapeBorder? shape;
  final Color? backgroundColor;
  final MainAxisAlignment? actionsAlignment;
  final VerticalDirection? actionsOverflowDirection;
  final double? actionsOverflowButtonSpacing;
  final Clip? clipBehavior;
  final String? semanticLabel;
  final double? elevation;

  const MedqAlertDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.scrollable = false,
    this.insetPadding,
    this.contentPadding,
    this.titlePadding,
    this.actionsPadding,
    this.shape,
    this.backgroundColor,
    this.actionsAlignment,
    this.actionsOverflowDirection,
    this.actionsOverflowButtonSpacing,
    this.clipBehavior,
    this.semanticLabel,
    this.elevation,
  });

  Widget _styled(BuildContext context, bool primary, Widget child) {
    return Theme(
      data: Theme.of(context).copyWith(
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            backgroundColor: primary ? T.indigo : Colors.transparent,
            foregroundColor: primary ? Colors.white : T.inkSoft,
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final acts = actions ?? const <Widget>[];
    return Dialog(
      insetPadding: insetPadding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      backgroundColor: backgroundColor ?? T.card,
      surfaceTintColor: Colors.transparent,
      clipBehavior: clipBehavior ?? Clip.none,
      shape: shape ?? RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: titlePadding ?? const EdgeInsets.fromLTRB(18, 18, 18, 0),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                      fontFamily: 'Georgia',
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                      color: T.ink,
                      height: 1.2),
                  child: title!,
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: contentPadding ?? const EdgeInsets.fromLTRB(18, 12, 18, 6),
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.45),
                  child: content ?? const SizedBox.shrink(),
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: T.borderSoft))),
              padding: actionsPadding ?? const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < acts.length; i++)
                    _styled(context, i == acts.length - 1, acts[i]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
