import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/remote_signature_packs.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';

SignatureRecipe _pack(String id) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$id.pack.json',
  ).readAsStringSync(),
);

/// M312/M315: packs using the clip detail layer need engine 5, which this
/// build has.
void main() {
  test('engine levels by feature', () {
    expect(packEngineLevel(_pack('flag_emblem')), 5);
    expect(packEngineLevel(_pack('flag_map')), 5);
    expect(packEngineLevel(_pack('passport_stamps')), 4);
    expect(packEngineLevel(_pack('torn_flag')), 1);
    // M315: the app draws the clip detail layer (Flag Emblem / Flag Map).
    expect(SignaturePackStore.engineLevel, 5);
  });
}
