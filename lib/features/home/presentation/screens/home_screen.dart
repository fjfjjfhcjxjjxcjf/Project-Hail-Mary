import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/wooden_shelf.dart';
import '../../../../core/widgets/bookshelf_book.dart';
import '../../../../core/widgets/library_widgets.dart';

/// Home screen: Antique library bookshelf with navigation.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppTheme.wood,
      body: CustomScrollView(
        slivers: [
          // ── App Bar ──
          SliverAppBar(
            expandedHeight: 120,
            floating: true,
            pinned: true,
            backgroundColor: AppTheme.primary,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                'Holkimanyus',
                style: AppTheme.headingStyle(size: 22),
              ),
              centerTitle: true,
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppTheme.primary, AppTheme.wood],
                  ),
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 20),
                      Icon(Icons.auto_stories, size: 36, color: AppTheme.brass),
                      const SizedBox(height: 4),
                      Text(
                        'Your Private Library',
                        style: AppTheme.captionStyle(
                          size: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.settings, color: AppTheme.brass),
                onPressed: () => context.push('/settings'),
              ),
            ],
          ),

          // ── Quick Actions on Parchment ──
          SliverToBoxAdapter(
            child: ParchmentCard(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Translate',
                    style: AppTheme.titleStyle(
                      size: 16,
                      color: AppTheme.textDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _ActionChip(
                        icon: Icons.text_fields,
                        label: 'Text',
                        onTap: () => context.push('/text'),
                      ),
                      const SizedBox(width: 8),
                      _ActionChip(
                        icon: Icons.description,
                        label: 'Document',
                        onTap: () => context.push('/document'),
                      ),
                      const SizedBox(width: 8),
                      _ActionChip(
                        icon: Icons.menu_book,
                        label: 'Manga',
                        onTap: () => context.push('/manga'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SliverToBoxAdapter(child: BrassOrnament()),

          // ── Currently Reading Shelf ──
          SliverToBoxAdapter(
            child: WoodenShelf(
              label: 'Currently Reading',
              children: _buildDemoBooks(3, context),
            ),
          ),

          // ── Recently Added Shelf ──
          SliverToBoxAdapter(
            child: WoodenShelf(
              label: 'Recently Added',
              children: _buildDemoBooks(5, context),
            ),
          ),

          // ── Finished Shelf ──
          SliverToBoxAdapter(
            child: WoodenShelf(
              label: 'Finished',
              children: _buildDemoBooks(2, context),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  List<Widget> _buildDemoBooks(int count, BuildContext context) {
    final titles = [
      'The Art of War',
      '1984',
      'Dune',
      'Foundation',
      'Neuromancer',
    ];
    final authors = ['Sun Tzu', 'Orwell', 'Herbert', 'Asimov', 'Gibson'];
    return List.generate(count, (i) {
      return BookshelfBook(
        title: titles[i % titles.length],
        author: authors[i % authors.length],
        progress: (i * 0.25).clamp(0.0, 1.0),
        onTap: () => context.push('/document'),
      );
    });
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: AppTheme.leather,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.brassDark, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Icon(icon, size: 24, color: AppTheme.brass),
              const SizedBox(height: 6),
              Text(
                label,
                style: AppTheme.bodyStyle(
                  size: 12,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
