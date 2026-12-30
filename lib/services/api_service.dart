import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/dados_acao.dart';
import '../models/parametros_simulacao.dart';
import '../models/resultado_simulacao.dart';

class ApiService {
  final http.Client _client;
  ApiService([http.Client? client]) : _client = client ?? http.Client();

  void close() => _client.close();

  Future<DadosAcao> consultar(String codigo) async {
    final ticker = codigo.trim().toUpperCase();
    if (!RegExp(r'^[A-Z][A-Z0-9]{3}([3-8]|11)$').hasMatch(ticker)) {
      throw ApiErro('Código de ação inválido. Exemplo: PETR4.');
    }
    return DadosAcao.fromJson(await _enviar('/acoes/$ticker'));
  }

  Future<ResultadoSimulacao> simular(ParametrosSimulacao parametros) async =>
      ResultadoSimulacao.fromJson(
        await _enviar('/simular', parametros.toJson()),
      );

  Future<Map<String, dynamic>> _enviar(
    String caminho, [
    Map<String, num>? corpo,
  ]) async {
    final url = Uri.http('127.0.0.1:8000', caminho);
    try {
      final pedido = corpo == null
          ? _client.get(url)
          : _client.post(
              url,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(corpo),
            );
      final resposta = corpo == null
          ? await pedido.timeout(const Duration(seconds: 55))
          : await pedido;
      final dados =
          jsonDecode(utf8.decode(resposta.bodyBytes)) as Map<String, dynamic>;
      if (resposta.statusCode != 200) {
        throw ApiErro(
          dados['detail'] is String
              ? dados['detail'] as String
              : 'Erro na API local.',
        );
      }
      return dados;
    } on TimeoutException {
      throw ApiErro('A API demorou para responder. Tente novamente.');
    } on http.ClientException {
      throw ApiErro('Inicie a API local em 127.0.0.1:8000.');
    } on SocketException {
      throw ApiErro('Falha de conexão com a API local.');
    } on FormatException {
      throw ApiErro('Resposta inválida da API local.');
    }
  }
}

class ApiErro implements Exception {
  final String mensagem;
  ApiErro(this.mensagem);
  @override
  String toString() => mensagem;
}
