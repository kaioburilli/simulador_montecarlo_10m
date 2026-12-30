class DadosAcao {
  final String ticker, tipo, fonte, data;
  final double preco;
  final double? sigma;
  final String? inicio, fim, motivo;
  final int? retornos, atraso;
  final int ano;
  final Projecao? dy;
  final double? media;
  final String? motivoDy;
  final List<DyAnual> historico;

  DadosAcao.fromJson(Map<String, dynamic> json)
    : ticker = json['ticker'],
      preco = (json['preco'] as num).toDouble(),
      tipo = json['tipo'],
      fonte = json['fonte'],
      data = json['data'],
      sigma = (json['sigma'] as num?)?.toDouble(),
      inicio = json['inicio'],
      fim = json['fim'],
      motivo = json['motivo'],
      retornos = json['retornos'],
      atraso = json['atraso'],
      ano = json['ano'],
      media = (json['historico_dy']?['media'] as num?)?.toDouble(),
      motivoDy = json['historico_dy']?['motivo'],
      historico = [
        for (final valor in json['historico_dy']?['valores'] ?? [])
          DyAnual.fromJson(valor),
      ],
      dy = json['dy'] == null ? null : Projecao.fromJson(json['dy']);
}

class Projecao {
  final double taxa;
  final String data;
  final Uri url;
  Projecao.fromJson(Map<String, dynamic> json)
    : taxa = (json['taxa'] as num).toDouble(),
      data = json['data'],
      url = Uri.parse(json['url']);
}

class DyAnual {
  final int ano;
  final double? taxa;
  final List<Uri> fontes;
  final String? metodologia;
  DyAnual.fromJson(Map<String, dynamic> json)
    : ano = json['ano'],
      taxa = (json['taxa'] as num?)?.toDouble(),
      metodologia = json['metodologia'],
      fontes = [for (final url in json['fontes']) Uri.parse(url)];
}
