import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

class AppCard extends StatelessWidget {
  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsets padding;
  final EdgeInsets headerPadding;

  const AppCard({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 14),
    this.headerPadding = const EdgeInsets.fromLTRB(14, 12, 14, 0),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: T.cardRadius,
        border: Border.all(color: T.border),
        boxShadow: T.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: headerPadding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title!, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: T.ink)),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(subtitle!, style: TextStyle(fontSize: 12.5, color: T.muted)),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final Color bg;
  final IconData? icon;
  final bool small;

  Pill(this.text, {super.key, Color? color, Color? bg, this.icon, this.small = false})
      : color = color ?? T.indigo,
        bg = bg ?? T.indigoSoft;

  factory Pill.type(String type) {
    final (c, b) = switch (type) {
      'mcq' => (T.indigo, T.indigoSoft),
      'tf' => (T.teal, T.tealSoft),
      'essay' => (T.amber, T.amberSoft),
      'case' => (const Color(0xFFDB2777), const Color(0xFFFCE8F3)),
      'osce' => (const Color(0xFF0F766E), const Color(0xFFDDF3F0)),
      _ => (T.muted, const Color(0xFFF1F2F6)),
    };
    final label = switch (type) {
      'mcq' => 'MCQ',
      'tf' => 'True / False',
      'essay' => 'Essay',
      'case' => 'Case',
      'osce' => 'OSCE',
      _ => type,
    };
    return Pill(label, color: c, bg: b);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 7 : 9, vertical: small ? 2.5 : 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: small ? 11 : 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(text, style: TextStyle(color: color, fontSize: small ? 10.5 : 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.1)),
        ],
      ),
    );
  }
}

class DiffDot extends StatelessWidget {
  final String difficulty;
  const DiffDot(this.difficulty, {super.key});

  @override
  Widget build(BuildContext context) {
    final color = switch (difficulty) {
      'easy' => T.green,
      'hard' => T.red,
      _ => T.amber,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(difficulty[0].toUpperCase() + difficulty.substring(1), style: TextStyle(fontSize: 12, color: T.muted)),
      ],
    );
  }
}

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final IconData icon;
  final Color accent;
  final Color accentBg;

  StatCard({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    required this.icon,
    Color? accent,
    Color? accentBg,
  })  : accent = accent ?? T.indigo,
        accentBg = accentBg ?? T.indigoSoft;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: T.cardRadius,
        border: Border.all(color: T.border),
        boxShadow: T.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: accentBg, borderRadius: BorderRadius.circular(9)),
                child: Icon(icon, size: 16, color: accent),
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: T.ink, letterSpacing: -0.6)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 12.5, color: T.muted, fontWeight: FontWeight.w500)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!, style: TextStyle(fontSize: 11, color: T.faint)),
          ],
        ],
      ),
    );
  }
}

class CoverageBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  CoverageBar(this.value, {super.key, Color? color, this.height = 6}) : color = color ?? T.indigo;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: height,
        backgroundColor: const Color(0xFFEFF0F6),
        valueColor: AlwaysStoppedAnimation(color),
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 8,
        spacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: T.ink, letterSpacing: -0.5)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: TextStyle(fontSize: 13, color: T.muted)),
              ],
            ],
          ),
          if (actions.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
        ],
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final double width;
  const SearchField({super.key, required this.controller, this.hint = 'Search', this.onChanged, this.width = 300});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: Icon(Icons.search, size: 17, color: T.faint),
          prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  icon: Icon(Icons.close, size: 15, color: T.faint),
                  onPressed: () {
                    controller.clear();
                    onChanged?.call('');
                  },
                ),
        ),
      ),
    );
  }
}

class FilterButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;
  const FilterButton({super.key, required this.label, required this.onTap, this.active = false, this.icon});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: active ? T.indigoSoft : Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: active ? const Color(0xFFC7CBF8) : T.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 14, color: active ? T.indigo : T.muted), const SizedBox(width: 5)],
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: active ? T.indigo : T.inkSoft)),
            const SizedBox(width: 4),
            Icon(Icons.keyboard_arrow_down, size: 15, color: active ? T.indigo : T.faint),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: T.indigo, size: 22),
          ),
          const SizedBox(height: 12),
          Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: T.ink)),
          const SizedBox(height: 4),
          Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.45)),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ],
      ),
    );
  }
}

class ComingNext extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  const ComingNext({super.key, required this.title, required this.message, this.icon = Icons.construction_outlined});

  @override
  Widget build(BuildContext context) {
    return AppCard(child: EmptyState(icon: icon, title: title, message: message));
  }
}

String formatCount(int n) {
  final s = n.toString();
  if (s.length <= 3) return s;
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}

String questionSnippet(Question q) {
  final base = q.type == 'case' ? (q.caseText ?? q.text) : q.text;
  return base.replaceAll('\n', ' ').trim();
}
