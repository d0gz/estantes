# Fase 3 — Identificação de livros e sumário

Objetivo da fase: identificar livros (jurídicos ou não) por OCR da Apple + Gemini, com revisão do usuário, e capturar o sumário; o LexML fica como parte opcional.

## Ajuste — "Cancelar" da tela Busca à esquerda (2026-11-08)

Ajuste pedido pelo Ricardo, fora do checklist.

### O que foi feito
Em `ios/Estantes/Apresentacao/Busca/BuscaView.swift` (linha 56), o `ToolbarItem(placement: .confirmationAction)` virou `.cancellationAction`. O botão "Cancelar" saiu do canto direito e foi para o esquerdo, como em `LivroFormularioView`, `EditarSumarioView`, `EscolhaDeCategoriasView` e `CategoriaFormularioView`.

### Conceitos envolvidos
- **Placement semântico da toolbar.** Em SwiftUI você declara o *papel* do botão (`.confirmationAction`, `.cancellationAction`, `.primaryAction`...) e o sistema decide posição e peso visual conforme a plataforma. No iOS, `.confirmationAction` vai à direita e em negrito (convenção de "Salvar/OK"); `.cancellationAction` vai à esquerda, peso normal. O botão estava à direita porque declarava o papel errado, não por uma escolha de posição.
- **Conflito de posição.** O lado esquerdo só está livre porque a tela usa `.navigationBarBackButtonHidden(true)`. Com o botão de voltar visível, os dois disputariam o espaço.

### Por que assim
Usar o papel certo mantém a consistência com as outras telas "Cancelar" sem repetir decisão de layout, e se adapta a outras plataformas ou a mudanças do sistema (por exemplo, o visual do iOS 26).

### Alternativas descartadas
`.navigationBarLeading` fixa só a posição, sem dizer o que o botão faz. Funcionaria hoje, mas destoaria das demais telas e perderia a adaptação automática. Note também que `.navigationBarLeading` é posicional e não afeta o peso da fonte.

### Padrões e boas práticas
Prefira descrever intenção (papel) a descrever coordenadas. Evite isso só quando precisar de uma posição específica que nenhum papel expresse.

### Armadilhas
- O `docs/PLANO.md` (linhas 543 e 735) ainda diz "Cancelar à direita", herdado do desenho do `.searchable`, que põe o Cancelar à direita do campo. Esta mudança reverte esse detalhe; o PLANO precisa ser atualizado para não contradizer o código.
- Nenhum teste cobre a posição do botão (é só apresentação); a conferência foi visual, em `docs/capturas/Busca/Busca_3.1-escuro.png`.

### Para ir além
- Documentação Apple: `ToolbarItemPlacement` (`cancellationAction`, `confirmationAction`).
- Human Interface Guidelines, seção "Toolbars" e "Navigation bars".

### Perguntas
1. Com suas palavras: qual a diferença entre `.cancellationAction` e `.navigationBarLeading`, e por que a primeira é preferível aqui?
2. O que aconteceria se a tela removesse `.navigationBarBackButtonHidden(true)`?
3. Por que nenhum dos 548 testes pegaria este bug, e que tipo de verificação pegaria?

### Minhas respostas
<!-- Ricardo responde aqui por escrito. O teacher corrige na próxima chamada. -->

(sem respostas)

## Tarefa avulsa — Proteção contra segredos em permissões do Claude Code (2026-11-09)

### O que foi feito
Auditoria do repositório (público) após notícia sobre a pesquisa da Apiiro, e duas proteções preventivas: `.claude/settings.local.json` entrou no `.gitignore` e `Read(./.env)` entrou em `permissions.deny` no `.claude/settings.json`. A auditoria não achou nada exposto; não há credencial a trocar.

### Conceitos envolvidos
- **O vetor.** Ao escolher "Yes, and don't ask again" para um comando com credencial literal (ex.: uma senha dentro de uma URL), o comando inteiro vira regra `allow` em `.claude/settings.local.json`, em texto puro. Se esse arquivo for commitado num repositório público, o segredo é publicado. Não é CVE: é um fluxo de uso que mistura conveniência e persistência.
- **Exposto não é vazado.** Exposto = o segredo está num lugar acessível a quem não deveria. Vazado = alguém de fato o obteve. Você só pode provar a primeira; a segunda, em repositório público, deve ser presumida (há bots que varrem commits em segundos).
- **Rotacionar antes de limpar.** Se um dia vazar: primeiro invalide e troque a credencial; só depois limpe. Apagar do arquivo não apaga do histórico git, nem das cópias e forks já feitos. Reescrever histórico é higiene, não remédio.
- **Por que busca por formato não basta.** Gitleaks e TruffleHog procuram padrões (prefixos de chave, entropia). Uma senha de banco dentro de um comando comum não tem formato reconhecível; por isso 215 arquivos passaram. A auditoria aqui também foi por regex, então tem o mesmo limite.
- **`.gitignore` só afeta arquivos não rastreados.** Se o arquivo já estiver no índice do git, ignorá-lo não o remove (seria preciso `git rm --cached`). Aqui o arquivo nunca existiu no repositório, então a regra basta.
- **Defesa em profundidade.** Várias camadas imperfeitas somadas: `.gitignore` (impede o commit acidental), `deny` (impede a ferramenta de ler o `.env`), hábito (não aprovar segredo literal).

