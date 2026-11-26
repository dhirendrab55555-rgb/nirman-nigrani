import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';

const dataSources = <(String, String, String)>[
  ('eProcurement Rajasthan (NIC)', 'https://eproc.rajasthan.gov.in/', 'Tenders, organisation chain, results, archive'),
  ('SHPP – Single Holistic Procurement Portal', 'https://shpp.rajasthan.gov.in/', 'State tenders from 01-10-2026'),
  ('SPPP – State Public Procurement Portal', 'https://sppp.rajasthan.gov.in/', 'Work orders, comparison charts, debarred firms'),
  ('Jan Soochna Portal', 'https://jansoochna.rajasthan.gov.in/', 'RTI Sec 4(2) disclosures'),
  ('PWD Rajasthan disclosures (PDF)', 'https://jankalyanfile.rajasthan.gov.in/', 'Registered contractor lists'),
  ('Local Government Directory (LGD)', 'https://lgdirectory.gov.in/', 'Districts, sub-districts, villages, towns'),
  ('Rajasthan RTI Portal', 'https://rti.rajasthan.gov.in/', 'Where you file your RTI (link only)'),
];

/// Screen 10: data sources, last refresh, disclaimer, contact.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final data = ref.watch(districtDataProvider).value;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('about.title')), actions: const [LanguageToggle()]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const DisclaimerBanner(),
        const SizedBox(height: 12),
        Text(s.t('about.sources'), style: Theme.of(context).textTheme.titleSmall),
        for (final (name, url, what) in dataSources)
          ListTile(dense: true, title: Text(name), subtitle: Text('$what\n$url'), isThreeLine: true, onTap: () => openUrl(url)),
        const Divider(),
        ListTile(
          title: Text(s.t('about.last_refresh')),
          subtitle: Text(data == null ? '—' : formatDate(data.generatedAt ?? data.fetchedAt)),
        ),
        Padding(padding: const EdgeInsets.all(8), child: Text(s.t('about.rules'))),
        Padding(padding: const EdgeInsets.all(8), child: Text(s.t('about.privacy'))),
        if (AppConfig.contactEmail.isNotEmpty)
          ListTile(
            title: Text(s.t('about.contact')),
            subtitle: Text(AppConfig.contactEmail),
            onTap: () => openUrl('mailto:${AppConfig.contactEmail}'),
          ),
        ListTile(title: Text(s.t('about.version')), subtitle: const Text('0.1.0')),
      ]),
    );
  }
}
