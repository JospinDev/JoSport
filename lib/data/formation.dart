import 'models.dart';

// Depth on the pitch (0 = goalkeeper, 5 = striker) from ESPN/Opta position codes.
double _depth(String? pos) {
  final p = (pos ?? '').toUpperCase();
  if (p == 'G' || p == 'GK') return 0;
  if (const {'RB', 'LB', 'CD', 'CD-L', 'CD-R', 'D', 'SW', 'CB', 'CB-L', 'CB-R'}.contains(p)) return 1;
  if (const {'RWB', 'LWB', 'WB'}.contains(p)) return 1.6;
  if (p.startsWith('DM')) return 2;
  if (p.startsWith('AM')) return 4;
  if (const {'RW', 'LW', 'W'}.contains(p)) return 4.5;
  if (p.startsWith('CF') || p.startsWith('ST') || p == 'F' || p.startsWith('F-')) return 5;
  return 3; // CM, RM, LM, M…
}

// -1 = player's right side, 1 = left side.
double _side(String? pos) {
  final p = (pos ?? '').toUpperCase();
  if (p.endsWith('-R') || (p.startsWith('R') && p.length > 1)) return -1;
  if (p.endsWith('-L') || (p.startsWith('L') && p.length > 1)) return 1;
  return 0;
}

/// Lines from goalkeeper to attack; each line ordered from the player's right to left.
List<List<LineupPlayer>> formationLines(Lineup lineup) {
  final starters = [...lineup.starters];
  if (starters.length < 11) return [];
  starters.sort((a, b) => (a.formationPlace ?? 99).compareTo(b.formationPlace ?? 99));
  final gk = starters.firstWhere((p) => _depth(p.position) == 0, orElse: () => starters.first);
  final outfield = starters.where((p) => p != gk).toList()
    ..sort((a, b) {
      final d = _depth(a.position).compareTo(_depth(b.position));
      return d != 0 ? d : _side(a.position).compareTo(_side(b.position));
    });

  final sizes = (lineup.formation ?? '').split('-').map(int.tryParse).toList();
  List<List<LineupPlayer>> lines;
  if (sizes.isNotEmpty && !sizes.contains(null) && sizes.fold<int>(0, (a, b) => a + b!) == outfield.length) {
    lines = [];
    var k = 0;
    for (final n in sizes) {
      lines.add(outfield.sublist(k, k + n!));
      k += n;
    }
  } else {
    final byDepth = <int, List<LineupPlayer>>{};
    for (final p in outfield) {
      byDepth.putIfAbsent(_depth(p.position).round(), () => []).add(p);
    }
    lines = (byDepth.keys.toList()..sort()).map((k) => byDepth[k]!).toList();
  }
  for (final line in lines) {
    line.sort((a, b) => _side(a.position).compareTo(_side(b.position)));
  }
  return [
    [gk],
    ...lines,
  ];
}
