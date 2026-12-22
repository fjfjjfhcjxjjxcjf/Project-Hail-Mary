import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../main.dart'; // For navigationIndexProvider

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allProviders = ref.watch(providersProvider).toList();
    final activeProviders = ref.watch(activeProvidersProvider);
    final total = allProviders.length;
    final activeCount = activeProviders.length;

    void switchToTranslateAndNavigate(String path) {
      ref.read(navigationIndexProvider.notifier).setState(1);
      // Navigate within Translate tab
      Future.microtask(() {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Top App Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Holkimanyus', style: AppTheme.headingStyle(size: 22)),
                        const SizedBox(height: 2),
                        Text('Neural Translation Studio', style: AppTheme.captionStyle(size: 12)),
                      ],
                    ),
                    // Open Providers sheet via modal as well for quick access
                    IconButton(
                      onPressed: () => context.push('/providers'),
                      icon: const Icon(Icons.tune_rounded, color: AppTheme.textSecondary, size: 20),
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.surface,
                        side: const BorderSide(color: AppTheme.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Main Action Hero Card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.border),
                  ),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.accentMuted,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.bolt_rounded, color: AppTheme.accent, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Text('Quick Workspace', style: AppTheme.titleStyle(size: 16)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _PrimaryWorkTile(
                              title: 'Documents',
                              subtitle: 'PDF, EPUB, DOCX',
                              icon: Icons.article_outlined,
                              onTap: () => switchToTranslateAndNavigate('/document'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _PrimaryWorkTile(
                              title: 'Manga & Comic',
                              subtitle: 'Vision, Inpaint & RTL',
                              icon: Icons.auto_fix_high_rounded,
                              onTap: () => ref
                                  .read(navigationIndexProvider.notifier)
                                  .setState(4),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Provider Health / Status Row
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  children: [
                    _MiniStatusBadge(
                      label: 'Active Engines',
                      value: '$activeCount',
                      color: AppTheme.success,
                    ),
                    const SizedBox(width: 8),
                    _MiniStatusBadge(
                      label: 'Total Available',
                      value: '$total',
                      color: AppTheme.accent,
                    ),
                  ],
                ),
              ),
            ),

            // Active Provider Roster
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text('AI PROVIDERS', style: AppTheme.captionStyle(size: 11)),
              ),
            ),

            if (activeProviders.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: AppTheme.textMuted, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'No AI model connected yet.',
                            style: AppTheme.bodyStyle(size: 13),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.read(navigationIndexProvider.notifier).setState(2),
                          child: const Text('Connect', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final p = activeProviders[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AppTheme.success,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name, style: AppTheme.titleStyle(size: 14)),
                                  Text('${p.type.name} • ${p.isFreeTier ? 'Free Tier' : 'API Key'}', style: AppTheme.captionStyle()),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted, size: 18),
                          ],
                        ),
                      );
                    },
                    childCount: activeProviders.length,
                  ),
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

class _PrimaryWorkTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _PrimaryWorkTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppTheme.accent, size: 22),
            const SizedBox(height: 12),
            Text(title, style: AppTheme.titleStyle(size: 14, weight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(subtitle, style: AppTheme.captionStyle()),
          ],
        ),
      ),
    );
  }
}

class _MiniStatusBadge extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniStatusBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTheme.captionStyle(size: 11)),
            Text(value, style: AppTheme.titleStyle(size: 13, color: color, weight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
