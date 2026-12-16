import CoreData
import XCTest
@testable import Estantes

/// Gera o banco fixo do modelo 1 (`Recursos/Estantes-modelo1.sqlite`), usado pelo teste de migração (3.1).
///
/// Não é um teste de verdade: fica pulado. Para gerar de novo (raramente; o arquivo está no Git):
///     TEST_RUNNER_GERAR_BANCO_MODELO1=1 ./scripts/testar.sh
/// (o xcodebuild repassa a variável ao teste sem o prefixo `TEST_RUNNER_`, como no `RELATORIO=1`).
///
/// Por que assim (decisão de 16/12 no PLANO):
/// - Carrega a versão 1 do modelo PELO NOME (`Estantes.mom` dentro do `Estantes.momd`), não o modelo atual.
///   Depois da versão 2, o modelo atual já terá o `tipo`; este gerador continua escrevendo o esquema de 1.
/// - Cria objetos genéricos (`NSManagedObject` + `setValue(_:forKey:)`), não `LivroMO` e companhia: essas
///   classes passam a corresponder à versão 2. Por isso as entidades da cópia apontam para `NSManagedObject`.
/// - Grava os textos no formato do banco à mão (autores por linha, colaborador "papel<TAB>nome", CDDir com " > "),
///   sem passar pelo `Conversao.swift`: o teste de migração compara com valores escritos independentemente.
/// - `journal_mode=DELETE`: sem o diário WAL, o banco é um arquivo só (sem `-wal` e `-shm`).
/// - Foto pequena (4 KB): acima de ~100 KB o Core Data a guardaria numa pasta ao lado do `.sqlite`.
final class GeradorDoBancoModelo1: XCTestCase {
    func testGerarBancoDoModelo1() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["GERAR_BANCO_MODELO1"] == "1",
            "só com GERAR_BANCO_MODELO1=1"
        )

        let destino = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Recursos/Estantes-modelo1.sqlite")
        try FileManager.default.createDirectory(
            at: destino.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        for sufixo in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: destino.path + sufixo)
        }

        let coordenador = NSPersistentStoreCoordinator(managedObjectModel: try Self.modelo1())
        let loja = try coordenador.addPersistentStore(
            ofType: NSSQLiteStoreType,
            configurationName: nil,
            at: destino,
            options: [NSSQLitePragmasOption: ["journal_mode": "DELETE"]]
        )
        let contexto = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        contexto.persistentStoreCoordinator = coordenador

        Self.preencher(contexto)
        try contexto.save()
        try coordenador.remove(loja)  // fecha o arquivo antes de o teste terminar

        // O Core Data cria `.Estantes-modelo1_SUPPORT/_EXTERNAL_DATA` mesmo vazia (a foto ficou dentro do banco).
        let suporte = destino.deletingLastPathComponent().appendingPathComponent(".Estantes-modelo1_SUPPORT")
        try? FileManager.default.removeItem(at: suporte)
    }

    /// Cópia da versão 1 com as entidades ligadas a `NSManagedObject`, para não disputar `LivroMO` etc.
    /// com o modelo do app carregado no mesmo processo.
    private static func modelo1() throws -> NSManagedObjectModel {
        let url = try XCTUnwrap(
            Bundle(for: PersistenceController.self)
                .url(forResource: "Estantes", withExtension: "mom", subdirectory: "Estantes.momd"),
            "versão 1 do modelo (Estantes.mom) não está no bundle do app"
        )
        let original = try XCTUnwrap(NSManagedObjectModel(contentsOf: url))
        let copia = try XCTUnwrap(original.copy() as? NSManagedObjectModel)
        for entidade in copia.entities {
            entidade.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
        }
        return copia
    }

    // MARK: - Conteúdo (valores fixos: o teste de migração os repete como literais)

    private static func preencher(_ contexto: NSManagedObjectContext) {
        func novo(_ entidade: String, _ valores: [String: Any]) -> NSManagedObject {
            let objeto = NSEntityDescription.insertNewObject(forEntityName: entidade, into: contexto)
            for (chave, valor) in valores { objeto.setValue(valor, forKey: chave) }
            return objeto
        }

        let estante = novo("Estante", [
            "id": UUID(uuidString: "E0000000-0000-0000-0000-000000000001")!,
            "nome": "Direito civil",
            "criadaEm": Date(timeIntervalSince1970: 1_760_000_000),
        ])
        let categoria = novo("Categoria", [
            "id": UUID(uuidString: "C0000000-0000-0000-0000-000000000001")!,
            "nome": "Clássicos",
            "cor": "indigo",
        ])

        // Livro completo: todos os opcionais preenchidos, categoria, sumário e foto.
        let completo = novo("Livro", [
            "id": UUID(uuidString: "B0000000-0000-0000-0000-000000000001")!,
            "titulo": "Tratado de direito privado",
            "subtitulo": "Direito das obrigações: obrigações e suas espécies",
            "autores": "Miranda, Pontes de\nCampos, Fulano de",
            "colaboradores": "atualização\tSilva, Beltrano da\nprefácio\tSouza, Ciclano de",
            "editora": "Borsoi",
            "local": "Rio de Janeiro",
            "edicao": "3. ed.",
            "volume": 48,
            "volumeRotulo": "Tomo XLVIII",
            "parte": "Parte especial",
            "serie": "Coleção de teste",
            "artigosInicio": 1_710,
            "artigosFim": 1_720,
            "ano": 1964,
            "isbn13": "9788530300012",
            "paginas": 480,
            "cddir": "341.12",
            "cddirCaminho": "Direito > Direito civil > Obrigações",
            "urn": "urn:lex:br:teste:livro:1964;1",
            "origem": "lexml",
            "prateleira": "A3",
            "adicionadoEm": Date(timeIntervalSince1970: 1_760_100_000),
            "fotoMiniatura": fotoPequena,
        ])
        completo.setValue(estante, forKey: "estante")
        completo.setValue(Set([categoria]), forKey: "categorias")

        let itens: [[String: Any]] = [
            ["id": "A0000000-0000-0000-0000-000000000001", "ordem": 0, "nivel": 1,
             "titulo": "Obrigações", "origem": "manual"],
            ["id": "A0000000-0000-0000-0000-000000000002", "ordem": 1, "nivel": 2, "numeracao": "§ 5.108.",
             "titulo": "Conceito de obrigação", "pagina": "3", "origem": "gemini"],
            ["id": "A0000000-0000-0000-0000-000000000003", "ordem": 2, "nivel": 2, "numeracao": "§ 5.109.",
             "titulo": "Espécies", "pagina": "xii", "origem": "foto"],
        ]
        for var valores in itens {
            valores["id"] = UUID(uuidString: valores["id"] as! String)!
            novo("ItemSumario", valores).setValue(completo, forKey: "livro")
        }

        // Livro só com os obrigatórios (as listas ficam com o padrão "", ou seja, vazias).
        let minimo = novo("Livro", [
            "id": UUID(uuidString: "B0000000-0000-0000-0000-000000000002")!,
            "titulo": "Livro sem nada",
            "origem": "manual",
            "adicionadoEm": Date(timeIntervalSince1970: 1_760_200_000),
        ])
        minimo.setValue(estante, forKey: "estante")
    }

    /// 4 KB com um padrão conhecido (byte i = i % 251). Não precisa ser imagem: o banco guarda bytes.
    static let fotoPequena = Data((0..<4_096).map { UInt8($0 % 251) })
}
