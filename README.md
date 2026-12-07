# ATMOS IQ — V0.3

Inteligência meteorológica pessoal para o Garmin Instinct 3 Solar 45 mm.
Observe. Understand. Anticipate.

Arquitetura direta (Caderno de Encargos V1): só uma app Connect IQ em Monkey C. Os pedidos HTTPS
saem do relógio por `Communications.makeWebRequest()` e o Garmin Connect do telemóvel faz de
gateway. Não há app Android nem servidor.

Guia de utilização (cada ecrã, como ler, exemplos de decisão): [docs/GUIA_ATMOS_IQ.txt](docs/GUIA_ATMOS_IQ.txt).

## O que a V0.3 faz

- **Fonte atmosférica:** Open-Meteo Forecast (sem chave). Um pedido traz 6 h passadas e 24 h previstas,
  hora a hora: temperatura, sensação térmica, precipitação, probabilidade de precipitação, vento
  médio, rajada, direção, pressão ao nível do mar, código do tempo (OMM) e dia/noite.
  Resposta medida com 7 variáveis: ~1,8 KB (as 3 novas ainda por medir).
- **Fonte marítima:** Open-Meteo Marine (sem chave), ponto no mar definido pelo utilizador nas
  definições (sem ponto, o mar fica desligado), `cell_selection=sea`, mesma janela de 30 h. 15 variáveis:
  onda total, ondulação principal (período de **pico**), vaga, 2.ª ondulação, corrente, nível do
  mar (maré + meteorologia), barómetro invertido, temperatura da água. Resposta: ~3,5 KB.
  Ficaram fora do pedido do caderno, por medição: `wave_peak_period` (sempre vazio) e
  `wind_wave_peak_period` (1 s sem ondas de vento); `swell_wave_period` médio e direção/período
  da vaga não são usados no relógio.
- **Fila sequencial (caderno 3.2):** atmosférico e depois marítimo, um pedido de cada vez; cada
  fonte tem cache e estado próprios e a falha de uma não impede a outra.
- **Cache offline:** a previsão é validada e normalizada em inteiros escalados (Store.mc) e só
  substitui a anterior se for válida. Valores em falta ficam `null`, nunca zero.
- **Segundo plano (modo ECO):** de 4 em 4 h (2/4/6 h nas definições), só as fontes cuja cache
  esteja velha, seja de outro local (>~10 km) ou acabe nas próximas 6 h.
- **Glance** (164×61 px): idade dos dados (com "!" se velhos), temperatura em grande, vento e
  pressão, e um aviso prioritário (chuva agora ou em <3 h e pressão a cair depressa em caixa
  branca; chuva mais tarde; ou "SEM CHUVA PRÓX. 22H"). As duas primeiras linhas cabem à
  esquerda da janela circular, para quando o glance está no topo da lista.
- **App, 4 ecrãs principais** (branco sobre preto, Roboto Condensed, ícones que mudam com os dados):
  - **Visão Geral:** data, ícone do tempo (código OMM, dia/noite), temperatura e sensação térmica,
    vento e rajada, probabilidade de chuva (máx. nas próximas 3 h). Janela circular e cápsula com
    o veredicto: ✓ *Condições favoráveis*, ! *Atenção: vento/chuva/…*, ✕ *Condições adversas*.
  - **Alertas:** risco calculado nas próximas 6 h (trovoada, vento, chuva, mar, pressão, neve,
    nevoeiro), título (*VENTO FORTE*, *TEMPO A DETERIORAR* quando há 2 ou mais riscos, *SEM
    ALERTAS*…), quando começa, rajada e chuva máximas e recomendação (*Evitar zonas expostas*,
    *Levar impermeável*, *Procurar abrigo*…). São indicadores calculados, **não avisos oficiais**.
  - **Linha do Tempo:** temperatura (linha com pontos) e chuva (barras por classe) nas próximas
    6 h, amplitude térmica, vento máximo e **janela ideal** (próximas 24 h: o maior período seguido
    ≥ 2 h seco, prob. < 40 %, rajada < 40 km/h, de dia, sem nevoeiro). A janela circular mostra a
    tendência da temperatura (barras a subir, a descer ou iguais).
  - **Mar & Tempo:** perfil de 12 h (ondas desenhadas com a altura prevista, maré em linha), onda,
    período de pico, maré com seta (enche/vaza/estofo), temperatura da água e estado do mar pela
    escala de Douglas (*Mar chão* … *Mar muito agitado* …).
