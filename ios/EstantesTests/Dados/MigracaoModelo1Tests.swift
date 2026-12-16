import XCTest
@testable import Estantes

/// Migração do Core Data (3.1, fronteira F1): o banco gravado no modelo 1, como o que já está no iPhone, abre no
/// modelo atual sem perder nada, e os livros antigos ganham `tipo = .juridico`.
///
/// Pega: esquema incompatível (o banco nem abre) e dado perdido em qualquer entidade.
/// Deixa passar: volume e tempo de um banco real.
///
/// O banco fixo vem do `GeradorDoBancoModelo1`. Os valores esperados abaixo são os mesmos literais que ele gravou,
/// escritos de novo aqui, e não lidos por outro caminho do app.
final class MigracaoModelo1Tests: XCTestCase {
    private var pasta: URL!
    private var persistencia: PersistenceController!
    private var repositorio: BibliotecaRepositorioCoreData!

    private let estanteId = UUID(uuidString: "E0000000-0000-0000-0000-000000000001")!
    private let categoriaId = UUID(uuidString: "C0000000-0000-0000-0000-000000000001")!
    private let completoId = UUID(uuidString: "B0000000-0000-0000-0000-000000000001")!
    private let minimoId = UUID(uuidString: "B0000000-0000-0000-0000-000000000002")!

    /// A migração reescreve o arquivo: o teste trabalha numa cópia, e o original do pacote fica intacto.
    override func setUpWithError() throws {
        let original = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "Estantes-modelo1", withExtension: "sqlite"),
            "Estantes-modelo1.sqlite não está no pacote dos testes"
        )
        pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        // Registrado logo depois de criar a pasta: limpa também se o resto do setUp falhar.
        let pastaCriada = pasta!
        addTeardownBlock { try? FileManager.default.removeItem(at: pastaCriada) }
        let copia = pasta.appendingPathComponent("Estantes.sqlite")
        try FileManager.default.copyItem(at: original, to: copia)

        persistencia = try PersistenceController(arquivo: copia)
        repositorio = BibliotecaRepositorioCoreData(persistencia: persistencia)
    }

    override func tearDownWithError() throws {
        repositorio = nil
        persistencia = nil
    }

    func testEstanteECategoriaSobrevivem() async throws {
        let estantes = try await repositorio.estantes()
        XCTAssertEqual(estantes, [
            Estante(id: estanteId, nome: "Direito civil", criadaEm: Date(timeIntervalSince1970: 1_760_000_000)),
        ])

        let categorias = try await repositorio.categorias()
        XCTAssertEqual(categorias, [Categoria(id: categoriaId, nome: "Clássicos", cor: .indigo)])
    }

    func testLivroCompletoSobreviveEFicaJuridico() async throws {
        let esperado = Livro(
            id: completoId,
            estanteId: estanteId,
            titulo: "Tratado de direito privado",
            subtitulo: "Direito das obrigações: obrigações e suas espécies",
            autores: ["Miranda, Pontes de", "Campos, Fulano de"],
            colaboradores: [
                Colaborador(nome: "Silva, Beltrano da", papel: "atualização"),
                Colaborador(nome: "Souza, Ciclano de", papel: "prefácio"),
            ],
            editora: "Borsoi",
            local: "Rio de Janeiro",
            edicao: "3. ed.",
            volume: 48,
            volumeRotulo: "Tomo XLVIII",
            parte: "Parte especial",
            serie: "Coleção de teste",
            artigosInicio: 1_710,
            artigosFim: 1_720,
            ano: 1964,
            isbn13: "9788530300012",
            paginas: 480,
            cddir: "341.12",
            cddirCaminho: ["Direito", "Direito civil", "Obrigações"],
            urn: "urn:lex:br:teste:livro:1964;1",
            origem: .lexml,
            tipo: .juridico,
            prateleira: "A3",
            categoriaIds: [categoriaId],
            itensSumario: [
                ItemSumario(
                    id: UUID(uuidString: "A0000000-0000-0000-0000-000000000001")!,
                    nivel: 1, titulo: "Obrigações", origem: .manual
                ),
                ItemSumario(
                    id: UUID(uuidString: "A0000000-0000-0000-0000-000000000002")!,
                    nivel: 2, numeracao: "§ 5.108.", titulo: "Conceito de obrigação", pagina: "3", origem: .gemini
                ),
                ItemSumario(
                    id: UUID(uuidString: "A0000000-0000-0000-0000-000000000003")!,
                    nivel: 2, numeracao: "§ 5.109.", titulo: "Espécies", pagina: "xii", origem: .foto
                ),
            ],
            adicionadoEm: Date(timeIntervalSince1970: 1_760_100_000)
        )

        let lido = try await repositorio.livro(id: completoId)
        XCTAssertEqual(lido, esperado)
    }

    func testFotoSobrevive() async throws {
        let foto = try await repositorio.fotoMiniatura(doLivro: completoId)
        // O mesmo padrão do gerador, escrito de novo: 4 096 bytes, byte i = i % 251.
        XCTAssertEqual(foto, Data((0..<4_096).map { UInt8($0 % 251) }))
    }

    func testLivroSoComObrigatoriosSobreviveEFicaJuridico() async throws {
        let esperado = Livro(
            id: minimoId,
            estanteId: estanteId,
            titulo: "Livro sem nada",
            origem: .manual,
            tipo: .juridico,
            adicionadoEm: Date(timeIntervalSince1970: 1_760_200_000)
        )

        let lido = try await repositorio.livro(id: minimoId)
        XCTAssertEqual(lido, esperado)
        let foto = try await repositorio.fotoMiniatura(doLivro: minimoId)
        XCTAssertNil(foto)
    }
}
