import 'package:flutter/material.dart';

import '../book_layout.dart';
import '../db/dao.dart';
import '../last_read.dart';
import '../models.dart';
import '../theme.dart';
import 'widgets.dart';

/// Alternative designs for the chapter reading page, drawn from the same real
/// chapter text the reader shows, so a layout can be chosen by looking at it.
class ChapterShowcasePage extends StatefulWidget {
  final int variant;

  const ChapterShowcasePage({super.key, required this.variant});

  @override
  State<ChapterShowcasePage> createState() => _ChapterShowcasePageState();
}

class _ChapterShowcasePageState extends State<ChapterShowcasePage> {
  bool loading = true;
  Module? book;
  Topic? chapter;
  int index = 0;
  int total = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mods = await Dao.modules_();
    final mod = mods.firstOrNull;
    var list = <Topic>[];
    if (mod != null) list = await Dao.topics(mod.id);
    final here = mod == null ? null : await LastRead.get(mod.id);
    var i = list.indexWhere((t) => t.id == here);
    if (i < 0) i = list.isEmpty ? 0 : 0;
    if (!mounted) return;
    setState(() {
      book = mod;
      index = i;
      total = list.length;
      chapter = list.isEmpty ? null : list[i];
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
          backgroundColor: T.canvas,
          body: const Center(child: CircularProgressIndicator()));
    }
    final blocks = parseBlocks(chapter?.body ?? '');
    return Scaffold(
      backgroundColor: T.canvas,
      body: SafeArea(
        bottom: false,
        child: widget.variant == 3
            ? _Magazine(
                book: book?.name ?? '',
                title: chapter?.name ?? '',
                number: index + 1,
                of: total,
                blocks: blocks)
            : _Editorial(
                book: book?.name ?? '',
                title: chapter?.name ?? '',
                number: index + 1,
                of: total,
                blocks: blocks),
      ),
    );
  }
}

class Blk {
  final String kind; // head, para, item, quote
  final String text;
  const Blk(this.kind, this.text);
}

List<Blk> parseBlocks(String body) {
  final out = <Blk>[];
  for (final raw in body.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final clean = line
        .replaceAll(RegExp(r'\*\*|__|==|\^[cr]'), '')
        .replaceAll(RegExp(r'\[/?[a-zA-Z]+\]'), '')
        .trim();
    if (clean.isEmpty) continue;
    if (clean.startsWith('### ')) {
      out.add(Blk('head', clean.substring(4)));
    } else if (clean.startsWith('## ')) {
      out.add(Blk('head', clean.substring(3)));
    } else if (clean.startsWith('# ')) {
      out.add(Blk('head', clean.substring(2)));
    } else if (RegExp(r'^\d+[.)]\s').hasMatch(clean)) {
      out.add(Blk('item', clean));
    } else if (clean.startsWith('- ') || clean.startsWith('* ')) {
      out.add(Blk('item', '•  ${clean.substring(2)}'));
    } else {
      out.add(Blk('para', clean));
    }
  }
  return out;
}

Widget _readerBar(String textSize) {
  Widget cell(IconData i, String label) => Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 19, color: T.muted),
          const SizedBox(height: 3),
          Text(label,
              style: TextStyle(fontSize: 10, height: 1.2, color: T.muted)),
        ]),
      );
  return Container(
    padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
    decoration: BoxDecoration(
        color: T.card,
        border: Border(top: BorderSide(color: T.border))),
    child: Row(children: [
      cell(Icons.list_rounded, 'Contents'),
      cell(Icons.bookmark_border_rounded, 'Bookmark'),
      cell(Icons.text_fields_rounded, textSize),
      cell(Icons.nightlight_round, 'Night'),
    ]),
  );
}

/// 2. An editorial page: a copper band carries the chapter number and title,
/// the text opens with a raised cap, and the section numbers sit in the margin.
class _Editorial extends StatelessWidget {
  final String book;
  final String title;
  final int number;
  final int of;
  final List<Blk> blocks;

  const _Editorial(
      {required this.book,
      required this.title,
      required this.number,
      required this.of,
      required this.blocks});

