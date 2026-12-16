import XCTest
@testable import Estantes

/// A busca do Inicio, com a `BibliotecaIndexada` de verdade sobre o repositório falso.
@MainActor
final class BuscaViewModelTests: XCTestCase {
    private let escritorio = Estante(nome: "Escritório", criadaEm: Date(timeIntervalSinceReferenceDate: 1))
    private let sala = Estante(nome: "Sala", criadaEm: Date(timeIntervalSinceReferenceDate: 2))
    private lazy var lassalle = Livro(
        estanteId: escritorio.id, titulo: "A essência da constituição", autores: ["Lassalle, Ferdinand"]
    )
    private lazy var pontes = Livro(
        estanteId: sala.id, titulo: "Tratado de direito privado", autores: ["Pontes de Miranda"]
    )
    private lazy var base = BibliotecaRepositorioEmMemoria(estantes: [escritorio, sala], livros: [lassalle, pontes])
    private lazy var viewModel = BuscaViewModel(biblioteca: BibliotecaIndexada(base: base))

    func testTextoVazioSemFiltroMostraADica() async {
        viewModel.texto = "  "

        await viewModel.buscar()

        XCTAssertEqual(viewModel.estado, .dica)
    }

    func testTextoQueAchaMostraOsResultados() async {
        viewModel.texto = "lassalle"

        await viewModel.buscar()

        XCTAssertEqual(ids(viewModel.estado), [lassalle.id])
    }

    func testTextoQueNaoAchaNadaMostraNadaEncontrado() async {
        viewModel.texto = " xyzw "

        await viewModel.buscar()

        // O texto buscado (aparado) fica no estado: a mensagem não muda enquanto se digita a próxima busca.
        XCTAssertEqual(viewModel.estado, .nadaEncontrado(texto: "xyzw"))
    }

    // Só filtro, nenhum livro passa: a tela diz "nos filtros", sem texto buscado.
    func testSoComFiltroSemLivrosNaoTemTextoBuscado() async {
        viewModel.filtro.anoMinimo = 2030

        await viewModel.buscar()

        XCTAssertEqual(viewModel.estado, .nadaEncontrado(texto: nil))
    }

    // Na volta do Detalhe, a busca roda de novo pela `chave` (o `.task(id:)` cancela a anterior), e não em paralelo.
    func testPedirNovaBuscaMudaAChave() {
        let antes = viewModel.chave

        viewModel.pedirNovaBusca()

        XCTAssertNotEqual(viewModel.chave, antes)
    }

    func testSoComFiltroListaOsLivrosQuePassamNele() async {
        viewModel.filtro.estanteIds = [sala.id]

        await viewModel.buscar()

        XCTAssertEqual(ids(viewModel.estado), [pontes.id])
    }

    // MARK: - Correção

    func testErroDeDigitacaoECorrigidoEBuscarExatamenteDesliga() async {
        viewModel.texto = "lassale"
        await viewModel.buscar()
        XCTAssertEqual(ids(viewModel.estado), [lassalle.id])
        XCTAssertEqual(correcoes(viewModel.estado), [Correcao(digitado: "lassale", usado: "lassalle")])

        viewModel.buscarExatamente()
        await viewModel.buscar()

        XCTAssertEqual(viewModel.estado, .nadaEncontrado(texto: "lassale"))
    }

    func testMudarOTextoDepoisDeBuscarExatamenteVoltaACorrigir() async {
        viewModel.texto = "lassale"
        viewModel.buscarExatamente()

        viewModel.texto = "lassale "
        await viewModel.buscar()

        XCTAssertEqual(ids(viewModel.estado), [lassalle.id])
    }

    func testFalhaAoPrepararOIndiceMostraOErro() async {
        base.falharAoLer = true
        viewModel.texto = "lassalle"

        await viewModel.buscar()

        XCTAssertEqual(viewModel.estado, .erro("Não foi possível preparar a busca."))
    }

    // MARK: - Anos (tela Filtros)

    // Enquanto se digita "1972", o campo passa por "1", "19", "197": nenhum deles pode filtrar.
    func testAnoSoContaComQuatroDigitos() {
        XCTAssertEqual(BuscaViewModel.ano(deTexto: "1972"), 1972)
        XCTAssertNil(BuscaViewModel.ano(deTexto: "197"))
        XCTAssertNil(BuscaViewModel.ano(deTexto: ""))
        XCTAssertNil(BuscaViewModel.ano(deTexto: "19720"))
        XCTAssertNil(BuscaViewModel.ano(deTexto: "19a2"))
    }

    func testFaixaInvertidaSoComOsDoisAnosEOInicialDepoisDoFinal() {
        viewModel.filtro = FiltroBusca(anoMinimo: 1980, anoMaximo: 1960)
        XCTAssertTrue(viewModel.faixaDeAnosInvertida)

        viewModel.filtro = FiltroBusca(anoMinimo: 1960, anoMaximo: 1960)
        XCTAssertFalse(viewModel.faixaDeAnosInvertida)

        viewModel.filtro = FiltroBusca(anoMinimo: 1980)
        XCTAssertFalse(viewModel.faixaDeAnosInvertida)
    }

    // MARK: - Filtros

    func testAlternarDuasVezesDesmarcaAEstante() {
        viewModel.alternar(estante: sala.id)
        viewModel.alternar(estante: escritorio.id)
        XCTAssertEqual(viewModel.filtro.estanteIds, [sala.id, escritorio.id])
        viewModel.alternar(estante: sala.id)

        XCTAssertEqual(viewModel.filtro.estanteIds, [escritorio.id])
    }

