import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/resultado_simulacao.dart';

final _numero = NumberFormat('#,##0.00', 'pt_BR');
String percentual(double fracao) => '${_numero.format(fracao * 100)}%';
String _reais(double valor) => 'R\$ ${_numero.format(valor)}';

class PainelResultado extends StatefulWidget {
  final ResultadoSimulacao resultado;
  const PainelResultado(this.resultado, {super.key});

  @override
  State<PainelResultado> createState() => _PainelResultadoState();
}

class _PainelResultadoState extends State<PainelResultado> {
  final horizontal = ScrollController();

  @override
  void dispose() {
    horizontal.dispose();
    super.dispose();
  }

  Widget destaque(String titulo, String valor) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xffe8f6ef),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo),
        const SizedBox(height: 6),
        Text(
          valor,
          style: const TextStyle(
            color: Color(0xff005546),
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );

  String formatar(String coluna, String linha) {
    final valor = widget.resultado.estatisticas[coluna]![linha]!;
    if (const {'preco', 'patrimonio', 'proventos'}.contains(coluna)) {
      return _reais(valor);
    }
    if (linha == 'desvio') return '${_numero.format(valor * 100)} p.p.';
    return percentual(valor);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.resultado;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final largura = box.maxWidth < 690
                ? box.maxWidth
                : (box.maxWidth - 24) / 3;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                destaque(
                  'Probabilidade de superar o CDI',
                  percentual(r.probabilidade),
                ),
                destaque('CDI acumulado', percentual(r.cdiAcumulado)),
                destaque('Rentabilidade total mediana', percentual(r.mediana)),
              ].map((item) => SizedBox(width: largura, child: item)).toList(),
            );
          },
        ),
        const SizedBox(height: 18),
        Text(
          '${r.anos} ${r.anos == 1 ? "ano" : "anos"}  •  ${NumberFormat.decimalPattern("pt_BR").format(r.quantidade)} cenários  •  CDI anual de ${percentual(r.cdiAnual)}  •  Valor final no CDI: ${_reais(r.patrimonioCdi)}',
        ),
        const SizedBox(height: 8),
        Text(
          'DY médio anual usado: ${percentual(r.dyMedio)}. Os proventos acumulados em percentual usam o preço inicial como base.',
        ),
        const SizedBox(height: 14),
        Scrollbar(
          controller: horizontal,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: horizontal,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 14),
            child: DataTable(
              horizontalMargin: 14,
              columnSpacing: 24,
              dataRowMinHeight: 44,
              dataRowMaxHeight: 50,
              headingRowColor: const WidgetStatePropertyAll(Color(0xff103e34)),
              headingTextStyle: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
              columns: [
                const DataColumn(label: Text('Estatística')),
                for (final titulo in ResultadoSimulacao.colunas.values)
                  DataColumn(
                    numeric: true,
                    label: Text(titulo, textAlign: TextAlign.right),
                  ),
              ],
              rows: [
                for (final linha in ResultadoSimulacao.linhas.entries)
                  DataRow(
                    color: linha.key == 'p50'
                        ? const WidgetStatePropertyAll(Color(0xffe8f6ef))
                        : null,
                    cells: [
                      DataCell(Text(linha.value)),
                      for (final coluna in ResultadoSimulacao.colunas.keys)
                        DataCell(Text(formatar(coluna, linha.key))),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const Text(
          'Valores brutos, antes de impostos e custos. Empates com o CDI ficam fora das vitórias. O desvio padrão populacional das taxas é expresso em pontos percentuais (p.p.).',
        ),
      ],
    );
  }
}
