import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/bean/widget/loading_indicator.dart';
import 'package:kazumi/modules/plugin/plugin_http_module.dart';
import 'package:kazumi/pages/plugin_editor/plugin_catalog_view.dart';
import 'package:kazumi/plugins/plugins_controller.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late PathProviderPlatform originalPaths;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('kazumi_catalog_');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPaths(directory.path);
    Hive.init(directory.path);
    await GStorage.init();
    await GStorage.putSetting(
      SettingsKeys.ruleRepositoryUrl,
      'https://example.test/',
    );
  });

  tearDownAll(() async {
    await Hive.close();
    PathProviderPlatform.instance = originalPaths;
    await directory.delete(recursive: true);
  });

  for (final onboarding in [false, true]) {
    final location = onboarding ? 'onboarding' : 'repository menu';
    testWidgets('$location keeps cached rules visible while refreshing', (
      tester,
    ) async {
      final nextCatalog = Completer<List<PluginHTTPItem>>();
      PluginHTTPItem item(String name) => PluginHTTPItem(
        name: name,
        version: '1',
        author: '',
        lastUpdate: 0,
        useNativePlayer: true,
      );
      var requests = 0;
      final controller = PluginsController(
        catalogLoader: (repository) async {
          expect(repository, 'https://example.test/');
          requests++;
          return requests == 1 ? [item('已缓存规则')] : nextCatalog.future;
        },
      );
      await controller.ensurePluginCatalog();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: onboarding
                ? PluginCatalogView.onboarding(
                    controller: controller,
                    builder: (_, slivers) => CustomScrollView(slivers: slivers),
                  )
                : PluginCatalogView(controller: controller),
          ),
        ),
      );
      final refresh = find.byTooltip(onboarding ? '刷新规则列表' : '仓库选项');
      await tester.tap(refresh);
      if (!onboarding) {
        await tester.pumpAndSettle();
        expect(find.textContaining('加速方式'), findsNothing);
        expect(find.text('仓库地址'), findsOneWidget);
        await tester.tap(find.text('刷新列表'));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final loading = find.byTooltip('正在加载规则列表');
      expect(find.text('已缓存规则'), findsOneWidget);
      expect(
        find.descendant(of: loading, matching: find.byType(LoadingIndicator)),
        findsOneWidget,
      );
      expect(refresh, findsNothing);
      await tester.tap(loading);
      expect(requests, 2);
      nextCatalog.complete([item('更新后的规则')]);
      await tester.pumpAndSettle();
      expect(refresh, findsOneWidget);
      expect(loading, findsNothing);
      expect(find.text('更新后的规则'), findsOneWidget);
      expect(find.text('已缓存规则'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
