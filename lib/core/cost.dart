import 'models.dart';

/// Typical 2026 rates in rupees per sq ft. City, soil and brands move these a lot.
enum Finish {
  basic('Basic', 1700, 1200, 'Sound structure, simple tiles and fittings'),
  standard('Standard', 2300, 2000, 'Vitrified tiles, branded fittings, modular kitchen'),
  premium('Premium', 3200, 3500, 'Marble or wood floors, designer fittings');

  const Finish(this.label, this.build, this.interiors, this.about);
  final String label, about;
  final int build, interiors;

  int rate(Brief b) => b.isFlat ? interiors : build;
}

/// Rough shares of a house budget. Sources differ, so these are for planning only.
const houseShares = {
  'Cement, steel, bricks, sand': .42,
  'Labour': .28,
  'Floors, doors, windows, paint': .19,
  'Plumbing and electrical': .11,
};

class Estimate {
  const Estimate(this.area, this.rate);
  factory Estimate.of(HomePlan p, int rate) => Estimate(p.builtArea, rate);
  final double area;
  final int rate;

  double get total => area * rate;
  double get low => total * .88;
  double get high => total * 1.15;
}

/// 2760000 -> ₹27.6 lakh, 12400000 -> ₹1.24 crore.
String rupees(double v) {
  String trim(double n, int places) => n.toStringAsFixed(places).replaceFirst(RegExp(r'\.?0+$'), '');
  if (v >= 9950000) return '₹${trim(v / 1e7, 2)} crore';
  if (v >= 99500) return '₹${v / 1e5 >= 100 ? (v / 1e5).round() : (v / 1e5).toStringAsFixed(1).replaceFirst('.0', '')} lakh';
  return '₹${v.round()}';
}
