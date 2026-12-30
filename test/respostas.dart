import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:simulador_montecarlo_1m/models/resultado_simulacao.dart';

http.Response consulta({bool completa = false}) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'ticker': 'PETR4',
      'preco': 30.5,
      'tipo': 'Fechamento',
      'fonte': 'brapi',
      'data': '2026-12-10T12:00:00-03:00',
      'sigma': 0.25,
      'inicio': '2025-12-01',
      'fim': '2026-12-10',
      'retornos': 252,
      'ano': 2027,
      'dy': {
        'taxa': 0.09,
        'data': '2026-12-01',
        'url': 'https://example.org/2027',
      },
      'historico_dy': {
        'media': completa ? 0.05 : null,
        'motivo': completa ? null : 'Sem fonte em 2025.',
        'valores': [
          for (var i = 0; i < 4; i++)
            {
              'ano': 2022 + i,
              'taxa': i == 3 && !completa ? null : 0.02 * (i + 1),
              'fontes': i == 3 && !completa
                  ? []
                  : ['https://example.org/${2022 + i}'],
              'metodologia': 'PRECO_FINAL',
            },
        ],
      },
    }),
  ),
  200,
);

http.Response simulacao() => http.Response(
  jsonEncode({
    'quantidade': 10000000,
    'anos': 4,
    'probabilidade_superar_cdi': 0.7,
    'dy_medio': 0.05,
    'cdi_anual': 0.1,
    'cdi_acumulado': 0.4641,
    'patrimonio_cdi': 44.65505,
    'estatisticas': {
      for (final chave in ResultadoSimulacao.colunas.keys)
        chave: {
          for (final linha in ResultadoSimulacao.linhas.keys)
            linha: chave == 'preco' ? 31.456 : 0.25,
        },
    },
  }),
  200,
);
