# Estantes — app iOS de estantes virtuais para livros, jurídicos ou não

## Leia antes de qualquer tarefa
- `docs/PLANO.md` — arquitetura, decisões já tomadas (com motivo) e checklist de cada fase.
  Não reabra uma decisão registrada ali sem avisar o Ricardo e explicar por quê.
- `docs/aprendizado/fase-N.md` da fase atual — o que já foi feito e aprendido.
- `GLOSSARY.md` — termos do domínio (use-os em nomes, testes e textos; evite os sinônimos listados).

## Objetivo do projeto
Este projeto existe para **aprender**, não só para entregar um app. O dono do repositório
(Ricardo) quer entender a fundo cada camada — do repositório ao deploy: algoritmos,
padrões, funcionamento interno e, principalmente, **o porquê de cada escolha**.

## Stack
- iOS: Swift 5, SwiftUI, **Core Data**, Vision (`VNDetectBarcodesRequest`, `VNRecognizeTextRequest`,
  `VNDetectRectanglesRequest`), AVFoundation (câmera da capa e da ficha ou folha de rosto),
  VisionKit (`VNDocumentCameraViewController`, para o sumário); cliente do Supabase em `URLSession`
  (o `supabase-swift` exige Xcode 26)
- Backend: Supabase (Edge Function `identificar-livro` em TypeScript/Deno; Postgres + `pg_trgm` + `unaccent` e RPC
  `buscar_livro` só para a parte opcional do LexML)
- Identificação: OCR da Apple + Gemini, com revisão do usuário (chave só na Edge Function, nunca no app)
- Dados: dataset LexML filtrado para registros do tipo "Livro" (parte opcional, só livros jurídicos)
- CI: GitHub Actions, runner `macos-26` com Xcode 26 (testes em push no main e em PRs que mexem em `ios/`; `.ipa` sem assinatura no "Run workflow")
- Instalação no iPhone: Sideloadly com Apple ID gratuito (o app vale 7 dias)