- **Páginas de detalhe:** Weather Timeline e Marine Timeline (12 h com cursor e valores exatos) e
  o **API Monitor** (estado por fonte, posição, memória, botão de atualização).

### Botões

| Onde                 | UP / DOWN                  | GPS                                                       | BACK                       |
| -------------------- | -------------------------- | --------------------------------------------------------- | -------------------------- |
| Ecrãs principais     | ecrã anterior / seguinte (Visão Geral → Alertas → Linha do Tempo → Mar → API Monitor) | abre a Timeline (do mar, a partir de Mar & Tempo); Monitor → atualizar | sai |
| Timelines            | hora anterior / seguinte   | abre/fecha valores exatos                                 | volta ao ecrã de onde veio |

MENU (UP premido) nas Timelines troca terra ↔ mar sem perder a hora nem o detalhe.

Mudar de página nunca faz pedidos. Pedidos em primeiro plano só ao abrir a app (se o segundo
plano não chegou) ou com GPS no Monitor (no mínimo 60 s entre pedidos).

### Posição

Por ordem: posição fixa das definições → última posição do relógio (sem ligar o GPS) → última
guardada → estação do Garmin Weather. Se não houver nenhuma, faz uma leitura única do GPS. Não
há posição por omissão.

## Critérios meteorológicos (explicáveis, a calibrar)

- **Precipitação** por hora (critérios OMM): <0,1 mm sem chuva (traço), <2,5 fraca (barra vazia),
  <10 moderada, <50 forte, ≥50 muito forte (barras cheias, altura por classe). A hora *t* do
  Open-Meteo é a soma de (*t*−1 h, *t*], e o gráfico e a contagem respeitam isso.
- **Tendência da pressão** em 3 h: <1 hPa estável, <3 sobe/desce, <6 rápido, ≥6 subida/queda
  forte. É a pressão prevista pelo modelo (MSL), não o barómetro do relógio.
- **Maré:** estado pelo declive do nível do mar entre a hora anterior e a seguinte (<6 cm
  estofo, senão enche/vaza). Preia-mar e baixa-mar são os extremos locais da série horária, com o
  instante afinado pela parábola dos três pontos à volta. É o nível do mar do modelo
  (inclui efeito meteorológico; `IB` guarda o barómetro invertido), com exatidão limitada junto à
  costa: **não é uma tabela de marés oficial**.
- **Resolução:** 1 h. As contagens arredondam à hora; abaixo de 1 h mostram minutos.

## Medições (simulador, SDK 9.3.0, instinct3solar45mm)

|                                            | Medido   | Limite  |
| ------------------------------------------ | -------- | ------- |
| App, pico durante os pedidos (terra + mar) | 38,5 KB  | 124 KB  |
| App, a desenhar                            | 35–37 KB | 124 KB  |
| Glance                                     | 12,9 KB  | 27,9 KB |
| Resposta Open-Meteo                        | 1,8 KB   | —       |
| Resposta Open-Meteo Marine (15 variáveis)  | ~3,5 KB  | —       |

O pico do serviço em segundo plano (limite 32 KB) ainda **não foi medido**: falta o relógio
físico. A consola regista `ATMOS om|omm code=… mem=…` em cada pedido.

## Compilar

```
SDK="$APPDATA/Garmin/ConnectIQ/Sdks/connectiq-sdk-win-9.3.0-2026-10-20-95888f262"
java -jar "$SDK/bin/monkeybrains.jar" -o bin/atmos.prg -f monkey.jungle \
    -y <developer_key> -d instinct3solar45mm
```

Pacote para a loja: o mesmo com `--package-app -r -o bin/atmos-iq.iq` (sem `-d`).

## Testar

- `tools/test.sh`: 23 testes unitários (parsers terra e mar, chuva, índices, classes, tendência,
  marés, formatação, alertas, janela ideal, estado do mar, ícones)
  no simulador, que tem de estar aberto.
- `tools/sim.sh <página> [cursor] [detalhe]`: abre uma cópia de teste numa página, com posição
  fixa (`LAT`/`LON`, por omissão Lisboa) e estado limpo, e faz um pedido real. Exemplos:
  `tools/sim.sh 1` (Timeline), `tools/sim.sh 1 5 1` (valores exatos de daqui a 5 h),
  `LAT=53.27 LON=-9.05 tools/sim.sh 1` (um sítio com chuva), `tools/sim.sh 2 4 1` (mar daqui a
  4 h; ponto de teste `MLAT`/`MLON`).
