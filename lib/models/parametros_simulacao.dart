class ParametrosSimulacao {
  final double preco, volatilidade, retorno, dyMedio, cdiAnual;
  final int anos;
  const ParametrosSimulacao(
    this.preco,
    this.volatilidade,
    this.retorno,
    this.anos,
    this.dyMedio,
    this.cdiAnual,
  );

  Map<String, num> toJson() => {
    'preco': preco,
    'sigma': volatilidade / 100,
    'mu': retorno / 100,
    'anos': anos,
    'dy_medio': dyMedio / 100,
    'cdi_anual': cdiAnual / 100,
  };
}
