import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/bean/dialog/dialog.dart';
import 'package:kazumi/bean/widget/connected_button_group.dart';
import 'package:kazumi/pages/player/controller/player_super_resolution.dart';
import 'package:kazumi/pages/player/super_resolution_dialog.dart';

void main() {
  test('sharpen does not renumber saved super-resolution modes', () {
    expect(
      [1, 2, 3, 4].map(SuperResolutionMode.fromStorageValue),
      [
        SuperResolutionMode.off,
        SuperResolutionMode.efficiency,
        SuperResolutionMode.quality,
        SuperResolutionMode.sharpen,
      ],
    );
    expect(SuperResolutionMode.sharpen.storageValue, 4);
  });

  testWidgets('larger labels reflow on resize without losing the selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.5,
          child: const SuperResolutionDialog(
            mode: SuperResolutionMode.off,
            shader: SuperResolutionShader.fragment,
          ),
        ),
      ),
    );
    for (final mode in SuperResolutionMode.values) {
      final label = find.text(mode.label);
      expect(label.hitTestable(), findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
        isFalse,
        reason: mode.label,
      );
    }
    final groups = find.byType(ConnectedButtonGroup<SuperResolutionMode>);
    expect(groups, findsNWidgets(2));
    await tester.tap(find.text('仅锐化'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(groups, findsOneWidget);
    expect(
      tester.widget<ConnectedButtonGroup<SuperResolutionMode>>(groups).selected,
      SuperResolutionMode.sharpen,
    );
  });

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
    for (final (action, mode) in [
      ('取消', SuperResolutionMode.quality),
      ('应用', SuperResolutionMode.quality),
      ('应用', SuperResolutionMode.sharpen),
    ]) {
      await tester.tap(find.text('打开设置'));
      await tester.pumpAndSettle();
      expect(find.text('图形性能不足时可能卡顿'), findsNothing);
      await tester.tap(find.text(mode.label));
      await tester.pumpAndSettle();
      expect(
        find.text('图形性能不足时可能卡顿'),
        mode == SuperResolutionMode.quality ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(
        selected,
        action == '取消'
            ? isNull
            : equals((mode, SuperResolutionShader.fragment)),
      );
    }
  });
}
