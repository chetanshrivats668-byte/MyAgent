import 'package:flutter/material.dart';
import '../models/agent_persona.dart';

class PersonaSelector extends StatelessWidget {
  final String selectedId;
  final ValueChanged<String> onChanged;
  const PersonaSelector({
    super.key,
    required this.selectedId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: personas.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (itemContext, i) {
          final p = personas[i];
          final sel = p.id == selectedId;
          return GestureDetector(
            onTap: () => onChanged(p.id),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: p.color.withValues(alpha: sel ? 1 : 0.25),
                    borderRadius: BorderRadius.circular(18),
                    border: sel ? Border.all(color: p.color, width: 2) : null,
                  ),
                  child: Icon(p.icon, color: sel ? Colors.white : p.color),
                ),
                const SizedBox(height: 4),
                Text(
                  p.name.split(' ').first,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
