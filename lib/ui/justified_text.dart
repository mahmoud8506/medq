import 'package:flutter/material.dart';

/// A paragraph set justified, with a limit on how far a line may be stretched.
///
/// Flutter's own justification fills every line to the right edge, so a line
/// that has to make room for a long word opens gaps that read as holes. Here
/// the paragraph is laid out line by line: a line is justified only while the
/// extra space per gap stays under [maxGapSpaces] spaces; a line that would
/// have to stretch further is set at its natural width instead, so the right
/// edge of that one line falls short rather than the words flying apart. The
/// last line of a paragraph is never stretched.
class JustifiedText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double maxGapSpaces;
  final Color? color;

  const JustifiedText(
    this.text, {
    super.key,
    required this.style,
    this.maxGapSpaces = 2,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final dir = Directionality.of(context);
    return LayoutBuilder(builder: (c, box) {
      final width = box.maxWidth;
      if (width <= 0 || width.isInfinite || text.trim().isEmpty) {
        return Text(text, style: style, textAlign: TextAlign.justify);
      }
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: dir,
      )..layout(maxWidth: width);
      final metrics = painter.computeLineMetrics();
      final spaceWidth = (TextPainter(
                  text: TextSpan(text: ' ', style: style),
                  textDirection: dir)
                ..layout())
            .width;

      final lines = <Widget>[];
      var start = 0;
      var top = 0.0;
      for (var i = 0; i < metrics.length; i++) {
        final m = metrics[i];
        final probe = Offset(width - 0.5, top + m.height / 2);
        var end = painter.getPositionForOffset(probe).offset;
        if (end <= start) end = text.length;
        if (i == metrics.length - 1) end = text.length;
        final lineText = text.substring(start, end);
        start = end;
        top += m.height;

        final words = lineText
            .trim()
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();
        if (words.isEmpty) continue;
        final natural = (TextPainter(
                    text: TextSpan(text: words.join(' '), style: style),
                    textDirection: dir)
                  ..layout())
            .width;
        final gaps = words.length - 1;
        final last = i == metrics.length - 1;
        final extra = gaps > 0 ? (width - natural) / gaps : 0.0;
        // Never stretch the closing line, a one-word line, or a line that
        // would need more than the allowed gap to reach the margin.
        if (last || gaps == 0 || extra > spaceWidth * maxGapSpaces) {
          lines.add(SizedBox(
            width: double.infinity,
            child: Text(words.join(' '), style: style),
          ));
        } else {
          lines.add(Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              for (var k = 0; k < words.length; k++) ...[
                Text(words[k], style: style),
                if (k < words.length - 1)
                  SizedBox(width: spaceWidth + extra),
              ],
            ],
          ));
        }
      }
      return SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: lines,
        ),
      );
    });
  }
}
