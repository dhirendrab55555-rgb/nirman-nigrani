import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'core/providers.dart';
import 'core/storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Storage.init();
  runApp(const ProviderScope(child: NirmanNigraniApp()));
}

class NirmanNigraniApp extends ConsumerStatefulWidget {
  const NirmanNigraniApp({super.key});
  @override
  ConsumerState<NirmanNigraniApp> createState() => _NirmanNigraniAppState();
}

class _NirmanNigraniAppState extends ConsumerState<NirmanNigraniApp> {
  final _router = buildRouter();

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(settingsProvider.select((s) => s.lang));
    final s = ref.watch(stringsProvider);
    return MaterialApp.router(
      title: s.t('app.title'),
      debugShowCheckedModeBanner: false,
      locale: Locale(lang),
      supportedLocales: const [Locale('hi'), Locale('en')],
      localizationsDelegates: const [...GlobalMaterialLocalizations.delegates, GlobalWidgetsLocalizations.delegate],
      theme: ThemeData(colorSchemeSeed: const Color(0xFFE65100), useMaterial3: true),
      routerConfig: _router,
    );
  }
}
