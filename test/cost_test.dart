import 'package:delear/core/cost.dart';
import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/ui/cost_sheet.dart';
import 'package:delear/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('amounts read the Indian way', () {
    expect(rupees(2760000), '₹27.6 lakh');
    expect(rupees(3000000), '₹30 lakh');
    expect(rupees(12400000), '₹1.24 crore');
    expect(rupees(10000000), '₹1 crore');
    expect(rupees(100000000), '₹10 crore');
    expect(rupees(45000), '₹45000');
  });
  test('the range surrounds the total and the shares add up', () {
    const e = Estimate(1200, 2300);
    expect(e.low < e.total && e.total < e.high, isTrue);
    expect(houseShares.values.reduce((a, b) => a + b), closeTo(1, 1e-9));
  });

  testWidgets('finish and own rate change the estimate', (tester) async {
    const brief = Brief(kind: PropertyKind.house, width: 30, depth: 40, bedrooms: 2);
    final plan = generateLayouts(brief).plans.first;
    String range(int rate) {
      final e = Estimate.of(plan, rate);
      return '${rupees(e.low)} to ${rupees(e.high)}';
    }

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: CostSheet(plan: plan, unit: Unit.ft)))));
    expect(find.text(range(2300)), findsOneWidget);
    await tester.tap(find.text('Premium'));
    await tester.pump();
    expect(find.text(range(3200)), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2000');
    await tester.pump();
    expect(find.text(range(2000)), findsOneWidget);
    expect(find.text('Your own rate'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('Enter a rate'), findsOneWidget);
  });
}