### Por que assim
- `.gitignore` do projeto, e não só exclude global: ele é versionado e vale em qualquer clone ou máquina. O exclude global da Apple/Claude Code fica só na máquina que o configurou.
- `Read(./.env)` com caminho exato: bloqueia o `.env` real sem bloquear `.env.example`, que só tem placeholders e é útil ao assistente.
- Preferir `psql "$SUPABASE_DB_URL"`: só o nome da variável fica salvo na regra; o valor continua no ambiente.

### Alternativas descartadas
- Confiar só no exclude global: não acompanha o projeto.
- `Read(./.env*)`: pegaria o `.env.example` junto.
- Scanner de segredos na CI: útil, mas com o limite de formato descrito acima; fica como possível extra.

### Padrões e boas práticas
Menor privilégio e defesa em profundidade; segredos no ambiente, nunca em argumentos de comando; rotação como resposta padrão a qualquer suspeita. Não confie em nenhuma camada sozinha.

### Armadilhas
- `deny` em `Read` não barra `cat .env` pelo Bash: é redução de risco, não barreira. Só o hábito e o ambiente separam o segredo do comando.
- O `.gitignore` não protege arquivo já rastreado: confira com `git ls-files .claude`.
- Reautorizações antigas (`~/.claude.json`, por projeto) ficam fora do repositório, mas valem uma olhada periódica.

### Para ir além
- Documentação do Claude Code: seção de permissões e `settings` (`permissions.allow/deny`).
- GitHub Docs: "Removing sensitive data from a repository" (e por que se rotaciona primeiro).

### Perguntas
1. Com suas palavras: qual a diferença entre segredo "exposto" e "vazado", e por que isso muda a ordem "rotacionar, depois limpar"?
2. Se amanhã um `settings.local.json` com senha já tivesse sido commitado, o `.gitignore` resolveria? Que passos, em ordem, você daria?
3. Por que o `deny` em `Read(./.env)` não impede um `cat .env` via Bash, e o que você faria para cobrir essa lacuna?

### Minhas respostas
<!-- Ricardo responde aqui por escrito. O teacher corrige na próxima chamada. -->

## Tarefa 3.1 — Tipo do livro: jurídico ou geral (2026-12-16)

### O que foi feito
Entrou `TipoDeLivro` (`juridico`, `geral`) no Domínio, com `Livro.tipo` (padrão `.juridico`), e o atributo `tipo` em `LivroMO`, numa **versão 2** do modelo Core Data (`Estantes 2.xcdatamodel`). O JSON v1 passou a gravar e ler o campo (`LivroDTO.tipo: String?`), o `FiltroBusca` ganhou `tipo` (`nil` = "Todos"), e o `RascunhoLivro` o copia e aplica. Na interface há um `Picker` segmentado no Formulário e na tela Filtros. Testes: de 548 para 567 (3 pulados, 0 falhas), incluindo um banco `.sqlite` fixo do modelo 1 para provar a migração.

### Conceitos envolvidos

**Migração leve (lightweight migration) do Core Data.** Quando o modelo muda, o Core Data compara o modelo de origem (o que criou o arquivo) com o de destino (o do app). Se a diferença é "inferível" (atributo novo com padrão, atributo removido, renomeação declarada), ele faz um `ALTER TABLE` e preenche o padrão, sem código seu. Aqui: `ZTIPO` nasce com `"juridico"` em todos os livros antigos. Isso exige `NSMigratePersistentStoresAutomaticallyOption` e `NSInferMappingModelAutomaticallyOption` (o `NSPersistentContainer` liga as duas por padrão).

**O experimento do `Z_MODELCACHE` (a lição mais valiosa da tarefa).** O motivo registrado no PLANO para usar um `.sqlite` fixo era "gerar o banco no teste passaria se alguém editasse a versão 1 em vez de criar a 2, e o iPhone quebraria". Para ver o F1 falhar pelo motivo certo, o Claude fez o caminho errado de propósito (acrescentou `tipo` na versão 1) e **o teste passou**. A hipótese: o Core Data grava dentro do `.sqlite` uma cópia do modelo que o criou, na tabela `Z_MODELCACHE`; sem o modelo de origem no app, ele usa essa cópia como origem. O teste da hipótese foi tentar falsificá-la: o mesmo banco com `DROP TABLE Z_MODELCACHE` falhou com o erro 134130 (modelo de origem ausente). Confirmada.

