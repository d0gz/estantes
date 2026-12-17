import XCTest
@testable import Estantes

final class RascunhoLivroTests: XCTestCase {
    private let escritorio = UUID()
    private let sala = UUID()

    /// Rascunho novo só com os obrigatórios preenchidos.
    private func rascunhoMinimo() -> RascunhoLivro {
        var rascunho = RascunhoLivro(estanteId: escritorio)
        rascunho.titulo = "Teoria pura do direito"
        rascunho.autores = ["Kelsen, Hans"]
        rascunho.editora = "Martins Fontes"
        rascunho.ano = "1998"
        return rascunho
    }

    /// ISBN válido: 978852030000 com pesos 1,3,1,3… soma 82 → dígito verificador (10 − 2) = 8.
    private func livroCompleto() -> Livro {
        Livro(
            estanteId: escritorio, titulo: "Tratado de direito privado", subtitulo: "Direito de família",
            autores: ["Miranda, Pontes de", "Nery Jr., Nelson"],
            colaboradores: [Colaborador(nome: "Bastos, Aurélio Wander", papel: "prefácio")],
            editora: "Borsoi", local: "Rio de Janeiro",
            edicao: "2.ª ed.", volume: 48, volumeRotulo: "Tomo XLVIII", parte: "Parte especial",
            serie: "Coleção Tratado", artigosInicio: 1710, artigosFim: 1779, ano: 1965, isbn13: "9788520300008",
            paginas: 512, cddir: "341.1", cddirCaminho: ["Direito civil", "Família"], urn: "urn:lex:br:1965",
            origem: .lexml, prateleira: "caixa azul", categoriaIds: [UUID()],
            itensSumario: [ItemSumario(nivel: 1, titulo: "Do casamento")],
            adicionadoEm: Date(timeIntervalSinceReferenceDate: 100)
        )
    }

    // MARK: Tipo do livro (F5 da 3.1)

    func testLivroNovoComecaJuridico() throws {
        let livro = try XCTUnwrap(rascunhoMinimo().montar(sobre: nil))
        XCTAssertEqual(livro.tipo, .juridico)
    }

    func testLivroNovoSaiComOTipoEscolhido() throws {
        var rascunho = rascunhoMinimo()
        rascunho.tipo = .geral

        let livro = try XCTUnwrap(rascunho.montar(sobre: nil))

        XCTAssertEqual(livro.tipo, .geral)
    }

    /// Pega o rascunho que não lê o tipo do livro editado: salvar sem mexer o devolveria jurídico.
    func testEditarLivroGeralSemMexerNoTipoMantemGeral() throws {
        var geral = livroCompleto()
        geral.tipo = .geral

        let salvo = try XCTUnwrap(RascunhoLivro(livro: geral).montar(sobre: geral))

        XCTAssertEqual(salvo.tipo, .geral)
    }

    func testEditarETrocarOTipo() throws {
        var geral = livroCompleto()
        geral.tipo = .geral
        var rascunho = RascunhoLivro(livro: geral)
        rascunho.tipo = .juridico

        let salvo = try XCTUnwrap(rascunho.montar(sobre: geral))

        XCTAssertEqual(salvo.tipo, .juridico)
    }

    // MARK: Novo livro

    func testRascunhoNovoComecaComUmCampoDeAutorVazio() {
        let rascunho = RascunhoLivro(estanteId: escritorio)
        XCTAssertEqual(rascunho.autores, [""])
        XCTAssertEqual(rascunho.estanteId, escritorio)
        // Colaborador não é obrigatório: nenhuma linha vazia esperando.
        XCTAssertEqual(rascunho.colaboradores, [])
    }

    func testMontaLivroNovoManualComOsObrigatorios() throws {
        let livro = try XCTUnwrap(rascunhoMinimo().montar(sobre: nil))

        XCTAssertEqual(livro.titulo, "Teoria pura do direito")
        XCTAssertEqual(livro.autores, ["Kelsen, Hans"])
        XCTAssertEqual(livro.editora, "Martins Fontes")
        XCTAssertEqual(livro.ano, 1998)
        XCTAssertEqual(livro.estanteId, escritorio)
        XCTAssertEqual(livro.origem, .manual)
    }

    func testCamposOpcionaisVaziosOuSoDeEspacosViramNil() throws {
        var rascunho = rascunhoMinimo()
        rascunho.subtitulo = "   "
        rascunho.paginas = " "
        rascunho.prateleira = "\n"

        let livro = try XCTUnwrap(rascunho.montar(sobre: nil))

        XCTAssertNil(livro.subtitulo)
        XCTAssertNil(livro.paginas)
        XCTAssertNil(livro.prateleira)
        XCTAssertNil(livro.volume)
    }

