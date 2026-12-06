import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/bean/dialog/dialog.dart';
import 'package:kazumi/pages/player/controller/player_super_resolution.dart';
import 'package:kazumi/pages/player/super_resolution_dialog.dart';

void main() {
  testWidgets('compact player applies a selection only after confirmation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(678, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SuperResolutionSelection? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                selected = await KazumiDialog.show<SuperResolutionSelection>(
                  context: context,
                  builder: (_) => const SuperResolutionDialog(
                    mode: SuperResolutionMode.efficiency,
                    shader: SuperResolutionShader.fragment,
                  ),
                );
              },
              child: const Text('打开设置'),
            ),
          ),
        ),
      ),
    );
    for (final action in ['取消', '应用']) {
      await tester.tap(find.text('打开设置'));
      await tester.pumpAndSettle();
      expect(find.text('图形性能不足时可能卡顿'), findsNothing);
      await tester.tap(find.text('质量档'));
      await tester.pumpAndSettle();
      expect(find.text('图形性能不足时可能卡顿'), findsOneWidget);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(
        selected,
        action == '取消'
            ? isNull
            : equals((
                SuperResolutionMode.quality,
                SuperResolutionShader.fragment,
              )),
      );
    }
  });
}
