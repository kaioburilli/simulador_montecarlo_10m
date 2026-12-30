import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:intl/intl.dart';

import '../models/dados_acao.dart';
import '../models/parametros_simulacao.dart';
import '../models/resultado_simulacao.dart';
import '../services/api_service.dart';
import 'painel_resultado.dart';

const verde = Color(0xff103e34);

final moeda = NumberFormat.currency(
  locale: 'pt_BR',
  symbol: r'R$',
  decimalDigits: 2,
);
String data(String iso) =>
    DateFormat('dd/MM/yyyy').format(DateTime.parse(iso.substring(0, 10)));
String decimal(double v) =>
    v.toString().replaceFirst(RegExp(r'\.0$'), '').replaceAll('.', ',');

class SimuladorPage extends StatefulWidget {
  final ApiService? api;
  const SimuladorPage({super.key, this.api});
  @override
  State<SimuladorPage> createState() => _Pagina();
}

class _Pagina extends State<SimuladorPage> {
  late final api = widget.api ?? ApiService();
  final ticker = TextEditingController();
  final preco = TextEditingController(),
      sigma = TextEditingController(),
      dy = TextEditingController(),
      cdi = TextEditingController();
  final mu = TextEditingController(text: '12'),
      prazo = TextEditingController(text: '4');
  final rolagem = ScrollController();
  final fim = GlobalKey();
  double? volatilidadeOriginal;
  bool dyManual = false;
  DadosAcao? acao;
  ResultadoSimulacao? resultado;
  String? erroConsulta, erroCalculo;
  bool consultando = false, calculando = false;
  int versao = 0;

  @override
  void dispose() {
    for (final c in [ticker, preco, sigma, dy, cdi, mu, prazo, rolagem]) {
      c.dispose();
    }
    if (widget.api == null) {
      api.close();
    }
    super.dispose();
  }

  void limpar() {
    versao++;
    consultando = false;
    acao = null;
    resultado = null;
    erroConsulta = null;
    erroCalculo = null;
    preco.clear();
    sigma.clear();
    volatilidadeOriginal = null;
    dy.clear();
    dyManual = false;
  }

  Future<void> consultar() async {
    if (consultando || calculando) return;
    setState(() {
      limpar();
      consultando = true;
    });
    final pedido = versao;
    try {
      final dados = await api.consultar(ticker.text);
      if (!mounted || versao != pedido) return;
      setState(() {
        acao = dados;
        preco.text = decimal(dados.preco);
        if (dados.sigma != null) {
          volatilidadeOriginal = dados.sigma! * 100;
          sigma.text = NumberFormat(
            '0.00',
            'pt_BR',
          ).format(volatilidadeOriginal);
        }
        if (dados.media != null) {
          dy.text = decimal(dados.media! * 100);
        }
      });
    } catch (e) {
      if (mounted && versao == pedido) {
        setState(() => erroConsulta = e.toString());
      }
    } finally {
      if (mounted && versao == pedido) setState(() => consultando = false);
    }
  }

