import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_settings/data/app_settings_service.dart';
import '../domain/legal_document.dart';

class LegalScreen extends ConsumerWidget {
  const LegalScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appName = ref.watch(currentAppSettingsProvider).appName;

    return DefaultTabController(
      length: legalDocuments.length,
      initialIndex: initialTab == 1 ? 1 : 0,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Điều khoản & quyền riêng tư'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Điều khoản dịch vụ'),
              Tab(text: 'Chính sách bảo mật'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            for (final document in legalDocuments)
              _LegalDocumentView(document: document, appName: appName),
          ],
        ),
      ),
    );
  }
}

class _LegalDocumentView extends StatelessWidget {
  const _LegalDocumentView({required this.document, required this.appName});

  final LegalDocument document;
  final String appName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      children: [
        Card(
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appName,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  document.title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Cập nhật: 27/11/2026 · Có thể xem ngoại tuyến',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final section in document.sections) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 10),
                  for (var index = 0; index < section.paragraphs.length; index++) ...[
                    SelectableText(
                      legalTextForApp(section.paragraphs[index], appName),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.55,
                          ),
                    ),
                    if (index < section.paragraphs.length - 1)
                      const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
