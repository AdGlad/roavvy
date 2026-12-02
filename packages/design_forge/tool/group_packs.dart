// Turns the two-country designs into group packs (M237): list packs of two
// or more countries, capped at groupMaxCountries, re-locked at
// groupLockKeys. Pair packs are converted (asGroupPack); packs that already
// are group packs get their cap and locks refreshed. Run from
// packages/design_forge:
//
//   dart run tool/group_packs.dart ../design_studio/assets/signature
import 'dart:io';

import 'package:design_forge/design_forge.dart';

import 'src/group_caps.dart';

void main(List<String> args) {
  final dir = args.isEmpty ? '../design_studio/assets/signature' : args.first;
  for (final e in groupMaxCountries.entries) {
    final file = File('$dir/${e.key}.pack.json');
    final pack = SignaturePackCodec.decode(file.readAsStringSync());
    final group = pack.isPair
        ? pack.asGroupPack(maxCountries: e.value)
        : pack.copyWith(minCountries: 2, maxCountries: e.value);
    final locked = group.copyWith(locks: {
      for (final k in group.groupLockKeys(groupLockPairs))
        k: SignatureResolver.heroFor(group, k).recipeId,
    });
    file.writeAsStringSync(SignaturePackCodec.encode(locked));
    // ignore: avoid_print
    print('wrote ${file.path}: 2..${e.value} countries, '
        '${locked.locks.length} locks');
  }
}
