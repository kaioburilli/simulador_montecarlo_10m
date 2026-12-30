class ResultadoSimulacao {
  final int quantidade, anos;
  final double probabilidade, cdiAcumulado, patrimonioCdi, dyMedio, cdiAnual;
  final Map<String, Map<String, double>> estatisticas;

  static const linhas = {
    'media': 'Média',
    'p5': 'P5',
    'p20': 'P20',
    'p50': 'Mediana (P50)',
    'p70': 'P70',
    'p90': 'P90',
    'p95': 'P95',
    'desvio': 'Desvio padrão',
  };
  static const colunas = {
    'preco': 'Preço final\nR\$ por ação',
    'valorizacao': 'Valorização\ndo preço (%)',
    'proventos': 'Proventos\nR\$ por ação',
    'retorno_proventos': 'Proventos sobre\no preço inicial (%)',
    'patrimonio': 'Patrimônio final\nR\$ por ação',
    'rentabilidade_total': 'Rentabilidade\ntotal (%)',
  };

  double get mediana => estatisticas['rentabilidade_total']!['p50']!;

  ResultadoSimulacao.fromJson(Map<String, dynamic> json)
    : quantidade = json['quantidade'],
      anos = json['anos'],
      probabilidade = (json['probabilidade_superar_cdi'] as num).toDouble(),
      cdiAcumulado = (json['cdi_acumulado'] as num).toDouble(),
      patrimonioCdi = (json['patrimonio_cdi'] as num).toDouble(),
      dyMedio = (json['dy_medio'] as num).toDouble(),
      cdiAnual = (json['cdi_anual'] as num).toDouble(),
      estatisticas = {
        for (final chave in colunas.keys)
          chave: {
            for (final linha in linhas.keys)
              linha: (json['estatisticas'][chave][linha] as num).toDouble(),
          },
      };
}
