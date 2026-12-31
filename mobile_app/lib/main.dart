import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/cosmic_theme.dart';
import 'features/atlas_galaxy/atlas_galaxy_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'galaxy_3d/galaxy_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: KolektifRuyaAtlasiApp(),
    ),
  );
}

class KolektifRuyaAtlasiApp extends ConsumerWidget {
  const KolektifRuyaAtlasiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(atlasControllerProvider);

    Widget home;
    if (state.isInitializing && state.bundleStatus == null) {
      final prog = state.initProgress.clamp(0.0, 1.0);
      home = Scaffold(
        backgroundColor: CosmicTheme.deepSpace,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset(
                    'assets/images/app_logo.png',
                    width: 104,
                    height: 104,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Kolektif Rüya Atlası',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: prog > 0.01 ? prog : null,
                    minHeight: 6,
                    backgroundColor: Colors.white12,
                    color: CosmicTheme.starGold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  state.statusMessage ?? '29.937 rüya arşivi hazırlanıyor...',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: CosmicTheme.mutedText,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else if (!state.hasSeenOnboarding) {
      home = const OnboardingScreen();
    } else {
      home = const AtlasGalaxyScreen();
    }

    return MaterialApp(
      title: 'Kolektif Rüya Atlası',
      debugShowCheckedModeBanner: false,
      theme: CosmicTheme.darkTheme(),
      home: home,
    );
  }
}
