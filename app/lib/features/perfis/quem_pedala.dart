import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/format.dart';
import '../../core/painel_casa.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/ha_envio.dart';
import '../../data/perfis.dart';
import '../../data/providers.dart';
import '../../data/rides_store.dart';

/// Azul para a primeira pessoa e rosa para a segunda, as cores do painel da casa (Estéfano azul,
/// Duda rosa); depois verde e laranja.
const coresDosPerfis = [Color(0xFF2F6FD6), Color(0xFFD9468C), Color(0xFF138A52), Color(0xFFD97A0F)];

Color corDoPerfil(int indice) => coresDosPerfis[(indice < 0 ? 0 : indice) % coresDosPerfis.length];

/// A bolinha com a inicial da pessoa.
class AvatarPerfil extends StatelessWidget {
  const AvatarPerfil({super.key, required this.perfil, required this.cor, this.tamanho = 36});

  final Perfil perfil;
  final Color cor;
  final double tamanho;

  @override
  Widget build(BuildContext context) => Container(
    width: tamanho,
    height: tamanho,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
    child: Text(
      perfil.inicial,
      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: tamanho * 0.44),
    ),
  );
}

/// Quantos pedais a pessoa tem e quando foi o último (cartões da escolha).
final resumoDoPerfilProvider = FutureProvider.autoDispose.family<String, String>((ref, id) async {
  try {
    final e = ref.read(perfisProvider);
    final i = e.indice(id);
    if (i < 0) return '';
    final todos = await SqliteRidesStore(e.perfis[i].db ?? ref.read(databaseProvider)).stats();
    if (todos.isEmpty) return 'Ainda sem pedais';
    final ultimo = todos.map((s) => s.startedAt).reduce((a, b) => a.isAfter(b) ? a : b);
    return '${todos.length} ${todos.length == 1 ? 'pedal' : 'pedais'} · último em ${formatDate(ultimo)}';
  } catch (_) {
    return '';
  }
});

/// Fica por cima do app até alguém escolher (só com 2 pessoas ou mais no aparelho).
class PortaoQuemPedala extends ConsumerWidget {
  const PortaoQuemPedala({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final escolher = ref.watch(perfisProvider.select((e) => e.varios && !e.escolhido));
    return Stack(
      children: [
        child,
        if (escolher) const Positioned.fill(child: QuemVaiPedalarTela()),
      ],
    );
  }
}

/// “Quem vai pedalar?”: um cartão por pessoa.
class QuemVaiPedalarTela extends ConsumerWidget {
  const QuemVaiPedalarTela({super.key});

  static void _escolher(WidgetRef ref, String id) {
    ref.read(perfisProvider.notifier).escolher(id);
    // Os pedais dessa pessoa para a casa (só se ela tem endereço e algo mudou).
    final envio = ref.read(haEnvioProvider);
    Future.microtask(() async {
      try {
        await envio.aoAbrir();
      } catch (_) {
        // tenta na próxima vez
      }
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(perfisProvider);
    final temPainel = ref.watch(temPainelDaCasaProvider).value ?? false;
    return Material(
      color: AppColors.fundo,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                const Text('Quem vai pedalar?', style: AppText.titulo, textAlign: TextAlign.center),
                const SizedBox(height: 6),
                const Text(
                  'Cada um com os seus pedais, recordes e peso.',
                  style: AppText.subtitulo,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                for (final (i, p) in e.perfis.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CartaoPessoa(perfil: p, cor: corDoPerfil(i), onTap: () => _escolher(ref, p.id)),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Para trocar depois, toque na bolinha com a inicial, no topo.',
                  style: AppText.suave,
                  textAlign: TextAlign.center,
                ),
                if (temPainel) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton.icon(
                      onPressed: voltarAoPainel,
                      icon: const Icon(Icons.arrow_back_rounded),
                      label: const Text('Voltar ao painel da casa'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CartaoPessoa extends ConsumerWidget {
  const _CartaoPessoa({required this.perfil, required this.cor, required this.onTap});

  final Perfil perfil;
  final Color cor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resumo = ref.watch(resumoDoPerfilProvider(perfil.id)).value ?? '';
    return Semantics(
      button: true,
      label: 'Pedalar como ${perfil.nomeParaMostrar}',
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            AvatarPerfil(perfil: perfil, cor: cor, tamanho: 60),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    perfil.nomeParaMostrar,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.texto),
                  ),
                  if (resumo.isNotEmpty) Text(resumo, style: AppText.suave),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textoSuave, size: 28),
          ],
        ),
      ),
    );
  }
}

/// A bolinha de quem está pedalando, na barra do topo; tocar volta para a escolha.
class PerfilChip extends ConsumerWidget {
  const PerfilChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(perfisProvider);
    final p = e.perfilAtivo;
    if (!e.varios || p == null) return const SizedBox.shrink();
    return Semantics(
      button: true,
      label: 'Pedalando: ${p.nomeParaMostrar}. Trocar de pessoa',
      excludeSemantics: true,
      child: InkWell(
        key: const Key('perfil-chip'),
        customBorder: const CircleBorder(),
        onTap: () => ref.read(perfisProvider.notifier).trocar(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: AvatarPerfil(perfil: p, cor: corDoPerfil(e.indice(p.id)), tamanho: 36),
        ),
      ),
    );
  }
}

/// “Quem pedala neste aparelho” nos Ajustes (Você): a lista e o “Adicionar pessoa”.
class PessoasDoAparelho extends ConsumerWidget {
  const PessoasDoAparelho({super.key});

  Future<void> _adicionar(BuildContext context, WidgetRef ref) async {
    final nome = await showDialog<String>(context: context, builder: (_) => const _NomeDialog());
    if (nome == null || nome.trim().isEmpty) return;
    await ref.read(perfisProvider.notifier).adicionar(nome);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Pronto: ${nome.trim()} já pode pedalar aqui. Para trocar de pessoa, toque na bolinha do topo.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(perfisProvider);
    final perfis = e.perfis.isEmpty
        ? [Perfil(id: Perfil.idPrincipal, nome: ref.watch(settingsProvider).value?.nome ?? '')]
        : e.perfis;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Quem pedala neste aparelho', style: AppText.secao),
        const SizedBox(height: 4),
        const Text(
          'Cada pessoa tem os seus pedais, recordes, peso e treinos. As rotas e a bike são de todos.',
          style: AppText.suave,
        ),
        const SizedBox(height: 10),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, p) in perfis.indexed)
                ListTile(
                  leading: AvatarPerfil(perfil: p, cor: corDoPerfil(i)),
                  title: Text(p.nomeParaMostrar, style: AppText.corpoForte),
                  subtitle: p.id == e.ativo && perfis.length > 1
                      ? const Text('Pedalando agora: estes ajustes são desta pessoa', style: AppText.suave)
                      : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('adicionar-pessoa'),
          onPressed: () => _adicionar(context, ref),
          icon: const Icon(Icons.person_add_alt_1_outlined),
          label: const Text('Adicionar pessoa'),
        ),
      ],
    );
  }
}

class _NomeDialog extends StatefulWidget {
  const _NomeDialog();

  @override
  State<_NomeDialog> createState() => _NomeDialogState();
}

class _NomeDialogState extends State<_NomeDialog> {
  final _nome = TextEditingController();

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Adicionar pessoa'),
    content: TextField(
      key: const Key('nome-pessoa'),
      controller: _nome,
      autofocus: true,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(labelText: 'Nome', hintText: 'Como quer ser chamada'),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: () => Navigator.pop(context, _nome.text), child: const Text('Adicionar')),
    ],
  );
}
