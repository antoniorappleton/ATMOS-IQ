# ATMOS IQ — textos para a loja Connect IQ

Copiar cada bloco para o campo correspondente em https://apps.garmin.com/developer.
Atualizado a 17/12/2026 (V0.3, 4 ecrãs). Os marcadores "•" passaram a "-": a loja trata "•" como emoji e recusa o texto.
A app está só em português; a descrição em inglês serve para quem procura na loja em inglês.

---

## Nome da app

ATMOS IQ

## Descrição curta (Português)

Tempo, alertas e mar no Instinct 3: decide em segundos se é boa altura para sair.

## Descrição (Português)

ATMOS IQ — Observe. Understand. Anticipate.

Inteligência meteorológica pessoal para o Instinct 3 Solar 45 mm. Quatro ecrãs essenciais,
feitos para ler num relance, com símbolos e mensagens que mudam com a previsão.

1. VISÃO GERAL — estado atual e decisão rápida
- Ícone do tempo (sol, nuvens, chuva, neve, nevoeiro, trovoada; dia e noite)
- Temperatura e sensação térmica, vento e rajada, probabilidade de chuva
- Veredicto na janela circular: Condições favoráveis, Atenção ou Condições adversas

2. ALERTAS — risco e recomendação
- Analisa as próximas 6 horas: rajadas, chuva forte, trovoada, queda da pressão, mar, neve e nevoeiro
- Diz quando começa ("Próx. 2 h", "Agora") e o que fazer: Evitar zonas expostas, Levar impermeável, Procurar abrigo…

3. LINHA DO TEMPO — evolução nas próximas horas
- Temperatura e chuva hora a hora nas próximas 6 h
- Janela ideal: o melhor período seco, de dia e sem vento forte nas próximas 24 h

4. MAR & TEMPO — maré, ondas e água
- Altura da onda, período de pico, maré (a encher ou a vazar) e temperatura da água
- Estado do mar pela escala de Douglas (Mar chão … Mar muito agitado)

E ainda:
- Timelines detalhadas de 12 h com cursor e valores exatos (terra e mar)
- Glance com o próximo aviso (ex.: "CHUVA EM 2H")
- Funciona sem rede com os últimos dados guardados; atualiza em segundo plano de 4 em 4 h (modo ECO)
- Não precisa de app no telemóvel nem de conta: só o Garmin Connect

Definições (app Connect IQ no telemóvel → ATMOS IQ → Definições):
- Posição fixa (opcional; sem ela usa a última posição do relógio)
- Ponto marítimo (latitude e longitude no mar) para ligar o ecrã do mar
- Intervalo de atualização (2, 4 ou 6 h) e unidade do vento (km/h ou nós)

Importante: os alertas são indicadores calculados a partir da previsão, não avisos
oficiais. Para avisos oficiais consulte o IPMA ou o serviço meteorológico local. A maré vem
de um modelo e não substitui uma tabela de marés oficial.

Privacidade: só a posição (arredondada a ~100 m) e o ponto marítimo são enviados ao
Open-Meteo, através do Garmin Connect. Nada mais sai do relógio.

Manual de utilização (PDF): aroundwise.pt/uploads/manuais/atmos-iq.pdf

Dados meteorológicos: Open-Meteo.com (CC BY 4.0).

## Description (English)

ATMOS IQ — Observe. Understand. Anticipate.

Personal weather intelligence for the Instinct 3 Solar 45 mm. Four essential screens, built
to be read at a glance, with symbols and messages that change with the forecast.
(The watch interface is in Portuguese.)

1. OVERVIEW — current conditions and a quick decision
- Weather icon (sun, clouds, rain, snow, fog, thunder; day and night)
- Temperature and feels-like, wind and gusts, chance of rain
- Verdict in the round window: favourable, caution or adverse conditions

2. ALERTS — risk and advice
- Looks at the next 6 hours: gusts, heavy rain, thunderstorms, falling pressure, sea, snow and fog
- Tells you when it starts and what to do: avoid exposed areas, take rain gear, seek shelter…

3. TIMELINE — the next hours
- Hourly temperature and rain for the next 6 hours
- Ideal window: the best dry, daylight, low-wind period in the next 24 hours

4. SEA & WEATHER — tide, waves and water
- Wave height, peak period, tide (rising or falling) and water temperature
- Sea state on the Douglas scale

Also:
- Detailed 12-hour land and marine timelines with a time cursor and exact values
- Glance with the next warning
- Works offline with the last saved data; background updates every 4 h (ECO mode)
- No phone app or account needed: just Garmin Connect

Settings (Connect IQ phone app → ATMOS IQ → Settings): fixed position (optional), marine
point to enable the sea screen, update interval (2/4/6 h), wind unit (km/h or knots).

Important: alerts are indicators calculated from the forecast, not official warnings. Tides
come from a model and are not an official tide table.

Privacy: only your position (rounded to ~100 m) and the marine point are sent to
Open-Meteo, through Garmin Connect. Nothing else leaves the watch.

User manual (PDF, Portuguese): aroundwise.pt/uploads/manuais/atmos-iq.pdf

Weather data: Open-Meteo.com (CC BY 4.0).

## Novidades desta versão / What's new

PT: Nova interface com 4 ecrãs essenciais (Visão Geral, Alertas, Linha do Tempo, Mar & Tempo),
ícones do tempo, alertas com recomendação, janela ideal e estado do mar.
EN: New interface with 4 essential screens (Overview, Alerts, Timeline, Sea & Weather), weather
icons, alerts with advice, ideal window and sea state.

## Categoria e palavras-chave

Categoria: Watch App → Weather (Tempo)
Palavras-chave: weather, tempo, meteorologia, alertas, chuva, vento, mar, maré, ondas, surf,
montanha, open-meteo, instinct

---

## Preço

**Ainda não pode ser paga.** A app usa a API gratuita do Open-Meteo, que é só para uso não
comercial: uma app paga conta como uso comercial. Antes de pôr preço:

1. Subscrever um plano comercial do Open-Meteo (https://open-meteo.com/en/pricing). Confirmar
   o preço e se inclui a Marine API.
2. A chave do plano não pode ir dentro do `.iq` (extrai-se do pacote): os pedidos passam por um
   Cloudflare Worker, como o do Socorro Perto, que junta a chave.
3. Validar no relógio uns dias (bateria do serviço em segundo plano, glance ao sol).
4. Preço sugerido: 2,99 a 3,99 (a Garmin fica com 15% do preço sem IVA).

Até lá, publicar grátis. Regras da Garmin e passos em `appleton-labs-site/VENDA-APPS-GARMIN.md`.
