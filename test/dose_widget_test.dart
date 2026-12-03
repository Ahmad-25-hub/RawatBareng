import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/widgets/dose_widgets.dart';

void main() {
  testWidgets('tiga tombol catat minum tampil dan bisa ditekan', (
    tester,
  ) async {
    final pressed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DoseActionButtons(
            onTaken: () => pressed.add('sudah'),
            onPostpone: () => pressed.add('tunda'),
            onSkip: () => pressed.add('lewati'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Sudah minum'));
    await tester.tap(find.text('Tunda'));
    await tester.tap(find.text('Lewati'));

    expect(pressed, ['sudah', 'tunda', 'lewati']);
  });
}
