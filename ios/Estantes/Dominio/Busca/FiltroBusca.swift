import Foundation

/// Os filtros da busca (as chips): autor, editora, faixa de anos, estantes, prefixo de CDDir, categorias e tipo do livro.
///
/// Dimensões diferentes combinam com E; dentro de estantes e de categorias vale OU ("qualquer destas").
/// Opcional `nil`, texto em branco e conjunto vazio significam "sem filtro" naquela dimensão.
/// O motor aplica o filtro depois do BM25F, sobre os livros já pontuados: filtrar antes mudaria
/// o IDF e o mesmo livro mudaria de nota ao ligar uma chip.
struct FiltroBusca: Equatable {
    /// Cada palavra digitada precisa ser o começo de alguma palavra de um mesmo autor, em qualquer ordem:
    /// "jose afonso silva" e "silv" acham "Silva, José Afonso da". Usa o `Tokenizador` da busca, então
    /// palavras vazias ("da") são ignoradas.
    var autor: String?
    /// Basta a editora conter o texto, sem diferenciar maiúsculas nem acentos.
    var editora: String?
    /// Limites inclusivos. Com qualquer um deles, livro sem ano fica de fora; faixa invertida não aceita nenhum.
    var anoMinimo: Int?
    var anoMaximo: Int?
    var estanteIds: Set<UUID>
    /// "341.1" aceita "341.12": na classificação decimal, o prefixo é o assunto mais geral.
    var prefixoCDDir: String?
    var categoriaIds: Set<UUID>
    /// Jurídico ou geral; `nil` é "Todos" na tela.
    var tipo: TipoDeLivro?

    init(
        autor: String? = nil,
        editora: String? = nil,
        anoMinimo: Int? = nil,
        anoMaximo: Int? = nil,
        estanteIds: Set<UUID> = [],
        prefixoCDDir: String? = nil,
        categoriaIds: Set<UUID> = [],
        tipo: TipoDeLivro? = nil
    ) {
        self.autor = autor
        self.editora = editora
        self.anoMinimo = anoMinimo
        self.anoMaximo = anoMaximo
        self.estanteIds = estanteIds
        self.prefixoCDDir = prefixoCDDir
        self.categoriaIds = categoriaIds
        self.tipo = tipo
    }

    /// Nenhuma dimensão ligada: aceita qualquer livro.
    var estaVazio: Bool { preparado().estaVazio }

    /// Prepara o filtro a cada chamada: para testar muitos livros, use `preparado()` uma vez.
    func aceita(_ livro: Livro) -> Bool { preparado().aceita(livro) }

    /// O filtro com os textos procurados já normalizados. O motor prepara uma vez por consulta e
    /// testa todos os livros com ele, em vez de normalizar o mesmo texto a cada livro.
    func preparado() -> Preparado {
        Preparado(
            termosDoAutor: Tokenizador.termos(autor ?? ""),
            editora: FiltroBusca.textoNormalizado(editora),
            anoMinimo: anoMinimo,
            anoMaximo: anoMaximo,
            estanteIds: estanteIds,
            prefixoCDDir: FiltroBusca.semEspacos(prefixoCDDir),
            categoriaIds: categoriaIds,
            tipo: tipo
        )
    }

    /// Cada dimensão já na forma em que é comparada. Termos do autor vazios, editora e prefixo `nil` e
    /// conjuntos vazios significam "sem filtro": a regra "em branco = sem filtro" mora só em `preparado()`.
    struct Preparado {
        let termosDoAutor: [String]
        let editora: String?
        let anoMinimo: Int?
        let anoMaximo: Int?
        let estanteIds: Set<UUID>
        let prefixoCDDir: String?
        let categoriaIds: Set<UUID>
        let tipo: TipoDeLivro?

        var estaVazio: Bool {
            termosDoAutor.isEmpty
                && editora == nil
                && anoMinimo == nil
                && anoMaximo == nil
                && estanteIds.isEmpty
                && prefixoCDDir == nil
                && categoriaIds.isEmpty
                && tipo == nil
        }

        func aceita(_ livro: Livro) -> Bool {
            if !termosDoAutor.isEmpty,
               !livro.autores.contains(where: { Preparado.autor($0, casaCom: termosDoAutor) }) {
                return false
            }
            if let editoraProcurada = editora,
               !Normalizacao.chave(livro.editora ?? "").contains(editoraProcurada) {
                return false
            }
            if anoMinimo != nil || anoMaximo != nil {
                guard let ano = livro.ano else { return false }
                if let minimo = anoMinimo, ano < minimo { return false }
                if let maximo = anoMaximo, ano > maximo { return false }
            }
            if !estanteIds.isEmpty, !estanteIds.contains(livro.estanteId) {
                return false
            }
            if let prefixoProcurado = prefixoCDDir {
                guard let cddir = FiltroBusca.semEspacos(livro.cddir), cddir.hasPrefix(prefixoProcurado) else {
                    return false
                }
            }
            if !categoriaIds.isEmpty, categoriaIds.isDisjoint(with: livro.categoriaIds) {
                return false
            }
            if let tipoProcurado = tipo, livro.tipo != tipoProcurado {
                return false
            }
            return true
        }

        /// Todos os termos procurados no mesmo autor: "José Grinover" não casa com um livro que tenha
        /// um José e uma Grinover como coautores.
        private static func autor(_ nome: String, casaCom termosProcurados: [String]) -> Bool {
            let termosDoNome = Tokenizador.termos(nome)
            return termosProcurados.allSatisfy { procurado in
                termosDoNome.contains { $0.hasPrefix(procurado) }
            }
        }
    }

    /// Texto normalizado, ou `nil` se estiver ausente ou em branco.
    private static func textoNormalizado(_ texto: String?) -> String? {
        guard let texto = texto else { return nil }
        let normalizado = Normalizacao.chave(texto)
        return normalizado.isEmpty ? nil : normalizado
    }

    /// Código sem nenhum espaço, nem nas pontas nem no meio ("341 .2" vira "341.2"),
    /// ou `nil` se estiver ausente ou em branco.
    private static func semEspacos(_ texto: String?) -> String? {
        guard let texto = texto else { return nil }
        let codigo = texto.filter { !$0.isWhitespace }
        return codigo.isEmpty ? nil : codigo
    }
}
