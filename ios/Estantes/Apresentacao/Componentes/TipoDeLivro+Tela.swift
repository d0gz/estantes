import Foundation

extension TipoDeLivro {
    /// Nome do tipo na tela ("Não jurídico"). Fica na Apresentação: o valor bruto do Domínio (`geral`) é
    /// identificador de arquivo, não texto para o usuário (mesmo motivo do `CorCategoria.nomeNaTela`).
    var nomeNaTela: String {
        switch self {
        case .juridico: return "Jurídico"
        case .geral: return "Não jurídico"
        }
    }
}
