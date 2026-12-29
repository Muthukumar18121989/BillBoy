import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum LegalDocument {
  privacy('Privacy Policy', 'assets/legal/privacy-policy.md'),
  terms('Terms of Service', 'assets/legal/terms-of-service.md'),
  help('Help & Support', 'assets/legal/help.md');

  final String title;
  final String asset;
  const LegalDocument(this.title, this.asset);
}

/// Shows a bundled document. Supports only `#`/`##` headings, `- ` bullets and
/// plain paragraphs, which is all these files use.
class LegalPage extends StatefulWidget {
  final LegalDocument document;

  const LegalPage({super.key, required this.document});

  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  late final _text = rootBundle.loadString(widget.document.asset);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.document.title)),
      body: FutureBuilder<String>(
        future: _text,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load this page.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final lines = snapshot.data!
              .split('\n')
              .map((l) => l.trim())
              // The app bar already shows the title.
              .where((l) => l.isNotEmpty && !l.startsWith('# '));
          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [for (final line in lines) _line(context, line)],
            ),
          );
        },
      ),
    );
  }

  Widget _line(BuildContext context, String line) {
    final theme = Theme.of(context).textTheme;
    if (line.startsWith('## ')) {
      return Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(line.substring(3), style: theme.titleMedium),
      );
    }
    if (line.startsWith('- ')) {
      return Padding(
        padding: const EdgeInsets.only(left: 8, bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('•  ', style: theme.bodyMedium),
            Expanded(child: Text(line.substring(2), style: theme.bodyMedium)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(line, style: theme.bodyMedium),
    );
  }
}
