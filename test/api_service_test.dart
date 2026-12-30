import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:simulador_montecarlo_1m/models/parametros_simulacao.dart';
import 'package:simulador_montecarlo_1m/services/api_service.dart';

import 'respostas.dart';

void main() {
  test('Percentuais viram frações uma vez, incluindo DY e CDI', () async {
    final api = ApiService(
      MockClient((req) async {
        expect(req.method, 'POST');
        expect(req.url.path, '/simular');
        expect(jsonDecode(req.body), {
          'preco': 32.5,
          'sigma': 0.25,
          'mu': -0.05,
          'anos': 4,
          'dy_medio': 0.05,
          'cdi_anual': 0.1,
        });
        return simulacao();
      }),
    );
    final r = await api.simular(
      const ParametrosSimulacao(32.5, 25, -5, 4, 5, 10),
    );
    expect(r.estatisticas['preco']!['media'], 31.456);
  });
  test('Valida antes da consulta e preserva erro da API', () async {
    var chamadas = 0;
    final api = ApiService(
      MockClient((req) async {
        chamadas++;
        expect(req.url.path, '/acoes/PETR4');
        return http.Response(
          '{"detail":"Indisponível"}',
          502,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await expectLater(api.consultar('!!'), throwsA(isA<ApiErro>()));
    expect(chamadas, 0);
    await expectLater(
      api.consultar(' petr4 '),
      throwsA(predicate((e) => e.toString() == 'Indisponível')),
    );
    expect(chamadas, 1);
  });
}
