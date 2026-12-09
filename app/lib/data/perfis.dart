import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'db/app_database.dart';
import 'settings_store.dart';

/// Uma pessoa que pedala neste aparelho (08/12/2026: no tablet da casa pedalam o Estéfano e a
/// Duda). Cada uma tem o próprio banco (pedais, ajustes, treinos montados); as rotas e a bike
/// ficam no banco principal, o de sempre. Num celular com uma pessoa só, nada muda.
class Perfil {
  const Perfil({required this.id, required this.nome, this.db});

  static const idPrincipal = 'principal';

  final String id;

  /// O “Seu nome” dos Ajustes dessa pessoa; vazio = sem nome.
  final String nome;

  /// O banco dessa pessoa; null = o principal (`databaseProvider`).
  final Database? db;

  bool get principal => id == idPrincipal;

  String get nomeParaMostrar {
    final n = nome.trim();
    if (n.isNotEmpty) return n;
    return principal ? 'Eu' : 'Sem nome';
  }

  String get inicial => nomeParaMostrar.substring(0, 1).toUpperCase();

  Perfil comNome(String novo) => Perfil(id: id, nome: novo, db: db);
}

/// Onde ficam os bancos das outras pessoas: `pedal_local_p<número>.db`, ao lado do principal.
/// A lista de pessoas é a lista desses arquivos (nada de arquivo de controle que possa se perder).
abstract class BancosDosPerfis {
  /// Os ids das pessoas além da principal, na ordem em que foram criadas.
  Future<List<String>> ids();

  /// Abre (ou cria) o banco de uma pessoa.
  Future<Database> abrir(String id);
}

class PastaBancosDosPerfis implements BancosDosPerfis {
  PastaBancosDosPerfis({this.factory, this.pasta});

  /// Nos testes, `databaseFactoryFfi`; null = o do Android.
  final DatabaseFactory? factory;

  /// Nos testes, uma pasta temporária; null = a pasta dos bancos do app.
  final String? pasta;

  static final _arquivo = RegExp(r'^pedal_local_(p\d+)\.db$');

  static String nomeDoArquivo(String id) => 'pedal_local_$id.db';

  Future<String> _onde() async => pasta ?? await (factory ?? databaseFactory).getDatabasesPath();

  @override
  Future<List<String>> ids() async {
    final pasta = Directory(await _onde());
    if (!await pasta.exists()) return const [];
    final ids = <String>[];
    await for (final f in pasta.list()) {
      if (f is! File) continue;
      final m = _arquivo.firstMatch(p.basename(f.path));
      if (m != null) ids.add(m.group(1)!);
    }
    // p<milissegundos>: a ordem dos números é a ordem de criação
    ids.sort((a, b) => (int.tryParse(a.substring(1)) ?? 0).compareTo(int.tryParse(b.substring(1)) ?? 0));
    return ids;
  }

  @override
  Future<Database> abrir(String id) async =>
      openAppDatabase(factory: factory, path: p.join(await _onde(), nomeDoArquivo(id)));
}

/// A principal e as outras pessoas, com os nomes dos Ajustes de cada uma. Um banco que não abre
/// fica de fora (o arquivo continua lá; os pedais não se perdem).
Future<List<Perfil>> carregarPerfis(Database principal, BancosDosPerfis bancos) async {
  final perfis = [Perfil(id: Perfil.idPrincipal, nome: (await SqliteSettingsStore(principal).load()).nome ?? '')];
  for (final id in await bancos.ids()) {
    try {
      final db = await bancos.abrir(id);
      perfis.add(Perfil(id: id, nome: (await SqliteSettingsStore(db).load()).nome ?? '', db: db));
    } catch (_) {
      // banco estragado ou de uma versão mais nova: fica de fora desta vez
    }
  }
  return perfis;
}

class PerfisEstado {
  const PerfisEstado({this.perfis = const [], this.ativo = Perfil.idPrincipal, this.escolhido = true});

  /// A principal primeiro. Vazio = só a principal (testes e celulares sem as outras).
  final List<Perfil> perfis;

  /// Quem está pedalando agora.
  final String ativo;

  /// Já escolheu nesta abertura (ou não precisa escolher).
  final bool escolhido;

  bool get varios => perfis.length > 1;

  Perfil? get perfilAtivo {
    for (final p in perfis) {
      if (p.id == ativo) return p;
    }
    return null;
  }

  /// A posição da pessoa (decide a cor da bolinha); -1 = não existe.
  int indice(String id) => perfis.indexWhere((p) => p.id == id);

  PerfisEstado copyWith({List<Perfil>? perfis, String? ativo, bool? escolhido}) => PerfisEstado(
    perfis: perfis ?? this.perfis,
    ativo: ativo ?? this.ativo,
    escolhido: escolhido ?? this.escolhido,
  );
}

/// As pessoas lidas no main(), antes de o app desenhar. Sem sobrescrever: só a principal.
final perfisIniciaisProvider = Provider<List<Perfil>>((ref) => const []);

final bancosDosPerfisProvider = Provider<BancosDosPerfis>((ref) => PastaBancosDosPerfis());

final perfisProvider = NotifierProvider<PerfisController, PerfisEstado>(PerfisController.new);

class PerfisController extends Notifier<PerfisEstado> {
  @override
  PerfisEstado build() {
    final perfis = ref.watch(perfisIniciaisProvider);
    return PerfisEstado(perfis: perfis, escolhido: perfis.length < 2);
  }

  /// Quem vai pedalar agora.
  void escolher(String id) {
    if (state.indice(id) < 0) return;
    state = state.copyWith(ativo: id, escolhido: true);
  }

  /// Mostra de novo a tela “Quem vai pedalar?” (toque na bolinha do topo).
  void trocar() {
    if (state.varios) state = state.copyWith(escolhido: false);
  }

  /// O nome mudou nos Ajustes dessa pessoa.
  void renomear(String id, String nome) {
    if (state.indice(id) < 0) return;
    state = state.copyWith(perfis: [for (final p in state.perfis) p.id == id ? p.comNome(nome) : p]);
  }

  /// Cria o banco de uma pessoa nova, com o nome dela. Não muda quem está pedalando.
  Future<Perfil> adicionar(String nome) async {
    final limpo = nome.trim();
    final id = 'p${clock.now().millisecondsSinceEpoch}';
    final db = await ref.read(bancosDosPerfisProvider).abrir(id);
    await SqliteSettingsStore(db).save(AppSettings(nome: limpo.isEmpty ? null : limpo));
    final novo = Perfil(id: id, nome: limpo, db: db);
    final antes = state.perfis.isEmpty ? const [Perfil(id: Perfil.idPrincipal, nome: '')] : state.perfis;
    state = state.copyWith(perfis: [...antes, novo]);
    return novo;
  }
}
