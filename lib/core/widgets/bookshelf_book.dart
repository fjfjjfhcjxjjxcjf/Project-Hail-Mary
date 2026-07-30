import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// A single book on the shelf, displayed as a 3D book spine.
class BookshelfBook extends StatefulWidget {
  final String title;
  final String? author;
  final double progress; // 0.0 to 1.0
  final IconData icon;
  final Color? spineColor;
  final VoidCallback? onTap;

  const BookshelfBook({
    super.key,
    required this.title,
    this.author,
    this.progress = 0.0,
    this.icon = Icons.book,
    this.spineColor,
    this.onTap,
  });

  @override
  State<BookshelfBook> createState() => _BookshelfBookState();
}

class _BookshelfBookState extends State<BookshelfBook>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _liftAnim;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _liftAnim = Tween<double>(begin: 0, end: -12).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spineColor = widget.spineColor ??
        AppTheme.bookSpines[widget.title.hashCode.abs() % AppTheme.bookSpines.length];

    return MouseRegion(
      onEnter: (_) {
        setState(() => _isHovered = true);
        _controller.forward();
      },
      onExit: (_) {
        setState(() => _isHovered = false);
        _controller.reverse();
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _liftAnim,
          builder: (context, child) {
            return Transform.translate(
              offset: Offset(0, _liftAnim.value),
              child: child,
            );
          },
          child: Container(
            width: 52,
            height: 180,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(4),
                bottomLeft: Radius.circular(2),
                bottomRight: Radius.circular(2),
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  spineColor,
                  Color.lerp(spineColor, Colors.black, 0.3)!,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(_isHovered ? 0.6 : 0.3),
                  blurRadius: _isHovered ? 8 : 4,
                  offset: Offset(_isHovered ? 2 : 1, _isHovered ? 4 : 2),
                ),
                // Inner highlight (left edge light)
                BoxShadow(
                  color: Colors.white.withOpacity(0.1),
                  blurRadius: 1,
                  offset: const Offset(-1, 0),
                  spreadRadius: -2,
                ),
              ],
              border: Border.all(
                color: AppTheme.brassDark.withOpacity(0.4),
                width: 0.5,
              ),
            ),
            child: Stack(
              children: [
                // Gold top detail
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 6,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(4),
                        topRight: Radius.circular(4),
                      ),
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.brass,
                          AppTheme.brassDark,
                        ],
                      ),
                    ),
                  ),
                ),

                // Gold bottom detail
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: 4,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(2),
                        bottomRight: Radius.circular(2),
                      ),
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.brassDark,
                          AppTheme.brass,
                        ],
                      ),
                    ),
                  ),
                ),

                // Gold horizontal lines
                Positioned(
                  top: 14,
                  left: 4,
                  right: 4,
                  child: Container(height: 1, color: AppTheme.brass.withOpacity(0.5)),
                ),
                Positioned(
                  bottom: 10,
                  left: 4,
                  right: 4,
                  child: Container(height: 1, color: AppTheme.brass.withOpacity(0.5)),
                ),

                // Book spine text (rotated)
                Center(
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: Container(
                      width: 160,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            style: AppTheme.bodyStyle(
                              size: 10,
                              color: AppTheme.ivory,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                          if (widget.author != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.author!,
                              style: AppTheme.captionStyle(
                                size: 8,
                                color: AppTheme.brass,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),

                // Progress indicator (gold fill from bottom)
                if (widget.progress > 0)
                  Positioned(
                    bottom: 6,
                    left: 3,
                    right: 3,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(1),
                      child: LinearProgressIndicator(
                        value: widget.progress,
                        minHeight: 3,
                        backgroundColor: Colors.black.withOpacity(0.3),
                        valueColor: AlwaysStoppedAnimation<Color>(AppTheme.brass),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// AnimatedBuilder alias for Flutter compatibility
class AnimatedBuilder extends AnimatedWidget {
  final Widget Function(BuildContext, Widget?) builder;

  const AnimatedBuilder({
    super.key,
    required super.listenable,
    required this.builder,
  });

  Animation<double> get animation => listenable as Animation<double>;

  @override
  Widget build(BuildContext context) {
    return builder(context, null);
  }
}