## Ambiente: dois Xcodes (regra crítica)
O Mac do Ricardo (MacBook Pro 15" 2015) roda macOS Monterey com **Xcode 14.2 / Swift 5.7**.
A CI roda **Xcode 26**. Todo código precisa compilar nos dois. Portanto:
- Versão mínima iOS 16; `SWIFT_VERSION = 5.0`.
- **Proibido**: SwiftData, `@Observable`, macro `#Preview`, Swift Testing (`import Testing`),
  qualquer API marcada `@available(iOS 17, *)` ou mais nova sem `if #available`, macros em geral.
- Use: Core Data, `ObservableObject` + `@Published`, `PreviewProvider`, XCTest, `NavigationStack`.
- O projeto é gerado pelo XcodeGen a partir de `ios/project.yml` (`projectFormat: xcode14_0`).
  Nunca edite nem commite `Estantes.xcodeproj`. Arquivos novos em `ios/Estantes/` entram sozinhos.
- O Claude Code roda no próprio Mac (Monterey, apesar de não ser suportado oficialmente). Depois de
  mudar código Swift, rode `./scripts/testar.sh` antes de commitar: ele faz `cd ios && xcodegen generate`
  e `xcodebuild test -project Estantes.xcodeproj -scheme Estantes -destination 'platform=iOS Simulator,name=iPhone 14'`.
  Depois do push, acompanhe a CI (Xcode 26) com o `gh`.
- Ferramentas na máquina: Xcode 14.2 (`/Applications/Xcode.app`, via `xcode-select`), XcodeGen 2.46.0
  (binário em `/usr/local/bin`; não reinstale nem atualize), `gh` autenticado (abrir PRs com
  `gh pr create`, acompanhar a CI com `gh run list`/`gh run view`).

## Arquitetura (regra crítica — detalhes em docs/PLANO.md)
- MVVM em camadas: `Dominio/` (structs, regras puras, casos de uso, protocolos) ← `Dados/` e `Apresentacao/`.
- `Dominio/` importa só Foundation: nada de SwiftUI, CoreData, Vision ou rede.
- `NSManagedObject` só existe dentro de `Dados/Persistencia/`; telas e ViewModels usam structs.
- Dependências entram pelo `init`; a montagem fica em `App/Dependencias`. Sem singletons.
- Toda regra nova do Domínio nasce com teste XCTest em `EstantesTests/Dominio/`.
- A busca é **só local** (biblioteca do usuário, offline): índice invertido + BM25F em `Dominio/Busca/`.

## Testes
<!-- Adaptado de skills/engineering/tdd (Matt Pocock, github.com/mattpocock/skills, licença MIT). -->
Antes de escrever testes, liste no plano da tarefa as fronteiras (interfaces públicas) a testar, com
uma linha sobre o que cada uma pega e o que deixa passar, e espere o OK do Ricardo. Nada de teste
tautológico: o valor esperado vem de fonte independente (literal conhecido, exemplo resolvido, PLANO),
nunca recalculado como o código calcula. Um teste e uma implementação por vez (vermelho → verde).

## Estrutura
- `ios/project.yml` — definição do projeto (XcodeGen)
- `ios/Estantes/`, `ios/EstantesTests/` — código e testes
- `.github/workflows/` — `ios.yml` (testes e .ipa) e `supabase-keepalive.yml`
- `data/` — scripts de inspeção e limpeza do LexML
- `supabase/` — migrations e Edge Functions
- `docs/aprendizado/fase-N.md` — log de aprendizado de cada fase (mantido pelo teacher)
- `docs/guias/fase-N.md` — guia consolidado de cada fase (só Markdown, sem PDF)

## Fase atual
Fase 3 — Identificação de livros e sumário: **replanejada em 06/11** (OCR da Apple + Gemini + revisão; LexML opcional; livros
jurídicos e gerais). Concluída: 3.1 (tipo do livro: `TipoDeLivro`, modelo Core Data 2 com teste de migração contra `.sqlite` fixo,
`tipo` no JSON v1, filtro e `Picker`; 567 testes; 16/12). Próxima tarefa: 3.2 (servidor primeiro), em "Checklists" no `docs/PLANO.md`. (Atualize esta linha ao abrir uma nova fase.)
Fase 2 fechada (tag `fase-2`, guia em `docs/guias/fase-2.md`). Concluídas: 2.1 (entidades, porta e `ValidacaoSumario`), 2.2 (Core Data e repositório) e 2.3 (motor de busca:
passos 1–6, 2.3b obras em vários volumes e 2.3i sondas — plural, volume/artigos no índice, correção de digitação,
OU de reserva, peso do sumário 0,25; 224 testes; PR #22 mergeado), 2.4 (telas principais: lógica 2.4a–e e estilo de
todas as telas; 361 testes; PR #23 mergeado em 16/10), 2.5 (categorias: paleta de 10 com hex congelados, chip e
fluxo de chips, tela de gerenciar, escolha no Detalhe e na Estante; 400 testes; PR #24 mergeado) e 2.5b (conferência
do modelo com o OCR do Gemini: matéria no `subtitulo`, `Livro.colaboradores`, CDU na `FichaExtraida`, "Contrato de
campos" no PLANO; 408 testes; PR #25 mergeado) e 2.6 (sumário manual: `RascunhoSumario` no Domínio, cartão no
Detalhe, folha "Editar sumário" e tela de item com "Próximo item"; 449 testes; PR #26 mergeado) e 2.7 (busca na
interface: `BibliotecaIndexada` (actor decorador que mantém o índice), tela "Busca" própria com campo, chips, telas
Filtros e Categorias; correção da rolagem na primeira entrada da Estante e de Categorias; 490 testes; PR #27
mergeado) e 2.8 (exportar/importar + `.ipa` com exemplos pela opção `exemplos` do "Run workflow"; 539 testes;
PR #28 mergeado; testada no iPhone em 22/10) e 2.8b (todas as ocorrências do sumário na busca, bug do teste no
iPhone: itens com mais palavras da consulta, sem contar o título, na ordem do sumário; 541 testes; PR #30 mergeado).
2.9 (fechamento: textos curtos no menu ⋯, conferência do modo escuro, tokens `dica` e `sobreCategoria`; PR #32 mergeado) e auditoria dos
testes no `/fechar-fase` (548 testes; PR #33).

## Regras de trabalho
1. **Explique antes de fazer.** Antes de cada mudança relevante, diga em poucas linhas o que
   vai fazer, por quê, e qual alternativa foi descartada.
2. **Ricardo escreve parte do código.** Quando uma tarefa estiver marcada com `[eu escrevo]`,
   não escreva a solução: dê o enunciado, as dicas necessárias e atue como revisor do código dele.
3. **Ao concluir cada tarefa**, chame o subagente `teacher` passando:
   - a fase atual (N);
   - um resumo do que foi feito e das decisões tomadas;
   - a saída de `git diff` (ou `git diff HEAD~1` se já houve commit).
   O teacher acrescenta uma entrada em `docs/aprendizado/fase-N.md`. Não pule este passo.
4. **Ao fim da fase**, Ricardo roda `/fechar-fase`, que gera o guia consolidado em Markdown.
5. Commits pequenos, com mensagens em português no imperativo ("Adiciona modelo Estante").
6. Segredos (chaves de API, service role do Supabase) nunca entram no repositório.
7. Ao iniciar uma tarefa nova do checklist, ou quando surgir uma decisão com alternativas reais no
   meio de uma tarefa, sugira ao Ricardo rodar /decidir; não decida sozinho.
8. **Revisão em dois eixos.** Antes de commit relevante, rode `revisor` (padrões) e `revisor-spec`
   (item do checklist e decisões do PLANO) em paralelo; apresente os relatórios separados, sem
   misturar nem reordenar os achados (P1… e E1…).

## Uso de modelos (para economizar)
| Uso | Modelo |
| --- | --- |
| Desenvolvimento do dia a dia (sessão principal) | Sonnet |
| Planejamento de fase e decisões de arquitetura | Opus |
| `teacher` — registro por tarefa | Sonnet |
| `teacher-consolidador` — guia de fim de fase | Opus |
| `revisor` — revisão de código | Sonnet |
| `revisor-spec` — revisão contra o plano | Sonnet |

Troque o modelo da sessão com `/model` conforme a tarefa.

## Economia de contexto
- Para testar o app, rode `./scripts/testar.sh` (gera o projeto e mostra só erros e o resumo).
  Não rode `xcodebuild` direto: a saída tem milhares de linhas. Se precisar do detalhe de um erro,
  leia trechos do log indicado pelo script com `grep`/`tail`, nunca o arquivo inteiro.
- Não leia os arquivos grandes de `data/` (CSV, JSONL, cache_urn): consulte com `head`, `wc -l`
  ou scripts. O `.claude/settings.json` bloqueia a leitura direta deles.
- Para GitHub (PRs, CI, artefatos), use o `gh` em vez de abrir páginas.
- Uma tarefa por sessão; ao trocar de assunto, sugira ao Ricardo usar `/clear`.

# Compact instructions
Ao compactar, preserve: a fase e a tarefa atuais, decisões tomadas na sessão, arquivos alterados,
comandos de teste e o resultado do último teste. Descarte saídas longas de comandos e conteúdo de
arquivos já lidos.
