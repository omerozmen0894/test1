import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import 'privacy_policy_screen.dart';

/// Asks a player in Türkiye whether ads may be personalised (explicit
/// consent under KVKK). Both answers are equally easy to pick and the game
/// works the same either way. Returns the answer.
Future<bool?> showKvkkConsentDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    builder: (_) => const _KvkkConsentDialog(),
  );
}

class _KvkkConsentDialog extends StatelessWidget {
  const _KvkkConsentDialog();

  @override
  Widget build(BuildContext context) {
    final tr = context.l10n.isTr;
    Widget answer(bool allow) => Expanded(
          child: GameButton(
            onPressed: () => Navigator.of(context).pop(allow),
            variant: GameButtonVariant.glass,
            color: GameColors.cyan,
            height: 50,
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              allow
                  ? (tr ? 'İzin ver' : 'Allow')
                  : (tr ? 'İzin verme' : "Don't allow"),
              style: GameText.label(15),
            ),
          ),
        );
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: GamePanel(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            radius: 24,
            color: GameColors.panel,
            borderColor: GameColors.cyan.withValues(alpha: 0.35),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const GameIconTile(
                          icon: Icons.ads_click_rounded,
                          color: GameColors.cyan,
                          size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(tr ? 'Reklam tercihin' : 'Your ad choice',
                            style: GameText.title(19)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr
                        ? 'Wrap Maze ücretsiz kalsın diye reklam gösterir. İzin verirsen Google, reklam kimliğini ve cihaz bilgilerini kullanarak sana ilgi alanlarına göre reklam gösterebilir. Bu veriler yurt dışındaki Google sunucularına aktarılır.'
                        : 'Wrap Maze shows ads to stay free. If you allow it, Google may use your advertising ID and device information to show you ads based on your interests. This data is transferred to Google servers abroad.',
                    style: GameText.body(14),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr
                        ? 'İzin vermezsen oyun aynen çalışır; yalnızca kişiselleştirilmemiş reklamlar görürsün. Kararını Ayarlar > Gizlilik bölümünden istediğin zaman değiştirebilirsin.'
                        : "If you don't, the game works the same and you only see non-personalised ads. You can change this any time under Settings > Privacy.",
                    style: GameText.body(14),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 8)),
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const PrivacyPolicyScreen())),
                      child: Text(
                        tr ? 'KVKK aydınlatma metni' : 'Privacy notice (KVKK)',
                        style: GameText.label(13.5, color: GameColors.cyan),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      answer(false),
                      const SizedBox(width: 10),
                      answer(true),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
