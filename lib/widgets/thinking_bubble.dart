import 'package:flutter/material.dart';

/// Dots shown for a 0..1 animation value (cycles 0→3).
int thinkingDotCount(double value) => ((value * 4).floor() % 4);

/// "Thinking..." bubble shown while the AI generates a response.
/// Assistant-styled bubble with animated dots.
class ThinkingBubble extends StatefulWidget {
  const ThinkingBubble({super.key});

  @override
  State<ThinkingBubble> createState() => ThinkingBubbleState();
}

class ThinkingBubbleState extends State<ThinkingBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = isDark
        ? const Color(0xFF161922)
        : const Color(0xFFF1F2F4);
    final textColor = isDark
        ? const Color(0xFFF5F7FA)
        : const Color(0xFF111318);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
        ),
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) {
            final n = thinkingDotCount(_ctrl.value);
            return Text(
              'Thinking${'.' * n}',
              style: TextStyle(
                color: textColor.withValues(alpha: 0.75),
                fontSize: 14.5,
                fontStyle: FontStyle.italic,
              ),
            );
          },
        ),
      ),
    );
  }
}
