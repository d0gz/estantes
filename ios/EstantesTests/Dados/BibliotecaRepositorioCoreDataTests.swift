import CoreData
import XCTest
@testable import Estantes

/// Especificação do repositório Core Data. Cada teste usa um banco novo em memória (`/dev/null`).
/// Os testes de ida e volta (gravar → ler → comparar) exercitam a conversão em `Conversao.swift`.
final class BibliotecaRepositorioCoreDataTests: XCTestCase {
    private var persistencia: PersistenceController!
    private var repositorio: BibliotecaRepositorioCoreData!

    /// Datas fixas: comparar com `==` não depende do relógio.
    private let data = Date(timeIntervalSinceReferenceDate: 800_000_000)

    override func setUpWithError() throws {
        persistencia = try PersistenceController(emMemoria: true)
        repositorio = BibliotecaRepositorioCoreData(persistencia: persistencia)
    }

    override func tearDown() {
        repositorio = nil
        persistencia = nil
    }

    // MARK: Atalhos

    private func novaEstante(_ nome: String = "Sala") async throws -> Estante {
        let estante = Estante(nome: nome, criadaEm: data)
        try await repositorio.salvar(estante)
        return estante
    }

    /// Quantos objetos de uma entidade existem no banco (para conferir cascatas).
    /// Contexto de fundo com `perform`: o `viewContext` é da fila principal, e o teste não roda nela.
    private func quantidade(de entidade: String) async throws -> Int {
        let contexto = persistencia.container.newBackgroundContext()
        return try await contexto.perform {
            try contexto.count(for: NSFetchRequest<NSManagedObject>(entityName: entidade))
        }
    }

    /// Confere que a chamada lança exatamente `esperado`.
    private func esperarErro(
        _ esperado: ErroPersistencia,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ chamada: () async throws -> Void
    ) async {
        do {
            try await chamada()
            XCTFail("deveria lançar \(esperado)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? ErroPersistencia, esperado, file: file, line: line)
        }
    }

    // MARK: Ida e volta

    func testEstanteIdaEVolta() async throws {
        let estante = try await novaEstante("Escritório")
        let lidas = try await repositorio.estantes()
        XCTAssertEqual(lidas, [estante])
    }

    func testCategoriaIdaEVolta() async throws {
        let categoria = Categoria(nome: "Direito Tributário", cor: .verde)
        try await repositorio.salvar(categoria)
        let lidas = try await repositorio.categorias()
        XCTAssertEqual(lidas, [categoria])
    }

    /// Uma cor gravada que o enum não conhece mais (o "azul" da paleta de 03/10, ou um banco de versão mais nova)
    /// vira cinza na leitura, em vez de derrubar a lista. Aceito na 2.5: ainda não havia dados reais gravados.
    func testCorDesconhecidaNoBancoViraCinza() async throws {
        let id = UUID()
        let contexto = persistencia.container.newBackgroundContext()
        try await contexto.perform {
            let antiga = CategoriaMO(context: contexto)
            antiga.id = id
            antiga.nome = "Antiga"
            antiga.cor = "azul"
            try contexto.save()
        }

        let lidas = try await repositorio.categorias()

        XCTAssertEqual(lidas, [Categoria(id: id, nome: "Antiga", cor: .cinza)])
    }

    // F4 da 3.1: o tipo do livro no Core Data.

    /// Pega um erro na gravação do `tipo`: o banco cai no padrão "juridico" e o livro voltaria jurídico.
    func testLivroGeralIdaEVolta() async throws {
        let estante = try await novaEstante()
        let livro = Livro(estanteId: estante.id, titulo: "Dom Casmurro", tipo: .geral, adicionadoEm: data)

        try await repositorio.salvar(livro)
        let lido = try await repositorio.livro(id: livro.id)

        XCTAssertEqual(lido?.tipo, .geral)
    }

    /// Um tipo gravado que o enum não conhece (um banco de versão mais nova) vira jurídico na leitura, em vez de
    /// derrubar a lista. Decidido no PLANO (3.1): no Core Data, desconhecido = `juridico`.
    func testTipoDesconhecidoNoBancoViraJuridico() async throws {
        let estante = try await novaEstante()
        let livro = Livro(estanteId: estante.id, titulo: "Revista", tipo: .geral, adicionadoEm: data)
        try await repositorio.salvar(livro)

        let contexto = persistencia.container.newBackgroundContext()
        try await contexto.perform {
            let pedido = NSFetchRequest<LivroMO>(entityName: "Livro")
            pedido.predicate = NSPredicate(format: "id == %@", livro.id as CVarArg)
            let gravado = try XCTUnwrap(contexto.fetch(pedido).first)
            gravado.tipo = "revista"
            try contexto.save()
        }

        let lido = try await repositorio.livro(id: livro.id)

        XCTAssertEqual(lido?.tipo, .juridico)
    }

    func testLivroCompletoIdaEVolta() async throws {
        let estante = try await novaEstante()
        let categoria = Categoria(nome: "Contratos", cor: .vermelho)
        try await repositorio.salvar(categoria)

        let livro = Livro(
            estanteId: estante.id,
            titulo: "Curso de direito civil",
            subtitulo: "Contratos",
            autores: ["Gomes, Orlando", "Brito, Edvaldo"],
            editora: "Forense",
            edicao: "28. ed.",
            ano: 2022,
            isbn13: "9788530993962",
            paginas: 712,
            cddir: "341.32",
            cddirCaminho: ["Direito civil", "Obrigações", "Contratos"],
            urn: "urn:lex:br:rede.virtual.bibliotecas:livro:2022;000000000",
            origem: .lexml,
            prateleira: "2ª de cima",
            categoriaIds: [categoria.id],
            itensSumario: [
                // Página em romanos: o texto impresso volta igual (desde a 2.3b, `pagina` é String).
                ItemSumario(nivel: 1, titulo: "Prefácio", pagina: "XI", origem: .manual),
                ItemSumario(nivel: 1, numeracao: "Parte I", titulo: "Teoria geral", origem: .lexml),
                ItemSumario(nivel: 2, numeracao: "Capítulo 1", titulo: "Conceito de contrato", pagina: "3", origem: .foto),
                ItemSumario(nivel: 2, titulo: "Formação", pagina: "51", origem: .manual),
            ],
            adicionadoEm: data
        )
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido, livro)
    }

