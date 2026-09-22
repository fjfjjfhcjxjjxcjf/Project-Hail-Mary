import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../providers/presentation/providers/provider_registry_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/library_widgets.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(registryStatsProvider);
    final activeProviders = ref.watch(activeProvidersProvider);

    return Scaffold(
      backgroundColor: AppTheme.wood,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 160,
            floating: false,
            pinned: true,
            backgroundColor: AppTheme.primary,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                'Holkimanyus',
                style: AppTheme.headingStyle(size: 20),
              ),
              centerTitle: true,
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppTheme.primary, AppTheme.wood],
                  ),
                ),
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.auto_stories,
                        size: 48,
                        color: AppTheme.brass,
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Your Private Library',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.brass,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.15,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final items = [
                  {
                    'label': 'Total Providers',
                    'value': stats['total'] ?? 0,
                    'icon': Icons.cloud_queue,
                    'color': AppTheme.accent,
                  },
                  {
                    'label': 'Active',
                    'value': stats['active'] ?? 0,
                    'icon': Icons.check_circle,
                    'color': Colors.green,
                  },
                  {
                    'label': 'Available',
                    'value': stats['available'] ?? 0,
                    'icon': Icons.sync,
                    'color': AppTheme.brass,
                  },
                  {
                    'label': 'Free Tier',
                    'value': stats['free'] ?? 0,
                    'icon': Icons.free_breakfast,
                    'color': Colors.amber.shade700,
                  },
                ][index];

                return _StatParchmentCard(
                  label: items['label'] as String,
                  value: items['value'] as int,
                  icon: items['icon'] as IconData,
                  accentColor: items['color'] as Color,
                );
              }, childCount: 4),
            ),
          ),
          const SliverToBoxAdapter(child: BrassOrnament()),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 12),
                    child: Text(
                      'Quick Actions',
                      style: AppTheme.titleStyle(
                        size: 15,
                        color: AppTheme.brass,
                      ),
                    ),
                  ),
                  _ActionTile(
                    icon: Icons.description,
                    title: 'Translate Document',
                    subtitle: 'PDF, DOCX, EPUB with layout preservation',
                    onTap: () => context.push('/document'),
                    color: AppTheme.accent,
                  ),
                  const SizedBox(height: 8),
                  _ActionTile(
                    icon: Icons.text_fields,
                    title: 'Text Translation',
                    subtitle: 'Simple text or web content translation',
                    onTap: () => context.push('/text'),
                    color: Colors.lightBlueAccent,
                  ),
                  const SizedBox(height: 8),
                  _ActionTile(
                    icon: Icons.menu_book,
                    title: 'Manga / Image Translation',
                    subtitle: 'OCR-based image translation with inpainting',
                    onTap: () => context.push('/manga'),
                    color: Colors.pinkAccent,
                  ),
                  const SizedBox(height: 8),
                  _ActionTile(
                    icon: Icons.api,
                    title: 'Manage Providers',
                    subtitle: 'Configure AI translation providers',
                    onTap: () => context.push('/providers'),
                    color: AppTheme.brass,
                  ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: BrassOrnament()),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 12),
                    child: Text(
                      'Active Providers',
                      style: AppTheme.titleStyle(
                        size: 15,
                        color: AppTheme.brass,
                      ),
                    ),
                  ),
                  if (activeProviders.isEmpty)
                    ParchmentCard(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.cloud_off,
                              size: 36,
                              color: Colors.brown.shade300,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'No providers configured',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2C1810),
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Add providers in Settings or Providers tab',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF5D4037),
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: () => context.push('/providers'),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add Provider'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...activeProviders.map(
                      (p) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ParchmentCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                p.isFreeTier
                                    ? Icons.free_breakfast
                                    : Icons.star,
                                color: AppTheme.accent,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.name,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF2C1810),
                                      ),
                                    ),
                                    Text(
                                      '${p.type.name} • ${p.isFreeTier ? 'Free' : 'Paid'}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF5D4037),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }
}

class _StatParchmentCard extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color accentColor;

  const _StatParchmentCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return ParchmentCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: accentColor, size: 28),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value.toString(),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2C1810),
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF5D4037),
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color color;

  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppTheme.parchment,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.leatherLight, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2C1810),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF5D4037),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: AppTheme.leatherLight,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
