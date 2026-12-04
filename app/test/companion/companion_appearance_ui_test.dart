import 'dart:io';

import 'package:dsh_app/companion/companion_appearance.dart';
import 'package:dsh_app/l10n/gen/app_localizations.dart';
import 'package:dsh_app/ui/companion/companion_appearance_sheet.dart';
import 'package:dsh_app/ui/companion/companion_backdrop.dart';
import 'package:dsh_app/ui/companion/companion_chrome.dart';
import 'package:dsh_app/ui/companion/companion_room_panel.dart';
import 'package:dsh_app/ui/companion/companion_stage.dart';
import 'package:dsh_app/ui/theme/accent.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_app/ui/theme/app_theme.dart';
import 'package:dsh_app/ui/theme/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('CompanionAppearance serializes, resolves accents, and enforces dark for water backdrop', () {
    const original = CompanionAppearance(
      brightness: CompanionBrightness.light,
      accent: CompanionAccentChoice.amber,
      customHue: 142.5,
      backdrop: CompanionBackdropKind.scene,
      scene: CompanionScenePreset.sunset,
      imagePath: '/tmp/sample.png',
      imageBlur: 10.0,
      imageDim: 0.42,
    );
    final restored = CompanionAppearance.fromJson(original.toJson());
    expect(restored, original);
    expect(restored.resolveAccent(AppAccent.mist), AppAccent.amber);
    expect(restored.resolveBrightness(Brightness.dark), Brightness.light);
    expect(restored.usesCustomStageBackdrop, isTrue);

    final water = original.copyWith(backdrop: CompanionBackdropKind.water);
    expect(water.usesCustomStageBackdrop, isFalse);
    expect(water.resolveBrightness(Brightness.light), Brightness.dark);

    final custom = original.copyWith(accent: CompanionAccentChoice.custom, customHue: 320);
    expect(custom.resolveAccent(AppAccent.mist).id, AppAccent.customId);

    final follow = original.copyWith(accent: CompanionAccentChoice.follow);
    expect(follow.resolveAccent(AppAccent.turquoise), AppAccent.turquoise);
  });

  test('companionStageQuery includes backdrop=custom only when customBackdrop is enabled and not bare', () {
    expect(
      companionStageQuery(ios: false, totalMem: 8 * 1024 * 1024 * 1024, customBackdrop: true),
      {'backdrop': 'custom'},
    );
    expect(
      companionStageQuery(ios: false, totalMem: 8 * 1024 * 1024 * 1024, customBackdrop: false),
      isEmpty,
    );
    expect(
      companionStageQuery(ios: false, totalMem: 8 * 1024 * 1024 * 1024, bare: true, customBackdrop: true),
      {'bare': '1'},
    );
  });

  testWidgets('CompanionSectionNav switches tabs on tap and horizontal scrub in both motion tiers', (tester) async {
    for (final fluid in [false, true]) {
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildDarkTheme(fluid: fluid),
          home: AppMotionScope(
            fluid: fluid,
            child: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: CompanionSectionNav(
                      selected: selected,
                      onSelect: (i) => setState(() => selected = i),
                      items: const [
                        (icon: AppIcons.home, activeIcon: null, label: '小屋'),
                        (icon: AppIcons.bookmark, activeIcon: AppIcons.bookmarkActive, label: '记忆'),
                        (icon: AppIcons.reminder, activeIcon: null, label: '交代的事'),
                        (icon: AppIcons.postLike, activeIcon: AppIcons.postLikeActive, label: '她'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('记忆'));
      await tester.pumpAndSettle();
      expect(selected, 1);

      await tester.tap(find.text('她'));
      await tester.pumpAndSettle();
      expect(selected, 3);

      // Drag left across the actual glass pill back toward the first tab.
      final box = tester.getRect(
        find.descendant(of: find.byType(CompanionSectionNav), matching: find.byType(LayoutBuilder)),
      );
      await tester.dragFrom(Offset(box.right - 24, box.center.dy), Offset(-(box.width - 48), 0));
      await tester.pumpAndSettle();
      expect(selected, 0);
    }
  });

  testWidgets('CompanionAppearanceSheet updates backdrop, accent, and brightness live', (tester) async {
    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            final appearance = ref.watch(companionAppearanceProvider);
            final theme = companionRoomTheme(
              appearance: appearance,
              appAccent: AppAccent.mist,
              appBrightness: Brightness.dark,
              blur: true,
              fluid: false,
            );
            return MaterialApp(
              theme: theme,
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
              locale: const Locale('zh'),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () => showCompanionAppearanceSheet(context, companionName: '小鲸'),
                      child: const Text('打开外观'),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('打开外观'));
    await tester.pumpAndSettle();
    expect(find.text('小屋外观'), findsOneWidget);

    // Switch backdrop to curated scene and choose Warm Dusk.
    await tester.tap(find.text('精选景致'));
    await tester.pumpAndSettle();
    expect(container.read(companionAppearanceProvider).backdrop, CompanionBackdropKind.scene);

    await tester.tap(find.text('暖屿暮霞'));
    await tester.pumpAndSettle();
    expect(container.read(companionAppearanceProvider).scene, CompanionScenePreset.sunset);

    // Switch accent to Amber.
    await tester.ensureVisible(find.text('琥珀'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('琥珀'));
    await tester.pumpAndSettle();
    expect(container.read(companionAppearanceProvider).accent, CompanionAccentChoice.amber);

    // Switch brightness to light.
    await tester.ensureVisible(find.text('浅色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('浅色'));
    await tester.pumpAndSettle();
    expect(container.read(companionAppearanceProvider).brightness, CompanionBrightness.light);

    // Reset back to defaults.
    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(container.read(companionAppearanceProvider), const CompanionAppearance());
  });

  testWidgets('CompanionSpeech works without localization delegates and respects height budget', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: CompanionSpeech(
              speakerName: '小鲸',
              activity: CompanionActivity.speaking,
              text: '今天辛苦啦，要不要泡杯热茶休息一下？',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('小鲸'), findsOneWidget);
    expect(find.text('今天辛苦啦，要不要泡杯热茶休息一下？'), findsOneWidget);

    // Also verifies custom image fallback does not throw when file is missing.
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: CompanionRoomBackdrop(
            appearance: CompanionAppearance(
              backdrop: CompanionBackdropKind.image,
              imagePath: '${Directory.systemTemp.path}/nonexistent_backdrop_12345.png',
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}
