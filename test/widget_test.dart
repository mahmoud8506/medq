import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medq/theme.dart';
import 'package:medq/ui/widgets.dart';

void main() {
  testWidgets('stat card renders its value', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: const Scaffold(
        body: StatCard(label: 'Questions', value: '1,284', icon: Icons.help_outline_rounded),
      ),
    ));
    expect(find.text('1,284'), findsOneWidget);
    expect(find.text('Questions'), findsOneWidget);
  });
}
