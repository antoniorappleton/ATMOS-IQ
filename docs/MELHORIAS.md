# Melhorias do ATMOS IQ

Avaliação feita a 2026-12-16 sobre a V0.3 (commit b2a25da, "Redesign: 4 ecrãs").
O README tem o que a app faz. Este ficheiro diz o que ainda se pode melhorar, por ordem
de prioridade, e porquê.

## 1. Validar no relógio (bloqueia tudo o resto)

A app só correu no simulador. Antes de mexer em mais funções é preciso saber se a base
aguenta no aparelho:

- [ ] **Memória do serviço em segundo plano (limite 32 KB).** Nunca foi medida. O pico da
  app é 38,5 KB, mas o serviço só carrega o código `(:background)`. A consola mostra
  `ATMOS om code=… mem=…` em cada pedido: ligar o relógio por cabo e ler o log depois de
  um evento de 4 h. Se passar de ~28 KB, pedir menos variáveis ao Marine (hoje 15, ~3,5 KB).
- [ ] **Pedido real através do Garmin Connect** (no simulador o pedido sai pela rede do PC).
- [ ] **Sem telemóvel (-104).** Ver a mensagem no ecrã e se o glance mostra "!".
- [ ] **Glance:** largura real na lista e leitura ao sol.
- [ ] **Bateria:** comparar 2 dias com o modo ECO de 4 h e 2 dias sem a app. A app
  Watch Battery já faz este registo.

## 2. Correções pequenas (pouco esforço, evitam falhas raras)

1. **[feito 16/12] Gravar com `try/catch`.** `Store.saveForecast`, `Store.saveStatus` e `Locator.remember`
   chamam `Storage.setValue` sem proteção. Com o armazenamento cheio, o serviço em segundo
   plano termina com erro e a app pode fechar ao abrir. O Socorro Perto já teve este caso.
2. **[feito 16/12] Parar a fila com -104.** Hoje, sem telemóvel, a fila tenta o pedido do mar depois de
   o da terra já ter falhado. Com -104 (ou -2), parar a fila e marcar as duas fontes.
   Poupa bateria e tempo.
3. **Posição do serviço em segundo plano.** O serviço usa a última posição que a app
   guardou em `loc`. Quem só olha para o glance fica com a previsão do último sítio onde
   abriu a app. Melhoria: no `onTemporalEvent`, tentar também `Position.getInfo()`
   (não liga o GPS) e o `Weather.getCurrentConditions()`, se o serviço tiver acesso a eles.
   Confirmar primeiro no aparelho.
4. **Logs na versão da loja.** Os `System.println` do `Fetch` ficam no `.iq`. Não fazem
   mal, mas gastam código no serviço de 32 KB. Pô-los atrás de uma anotação `(:debug)`.

## 3. Loja e alcance

5. **Estado da loja por confirmar.** Já existem `bin/atmos-iq.iq`, a descrição e as imagens
   em `store/`. Falta saber se a app foi submetida (beta ou pública). Próximo passo:
   submeter como beta e instalar pela loja, porque só assim as definições aparecem na
   app Connect IQ do telemóvel.
6. **Mais relógios.** Só existe o `instinct3solar45mm`. O Instinct 3 Solar 50 mm e o
   Instinct 3 AMOLED têm outros ecrãs. Os outros Instinct 2/3 de ecrã igual
   (176×176 com subecrã) entram quase sem trabalho. Cada relógio novo precisa de
   capturas e de testes no simulador.
7. **Inglês.** O manifest só tem `por`. A descrição da loja já tem texto EN. Traduzir
   `strings.xml` alarga muito o público, e os textos do ecrã são curtos.

## 4. Funções (próximas versões)

8. **Marés oficiais (Stormglass).** Já está no README. Custa 10 pedidos/dia no plano
   gratuito, por isso só pedir 1 vez por dia e guardar os extremos de 2 dias. A chave
   fica em `secrets/` e nunca vai para o repositório. Atenção: com a chave dentro do
   `.iq`, qualquer pessoa a pode extrair. Por isso, quando houver utilizadores, a chave
   deve ficar num Worker (como no Socorro Perto) e não no relógio.
9. **Avisos do IPMA.** Já está no README. O IPMA tem JSON público por distrito
   (`warnings_www.json`). Mostrar em separado dos alertas calculados. Também pode passar
   por um Worker, para enviar ao relógio só o distrito certo (a resposta completa é grande).