    func testLivroMinimoMantemOpcionaisNil() async throws {
        let estante = try await novaEstante()
        let livro = Livro(estanteId: estante.id, titulo: "Manual", adicionadoEm: data)
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido, livro)
        XCTAssertEqual(lido?.autores, [])
        XCTAssertEqual(lido?.cddirCaminho, [])
        XCTAssertNil(lido?.ano)
        // Campos da 2.3b: ausentes voltam nil, não 0 nem "".
        XCTAssertNil(lido?.volume)
        XCTAssertNil(lido?.artigosInicio)
        XCTAssertNil(lido?.parte)
        XCTAssertNil(lido?.local)
    }

    // Ficha CIP real: "A essência da constituição / Ferdinand Lassale; prefácio de Aurélio Wander Bastos".
    // O segundo colaborador (sem papel impresso) testa a ordem e o papel vazio.
    func testColaboradoresIdaEVoltaNaOrdem() async throws {
        let estante = try await novaEstante()
        let livro = Livro(
            estanteId: estante.id,
            titulo: "A essência da constituição",
            autores: ["Lassale, Ferdinand"],
            colaboradores: [
                Colaborador(nome: "Bastos, Aurélio Wander", papel: "prefácio"),
                Colaborador(nome: "Cordeiro Filho, Antonio", papel: ""),
            ],
            adicionadoEm: data
        )
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido?.colaboradores, [
            Colaborador(nome: "Bastos, Aurélio Wander", papel: "prefácio"),
            Colaborador(nome: "Cordeiro Filho, Antonio", papel: ""),
        ])
    }

    // Um `Livro` que não passou pelo formulário (OCR, Gemini, importação) pode trazer tabulação ou quebra de linha
    // dentro do texto, os mesmos caracteres que separam papel, nome e linhas no banco. Viram espaço ao gravar.
    func testTabulacaoEQuebraDeLinhaNoTextoNaoQuebramOColaborador() async throws {
        let estante = try await novaEstante()
        let livro = Livro(
            estanteId: estante.id,
            titulo: "A essência da constituição",
            colaboradores: [Colaborador(nome: "Bastos,\nAurélio Wander", papel: "pre\tfácio")],
            adicionadoEm: data
        )
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido?.colaboradores, [Colaborador(nome: "Bastos, Aurélio Wander", papel: "pre fácio")])
    }

    func testLivroSemColaboradoresVoltaComListaVazia() async throws {
        let estante = try await novaEstante()
        let livro = Livro(estanteId: estante.id, titulo: "Manual", adicionadoEm: data)
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido?.colaboradores, [])
    }

    func testTomoDeObraEmVariosVolumesIdaEVolta() async throws {
        let estante = try await novaEstante()
        let livro = Livro(
            estanteId: estante.id,
            titulo: "Tratado de direito privado",
            autores: ["Pontes de Miranda"],
            editora: "Borsoi",
            local: "Rio de Janeiro",
            edicao: "3.ª ed., 2.ª reimpr.",
            volume: 48,
            volumeRotulo: "Tomo XLVIII",
            parte: "Direito das sucessões",
            serie: "Coleção Tratado",
            artigosInicio: 1710,
            artigosFim: 1779,
            ano: 1972,
            itensSumario: [ItemSumario(nivel: 1, numeracao: "§ 5.108.", titulo: "Conceito", pagina: "3")],
            adicionadoEm: data
        )
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido, livro)
    }

    func testSumarioVoltaNaOrdemDoArray() async throws {
        let estante = try await novaEstante()
        // Títulos fora da ordem alfabética, para a ordem só poder vir da posição.
        let titulos = ["Zebra", "Abelha", "Macaco", "Bode", "Tatu"]
        let itens = titulos.map { ItemSumario(nivel: 1, titulo: $0) }
        let livro = Livro(estanteId: estante.id, titulo: "Bichos", itensSumario: itens, adicionadoEm: data)
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido?.itensSumario.map(\.titulo), titulos)
    }

    func testLivroInexistenteDevolveNil() async throws {
        let lido = try await repositorio.livro(id: UUID())
        XCTAssertNil(lido)
    }

    // MARK: Atualização

    func testSalvarDuasVezesAtualizaSemDuplicar() async throws {
        var estante = try await novaEstante("Sala")
        estante.nome = "Sala de estar"
        try await repositorio.salvar(estante)

        let lidas = try await repositorio.estantes()
        XCTAssertEqual(lidas, [estante])
    }

    func testAtualizarLivroSubstituiOSumarioEmBloco() async throws {
        let estante = try await novaEstante()
        var livro = Livro(
            estanteId: estante.id,
            titulo: "Livro",
            itensSumario: [ItemSumario(nivel: 1, titulo: "A"), ItemSumario(nivel: 1, titulo: "B"), ItemSumario(nivel: 1, titulo: "C")],
            adicionadoEm: data
        )
        try await repositorio.salvar(livro)

        livro.itensSumario = [ItemSumario(nivel: 1, titulo: "Novo")]
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido?.itensSumario.map(\.titulo), ["Novo"])
        let itens = try await quantidade(de: ItemSumarioMO.nomeEntidade)
        XCTAssertEqual(itens, 1, "os itens antigos não podem sobrar no banco")
    }

    func testSalvarLivroNaoApagaAFotoDaMiniatura() async throws {
        let estante = try await novaEstante()
        var livro = Livro(estanteId: estante.id, titulo: "Com capa", adicionadoEm: data)
        try await repositorio.salvar(livro)
        try await repositorio.salvarFotoMiniatura(Data([1, 2, 3]), doLivro: livro.id)

        livro.titulo = "Com capa (2. ed.)"
        try await repositorio.salvar(livro)

        let foto = try await repositorio.fotoMiniatura(doLivro: livro.id)
        XCTAssertEqual(foto, Data([1, 2, 3]))
    }

    // MARK: Erros

    func testSalvarLivroEmEstanteInexistenteLancaErro() async throws {
        let estanteId = UUID()
        let livro = Livro(estanteId: estanteId, titulo: "Órfão")
        do {
            try await repositorio.salvar(livro)
            XCTFail("deveria lançar erro")
        } catch {
            XCTAssertEqual(error as? ErroPersistencia, .estanteNaoEncontrada(estanteId))
        }
    }

    func testSalvarLivroComCategoriaInexistenteLancaErro() async throws {
        let estante = try await novaEstante()
        let categoriaId = UUID()
        let livro = Livro(estanteId: estante.id, titulo: "Etiqueta fantasma", categoriaIds: [categoriaId])
        do {
            try await repositorio.salvar(livro)
            XCTFail("deveria lançar erro")
        } catch {
            XCTAssertEqual(error as? ErroPersistencia, .categoriaNaoEncontrada(categoriaId))
        }
    }

    // MARK: Exclusões

    func testApagarEstanteSemDestinoApagaOsLivrosESumarios() async throws {
        let estante = try await novaEstante()
        let livro = Livro(estanteId: estante.id, titulo: "Vai junto", itensSumario: [ItemSumario(nivel: 1, titulo: "Item")])
        try await repositorio.salvar(livro)

        try await repositorio.apagarEstante(id: estante.id, moverLivrosPara: nil)

        let estantes = try await repositorio.estantes()
        XCTAssertEqual(estantes, [])
        let livros = try await quantidade(de: LivroMO.nomeEntidade)
        XCTAssertEqual(livros, 0)
        let itens = try await quantidade(de: ItemSumarioMO.nomeEntidade)
        XCTAssertEqual(itens, 0)
    }

    func testApagarEstanteComDestinoMoveOsLivros() async throws {
        let origem = try await novaEstante("Origem")
        let destino = try await novaEstante("Destino")
        let livro = Livro(estanteId: origem.id, titulo: "Muda de lugar", adicionadoEm: data)
        try await repositorio.salvar(livro)

        try await repositorio.apagarEstante(id: origem.id, moverLivrosPara: destino.id)

        let estantes = try await repositorio.estantes()
        XCTAssertEqual(estantes, [destino])
        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido?.estanteId, destino.id)
    }

    func testApagarCategoriaSoTiraAEtiqueta() async throws {
        let estante = try await novaEstante()
        let fica = Categoria(nome: "Fica", cor: .vermelho)
        let sai = Categoria(nome: "Sai", cor: .vermelho)
        try await repositorio.salvar(fica)
        try await repositorio.salvar(sai)
        let livro = Livro(estanteId: estante.id, titulo: "Etiquetado", categoriaIds: [fica.id, sai.id])
        try await repositorio.salvar(livro)

        try await repositorio.apagarCategoria(id: sai.id)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido?.categoriaIds, [fica.id])
        let categorias = try await repositorio.categorias()
        XCTAssertEqual(categorias, [fica])
    }

    /// "Ambas" está nos dois primeiros livros, "Só uma" num deles: conta livros por categoria, e o livro com as duas
    /// conta uma vez em cada.
    func testQuantidadeDeLivrosPorCategoria() async throws {
        let estante = try await novaEstante()
        let ambas = Categoria(nome: "Ambas", cor: .vermelho)
        let soUma = Categoria(nome: "Só uma", cor: .verde)
        try await repositorio.salvar(ambas)
        try await repositorio.salvar(soUma)
        try await repositorio.salvar(Livro(estanteId: estante.id, titulo: "Com as duas", categoriaIds: [ambas.id, soUma.id]))
        try await repositorio.salvar(Livro(estanteId: estante.id, titulo: "Com uma", categoriaIds: [ambas.id]))
        try await repositorio.salvar(Livro(estanteId: estante.id, titulo: "Sem nenhuma"))

        let quantidades = try await repositorio.quantidadeDeLivrosPorCategoria()

        XCTAssertEqual(quantidades, [ambas.id: 2, soUma.id: 1])
    }

    /// Contrato da porta: toda categoria aparece, e a sem livros vem com 0 (não fica de fora).
    func testCategoriaSemLivrosApareceComZero() async throws {
        let vazia = Categoria(nome: "Vazia", cor: .cinza)
        try await repositorio.salvar(vazia)

        let quantidades = try await repositorio.quantidadeDeLivrosPorCategoria()

        XCTAssertEqual(quantidades, [vazia.id: 0])
    }

    func testApagarLivroDiminuiAQuantidadeDaCategoria() async throws {
        let estante = try await novaEstante()
        let penal = Categoria(nome: "Penal", cor: .amarelo)
        try await repositorio.salvar(penal)
        let fica = Livro(estanteId: estante.id, titulo: "Fica", categoriaIds: [penal.id])
        let sai = Livro(estanteId: estante.id, titulo: "Sai", categoriaIds: [penal.id])
        try await repositorio.salvar(fica)
        try await repositorio.salvar(sai)

        try await repositorio.apagarLivro(id: sai.id)

        let quantidades = try await repositorio.quantidadeDeLivrosPorCategoria()
        XCTAssertEqual(quantidades, [penal.id: 1])
    }

    func testApagarLivroApagaOSumario() async throws {
        let estante = try await novaEstante()
        let livro = Livro(estanteId: estante.id, titulo: "Some", itensSumario: [ItemSumario(nivel: 1, titulo: "Item")])
        try await repositorio.salvar(livro)

        try await repositorio.apagarLivro(id: livro.id)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertNil(lido)
        let itens = try await quantidade(de: ItemSumarioMO.nomeEntidade)
        XCTAssertEqual(itens, 0)
    }

    // MARK: Consultas

    func testLivrosNaEstanteSoDaquelaEstanteEPorTitulo() async throws {
        let sala = try await novaEstante("Sala")
        let quarto = try await novaEstante("Quarto")
        for titulo in ["Penal", "Civil"] {
            try await repositorio.salvar(Livro(estanteId: sala.id, titulo: titulo))
        }
        try await repositorio.salvar(Livro(estanteId: quarto.id, titulo: "Tributário"))

        let daSala = try await repositorio.livros(naEstante: sala.id)
        XCTAssertEqual(daSala.map(\.titulo), ["Civil", "Penal"])
        let quantidade = try await repositorio.quantidadeDeLivros(naEstante: sala.id)
        XCTAssertEqual(quantidade, 2)
        let todos = try await repositorio.todosOsLivros()
        XCTAssertEqual(todos.count, 3)
    }

    func testPrateleirasSemRepeticaoNemVazias() async throws {
        let estante = try await novaEstante()
        let outra = try await novaEstante("Outra")
        for prateleira in ["2ª de cima", "caixa azul", "2ª de cima", nil, ""] {
            try await repositorio.salvar(Livro(estanteId: estante.id, titulo: "Livro", prateleira: prateleira))
        }
        try await repositorio.salvar(Livro(estanteId: outra.id, titulo: "Livro", prateleira: "de outra estante"))

        let prateleiras = try await repositorio.prateleiras(naEstante: estante.id)
        XCTAssertEqual(prateleiras, ["2ª de cima", "caixa azul"])
    }

    // MARK: Foto da miniatura

    func testFotoMiniaturaSalvarLerRemover() async throws {
        let estante = try await novaEstante()
        let livro = Livro(estanteId: estante.id, titulo: "Com foto")
        try await repositorio.salvar(livro)

        try await repositorio.salvarFotoMiniatura(Data([0xFF, 0xD8]), doLivro: livro.id)
        let salva = try await repositorio.fotoMiniatura(doLivro: livro.id)
        XCTAssertEqual(salva, Data([0xFF, 0xD8]))

        try await repositorio.salvarFotoMiniatura(nil, doLivro: livro.id)
        let removida = try await repositorio.fotoMiniatura(doLivro: livro.id)
        XCTAssertNil(removida)
    }

    // MARK: Revisão da 2.2

    func testApagarEstanteComDestinoIgualAElaMesmaLancaErroSemApagar() async throws {
        let estante = try await novaEstante()
        try await repositorio.salvar(Livro(estanteId: estante.id, titulo: "Fica"))

        await esperarErro(.destinoInvalido(estante.id)) {
            try await self.repositorio.apagarEstante(id: estante.id, moverLivrosPara: estante.id)
        }

        let livros = try await repositorio.quantidadeDeLivros(naEstante: estante.id)
        XCTAssertEqual(livros, 1)
    }

    func testApagarEstanteComDestinoInexistenteLancaErroSemApagar() async throws {
        let estante = try await novaEstante()
        try await repositorio.salvar(Livro(estanteId: estante.id, titulo: "Fica"))
        let destino = UUID()

        await esperarErro(.estanteNaoEncontrada(destino)) {
            try await self.repositorio.apagarEstante(id: estante.id, moverLivrosPara: destino)
        }

        let estantes = try await repositorio.estantes()
        XCTAssertEqual(estantes, [estante])
        let livros = try await repositorio.quantidadeDeLivros(naEstante: estante.id)
        XCTAssertEqual(livros, 1)
    }

    func testEsvaziarOSumarioApagaOsItens() async throws {
        let estante = try await novaEstante()
        var livro = Livro(estanteId: estante.id, titulo: "Livro", itensSumario: [ItemSumario(nivel: 1, titulo: "A")])
        try await repositorio.salvar(livro)

        livro.itensSumario = []
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido?.itensSumario, [])
        let itens = try await quantidade(de: ItemSumarioMO.nomeEntidade)
        XCTAssertEqual(itens, 0)
    }

    /// O fluxo normal de edição: a tela muda um item e salva o livro com os MESMOS ids nos itens.
    func testEditarOSumarioMantendoOsIdsNaoDuplica() async throws {
        let estante = try await novaEstante()
        var livro = Livro(
            estanteId: estante.id,
            titulo: "Livro",
            itensSumario: [ItemSumario(nivel: 1, titulo: "A"), ItemSumario(nivel: 1, titulo: "B")],
            adicionadoEm: data
        )
        try await repositorio.salvar(livro)

        livro.itensSumario[1].titulo = "B corrigido"
        livro.itensSumario.swapAt(0, 1)
        try await repositorio.salvar(livro)

        let lido = try await repositorio.livro(id: livro.id)
        XCTAssertEqual(lido, livro)
        let itens = try await quantidade(de: ItemSumarioMO.nomeEntidade)
        XCTAssertEqual(itens, 2)
    }

    func testMudarAEstanteDoLivroPeloSalvar() async throws {
        let sala = try await novaEstante("Sala")
        let quarto = try await novaEstante("Quarto")
        var livro = Livro(estanteId: sala.id, titulo: "Viajante")
        try await repositorio.salvar(livro)

        livro.estanteId = quarto.id
        try await repositorio.salvar(livro)

        let naSala = try await repositorio.livros(naEstante: sala.id)
        let noQuarto = try await repositorio.livros(naEstante: quarto.id)
        XCTAssertEqual(naSala, [])
        XCTAssertEqual(noQuarto.map(\.id), [livro.id])
    }

    /// A regra dos ids inexistentes, documentada na porta.
    func testIdsInexistentes() async throws {
        let nenhum = UUID()
        try await repositorio.apagarEstante(id: nenhum, moverLivrosPara: nil)
        try await repositorio.apagarLivro(id: nenhum)
        try await repositorio.apagarCategoria(id: nenhum)
        let quantidade = try await repositorio.quantidadeDeLivros(naEstante: nenhum)
        XCTAssertEqual(quantidade, 0)
        let prateleiras = try await repositorio.prateleiras(naEstante: nenhum)
        XCTAssertEqual(prateleiras, [])
        let foto = try await repositorio.fotoMiniatura(doLivro: nenhum)
        XCTAssertNil(foto)

        await esperarErro(.livroNaoEncontrado(nenhum)) {
            try await self.repositorio.salvarFotoMiniatura(Data([1]), doLivro: nenhum)
        }
    }

    /// O `/dev/null` nunca prova que os dados sobrevivem ao fechar o app. Aqui o banco é um arquivo de
    /// verdade: grava com um controller, abre outro no mesmo arquivo (como ao reabrir o app) e lê.
    func testDadosSobrevivemAReabrirOBanco() async throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appendingPathComponent("Estantes.sqlite")

        let estante = Estante(nome: "Persistente", criadaEm: data)
        let livro = Livro(
            estanteId: estante.id,
            titulo: "Sobrevive",
            itensSumario: [ItemSumario(nivel: 1, titulo: "Item")],
            adicionadoEm: data
        )
        do {
            let primeiro = BibliotecaRepositorioCoreData(persistencia: try PersistenceController(arquivo: arquivo))
            try await primeiro.salvar(estante)
            try await primeiro.salvar(livro)
        }

        let reaberto = BibliotecaRepositorioCoreData(persistencia: try PersistenceController(arquivo: arquivo))
        let estantes = try await reaberto.estantes()
        XCTAssertEqual(estantes, [estante])
        let lido = try await reaberto.livro(id: livro.id)
        XCTAssertEqual(lido, livro)
    }

    // MARK: Substituir a biblioteca inteira (importação, 2.8)

    func testSubstituirDeixaOBancoIgualAoConteudo() async throws {
        let sala = try await novaEstante("Sala")
        let civil = Categoria(nome: "Civil", cor: .laranja)
        try await repositorio.salvar(civil)
        let sai = Livro(estanteId: sala.id, titulo: "Sai", categoriaIds: [civil.id], itensSumario: [
            ItemSumario(nivel: 1, titulo: "Um"), ItemSumario(nivel: 1, titulo: "Dois"),
        ], adicionadoEm: data)
        let muda = Livro(estanteId: sala.id, titulo: "Muda", adicionadoEm: data)
        try await repositorio.salvar(sai)
        try await repositorio.salvar(muda)

        let escritorio = Estante(nome: "Escritório", criadaEm: data)
        let penal = Categoria(nome: "Penal", cor: .roxo)
        let mudado = Livro(id: muda.id, estanteId: escritorio.id, titulo: "Mudou", categoriaIds: [penal.id],
                           itensSumario: [ItemSumario(nivel: 1, titulo: "Único")], adicionadoEm: data)
        let novo = Livro(estanteId: escritorio.id, titulo: "Novo", adicionadoEm: data)
        try await repositorio.substituirBiblioteca(
            por: ConteudoDaBiblioteca(estantes: [escritorio], categorias: [penal], livros: [mudado, novo])
        )

        let estantes = try await repositorio.estantes()
        XCTAssertEqual(estantes, [escritorio])
        let categorias = try await repositorio.categorias()
        XCTAssertEqual(categorias, [penal])
        let livros = try await repositorio.livros(naEstante: escritorio.id)
        XCTAssertEqual(livros, [mudado, novo])
        let itens = try await quantidade(de: ItemSumarioMO.nomeEntidade)
        XCTAssertEqual(itens, 1)
        let saiu = try await repositorio.livro(id: sai.id)
        XCTAssertNil(saiu)
    }

    func testSubstituirMantemAFotoDoLivroQueContinua() async throws {
        let sala = try await novaEstante("Sala")
        let fica = Livro(estanteId: sala.id, titulo: "Fica", adicionadoEm: data)
        let sai = Livro(estanteId: sala.id, titulo: "Sai", adicionadoEm: data)
        try await repositorio.salvar(fica)
        try await repositorio.salvar(sai)
        try await repositorio.salvarFotoMiniatura(Data([1, 2, 3]), doLivro: fica.id)
        try await repositorio.salvarFotoMiniatura(Data([4, 5, 6]), doLivro: sai.id)

        var editado = fica
        editado.titulo = "Fica, com outro título"
        try await repositorio.substituirBiblioteca(por: ConteudoDaBiblioteca(estantes: [sala], livros: [editado]))

        let foto = try await repositorio.fotoMiniatura(doLivro: fica.id)
        XCTAssertEqual(foto, Data([1, 2, 3]))
        let livros = try await quantidade(de: LivroMO.nomeEntidade)
        XCTAssertEqual(livros, 1)
    }

    func testSubstituirComLivroEmEstanteForaDoConteudoLancaErroSemMudarNada() async throws {
        let sala = try await novaEstante("Sala")
        let antigo = Livro(estanteId: sala.id, titulo: "Antigo", adicionadoEm: data)
        try await repositorio.salvar(antigo)
        let sumida = UUID()

        let escritorio = Estante(nome: "Escritório", criadaEm: data)
        let conteudo = ConteudoDaBiblioteca(
            estantes: [escritorio],
            livros: [Livro(estanteId: escritorio.id, titulo: "Bom", adicionadoEm: data),
                     Livro(estanteId: sumida, titulo: "Perdido", adicionadoEm: data)]
        )
        await esperarErro(.estanteNaoEncontrada(sumida)) {
            try await self.repositorio.substituirBiblioteca(por: conteudo)
        }

        let estantes = try await repositorio.estantes()
        XCTAssertEqual(estantes, [sala])
        let livros = try await repositorio.todosOsLivros()
        XCTAssertEqual(livros, [antigo])
    }

    func testSubstituirComCategoriaForaDoConteudoLancaErroSemMudarNada() async throws {
        let sala = try await novaEstante("Sala")
        let civil = Categoria(nome: "Civil", cor: .laranja)
        try await repositorio.salvar(civil)
        let sumida = UUID()

        let conteudo = ConteudoDaBiblioteca(
            estantes: [sala],
            livros: [Livro(estanteId: sala.id, titulo: "Etiqueta perdida", categoriaIds: [sumida], adicionadoEm: data)]
        )
        await esperarErro(.categoriaNaoEncontrada(sumida)) {
            try await self.repositorio.substituirBiblioteca(por: conteudo)
        }

        let categorias = try await repositorio.categorias()
        XCTAssertEqual(categorias, [civil])
        let livros = try await repositorio.todosOsLivros()
        XCTAssertEqual(livros, [])
    }
}