```mermaid
flowchart LR
  A[".sqlite do iPhone<br/>+ Z_MODELCACHE"] --> B{"Core Data abre"}
  B -->|"app tem o modelo de origem"| C["usa o do app"]
  B -->|"app NÃO tem"| D["usa a cópia em Z_MODELCACHE"]
  C --> E["migração leve"]
  D --> E
```

Consequência: o motivo antigo estava **errado**; editar a versão 1 não quebraria o iPhone numa mudança leve. O PLANO foi corrigido. A versão 2 continua certa por três razões: é a prática documentada pela Apple, o gerador carrega a versão 1 pelo nome, e uma migração futura com mapeamento manual (`NSMappingModel`) precisa do modelo de origem de verdade. E o F1 segue útil porque pega o que a migração leve **não** infere (ex.: `String` → `Int`) e dado perdido, contra um banco real.

Isso é método científico aplicado a código: um teste que você espera ver falhar e passa é **informação**, não sorte. Fluxo: hipótese → experimento que poderia refutá-la → conclusão → corrigir o registro.

**Vermelho de compilação × vermelho de comportamento.** Um teste que "falha" porque o símbolo não existe só prova que o código ainda não foi escrito. Um que compila e falha com o valor errado prova que ele **observa** a coisa certa. Na tarefa: com `tipo = livro.tipo.rawValue` comentado, `testLivroGeralIdaEVolta` falhou (juridico ≠ geral); com o campo de `FiltroBusca` criado e sem uso, vieram 5 falhas, entre elas o teste da 2.3 que liga cada dimensão e exige que `estaVazio` deixe de ser verdadeiro (7 → 8 dimensões), que existe justamente para pegar dimensão esquecida; no F5, sem copiar o tipo no `init(livro:)`, editar um livro geral sem mexer o salvava como jurídico. Os testes que já nasceram verdes (valor desconhecido no Core Data, JSON sem `tipo`, "livro novo começa jurídico") foram declarados como proteção de regressão, sem fingir que guiaram o código.

**Decodificação tolerante, mas não cega (JSON v1).** `tipo: String?` é opcional só para ler backups antigos; ao gravar, sempre vai. Valor desconhecido **rejeita o arquivo** (função `valor(_:de:)`): ausente = backup antigo, trate como padrão; presente e inválido = corrupção ou versão futura, não adivinhe. Um campo aditivo não exige subir a versão do formato. Porém a compatibilidade é só **para frente**: um app anterior à 3.1 importando backup novo ignora a chave (o `Decodable` ignora chaves desconhecidas) e os livros gerais voltam jurídicos sem aviso. Aceito porque são 1 ou 2 usuários com o mesmo app. Se o público crescesse, a saída seria subir a versão do formato para o app antigo recusar o arquivo.

**Banco fixo como fixture e o gerador.** `GeradorDoBancoModelo1` é um teste pulado (roda com `TEST_RUNNER_GERAR_BANCO_MODELO1=1`) que produz o `.sqlite`. Detalhes que importam: aponta as entidades da cópia do modelo para `NSManagedObject` (duas classes `LivroMO` no mesmo processo disputariam o nome); `journal_mode=DELETE` evita os arquivos `-wal`/`-shm` (o arquivo seria um conjunto de três); apaga a pasta vazia `_SUPPORT/_EXTERNAL_DATA` que o Core Data cria. O banco tem biblioteca completa com foto pequena para exercitar sumário, categorias e imagem na migração.

**Filtro como valor: `nil` = "Todos".** `Optional<TipoDeLivro>` modela "sem restrição" sem criar um terceiro caso falso no enum. O `estaVazio` e o `aceita` precisam conhecer cada dimensão; é por isso que a lista dos filtros aparece em mais de um lugar e os testes cobrem as pontas.

**Regra de dependência de camadas.** `TipoDeLivro` é Domínio (só Foundation); `nomeNaTela` ("Jurídico"/"Geral") fica na Apresentação, porque texto de tela é decisão de interface (e de idioma), não regra de negócio. `limparFiltrosDaTela()` saiu da View para o ViewModel por um motivo de testabilidade: lógica em `View` não se testa com XCTest sem UI.

### Por que assim
- **Padrão `.juridico`:** todos os livros existentes eram jurídicos (o projeto nasceu para isso); o padrão deixa a migração sem perda e o app antigo coerente.
- **Banco fixo (Q1):** o que o iPhone do Ricardo tem de fato é um arquivo gerado por uma versão antiga do app; reproduzir esse arquivo é mais fiel que simulá-lo.
- **JPEG mantido (Q2):** medição com 10 fotos reduzidas a 1200 px (`sips`):

