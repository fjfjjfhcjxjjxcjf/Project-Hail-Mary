import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A wooden shelf that holds books. Features realistic wood grain and brass brackets.
class WoodenShelf extends StatelessWidget {
  final String? label;
  final List<Widget> children;

  const WoodenShelf({super.key, this.label, this.children = const []});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section label
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(left: 20, bottom: 8, top: 16),
            child: Row(
              children: [
                // Brass ornament
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [AppTheme.brass, AppTheme.brassDark],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.brass.withOpacity(0.3),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  label!,
                  style: AppTheme.titleStyle(
                    size: 14,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 1,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.brassDark.withOpacity(0.5),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Books on shelf
        if (children.isNotEmpty)
          SizedBox(
            height: 210,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: children,
            ),
          ),

        // Shelf surface (wood plank)
        Container(
          height: 14,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppTheme.leatherLight,
                AppTheme.leather,
                Color(0xFF3B2212),
              ],
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(2),
              bottomRight: Radius.circular(2),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.4),
                blurRadius: 6,
                offset: const Offset(0, 4),
              ),
              // Highlight on top edge
              BoxShadow(
                color: Colors.white.withOpacity(0.08),
                blurRadius: 1,
                offset: const Offset(0, -1),
                spreadRadius: -1,
              ),
            ],
          ),
          child: Stack(
            children: [
              // Brass brackets (left)
              Positioned(
                left: 8,
                top: 0,
                child: Container(
                  width: 6,
                  height: 14,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppTheme.brass, AppTheme.brassDark],
                    ),
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(2),
                      bottomRight: Radius.circular(2),
                    ),
                  ),
                ),
              ),
              // Brass brackets (right)
              Positioned(
                right: 8,
                top: 0,
                child: Container(
                  width: 6,
                  height: 14,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppTheme.brass, AppTheme.brassDark],
                    ),
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(2),
                      bottomRight: Radius.circular(2),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