    // Várias categorias ao mesmo tempo (tela Categorias da busca): dentro delas vale OU, como nas estantes.
    func testAlternarCategoriasMarcaVariasEDesmarcaUma() {
        let civil = Categoria(nome: "Civil", cor: .laranja)
        let penal = Categoria(nome: "Penal", cor: .amarelo)

        viewModel.alternar(categoria: civil.id)
        viewModel.alternar(categoria: penal.id)
        XCTAssertEqual(viewModel.filtro.categoriaIds, [civil.id, penal.id])
        viewModel.alternar(categoria: civil.id)

        XCTAssertEqual(viewModel.filtro.categoriaIds, [penal.id])
    }

    func testRotuloDoChipDeCategorias() async throws {
        let civil = Categoria(nome: "Civil", cor: .laranja)
        let penal = Categoria(nome: "Penal", cor: .amarelo)
        try await base.salvar(civil)
        try await base.salvar(penal)
        await viewModel.carregarOpcoes()
        XCTAssertEqual(viewModel.rotuloDasCategorias, "Categorias")

        viewModel.alternar(categoria: civil.id)
        XCTAssertEqual(viewModel.rotuloDasCategorias, "Civil")

        viewModel.alternar(categoria: penal.id)
        XCTAssertEqual(viewModel.rotuloDasCategorias, "Categorias (2)")
    }

    // Os chips da linha do resultado, na ordem da lista de categorias (alfabética); id sem categoria some.
    func testCategoriasDoLivroNaOrdemDaListaSemIdsDesconhecidos() async throws {
        let civil = Categoria(nome: "Civil", cor: .laranja)
        let penal = Categoria(nome: "Penal", cor: .amarelo)
        try await base.salvar(penal)
        try await base.salvar(civil)
        await viewModel.carregarOpcoes()
        var livro = lassalle
        livro.categoriaIds = [penal.id, civil.id, UUID()]

        XCTAssertEqual(viewModel.categorias(de: livro), [civil, penal])
    }

    func testQuantidadeNaFolhaContaAutorEditoraEAnosComoUm() {
        viewModel.filtro = FiltroBusca(autor: "Pontes", editora: "Borsoi", anoMinimo: 1954, anoMaximo: 1972)
        XCTAssertEqual(viewModel.quantidadeDeFiltrosDaTela, 3)

        viewModel.filtro = FiltroBusca(anoMaximo: 1972)
        XCTAssertEqual(viewModel.quantidadeDeFiltrosDaTela, 1)
    }

    // F6 da 3.1: o tipo fica na tela Filtros, então conta no "Filtros (n)" e sai no "Limpar estes filtros".
    func testQuantidadeNaFolhaContaOTipo() {
        viewModel.filtro = FiltroBusca(tipo: .geral)
        XCTAssertEqual(viewModel.quantidadeDeFiltrosDaTela, 1)

        viewModel.filtro = FiltroBusca(autor: "Machado", tipo: .geral)
        XCTAssertEqual(viewModel.quantidadeDeFiltrosDaTela, 2)
    }

    /// Estantes e categorias são dos chips, não da tela Filtros: continuam marcadas.
    func testLimparFiltrosDaTelaTiraTextoAnosETipoMasNaoOsChips() {
        let categoria = UUID()
        viewModel.filtro = FiltroBusca(
            autor: "Machado", editora: "Garnier", anoMinimo: 1890, anoMaximo: 1900,
            estanteIds: [sala.id], categoriaIds: [categoria], tipo: .geral
        )

        viewModel.limparFiltrosDaTela()

        XCTAssertEqual(viewModel.filtro, FiltroBusca(estanteIds: [sala.id], categoriaIds: [categoria]))
    }

    // O `FiltroBusca` trata texto em branco como "sem filtro": o chip não pode dizer o contrário.
    // Estantes e categorias não contam: os chips delas mostram a seleção.
    func testQuantidadeNaFolhaIgnoraTextoEmBrancoEOsChips() {
        viewModel.filtro = FiltroBusca(autor: "  ", editora: "", estanteIds: [sala.id])

        XCTAssertEqual(viewModel.quantidadeDeFiltrosDaTela, 0)
    }

    func testCarregarOpcoesTrazAsEstantesEAsCategoriasDosChips() async throws {
        let civil = Categoria(nome: "Civil", cor: .laranja)
        try await base.salvar(civil)

        await viewModel.carregarOpcoes()

        XCTAssertEqual(viewModel.estantes, [escritorio, sala])
        XCTAssertEqual(viewModel.categorias, [civil])
        XCTAssertEqual(viewModel.nomeDaEstante(pontes.estanteId), "Sala")
        XCTAssertNil(viewModel.nomeDaEstante(UUID()))
    }

    func testCarregarOpcoesTiraDoFiltroAEstanteEACategoriaQueNaoExistemMais() async throws {
        let civil = Categoria(nome: "Civil", cor: .laranja)
        let apagada = Categoria(nome: "Penal", cor: .amarelo)
        try await base.salvar(civil)
        viewModel.filtro = FiltroBusca(estanteIds: [sala.id, UUID()], categoriaIds: [civil.id, apagada.id])

        await viewModel.carregarOpcoes()

        XCTAssertEqual(viewModel.filtro, FiltroBusca(estanteIds: [sala.id], categoriaIds: [civil.id]))
    }

    private func correcoes(_ estado: BuscaViewModel.Estado) -> [Correcao]? {
        guard case let .resultados(resposta) = estado else { return nil }
        return resposta.correcoes
    }

    /// Os livros da lista, ou `nil` se o estado não é `.resultados`.
    private func ids(_ estado: BuscaViewModel.Estado) -> [UUID]? {
        guard case let .resultados(resposta) = estado else { return nil }
        return resposta.resultados.map { $0.livro.id }
    }
}
