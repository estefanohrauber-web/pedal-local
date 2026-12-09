import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pedal_local/data/db/app_database.dart';
import 'package:pedal_local/data/ha_envio.dart';
import 'package:pedal_local/data/perfis.dart';
import 'package:pedal_local/data/providers.dart';
import 'package:pedal_local/data/rides_store.dart';
import 'package:pedal_local/data/routes_store.dart';
import 'package:pedal_local/data/settings_store.dart';
import 'package:pedal_local/domain/power.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

RideRecord pedal(String id) => RideRecord(
      id: id,
      mode: RideMode.livre,
      startedAt: DateTime(2026, 12, 8, 20),
      movingTimeS: 600,
      distanceM: 5000,
      avgPowerW: 150,
      avgSpeedKmh: 30,
      gainM: 0,
      kcal: 90,
      completed: true,
    );

void main() {
  sqfliteFfiInit();
  late Directory pasta;

  setUp(() => pasta = Directory.systemTemp.createTempSync('perfis'));
  tearDown(() {
    try {
      pasta.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('comBikeDe troca só a bike e a calibração', () {
    const pessoa = AppSettings(nome: 'Duda', pesoKg: 60, metaSemanalKm: 30, ftp: 150, haEndereco: 'http://casa/d');
    const casa = AppSettings(
      nome: 'Estéfano',
      pesoKg: 75,
      modoPotencia: PowerMode.estimada,
      base: 0.7,
      fator: 0.3,
      ultimaBikeId: 'AA:BB',
      ultimaBikeNome: 'WINNEK',
      controleBike: false,
      voltasBotao: 8,
      limiteBotao: 6,
    );
    final s = pessoa.comBikeDe(casa);
    expect([s.nome, s.pesoKg, s.metaSemanalKm, s.ftp, s.haEndereco], ['Duda', 60, 30, 150, 'http://casa/d']);
    expect([s.modoPotencia, s.base, s.fator, s.ultimaBikeId, s.ultimaBikeNome, s.controleBike, s.voltasBotao, s.limiteBotao],
        [PowerMode.estimada, 0.7, 0.3, 'AA:BB', 'WINNEK', false, 8, 6]);
  });

  test('ajustes de outra pessoa: a bike vem e vai para a principal', () async {
    final principal = MemorySettingsStore(const AppSettings(nome: 'Estéfano', pesoKg: 75, ultimaBikeId: 'AA'));
    final duda = MemorySettingsStore(const AppSettings(nome: 'Duda', pesoKg: 60));
    final store = PerfilSettingsStore(duda, principal);

    final lido = await store.load();
    expect([lido.nome, lido.pesoKg, lido.ultimaBikeId], ['Duda', 60, 'AA']);

    await store.save(lido.copyWith(pesoKg: 61, ultimaBikeId: 'BB', voltasBotao: 9));
    final p = await principal.load();
    expect([p.nome, p.pesoKg, p.ultimaBikeId, p.voltasBotao], ['Estéfano', 75, 'BB', 9]);
    expect((await duda.load()).pesoKg, 61);
  });

  test('a lista de pessoas é a lista dos bancos pedal_local_p*.db', () async {
    for (final nome in ['pedal_local.db', 'pedal_local_p20.db', 'pedal_local_p3.db', 'pedal_local_p3.db-journal', 'outro.db']) {
      File(p.join(pasta.path, nome)).writeAsStringSync('');
    }
    final bancos = PastaBancosDosPerfis(factory: databaseFactoryFfi, pasta: pasta.path);
    expect(await bancos.ids(), ['p3', 'p20']);
  });

  test('cada pessoa com os seus pedais; rotas e bike da casa', () async {
    final principal = await openAppDatabase(factory: databaseFactoryFfi, path: p.join(pasta.path, 'pedal_local.db'));
    await SqliteSettingsStore(principal).save(const AppSettings(nome: 'Estéfano', ultimaBikeId: 'AA'));
    final bancos = PastaBancosDosPerfis(factory: databaseFactoryFfi, pasta: pasta.path);
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(principal),
      bancosDosPerfisProvider.overrideWithValue(bancos),
      perfisIniciaisProvider.overrideWithValue(await carregarPerfis(principal, bancos)),
    ]);
    addTearDown(c.dispose);

    expect(c.read(perfisProvider).varios, isFalse);
    expect(c.read(perfisProvider).escolhido, isTrue);
    await c.read(ridesStoreProvider).upsert(pedal('dele'));
    await c.read(routesStoreProvider).upsert(RouteRecord(
      id: 'r1',
      name: 'Volta do bairro',
      createdAt: DateTime(2026, 12, 8),
      waypoints: const [],
      points: const [],
      distanceM: 1000,
      gainM: 0,
      lossM: 0,
    ));

    final duda = await c.read(perfisProvider.notifier).adicionar('  Duda ');
    expect(c.read(perfisProvider).perfis.map((x) => x.nomeParaMostrar), ['Estéfano', 'Duda']);
    expect(c.read(perfisProvider).ativo, Perfil.idPrincipal); // adicionar não troca quem pedala

    c.read(perfisProvider.notifier).escolher(duda.id);
    expect(await c.read(ridesStoreProvider).recent(), isEmpty);
    await c.read(ridesStoreProvider).upsert(pedal('dela'));
    expect((await c.read(routesStoreProvider).all()).map((r) => r.id), ['r1']);
    final s = await c.read(settingsStoreProvider).load();
    expect([s.nome, s.ultimaBikeId], ['Duda', 'AA']);

    c.read(perfisProvider.notifier).escolher(Perfil.idPrincipal);
    expect((await c.read(ridesStoreProvider).recent()).map((r) => r.id), ['dele']);

    // na próxima abertura do app, a Duda continua lá
    final denovo = await carregarPerfis(principal, bancos);
    expect(denovo.map((x) => x.nome), ['Estéfano', 'Duda']);
    final c2 = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(principal),
      perfisIniciaisProvider.overrideWithValue(denovo),
    ]);
    addTearDown(c2.dispose);
    expect(c2.read(perfisProvider).escolhido, isFalse); // com 2 pessoas, pergunta quem vai pedalar
  });

  test('o estado do envio para a casa é um arquivo por pessoa', () {
    expect(arquivoDoPerfil('ha_envio', Perfil.idPrincipal), 'ha_envio.json');
    expect(arquivoDoPerfil('ha_envio', 'p12'), 'ha_envio_p12.json');
  });
}