10. **Calibrar os critérios com dias reais.** Os limites de chuva, vento e pressão são
    "a calibrar". Registar 2 ou 3 semanas de previsões contra o tempo que fez (notas ou
    capturas) e ajustar.
11. **Complicação ou campo de dados.** Um campo de dados com o vento ou a chuva das
    próximas horas para usar durante atividades (surf, corrida). Só depois de o item 1
    estar fechado.

## 5. Organização do código

12. **Dividir `AtmosView.mc` (1009 linhas).** Tem os 4 ecrãs, os detalhes e o API Monitor.
    Separar por ecrã (`OverviewPage`, `AlertsPage`, `TimelinePage`, `SeaPage`) torna as
    alterações mais seguras. Não muda nada para o utilizador. Fazer só quando houver
    uma alteração grande a estes ecrãs.
13. **Testes sem simulador aberto.** Os 23 testes exigem o simulador aberto. Os parsers e
    o `Wx`/`Insight` podiam ter cópias em Python para correr num instante. Opcional.

## Dúvidas em aberto

- A app já foi submetida à loja (beta ou pública)? Ver o item 5.
- O serviço em segundo plano consegue ler `Position.getInfo()` no Instinct 3? Ver o item 3.

## 2026-12-16: segurança do relógio e dos dados

**Pedido:** fazer as melhorias com cuidado sobretudo com a segurança do relógio e dos dados.

**Verificado:**
- Não há segredos no histórico do git. O `.gitignore` já cobre `developer_key*`, `*.der`,
  `*.pem`, `secrets/` e os pacotes.
- Os pedidos levam só a posição com 3 casas decimais (~100 m) e o ponto marítimo. A consola
  regista o código e a memória, nunca a posição.

**Feito:**
- `Store.put()`: todas as gravações (previsões, estados e `loc`) passam por `try/catch`.
  Com a memória cheia, a app, o glance e o serviço não fecham, e fica a cache anterior.
- `Fetch`: com -104 (sem telemóvel), as fontes que faltam ficam marcadas com -104, sem
  tentar o pedido.

**Testado:** compila; 23/23 testes no simulador; pedido real (Lisboa, terra e mar) com o
ecrã Visão Geral correto, a 53,8/123,9 KB.

**Por decidir:**
- **Posição com 2 casas (~1 km) em vez de 3.** Esconde mais a morada. Mas o Open-Meteo
  corrige a temperatura pela altitude do ponto pedido, e na serra 1 km pode mudar a
  altitude em centenas de metros (1 a 3 °C). Fica com 3 casas até haver decisão.
- **Chave de assinatura do `.iq`.** `tools/test.sh` usa por omissão a chave do outro
  computador (`Tools/garmin-key`). Se a app já foi submetida à loja com essa chave, todas
  as versões têm de usar a mesma. Não gerei `.iq`: confirmar primeiro qual a chave.

**Decidido (16/12):**
- **Posição: fica com 3 casas (~100 m).** O utilizador preferiu temperaturas certas na serra.
- **Chave de assinatura: a do Desktop (`Desktop/Garmin/developer_key`).** O `atmos-iq.iq` de
  30/11 traz um `dev_key.pub` com o mesmo módulo que essa chave, e `Tools/garmin-key` não
  existe neste PC. `tools/sim.sh`, `tools/test.sh` e `store/tools/capture.sh` usam agora a
  chave do Desktop e, se ela faltar, `Tools/garmin-key`. Novo `bin/atmos-iq.iq` gerado com
  essa chave (não vai para o git). A cópia de segurança da chave está em
  `Desktop/Garmin/Chaves-backup/Garmin-Desktop/`.


## 2026-12-17: textos da loja, manual em PDF e preço

**Pedido:** atualizar o site com a evolução das apps, preparar a venda na loja Connect IQ e fazer manuais de utilização para descarregar do aroundwise.pt.

**Feito:** textos da loja revistos em `store/` (descrição PT/EN, novidades, link do manual, secção "Preço"). Manual em PDF: https://aroundwise.pt/uploads/manuais/atmos-iq.pdf (fonte em `appleton-labs-site/manuais/`). Regras de venda da Garmin em `appleton-labs-site/VENDA-APPS-GARMIN.md`: a Garmin fica com 15% do preço sem IVA; a taxa anual (100 USD) e a candidatura a merchant estão por confirmar no portal.

**Decisão sugerida:** não pôr preço enquanto usar a API gratuita do Open-Meteo (não comercial); antes, plano comercial com a chave num Worker. Os marcadores • da descrição passaram a - (a loja recusa •).
