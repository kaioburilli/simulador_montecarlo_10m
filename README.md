# Simulador MonteCarlo 1M

**10 milhões de cenários por execução.** O simulador estima em quantos cenários uma ação da B3, somada aos proventos recebidos, termina o prazo com patrimônio maior que uma aplicação no CDI.

O **1M** é parte do nome original da janela, do pacote Dart e do repositório. A [função de simulação](backend/monte_carlo.py) usa `n=10_000_000`. A tela informa o número de cenários efetivamente calculados.

## Como usar

1. Digite um código como `PETR4` e clique em **Consultar**. Confira o preço, a data, a fonte e o atraso, quando informado. Se a fonte fornecer apenas o fechamento, a tela identifica esse valor.
2. Confira a volatilidade e os quatro DY anuais. Abra os links de cada ano para revisar as fontes. Você pode editar o preço, a volatilidade e o DY ou preencher os campos manualmente.
3. Defina o crescimento anual esperado do **preço** (μ), o prazo em anos inteiros e o CDI anual esperado. O exemplo inicial usa 12% para μ e quatro anos de prazo. A janela do DY continua com quatro anos, mesmo que você escolha outro prazo.
4. Clique em **Simular 10 milhões de cenários**. A tela destaca a probabilidade de superar o CDI, o CDI acumulado e a rentabilidade total mediana da ação.

Na tela, digite `5`, `5,00` ou `5.00` para informar 5%. Na API, essa taxa é `0.05`. O CDI anual é uma hipótese obrigatória do usuário.

## Dados e tecnologias

