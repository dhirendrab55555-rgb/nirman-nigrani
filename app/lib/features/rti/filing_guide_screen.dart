import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';

/// F6 filing guide (static text from the spec; verify against rti.rajasthan.gov.in before release).
const filingGuideEn = <(String, String)>[
  ('Online',
      'Go to rti.rajasthan.gov.in, log in with your Rajasthan SSO ID or mobile number, pick the department (Public Works Department), paste the text of your application, and pay Rs 10 online. BPL applicants pay nothing with BPL proof.'),
  ('Offline',
      'Send the application by speed post to the Public Information Officer (PIO) with Rs 10 by demand draft, banker’s cheque or cash receipt. Indian Postal Order (IPO) is not a prescribed mode in Rajasthan.'),
  ('Time limits',
      'The PIO must reply within 30 days. If there is no reply or the reply is unsatisfactory, file a First Appeal (free) to the First Appellate Officer within 30 days. A Second Appeal goes to the Rajasthan State Information Commission, Jaipur, within 90 days.'),
  ('Who can file',
      'Only Indian citizens can file. You must give a name and an address for the reply. You do not need to give any reason for asking (Section 6(2)).'),
];

const filingGuideHi = <(String, String)>[
  ('ऑनलाइन',
      'rti.rajasthan.gov.in पर जाएँ, राजस्थान SSO ID या मोबाइल नंबर से लॉगिन करें, विभाग (सार्वजनिक निर्माण विभाग) चुनें, अपने आवेदन का टेक्स्ट पेस्ट करें और ₹10 ऑनलाइन जमा करें। BPL आवेदक BPL प्रमाण के साथ कोई शुल्क नहीं देते।'),
  ('ऑफ़लाइन',
      'आवेदन स्पीड पोस्ट से लोक सूचना अधिकारी (PIO) को भेजें, साथ में ₹10 डिमांड ड्राफ्ट, बैंकर्स चेक या नकद रसीद के रूप में। राजस्थान में भारतीय पोस्टल ऑर्डर (IPO) निर्धारित माध्यम नहीं है।'),
  ('समय-सीमा',
      'PIO को 30 दिन में जवाब देना होता है। जवाब न मिलने या असंतोषजनक जवाब पर 30 दिन के भीतर प्रथम अपीलीय अधिकारी को प्रथम अपील (निःशुल्क) करें। द्वितीय अपील 90 दिन के भीतर राजस्थान राज्य सूचना आयोग, जयपुर में होती है।'),
  ('कौन आवेदन कर सकता है',
      'सिर्फ भारतीय नागरिक आवेदन कर सकते हैं। जवाब के लिए नाम और पता देना ज़रूरी है। सूचना माँगने का कोई कारण बताने की ज़रूरत नहीं है (धारा 6(2))।'),
];

class FilingGuideScreen extends ConsumerWidget {
  const FilingGuideScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final items = s.isHi ? filingGuideHi : filingGuideEn;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('rti.how_to_file')), actions: const [LanguageToggle()]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final (title, body) in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(body),
              ]),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.open_in_new),
          label: const Text('rti.rajasthan.gov.in'),
          onPressed: () => openUrl('https://rti.rajasthan.gov.in/'),
        ),
      ]),
    );
  }
}
