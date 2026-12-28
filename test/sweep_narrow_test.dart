import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_checks.dart';

void main() {
  test('a sweep of narrow sizes never gives a broken plan', () {
    var made = 0;
    for (final w in [16.0, 22.5, 28.0]) {
      for (final d in [25.0, 36.5, 50.0]) {
        for (final (beds, floors) in [(1, 1), (3, 1), (4, 2)]) {
          final r = generateLayouts(Brief(width: w, depth: d, bedrooms: beds, bathrooms: 2, floors: floors), count: 2);
          expect(r.plans.isNotEmpty || r.problem != null, isTrue);
          for (final p in r.plans) {
            checkPlan(p);
            made++;
          }
        }
      }
    }
    expect(made, greaterThan(15));
  });
}