  double ler(
    TextEditingController campo,
    String nome, {
    bool zero = false,
    bool negativo = false,
  }) {
    final v = double.tryParse(campo.text.trim().replaceAll(',', '.'));
    if (v == null || !v.isFinite || (!negativo && (zero ? v < 0 : v <= 0))) {
      throw ApiErro(
        'Confira $nome. Use um número ${negativo
            ? "finito"
            : zero
            ? "maior ou igual a zero"
            : "positivo"}.',
      );
    }
    return v;
  }

  Future<void> simular() async {
    if (consultando || calculando) return;
    final pedido = versao;
    setState(() {
      resultado = null;
      erroCalculo = null;
      calculando = true;
    });
    try {
      final anos = ler(prazo, 'o prazo');
      if (anos != anos.truncateToDouble() || anos > 9223372036854775807) {
        throw ApiErro('Informe o prazo em anos inteiros positivos.');
      }
      final taxa = ler(cdi, 'o CDI anual', negativo: true);
      if (taxa <= -100) throw ApiErro('O CDI deve ser maior que -100%.');
      final params = ParametrosSimulacao(
        ler(preco, 'o preço'),
        volatilidadeOriginal ?? ler(sigma, 'a volatilidade', zero: true),
        ler(mu, 'o retorno', negativo: true),
        anos.toInt(),
        ler(dy, 'o DY médio anual', zero: true),
        taxa,
      );
      final r = await api.simular(params);
      if (!mounted || pedido != versao) return;
      setState(() => resultado = r);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && fim.currentContext != null) {
          Scrollable.ensureVisible(
            fim.currentContext!,
            alignment: 0,
            duration: const Duration(milliseconds: 300),
          );
        }
      });
    } catch (e) {
      if (mounted && pedido == versao) {
        setState(() => erroCalculo = e.toString());
      }
    } finally {
      if (mounted) setState(() => calculando = false);
    }
  }

  Widget campo(TextEditingController c, String label, String unidade) =>
      TextField(
        controller: c,
        enabled: !calculando && !consultando,
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        decoration: InputDecoration(
          labelText: label,
          suffixText: unidade.isEmpty ? null : unidade,
        ),
        onChanged: (_) => setState(() {
          if (c == sigma) volatilidadeOriginal = null;
          if (c == dy) dyManual = true;
          resultado = null;
          erroCalculo = null;
        }),
      );

  Widget consulta() => painel(Icons.search, 'Consultar ação', [
    Row(
      children: [
        Expanded(
          child: TextField(
            controller: ticker,
            decoration: const InputDecoration(
              labelText: 'Código da ação',
              hintText: 'PETR4',
            ),
            onChanged: (_) => setState(limpar),
            onSubmitted: (_) => consultar(),
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(
          onPressed: consultando || calculando ? null : consultar,
          style: FilledButton.styleFrom(minimumSize: const Size(110, 52)),
          child: Text(consultando ? 'Consultando…' : 'Consultar'),
        ),
      ],
    ),
    if (consultando) const LinearProgressIndicator(),
    if (erroConsulta != null) erro(erroConsulta!),
    if (acao case final a?) ...[
      Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            a.ticker,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: verde,
            ),
          ),
          Text(
            moeda.format(a.preco),
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: verde,
            ),
          ),
          Text(a.tipo),
        ],
      ),
      Text(
        '${a.fonte} • ${data(a.data)} às ${a.data.substring(11, 16)} (Brasília) • ${a.atraso == null ? "Atraso não informado" : "Atraso de ${a.atraso} min"}',
      ),
      Text(
        a.sigma == null
            ? '${a.motivo} Informe a volatilidade manualmente.'
            : 'Volatilidade anualizada de ${decimal(double.parse((a.sigma! * 100).toStringAsFixed(2)))}% • ${a.retornos} retornos de ${data(a.inicio!)} a ${data(a.fim!)}',
      ),
      const Divider(height: 1),
      const Text(
        'DY médio anual — últimos 4 anos',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 17,
          color: verde,
        ),
      ),
      if (a.historico.isNotEmpty) ...[
        Text(
          '${a.historico.first.ano} a ${a.historico.last.ano} • ${a.ticker}',
        ),
        for (final item in a.historico)
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${item.ano}   ${item.taxa == null ? "Sem dados" : percentual(item.taxa!)}',
              ),
              if (item.taxa == 0) const Text('Sem proventos'),
              if (item.metodologia != null)
                Text(
                  const {
                        'PRECO_INICIAL': 'Preço inicial',
                        'PRECO_MEDIO': 'Preço médio',
                        'PRECO_FINAL': 'Preço final',
                      }[item.metodologia] ??
                      'Base desconhecida',
                ),
              for (final (i, url) in item.fontes.indexed)
                TextButton.icon(
                  onPressed: () => abrir(url),
                  icon: const Icon(Icons.open_in_new, size: 15),
                  label: Text('Fonte ${i + 1}'),
                ),
            ],
          ),
      ],
      if (a.media == null)
        Text(
          'DY médio indisponível. ${a.motivoDy ?? "Histórico incompleto."} Informe a taxa manualmente.',
        )
      else
        Text(
          'Média validada de ${percentual(a.media!)}',
          style: const TextStyle(fontWeight: FontWeight.bold, color: verde),
        ),
      InputDecorator(
        decoration: InputDecoration(
          labelText: 'DY projetado para ${a.ano} • só para consulta',
        ),
        child: a.dy == null
            ? const Text('Projeção indisponível')
            : Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${percentual(a.dy!.taxa)} em ${data(a.dy!.data)}'),
                  TextButton.icon(
                    onPressed: () => abrir(a.dy!.url),
                    label: const Text('Fonte'),
                    icon: const Icon(Icons.open_in_new, size: 16),
                  ),
                ],
              ),
      ),
    ],
  ]);

  Future<void> abrir(Uri url) async {
    if (url.scheme != 'https' || url.host.isEmpty) return;
    try {
      final processo = await Process.run('rundll32.exe', [
        'url.dll,FileProtocolHandler',
        url.toString(),
      ]);
      if (processo.exitCode == 0) return;
    } on ProcessException {
      /* O endereço pode ser copiado abaixo. */
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: SelectableText(url.toString())));
    }
  }

  Widget parametros() => painel(Icons.tune, 'Parâmetros', [
    LayoutBuilder(
      builder: (context, box) {
        final largura = box.maxWidth < 410
            ? box.maxWidth
            : (box.maxWidth - 16) / 2;
        return Wrap(
          spacing: 16,
          runSpacing: 20,
          children: [
            campo(preco, 'Preço inicial', r'R$'),
            campo(sigma, 'Volatilidade anual', '%'),
            campo(mu, 'Retorno anual do preço (μ)', '%'),
            campo(prazo, 'Prazo', 'anos'),
            campo(dy, 'DY médio anual', '%'),
            campo(cdi, 'CDI anual esperado (%)', ''),
          ].map((w) => SizedBox(width: largura, child: w)).toList(),
        );
      },
    ),
    if (!dyManual && acao?.media != null)
      const Text(
        'DY preenchido com a média validada pelo Gemini.',
        style: TextStyle(color: verde),
      ),
    if (dyManual && dy.text.isNotEmpty)
      const Text(
        'DY informado manualmente',
        style: TextStyle(color: verde, fontWeight: FontWeight.bold),
      ),
    const Text(
      'μ é a hipótese de crescimento do preço, sem proventos. O CDI anual e o DY são constantes durante o prazo escolhido.',
    ),
    const Text(
      'A cada ano, o DY incide sobre o preço de fechamento. Os proventos ficam em dinheiro, sem juros ou reinvestimento.',
    ),
    if (erroCalculo != null) erro(erroCalculo!),
    FilledButton.icon(
      onPressed: consultando || calculando ? null : simular,
      style: FilledButton.styleFrom(
        minimumSize: const Size(double.infinity, 54),
      ),
      icon: const Icon(Icons.play_arrow_rounded),
      label: Text(
        calculando ? 'Calculando…' : 'Simular 10 milhões de cenários',
      ),
    ),
  ]);

  Widget saida() => Container(
    key: fim,
    child: painel(Icons.bar_chart_rounded, 'Resultado por ação', [
      if (calculando) ...[
        const LinearProgressIndicator(),
        const Text('Calculando 10 milhões de cenários com proventos anuais…'),
      ] else if (resultado case final r?)
        PainelResultado(r)
      else ...[
        Center(
          child: CustomPaint(size: const Size(220, 86), painter: _Curva()),
        ),
        const Text(
          'Preencha os parâmetros para comparar o patrimônio da ação com a aplicação no CDI.',
          textAlign: TextAlign.center,
        ),
      ],
    ]),
  );

  Widget erro(String texto) =>
      Text(texto, style: TextStyle(color: Theme.of(context).colorScheme.error));

  Widget painel(IconData icone, String titulo, List<Widget> filhos) =>
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xffd5e7db)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icone, color: verde),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    titulo,
                    style: const TextStyle(
                      color: verde,
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            for (final filho in filhos) ...[const SizedBox(height: 16), filho],
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Scrollbar(
      controller: rolagem,
      child: SingleChildScrollView(
        controller: rolagem,
        padding: const EdgeInsets.all(22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Color(0xff006555),
                      foregroundColor: Colors.white,
                      child: Icon(Icons.insights),
                    ),
                    SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Simulador MonteCarlo 1M',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: verde,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                LayoutBuilder(
                  builder: (context, box) {
                    final entrada = Column(
                      children: [
                        consulta(),
                        const SizedBox(height: 16),
                        parametros(),
                      ],
                    );
                    if (box.maxWidth < 900) return entrada;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: consulta()),
                        const SizedBox(width: 18),
                        Expanded(child: parametros()),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                saida(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Curva extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final linha = Path();
    for (var i = 0; i <= 80; i++) {
      final x = i / 80;
      final y =
          size.height *
          (.92 - .82 * math.exp(-math.pow((x - .42) * 5, 2) / (1 + x)));
      if (i == 0) {
        linha.moveTo(0, y);
      } else {
        linha.lineTo(x * size.width, y);
      }
    }
    canvas.drawPath(linha, Paint()..color = const Color(0xffdbf2e7));
    canvas.drawPath(
      linha,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xff16846e),
    );
  }

  @override
  bool shouldRepaint(_Curva oldDelegate) => false;
}
