import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Nút quay lại dạng ô trắng bo góc cho `AppBar.leading` — dùng cùng `leadingWidth: 56`, `titleSpacing: 4`.
/// Không có màn nào để quay lại thì không hiện gì.
class CardBackButton extends StatelessWidget {
  const CardBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Navigator.of(context).canPop()) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Center(
        child: DecoratedBox(
          decoration: cardDecoration(Theme.of(context).colorScheme, radius: 12),
          child: SizedBox(
            width: 36,
            height: 36,
            child: IconButton(
              tooltip: 'Quay lại',
              padding: EdgeInsets.zero,
              iconSize: 20,
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
      ),
    );
  }
}