| Formato | Média por foto | 200 livros |
|---|---|---|
| JPEG qualidade 80 | 197 KB | ≈ 39 MB |
| HEIC "80" | 126 KB (64%) | ≈ 25 MB |

  Ressalvas: as fotos de entrada já eram JPEG recomprimidos (1450×2576), e "80" não é a mesma qualidade nos dois codecs. Uns 14 MB em 200 livros não é economia clara, e o HEIC complicaria o export com fotos da Fase 5. Boa decisão de engenharia: medir antes de trocar, e parar quando o ganho não paga a complexidade.
- **Dois exemplos gerais ("Dom Casmurro", "Os sertões"):** exercitam o tipo novo na interface sem depender de dado jurídico.
- **`Picker` segmentado:** só dois valores, sempre visíveis, um toque. Menu seria um toque a mais sem ganho.

### Alternativas descartadas
- Gerar o banco antigo dentro do teste: fiel só se o gerador for fiel; vira teste que acompanha o código que deveria vigiar.
- Editar a versão 1 do modelo: funciona hoje (ver experimento), mas foge da prática documentada e fecha a porta para migração manual.
- HEIC para fotos: ver tabela.
- Subir a versão do JSON v1: desnecessário para campo aditivo com 1-2 usuários.
- Linha no Histórico do PLANO para o estilo do `Picker` (E9 do revisor): não é "difícil de reverter". Lista dos filtros em um só lugar (P2): os testes já cobrem as duas pontas.

### Padrões e boas práticas
- **Mudança aditiva e compatível:** campo novo com padrão, opcional na leitura, obrigatório na escrita.
- **Fixture binária versionada** para testes de migração; `addTeardownBlock` para limpar o que o teste cria.
- **Teste que você vê falhar pelo motivo certo** antes de ver passar.
- **Registro de decisão com motivo verificável:** quando o motivo se mostra falso, corrija o registro (o PLANO) em vez de deixá-lo apodrecer.
- Quando NÃO: fixture binária para tudo seria exagero; só vale onde o formato de bytes em disco é o que está em teste.

### Armadilhas
- Migração leve com atributo **não opcional sem padrão** falha; o padrão no modelo é obrigatório.
- Duas classes `NSManagedObject` com o mesmo nome em um processo geram avisos e comportamento ambíguo ("Multiple NSEntityDescriptions claim..."); por isso o gerador usa `NSManagedObject` genérico.
- O Core Data tem cache do modelo dentro do arquivo: um teste de migração que "passa" pode estar usando a cópia dele, não o seu modelo. Sempre tente fazê-lo falhar.
- Arquivo `.sqlite` em modo WAL vira três arquivos; commitar só um corrompe a fixture.
- Importar backup novo em app antigo perde o tipo em silêncio (ver P4).

### Ferramentas de terminal (parêntese)
Foram instalados lazygit, delta, bat e fzf, com a função `codigo` no `~/.zshrc`, para navegar pelo código sem Xcode. **Binários de release em vez do Homebrew:** o PLANO registra que o Homebrew não funciona neste Monterey (item 3.2: "o Homebrew não funciona; conferir antes"), então cada ferramenta veio como binário pronto para Mac Intel (`x86_64`) da página de releases no GitHub, conferido com `file` e com `--version` antes de copiar para `/usr/local/bin`. O delta ficou na 0.18.2 por ser a última versão com binário para Mac Intel. **lazygit só para leitura enquanto o Claude trabalha:** ele e o Claude usam o mesmo repositório; cada operação de escrita do git cria `.git/index.lock`, e se os dois tentarem escrever ao mesmo tempo um deles falha com "Unable to create index.lock" (mesma lição do "nunca dois testar.sh juntos").

### Para ir além
- Apple, "Core Data: Using Lightweight Migration" (Core Data Model Versioning and Data Migration Programming Guide).
- Martin Fowler, "Tolerant Reader" (sobre ler formatos que evoluem).
- Michael Nygard, "Documenting Architecture Decisions" (ADRs, e por que corrigir o registro quando o motivo muda).

### Perguntas
1. Com suas palavras: qual a diferença entre um vermelho de compilação e um vermelho de comportamento, e por que o segundo dá mais confiança?
2. Se o app passasse a ter `tipo` com três valores (`juridico`, `geral`, `academico`) e um backup novo fosse aberto pelo app da 3.1, o que aconteceria? Isso é bom ou ruim, e como você mudaria?
3. O experimento do `Z_MODELCACHE`: por que o teste passou quando o autor esperava que falhasse, qual experimento confirmou a explicação, e por que a versão 2 do modelo continua sendo a escolha certa mesmo assim?

### Minhas respostas
<!-- Ricardo responde aqui por escrito. O teacher corrige na próxima chamada. -->
