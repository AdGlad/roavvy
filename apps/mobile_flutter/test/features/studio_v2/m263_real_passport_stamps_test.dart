import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge_render/design_forge_render.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2/host/bundle_asset_resolver.dart';

/// M263: South Africa's entry stamp printed as the built-in "ZA ARRIVAL"
/// block, because its file holds a US stamp and had been unlinked. Every
/// country with real artwork must have it for both directions, and it must be
/// that country's.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const meta = 'assets/mobile_meta';
  final manifest =
      (jsonDecode(File('$meta/stamp_manifest.json').readAsStringSync()) as Map)
          .cast<String, String>();

  test('every stamped country has both an entry and an exit', () {
    final oneSided = [
      for (final key in manifest.keys)
        if (!manifest.containsKey(
          key.endsWith('-entry')
              ? key.replaceFirst('-entry', '-exit')
              : key.replaceFirst('-exit', '-entry'),
        ))
          key,
    ];
    expect(
      oneSided,
      isEmpty,
      reason:
          'add the other side with tool/derive_passport_stamps.py, or link '
          "the country's own stamp for both",
    );
  });

  test("each stamp's files exist and belong to its own country", () {
    for (final MapEntry(:key, value: base) in manifest.entries) {
      final cc = key.split('-').first.toLowerCase();
      expect(base, matches('-($cc|xx)-(entry|exit)'), reason: key);
      final json = jsonDecode(File('$meta/$base.json').readAsStringSync());
      final png = (json as Map)['png_asset'] as String;
      expect(File('assets/mobile_png/$png').existsSync(), isTrue, reason: key);
    }
  });

  test("artwork that shows another country's stamp is never linked", () {
    // The files are kept, but read as another country (or as nonsense).
    const wrong = {
      'south-africa-za-entry', // US, Fort Bridge
      'south-africa-za-exit', // "SOUTTH AFRICA"
      'kuwait-kw-entry', // Egypt
      'montserrat-ms-entry', // Brazil
      'burundi-bi-entry', // Burkina
      'chad-td-exit', // Niamey / Roissy
      'cuba-cu-exit', // Mexico
      'djibouti-dj-exit', // France
      'greece-gr-entry', // North Macedonia
      'greenland-gl-exit', // Greece
      'guinea-gn-entry', // Pernambuco
      'mali-ml-entry', // Spain
      'mauritania-mr-entry', // garbled Polish
      'mauritania-mr-exit', // "Arabic text"
      'moldova-md-exit', // Heathrow
      'samoa-ws-exit', // India
      'slovenia-si-exit', // Rzeszow
      'tajikistan-tj-exit', // Russia
      'turkmenistan-tm-entry', // Türkiye
    };
    expect(manifest.values.toSet().intersection(wrong), isEmpty);
  });

  test('the countries given new artwork are stamped both ways', () {
    const countries = 'HK KH KN MR MS NF PM RO SA SB SL SN SX VC';
    for (final cc in countries.split(' ')) {
      for (final side in ['entry', 'exit']) {
        expect(manifest['$cc-$side'], endsWith('-$side-v2'), reason: cc);
      }
    }
  });

  test('South Africa, Mozambique, South Africa: six real stamps', () async {
    final stamps = BundledPassportStamps();
    final refs = PassportLayout.parseTrips(
      'za|13 SEP 26|17 SEP 26;mz|17 SEP 26|23 SEP 26;za|23 SEP 26|01 OCT 26',
    );
    expect(refs, hasLength(6));
    final bases = <String>[
      for (final r in refs)
        (jsonDecode(await stamps.meta(r.slug)) as Map)['name'] as String,
    ];
    expect(bases.where((b) => b == 'south-africa-za-entry-v2').length, 2);
    expect(bases.where((b) => b == 'south-africa-za-exit-derived').length, 2);
    for (final r in refs) {
      expect(await stamps.png(r.slug), isNotEmpty, reason: r.slug);
    }
  });

  testWidgets('the six-stamp page renders', (tester) async {
    await tester.runAsync(() async {
      final page = await createBundleAssetResolver().resolvePassportCollage(
        PassportLayout.parseTrips(
          'za|13 SEP 26|17 SEP 26;mz|17 SEP 26|23 SEP 26;'
          'za|23 SEP 26|01 OCT 26',
        ),
        width: 1050,
        height: 1200,
        seed: 5,
        ink: PassportInk.black,
      );
      expect(page, isNotNull);
      final out = Platform.environment['M263_OUT'];
      if (out != null) {
        final png = await page!.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(Uint8List.sublistView(png!));
      }
    });
  });
}