    func testAparaEspacosNasPontas() throws {
        var rascunho = rascunhoMinimo()
        rascunho.titulo = "  Teoria pura do direito "
        rascunho.ano = " 1998 "

        let livro = try XCTUnwrap(rascunho.montar(sobre: nil))

        XCTAssertEqual(livro.titulo, "Teoria pura do direito")
        XCTAssertEqual(livro.ano, 1998)
    }

    /// Texto colado com linhas (ex.: título copiado de um PDF) não pode gravar "\n" nem espaços duplos.
    func testQuebraDeLinhaEEspacosRepetidosViramUmEspaco() throws {
        var rascunho = rascunhoMinimo()
        rascunho.titulo = "Direito \n civil"

        let livro = try XCTUnwrap(rascunho.montar(sobre: nil))

        XCTAssertEqual(livro.titulo, "Direito civil")
    }

    // MARK: Autores

    func testAutoresVaziosSaemEAOrdemFica() throws {
        var rascunho = rascunhoMinimo()
        rascunho.autores = [" Nery Jr., Nelson ", "", "  ", "Miranda, Pontes de"]

        let livro = try XCTUnwrap(rascunho.montar(sobre: nil))

        XCTAssertEqual(livro.autores, ["Nery Jr., Nelson", "Miranda, Pontes de"])
    }

    func testColaboradorSemNomeSaiOsOutrosFicamAparadosENaOrdem() throws {
        var rascunho = rascunhoMinimo()
        rascunho.colaboradores = [
            Colaborador(nome: "  Bastos,  Aurélio Wander ", papel: " prefácio "),
            Colaborador(nome: "   ", papel: "tradução"),
            Colaborador(nome: "Cordeiro Filho, Antonio", papel: "  "),
        ]

        let livro = try XCTUnwrap(rascunho.montar(sobre: nil))

        XCTAssertEqual(livro.colaboradores, [
            Colaborador(nome: "Bastos, Aurélio Wander", papel: "prefácio"),
            Colaborador(nome: "Cordeiro Filho, Antonio", papel: ""),
        ])
    }

    func testSemNenhumAutorPreenchidoEhObrigatorio() {
        for autores in [[], [""], ["  ", ""]] {
            var rascunho = rascunhoMinimo()
            rascunho.autores = autores
            XCTAssertEqual(rascunho.problemas(), [.autores: .obrigatorio], "\(autores)")
            XCTAssertNil(rascunho.montar(sobre: nil))
        }
    }

    // MARK: Obrigatórios

    func testRascunhoVazioApontaOsQuatroObrigatorios() {
        let rascunho = RascunhoLivro(estanteId: escritorio)
        XCTAssertEqual(rascunho.problemas(), [
            .titulo: .obrigatorio, .autores: .obrigatorio, .editora: .obrigatorio, .ano: .obrigatorio,
        ])
        XCTAssertNil(rascunho.montar(sobre: nil))
    }

    func testTituloEEditoraSoDeEspacosSaoObrigatorios() {
        var rascunho = rascunhoMinimo()
        rascunho.titulo = "   "
        rascunho.editora = " "
        XCTAssertEqual(rascunho.problemas(), [.titulo: .obrigatorio, .editora: .obrigatorio])
    }

    // MARK: Números

    func testNumeroInvalidoEmCadaCampoNumerico() {
        let invalidos = ["20a", "0", "-3", "1,5", "12 3", "1..710", ".710", "1.", "½", "99999999999999999999"]
        let campos: [(RascunhoLivro.Campo, WritableKeyPath<RascunhoLivro, String>)] = [
            (.ano, \.ano), (.paginas, \.paginas), (.volume, \.volume),
            (.artigosInicio, \.artigosInicio), (.artigosFim, \.artigosFim),
        ]
        for (campo, caminho) in campos {
            for texto in invalidos {
                var rascunho = rascunhoMinimo()
                rascunho[keyPath: caminho] = texto
                XCTAssertEqual(rascunho.problemas()[campo], .numeroInvalido, "\(campo) = \(texto)")
                XCTAssertNil(rascunho.montar(sobre: nil), "\(campo) = \(texto)")
            }
        }
    }

    func testAceitaPontoDeMilharComoNosArtigosImpressos() throws {
        var rascunho = rascunhoMinimo()
        rascunho.artigosInicio = "1.710"
        rascunho.artigosFim = "1.779"
        rascunho.paginas = "1.024"

        let livro = try XCTUnwrap(rascunho.montar(sobre: nil))

        XCTAssertEqual(livro.artigosInicio, 1710)
        XCTAssertEqual(livro.artigosFim, 1779)
        XCTAssertEqual(livro.paginas, 1024)
    }

