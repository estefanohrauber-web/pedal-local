import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'theme/app_theme.dart';

/// O painel da casa (Home Assistant no Fully Kiosk), no tablet do porão (08/12/2026). O painel abre
/// o Pedalaqui pelo HA; este botão faz o caminho de volta. Sem o Fully (celulares), não aparece.
const _canal = MethodChannel('pedalaqui/casa');

/// O aparelho tem o painel da casa (o Fully Kiosk instalado).
final temPainelDaCasaProvider = FutureProvider<bool>((ref) async {
  try {
    return await _canal.invokeMethod<bool>('temPainel') ?? false;
  } catch (_) {
    return false; // testes, ou Android sem o canal
  }
});

/// Abre o painel e fecha o Pedalaqui: a próxima abertura pergunta de novo quem vai pedalar.
Future<void> voltarAoPainel() async {
  try {
    if (await _canal.invokeMethod<bool>('voltar') == true) return;
  } catch (_) {
    // sem o canal: o “voltar” do Android faz o mesmo caminho
  }
  await SystemNavigator.pop();
}

/// O botão “Painel” da barra do topo.
class BotaoPainelCasa extends ConsumerWidget {
  const BotaoPainelCasa({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(ref.watch(temPainelDaCasaProvider).value ?? false)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Semantics(
        button: true,
        label: 'Voltar ao painel da casa',
        excludeSemantics: true,
        child: InkWell(
          key: const Key('botao-painel'),
          borderRadius: BorderRadius.circular(999),
          onTap: voltarAoPainel,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.superficie,
              border: Border.all(color: const Color(0xFFD5DCD8)),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.destaqueTexto),
                SizedBox(width: 6),
                Text(
                  'Painel',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.destaqueTexto),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
