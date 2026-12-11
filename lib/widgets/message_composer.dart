import 'package:flutter/material.dart';

class MessageComposer extends StatelessWidget {
  final TextEditingController controller;
  final bool loading;
  final bool listening;
  final String personaName;
  final VoidCallback onSend;
  final VoidCallback onMic;
  final VoidCallback onAttach;
  final VoidCallback? onImageGen;

  const MessageComposer({
    super.key,
    required this.controller,
    required this.loading,
    required this.listening,
    required this.personaName,
    required this.onSend,
    required this.onMic,
    required this.onAttach,
    this.onImageGen,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: cs.outlineVariant),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              icon: const Icon(Icons.add_circle_outline, size: 22),
              onPressed: onAttach,
              tooltip: 'Attach / Generate',
              visualDensity: VisualDensity.compact,
            ),
            if (onImageGen != null)
              IconButton(
                icon: const Icon(Icons.auto_awesome_outlined, size: 20),
                onPressed: onImageGen,
                tooltip: 'Generate image (Pollinations AI)',
                visualDensity: VisualDensity.compact,
              ),
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: 'Ask $personaName…',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                ),
                onSubmitted: (_) => onSend(),
              ),
            ),
            IconButton(
              icon: Icon(
                listening ? Icons.mic : Icons.mic_none,
                color: listening ? Colors.redAccent : null,
                size: 21,
              ),
              onPressed: onMic,
              tooltip: 'Voice input',
              visualDensity: VisualDensity.compact,
            ),
            Container(
              margin: const EdgeInsets.only(left: 2, bottom: 2),
              decoration: BoxDecoration(
                color: cs.primary,
                shape: BoxShape.circle,
              ),
              child: IconButton(
                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                padding: EdgeInsets.zero,
                icon: loading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: cs.onPrimary,
                        ),
                      )
                    : Icon(Icons.arrow_upward, color: cs.onPrimary, size: 20),
                onPressed: loading ? null : onSend,
                tooltip: 'Send',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
