import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ti_pari/screens/loading_screen.dart';

void main() {
  testWidgets("LoadingScreen s'affiche", (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoadingScreen()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(LoadingScreen), findsOneWidget);
    expect(find.text('Paris entre amis, simplement'), findsOneWidget);
  });
}
