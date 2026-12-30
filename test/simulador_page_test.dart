import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:simulador_montecarlo_1m/screens/simulador_page.dart';
import 'package:simulador_montecarlo_1m/services/api_service.dart';

import 'respostas.dart';

void main() {
  final campos = find.byType(TextField);
  final botao = find.textContaining('Simular 10');

  Future<void> abrir(
    WidgetTester t,
    MockClient cliente, {
    double largura = 1220,
  }) async {
    await t.binding.setSurfaceSize(Size(largura, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(home: SimuladorPage(api: ApiService(cliente))),
    );
    await t.enterText(campos.first, 'petr4');
    await t.tap(find.text('Consultar'));
    await t.pump();
  }

  Future<void> calcular(WidgetTester t) async {
    await t.ensureVisible(botao);
    await t.pumpAndSettle();
    await t.tap(botao);
    await t.pumpAndSettle();
  }

  testWidgets(
    'Histórico parcial, preenchimento manual e 7 de 10 acima do CDI',
    (t) async {
      var posts = 0;
      await abrir(
        t,
        MockClient((req) async {
          if (req.method == 'GET') return consulta();
          posts++;
          expect(jsonDecode(req.body), {
            'preco': 30.5,
            'sigma': 0.255,
            'mu': -0.012,
            'anos': 4,
            'dy_medio': 0.05,
            'cdi_anual': 0.1,
          });
          return simulacao();
        }),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('DY médio indisponível'), findsOneWidget);
      expect(find.textContaining('Sem fonte em 2025'), findsOneWidget);
      expect(t.widget<TextField>(campos.at(1)).controller!.text, '30,5');
      expect(t.widget<TextField>(campos.at(2)).controller!.text, '25,00');
      await t.enterText(campos.at(6), '10');
      await calcular(t);
      expect(posts, 0);
      await t.enterText(campos.at(2), '25,5');
      await t.enterText(campos.at(3), '-1.2');
      await t.enterText(campos.at(5), '5');
      await t.pumpAndSettle();
      expect(find.textContaining('manualmente'), findsWidgets);
      await calcular(t);
      expect(posts, 1);
      expect(find.text('70,00%'), findsOneWidget);
      expect(find.text('Mediana (P50)'), findsOneWidget);
      expect(find.text('P90'), findsOneWidget);
      expect(find.text('25,00 p.p.'), findsNWidgets(3));
      await t.enterText(campos.at(6), '9');
      await t.pumpAndSettle();
      expect(find.text('P90'), findsNothing);
      await t.enterText(campos.first, 'VALE3');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(campos.at(5)).controller!.text, isEmpty);
      expect(find.textContaining('Sem fonte'), findsNothing);
    },
  );

  testWidgets(
    'Usa média histórica, separa projeção e aceita prazo de dois anos',
    (t) async {
      var posts = 0;
      await abrir(
        t,
        MockClient((req) async {
          if (req.method == 'GET') return consulta(completa: true);
          posts++;
          expect(jsonDecode(req.body)['dy_medio'], 0.05);
          expect(jsonDecode(req.body)['anos'], 2);
          return simulacao();
        }),
        largura: 540,
      );
      await t.pumpAndSettle();
      expect(find.textContaining('2022 a 2025'), findsOneWidget);
      expect(find.textContaining('9,00%'), findsOneWidget);
      expect(t.widget<TextField>(campos.at(5)).controller!.text, '5');
      await t.enterText(campos.at(4), '2,5');
      await t.enterText(campos.at(6), '10');
      await calcular(t);
      expect(posts, 0);
      await t.enterText(campos.at(4), '2');
      await t.enterText(campos.at(6), '-100');
      await calcular(t);
      expect(posts, 0);
      await t.enterText(campos.at(6), '10.0');
      await calcular(t);
      expect(posts, 1);
      expect(find.byType(DataTable), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Ignora consulta atrasada após trocar o ticker', (t) async {
    final espera = Completer<http.Response>();
    await abrir(t, MockClient((req) => espera.future));
    expect(find.textContaining('Consultando'), findsOneWidget);
    await t.enterText(campos.first, 'VALE3');
    espera.complete(consulta(completa: true));
    await t.pumpAndSettle();
    for (final i in [1, 2, 5]) {
      expect(t.widget<TextField>(campos.at(i)).controller!.text, isEmpty);
    }
    expect(find.text('Fechamento'), findsNothing);
  });
}