    func testISBNComLetraOuDigitoVerificadorErradoEhProblema() {
        for texto in ["978-0-306-40615-8", "978030640615A", "12345"] {
            var rascunho = rascunhoMinimo()
            rascunho.isbn13 = texto
            XCTAssertEqual(rascunho.problemas(), [.isbn: .isbnInvalido], texto)
            XCTAssertNil(rascunho.montar(sobre: nil), texto)
        }
    }

    func testISBNEmBrancoContinuaOpcional() throws {
        var rascunho = rascunhoMinimo()
        rascunho.isbn13 = "   "
        XCTAssertEqual(rascunho.problemas(), [:])
        XCTAssertNil(try XCTUnwrap(rascunho.montar(sobre: nil)).isbn13)
    }

    func testISBNGuardaOs13DigitosSemHifens() throws {
        var rascunho = rascunhoMinimo()
        rascunho.isbn13 = "0-306-40615-2"
        XCTAssertEqual(try XCTUnwrap(rascunho.montar(sobre: nil)).isbn13, "9780306406157")
    }

    func testArtigoFinalAntesDoInicialEhProblema() {
        var rascunho = rascunhoMinimo()
        rascunho.artigosInicio = "1779"
        rascunho.artigosFim = "1.710"
        XCTAssertEqual(rascunho.problemas(), [.artigosFim: .fimAntesDoInicio])
    }

    func testArtigosIguaisOuSoUmaPontaSaoValidos() {
        for (inicio, fim) in [("1710", "1710"), ("1710", ""), ("", "1779")] {
            var rascunho = rascunhoMinimo()
            rascunho.artigosInicio = inicio
            rascunho.artigosFim = fim
            XCTAssertEqual(rascunho.problemas(), [:], "\(inicio)–\(fim)")
        }
    }

    // MARK: Edição

    func testIdaEVoltaSemMudarNadaDevolveOMesmoLivro() {
        let livro = livroCompleto()
        XCTAssertEqual(RascunhoLivro(livro: livro).montar(sobre: livro), livro)
    }

    func testEdicaoPreservaOQueOFormularioNaoMostra() throws {
        let original = livroCompleto()
        var rascunho = RascunhoLivro(livro: original)
        rascunho.titulo = "Tratado de direito privado (reimpr.)"
        rascunho.estanteId = sala

        let editado = try XCTUnwrap(rascunho.montar(sobre: original))

        XCTAssertEqual(editado.titulo, "Tratado de direito privado (reimpr.)")
        XCTAssertEqual(editado.estanteId, sala)
        XCTAssertEqual(editado.id, original.id)
        XCTAssertEqual(editado.adicionadoEm, original.adicionadoEm)
        XCTAssertEqual(editado.origem, .lexml)
        XCTAssertEqual(editado.itensSumario, original.itensSumario)
        XCTAssertEqual(editado.categoriaIds, original.categoriaIds)
        XCTAssertEqual(editado.cddir, original.cddir)
        XCTAssertEqual(editado.cddirCaminho, original.cddirCaminho)
        XCTAssertEqual(editado.urn, original.urn)
    }

    func testEdicaoApagandoUmCampoOpcionalGravaNil() throws {
        let original = livroCompleto()
        var rascunho = RascunhoLivro(livro: original)
        rascunho.volumeRotulo = ""
        rascunho.artigosInicio = ""
        rascunho.artigosFim = ""

        let editado = try XCTUnwrap(rascunho.montar(sobre: original))

        XCTAssertNil(editado.volumeRotulo)
        XCTAssertNil(editado.artigosInicio)
        XCTAssertNil(editado.artigosFim)
    }

    func testLivroImportadoSemEditoraEAnoPedeOsDoisParaSalvar() {
        let importado = Livro(estanteId: escritorio, titulo: "Código civil anotado", autores: ["Nery Jr., Nelson"], origem: .lexml)
        let rascunho = RascunhoLivro(livro: importado)

        XCTAssertEqual(rascunho.autores, ["Nery Jr., Nelson"])
        XCTAssertEqual(rascunho.problemas(), [.editora: .obrigatorio, .ano: .obrigatorio])
        XCTAssertNil(rascunho.montar(sobre: importado))
    }

    func testLivroSemAutoresAbreComUmCampoVazio() {
        let livro = Livro(estanteId: escritorio, titulo: "Constituição federal")
        XCTAssertEqual(RascunhoLivro(livro: livro).autores, [""])
    }
}