| Componente | Função |
|---|---|
| Flutter e Dart | Interface para Windows, edição das hipóteses, consulta das fontes e apresentação dos resultados |
| FastAPI | API em `127.0.0.1:8000`. O Flutter usa `GET /acoes/{ticker}` e `POST /simular` |
| [brapi](https://brapi.dev/docs/acoes) | Cotação da ação em reais e histórico diário de preços |
| [Gemini com Google Search](https://ai.google.dev/gemini-api/docs/google-search) | Pesquisas independentes do DY histórico e da projeção do próximo ano |
| Python e NumPy | Validação dos dados, simulação anual e cálculo das estatísticas |

A volatilidade anual é o desvio padrão amostral de 252 retornos logarítmicos diários, multiplicado por √252. O backend usa os últimos 253 fechamentos ajustados válidos, em ordem cronológica e sem datas repetidas. Se o histórico for insuficiente, a tela mantém a cotação disponível e permite digitar a volatilidade.

### Como o aplicativo confere o DY

O *dividend yield* (DY) médio usa os quatro anos-calendário completos anteriores à data de São Paulo. Por exemplo, uma consulta em 2026 considera 2022 a 2025. O Gemini pesquisa os percentuais anuais, a metodologia e a média. O backend confere o ticker, a classe da ação, os anos e as referências do Google Search vinculadas a cada valor.

A pesquisa considera dividendos e juros sobre capital próprio pagos no ano. Os quatro anos devem adotar a mesma base de preço (inicial, final ou médio). O Python recalcula a média aritmética e aceita diferença de até **0,01 ponto percentual** em relação à média pesquisada. Um ano com ausência de pagamentos confirmada entra com zero. Um ano sem informação deixa a média indisponível.

Quando faltam evidências, há conflito ou o Gemini falha, os valores válidos permanecem visíveis e o usuário precisa preencher o DY médio. A projeção do ano seguinte aparece em um campo separado e serve apenas para consulta.

## Como funciona a simulação

O modelo usa movimento browniano geométrico com um passo por ano. Cada cenário começa com o preço inicial e zero em caixa. Em cada ano, o NumPy sorteia um choque normal padrão independente por cenário, atualiza o preço e calcula os proventos sobre o fechamento.

```python
preco *= np.exp((mu - 0.5 * sigma**2) + sigma * Z)
proventos += preco * dy_medio
```

O crescimento esperado do preço (μ) exclui proventos. O DY permanece fixo, mas o valor recebido em reais varia com o fechamento de cada ano. Os proventos ficam em dinheiro, sem juros ou reinvestimento.

O backend reutiliza três vetores de 10 milhões de números de 64 bits (cerca de 240 MB somados). Eles guardam o preço corrente, o caixa e um espaço de trabalho. O Flutter recebe apenas o resumo agregado. Enquanto há uma simulação em andamento, outra solicitação de cálculo recebe HTTP 409.

### Exemplo hipotético com DY de 5% ao ano

Considere uma ação comprada por R$ 40,00 e mantida por dois anos.

| Ano | Fechamento | Proventos do ano | Proventos acumulados |
|---|---:|---:|---:|
| 1 | R$ 40,00 | R$ 2,00 | R$ 2,00 |
| 2 | R$ 60,00 | R$ 3,00 | **R$ 5,00** |

O patrimônio final é de **R$ 65,00 por ação**. A valorização do preço foi de 50% e os proventos representaram 12,5% do investimento inicial. A rentabilidade total chegou a **62,5% em dois anos**.

### Como interpretar a comparação com o CDI

O simulador compara valores brutos, antes de impostos e custos, usando o mesmo capital e prazo.

```python
patrimonio_acao = preco_final + proventos_acumulados
patrimonio_cdi = preco_inicial * (1 + cdi_anual) ** anos
rentabilidade_total = patrimonio_acao / preco_inicial - 1
probabilidade_superar_cdi = np.mean(patrimonio_acao > patrimonio_cdi)
```

Se a ação superar o CDI em 7 milhões dos 10 milhões de cenários, a probabilidade estimada nesse exemplo hipotético será de 70%. Empates ficam fora das vitórias. A comparação usa os valores antes do arredondamento para a tela.

A tabela mostra média, P5, P20, mediana (P50), P70, P90, P95 e desvio padrão populacional. Preço final, proventos e patrimônio aparecem em reais por ação. Valorização, proventos sobre o preço inicial e rentabilidade total aparecem em percentual, com desvios em pontos percentuais.

O cálculo soma preço e proventos dentro de cada cenário antes de obter os percentis. Por isso, a mediana do patrimônio final pode diferir da soma das medianas do preço e dos proventos.

## Como executar no Windows

Use o [Flutter para Windows](https://docs.flutter.dev/platform-integration/windows/setup) com o Dart compatível com o [pubspec.yaml](pubspec.yaml), Visual Studio com **Desenvolvimento para desktop com C++** e Python 3.12 com pip. Confira o ambiente com `flutter doctor -v`. Abra dois terminais PowerShell na pasta do repositório.

### 1. Preparar o backend

No primeiro terminal, configure o ambiente. O comando de cópia preserva um `.env` que já exista.

```powershell
cd backend
if (!(Test-Path .venv)) { python -m venv .venv }
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
if (!(Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
```

Preencha os campos localmente em `backend/.env`.

```dotenv
BRAPI_TOKEN=
GEMINI_API_KEY=
GEMINI_MODEL=
```

Use o token da brapi conforme seu plano, a chave do Gemini e o identificador de um modelo com Google Search. Reinicie a API após modificar o arquivo. O Git ignora o arquivo local. O [modelo de configuração](backend/.env.example) contém os três campos vazios.

### 2. Iniciar a API local

Ainda na pasta `backend`, inicie um único processo e mantenha o terminal aberto.

```powershell
.\.venv\Scripts\python.exe -m uvicorn main:app --host 127.0.0.1 --port 8000 --no-access-log
```

A [documentação interativa da API](http://127.0.0.1:8000/docs) mostra o formato dos parâmetros. As consultas externas são feitas pelo backend.

### 3. Abrir o aplicativo

No segundo terminal, na raiz do repositório, execute:

```powershell
flutter pub get
flutter run -d windows
```

## Testes e desempenho

Execute na raiz do repositório após instalar as dependências:

```powershell
flutter analyze
flutter test
.\backend\.venv\Scripts\python.exe -m pytest backend\tests -q
```

| Verificação local | Resultado |
|---|---|
| Análise estática do Flutter | Sem problemas |
| Testes Flutter | 5 passaram |
| Testes Python | 34 passaram. O Starlette emitiu um aviso de depreciação sobre o uso de httpx com TestClient |
| Cálculo de 10.000.000 de cenários por quatro anos | 1,70 s, incluindo estatísticas e excluindo consultas e tráfego HTTP |

A medição usou preço de R$ 40,00, μ de 12%, volatilidade de 25%, DY de 5%, CDI de 10% e semente 97. Esses parâmetros são hipotéticos. O tempo varia com o computador e o prazo.

Os testes usam respostas simuladas para as APIs externas. Cobrem a validação do DY de quatro anos, a conversão de percentuais, o preenchimento manual, a troca de ticker, os proventos anuais, os empates com o CDI e os percentis do patrimônio combinado.

## Limitações e verificações pendentes

O modelo mantém constantes μ, volatilidade, DY e CDI, com pagamentos aproximados pelo fechamento anual. A probabilidade de superar o CDI depende das hipóteses escolhidas. Mais cenários reduzem a variação aleatória da estimativa, mas não corrigem premissas inadequadas.

- A consulta real de PETR4 pela brapi já retornou cotação e volatilidade. O acesso a outros papéis depende do plano e da disponibilidade de histórico ajustado.
- As pesquisas reais de DY histórico e projetado ainda precisam de validação com uma chave do Gemini. O backend confere as citações vinculadas à resposta. A confirmação dos valores nas páginas originais depende da revisão das fontes pelo usuário.
- A compilação do executável Windows pelo fluxo padrão ainda precisa ser verificada em um ambiente com a carga de trabalho C++ do Visual Studio.
