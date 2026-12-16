import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_lab/flag_source.dart';
import 'package:design_lab/render_service.dart';
import 'package:design_lab/signature/signature_edit.dart';
import 'package:design_lab/signature/signature_io.dart';
import 'package:design_lab/signature/signature_sweep.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Headless review export for a Signature Recipe (M191 T7): renders every
/// country's hero, runs the QA checks, and writes a contact sheet + QA report
/// — the same sweep the Lab's Signature Workbench runs. Skipped unless PACK is
/// set. From apps/design_lab:
///
///   PACK=torn_flag flutter test test/signature_qa_cli_test.dart
///
/// Optional: COUNTRIES=us,jp,br (default: every bundled flag), VARIATIONS=8
/// (also check variations 1..n), LABEL=… (output folder name).
///
/// Pair packs (`"countries": 2`, ADR-185) sheet their sample pairs (the
/// pack's `samplePairs`, else SignatureSweep.defaultSamplePairs) with the
/// pair checks; PAIRS=us+co,fr+it renders those pairs instead.
/// List packs (`"countries": "n"`, M214) sheet the sample lists (3, 6, 12,
/// 24, 48 countries); LISTS=us,fr,jp;de,it renders those lists instead.
/// Group packs (two-country designs for any count, M237/M240) sheet the 32
/// sample pairs plus two lists per count up to their maximum;
/// GROUPS=gr,it,es;us,co,mx,br renders those groups instead (LISTS= and, as
/// two-country lists, PAIRS= also work). See SignatureSweep.cliKeys.
/// PACK_FILE=path/to/x.pack.json sheets a pack that is not in the bundle yet.
/// Output: design_studio/contact_sheets/signature/PACK/LABEL/.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final env = Platform.environment;
  final packId = env['PACK'] ?? env['PACK_FILE'];

  testWidgets(
    'signature review export',
    (tester) async {
      final source = FlagSource.locate()!;
      final io = SignatureIO.fromFlagDir(source.dir);
      final packFile = env['PACK_FILE'];
      final pack = packFile != null
          ? SignaturePackCodec.decode(File(packFile).readAsStringSync())
          : io.load(packId!);
      final countries = SignatureSweep.cliKeys(
        pack,
        env,
        pack.isPair || pack.isList
            ? source.codes()
            : SignatureSweep.singleCodes(
                pack,
                source.codes(),
                hasOutline: source.hasCountryOutline,
                symbolsFor: source.lineArtSlugsFor,
              ),
      );
      final variations = int.tryParse(env['VARIATIONS'] ?? '') ?? 0;
      final label = env['LABEL'] ?? 'review-${SignatureIO.timestamp()}';
      // LONG_SIDE = preview size in px (default 375) for a closer look.
      final longSide =
          int.tryParse(env['LONG_SIDE'] ?? '') ??
          SignatureSweep.defaultLongSide;
      final sweep = SignatureSweep(
        RenderService(source.resolver()),
        longSide: longSide,
      );

      await tester.runAsync(() async {
        const arial = '/System/Library/Fonts/Supplemental/Arial.ttf';
        if (File(arial).existsSync()) {
          final bytes = File(arial).readAsBytesSync();
          await (FontLoader(
            'LabLabel',
          )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        }
        final sw = Stopwatch()..start();
        final cells = await sweep
            .run(pack, countries, variations: variations, keepImages: false)
            .toList();
        // Heroes are re-rendered (cached) with images for the sheet only, so a
        // full variation sweep never holds thousands of images at once.
        final heroes = [
          for (final cc in countries) await sweep.cell(pack, cc, 0),
        ];
        final report = SignatureSweep.report(
          pack,
          cells,
          label: label,
          longSide: longSide,
        );
        final sheet = await SignatureSweep.contactSheet(
          heroes,
          labelFontFamily: 'LabLabel',
          names: source.countryNames(),
        );
        final (png, json) = io.writeReview(
          pack.id,
          label,
          sheetPng: sheet,
          report: report,
        );
        // ignore: avoid_print
        print(
          'pack ${pack.id} v${pack.version} (${pack.status.name}): '
          '${countries.length} ${pack.isPair ? 'pairs' : 'countries'}, '
          '$variations variations each, '
          '${sw.elapsed.inSeconds}s\n'
          'summary: ${report['summary']}\n'
          'blockers: ${(report['blockers'] as List).length}\n'
          'sheet:  ${png.path}\nreport: ${json.path}',
        );

        // APPROVE=1 (owner sign-off given outside the Lab): the Lab's Approve
        // button headless. Needs VARIATIONS >= approvalVariations and no hard
        // failure; locks the default lock countries the pack renders.
        if (env['APPROVE'] == '1') {
          final blockers = report['blockers'] as List;
          if (variations < SignatureSweep.approvalVariations) {
            throw StateError(
              'APPROVE needs VARIATIONS=${SignatureSweep.approvalVariations}',
            );
          }
          if (blockers.isNotEmpty) {
            throw StateError('Not approved: ${blockers.length} hard failures');
          }
          final locks = [
            for (final c in SignatureSweep.defaultLocksFor(pack))
              if (countries.contains(c)) c,
          ];
          final approved = SignatureEdit.approve(
            pack,
            lockCountries: locks.isEmpty ? [countries.first] : locks,
            approvedAt: DateTime.now(),
          );
          io.save(approved);
          final vLabel = 'v${approved.version}';
          io.writeReview(
            approved.id,
            vLabel,
            sheetPng: sheet,
            report: SignatureSweep.report(approved, cells, label: vLabel),
          );
          // ignore: avoid_print
          print(
            'APPROVED ${approved.id} v${approved.version} '
            'at ${approved.approvedAt}; locks: ${approved.locks.keys.join(', ')}',
          );
        }
      });
    },
    skip: packId == null,
    timeout: const Timeout(Duration(minutes: 60)),
  );
}
