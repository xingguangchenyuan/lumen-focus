import 'package:material_ui/material_ui.dart';

import '../../../core/ui.dart';

/// A quiet ending to the focus page; its height follows the text and text scale.
class FocusReflection extends StatelessWidget {
  const FocusReflection({super.key});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 340),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.t(
              '不积跬步，无以至千里；不积小流，无以成江海。',
              'A journey of a thousand miles grows from small steps; '
                  'a mighty river grows from little streams.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.fg.withValues(alpha: .82),
              fontSize: 14,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.t('—— 荀子《劝学》', '— Xunzi, Encouraging Learning'),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.muted, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    ),
  );
}
