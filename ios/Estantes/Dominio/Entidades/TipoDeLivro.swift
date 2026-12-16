import Foundation

/// Se o livro é jurídico ou não (3.1). Muda o prompt do Gemini, o passo do LexML (só jurídico) e um filtro
/// na busca; não aparece na lista.
///
/// O valor bruto (`String`) vai para o Core Data e para o JSON exportado, por isso não pode mudar depois de
/// publicado. `geral`, e não `naoJuridico`: uma negação ficaria errada se um dia surgisse um terceiro tipo
/// (decisão de 06/11). O texto da tela ("Não jurídico") é da Apresentação.
///
/// O padrão é `juridico`: é o que vale para os livros gravados antes da 3.1 e para o JSON sem o campo.
enum TipoDeLivro: String, CaseIterable {
    case juridico
    case geral
}