- `tools/shot.ps1 -out <png>`: captura da janela do simulador.
- `tools/gen_fonts.py`: volta a gerar as fontes `f9`/`f13` (DejaVu) e `r13`/`r16`/`r20`/`r38`
  (Roboto Condensed Bold, OFL) (Pillow e numpy).
- `tools/gen_icons.py`: volta a gerar os ícones (fontes `ib` e `is`); com um caminho como
  argumento grava também folhas de pré-visualização.

## Publicar na loja Connect IQ

App nova e independente (UUID `cce109ace9d34d9ea20479f4caa13b99`), só para o
`instinct3solar45mm`.

1. Gerar o pacote (pede a chave de programador):
   ```
   java -jar "$SDK/bin/monkeybrains.jar" -o bin/atmos-iq.iq -f monkey.jungle        -y <developer_key> --package-app -r
   ```
2. Em https://apps.garmin.com/developer → *Upload an App*: carregar `bin/atmos-iq.iq`, tipo
   *Watch App*, e preencher nome, descrição, ícone da loja e capturas.
3. Para testar antes de publicar: submeter como **beta** (só visível para a conta do autor).

Instalada pela loja, as definições ficam na app Connect IQ do telemóvel (*Os meus dispositivos*
→ ATMOS IQ → *Definições*): posição fixa, ponto marítimo, intervalo e unidade do vento.

Imagens para a loja (pasta `store/`, geradas por scripts em `store/tools/`):

| Ficheiro | Medida | Gerado por |
|---|---|---|
| `store-icon-500.png`, `store-icon-1024.png` | 500×500, 1024×1024 | `make_icon.py` |
| `hero-1440x720.png` (texto em português) | 1440×720 | `make_hero.py` |
| `screenshots/01…09-*.png` (Visão Geral, Alertas, Linha do Tempo, Mar, Timeline, valores, Marine Timeline, API Monitor, glance) | 680×865, ≤150 KB | `capture.sh` + `crop.py` |
| `DESCRICAO.md` (descrição PT/EN, novidades, palavras-chave) | — | à mão |

As capturas usam dados reais do Open-Meteo para Bergen e o mar ao largo (vento, chuva e mar
agitado: mostram os alertas); `capture.sh` precisa do simulador aberto e livre durante ~6 min.

Notas para a submissão:
- **Privacidade:** a posição (3 casas decimais) e o ponto marítimo são enviados ao Open-Meteo,
  através do Garmin Connect. Nada mais sai do relógio.
- **Open-Meteo:** o plano sem chave é para uso não comercial; uma app gratuita cumpre. Uma app
  paga precisa do plano comercial do Open-Meteo.
- **Fontes de ecrã:** geradas por `tools/gen_fonts.py` a partir da DejaVu Sans Condensed Bold
  (licença livre, `tools/DejaVu-LICENSE.txt`) e da Roboto Condensed (SIL OFL 1.1,
  `tools/RobotoCondensed-OFL.txt`).

## Instalar por cabo (desenvolvimento)

Copiar `bin/atmos.prg` para `GARMIN/APPS/` do relógio. Neste modo as definições do telemóvel não
estão disponíveis: valem as de `resources/properties/properties.xml` (posição do relógio, mar
desligado). Para testar o mar por cabo, pôr um ponto em `MarineLat`/`MarineLon` só na cópia local. Para as ter, publicar como beta na
loja Connect IQ.

## Por validar no relógio físico

- Pedido real através do Garmin Connect (no simulador sai pela rede do PC).
- Serviço em segundo plano: memória, fiabilidade de 4 em 4 h, comportamento sem telemóvel (-104).
- Largura real do glance na lista e legibilidade ao sol.
- Consumo de bateria adicional.

## Próximos passos (V0.3)

- **Stormglass:** marés oficiais (extremos astronómicos, `tide/extremes/point`) e comparação de
  modelos, com orçamento diário (plano gratuito: 10 pedidos/dia) e tratamento de 401/402/429.
  A chave **nunca** vai para o repositório: ficará num ficheiro local ignorado pelo git
  (`secrets/`), só compilado para o relógio. Uma chave no relógio não é um segredo inviolável.
- **IPMA:** avisos oficiais, distinguidos dos indicadores calculados.