  @override
  Widget build(BuildContext context) {
    var seenFirstPara = false;
    var section = 0;
    final body = <Widget>[];
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      if (b.kind == 'head') {
        section++;
        body.add(Padding(
          padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 26,
                child: Text('$section',
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 13,
                        height: 1.5,
                        color: T.indigo)),
              ),
              Expanded(
                child: Text(b.text,
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 17,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                        color: T.ink)),
              ),
            ],
          ),
        ));
      } else if (b.kind == 'item') {
        body.add(Padding(
          padding: const EdgeInsets.fromLTRB(26, 0, 0, 9),
          child: Text(b.text,
              textAlign: TextAlign.justify,
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 14.5,
                  height: 1.7,
                  color: T.ink)),
        ));
      } else {
        if (!seenFirstPara) {
          seenFirstPara = true;
          final first = b.text.characters.first;
          final rest = b.text.substring(first.length);
          body.add(Padding(
            padding: const EdgeInsets.fromLTRB(26, 0, 0, 12),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: first,
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 42,
                        height: 1.0,
                        fontWeight: FontWeight.w700,
                        color: T.indigo)),
                TextSpan(
                    text: rest,
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 14.5,
                        height: 1.75,
                        color: T.ink)),
              ]),
              textAlign: TextAlign.justify,
            ),
          ));
        } else {
          body.add(Padding(
            padding: const EdgeInsets.fromLTRB(26, 0, 0, 12),
            child: Text(b.text,
                textAlign: b.text.trim().length >= 180
                    ? TextAlign.justify
                    : TextAlign.left,
                style: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 14.5,
                    height: 1.75,
                    color: T.ink)),
          ));
        }
      }
    }

    return Column(children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        color: T.indigo,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.arrow_back, size: 19, color: T.canvas),
            const SizedBox(width: 10),
            Text(book.toUpperCase(),
                style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w700,
                    color: T.canvas.withValues(alpha: .8))),
          ]),
          const SizedBox(height: 16),
          Text('CHAPTER $number${of > 0 ? ' OF $of' : ''}',
              style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w700,
                  color: T.canvas.withValues(alpha: .85))),
          const SizedBox(height: 8),
          Text(title,
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 26,
                  height: 1.2,
                  color: T.canvas)),
        ]),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          children: body,
        ),
      ),
      _readerBar('Aa'),
    ]);
  }
}

/// 3. A magazine page: the chapter number runs up a copper rail on the left,
/// the title is set large, and a pull-quote breaks the text after the opening
/// section.
class _Magazine extends StatelessWidget {
  final String book;
  final String title;
  final int number;
  final int of;
  final List<Blk> blocks;

  const _Magazine(
      {required this.book,
      required this.title,
      required this.number,
      required this.of,
      required this.blocks});

  String _pull() {
    for (final b in blocks) {
      if (b.kind == 'para' && b.text.length > 90) {
        final cut = b.text.indexOf('. ');
        if (cut > 40) return b.text.substring(0, cut + 1);
        return '${b.text.substring(0, 100)}…';
      }
    }
    return '';
  }

  Widget _quoteBlock(String quote) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
            color: T.card,
            border: Border(left: BorderSide(color: T.indigo, width: 3))),
        child: Text(quote,
            style: TextStyle(
                fontFamily: 'Georgia',
                fontSize: 16.5,
                height: 1.45,
                fontStyle: FontStyle.italic,
                color: T.indigo)),
      );

  @override
  Widget build(BuildContext context) {
    final quote = _pull();
    var placed = false;
    var heads = 0;
    final body = <Widget>[];
    for (final b in blocks) {
      if (b.kind == 'head') {
        heads++;
        body.add(Padding(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
          child: Text(b.text,
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 17.5,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: T.ink)),
        ));
        if (false) {
          placed = true;
          body.add(Container(
            margin: const EdgeInsets.fromLTRB(0, 10, 0, 14),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
                color: T.card,
                border: Border(left: BorderSide(color: T.indigo, width: 3))),
            child: Text(quote,
                style: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 16.5,
                    height: 1.45,
                    fontStyle: FontStyle.italic,
                    color: T.indigo)),
          ));
        }
        if (!placed && heads > 0 && quote.isNotEmpty) {
          placed = true;
          body.add(_quoteBlock(quote));
        }
      } else if (b.kind == 'item') {
        body.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(b.text,
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 14.5,
                  height: 1.7,
                  color: T.ink)),
        ));
      } else {
        body.add(Padding(
          padding: const EdgeInsets.only(bottom: 11),
          child: Text(b.text,
              textAlign: b.text.trim().length >= 180
                  ? TextAlign.justify
                  : TextAlign.left,
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 14.5,
                  height: 1.7,
                  color: T.ink)),
        ));
      }
    }
    if (!placed && quote.isNotEmpty) {
      body.insert(
          0,
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
                color: T.card,
                border: Border(left: BorderSide(color: T.indigo, width: 3))),
            child: Text(quote,
                style: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 16.5,
                    height: 1.45,
                    fontStyle: FontStyle.italic,
                    color: T.indigo)),
          ));
    }

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Row(children: [
          Icon(Icons.arrow_back, size: 19, color: T.ink),
          const SizedBox(width: 10),
          Text(book.toUpperCase(),
              style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.3,
                  fontWeight: FontWeight.w700,
                  color: T.muted)),
        ]),
      ),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 52,
            child: Column(children: [
              const SizedBox(height: 6),
              RotatedBox(
                quarterTurns: 3,
                child: Text('CHAPTER $number',
                    style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 2.4,
                        fontWeight: FontWeight.w700,
                        color: T.indigo)),
              ),
              const SizedBox(height: 10),
              Expanded(
                  child: Container(width: 1.5, color: T.indigo.withValues(alpha: .35))),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(4, 0, 18, 18),
              children: [
                Text(title,
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 29,
                        height: 1.15,
                        color: T.ink)),
                const SizedBox(height: 6),
                Text([book, 'Chapter $number of $of'].join('  ·  '),
                    style: TextStyle(
                        fontSize: 11.5, height: 1.4, color: T.muted)),
                const SizedBox(height: 12),
                Container(height: 2, width: 40, color: T.indigo),
                const SizedBox(height: 14),
                ...body,
              ],
            ),
          ),
        ]),
      ),
      _readerBar('Aa'),
    ]);
  }
}
