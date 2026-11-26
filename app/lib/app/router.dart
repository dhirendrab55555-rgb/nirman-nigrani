import 'package:go_router/go_router.dart';

import '../core/storage.dart';
import '../features/about/about_screen.dart';
import '../features/contractor/contractor_screen.dart';
import '../features/home/home_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/reports/report_screen.dart';
import '../features/rti/filing_guide_screen.dart';
import '../features/rti/my_rtis_screen.dart';
import '../features/rti/rti_builder_screen.dart';
import '../features/search/search_screen.dart';
import '../features/work_detail/work_detail_screen.dart';
import '../features/works/works_list_screen.dart';

GoRouter buildRouter() => GoRouter(
      initialLocation: '/',
      redirect: (context, state) {
        final onboarded = (Storage.settings.get('onboarded') as bool?) ?? false;
        if (!onboarded && state.matchedLocation != '/onboarding') return '/onboarding';
        return null;
      },
      routes: [
        GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
        GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
        GoRoute(path: '/works', builder: (_, _) => const WorksListScreen()),
        GoRoute(path: '/work/:id', builder: (_, st) => WorkDetailScreen(workId: st.pathParameters['id']!)),
        GoRoute(path: '/contractor/:id', builder: (_, st) => ContractorScreen(contractorId: st.pathParameters['id']!)),
        GoRoute(path: '/rti/:workId', builder: (_, st) => RtiBuilderScreen(workId: st.pathParameters['workId']!)),
        GoRoute(path: '/rtis', builder: (_, _) => const MyRtisScreen()),
        GoRoute(path: '/filing-guide', builder: (_, _) => const FilingGuideScreen()),
        GoRoute(path: '/report/:workId', builder: (_, st) => ReportScreen(workId: st.pathParameters['workId']!)),
        GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
        GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
      ],
    );
