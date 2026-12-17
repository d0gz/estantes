import SwiftUI

/// A tela "Filtros" da busca: autor, editora, anos e tipo do livro, ligados direto ao filtro, então a
/// lista já está atualizada na volta. Empurrada pela "Busca", como o Detalhe, para a busca continuar como ficou.
/// Estantes e categorias ficam nos chips (Categorias numa tela própria), e a CDDir fica fora até haver livros com ela.
struct FiltrosDaBuscaView: View {
    @ObservedObject var busca: BuscaViewModel
    /// O texto dos anos como foi digitado: "197" fica no campo, mas só um ano completo vai para o filtro.
    @State private var anoInicial: String
    @State private var anoFinal: String

    init(busca: BuscaViewModel) {
        self.busca = busca
        _anoInicial = State(initialValue: busca.filtro.anoMinimo.map(String.init) ?? "")
        _anoFinal = State(initialValue: busca.filtro.anoMaximo.map(String.init) ?? "")
    }

    var body: some View {
        Form {
            Section("Autor") {
                TextField("Autor", text: texto(\.autor), prompt: Text.dica("Ex.: Pontes de Miranda"))
                    .textInputAutocapitalization(.words)
            }
            Section("Editora") {
                TextField("Editora", text: texto(\.editora), prompt: Text.dica("Ex.: Saraiva"))
                    .textInputAutocapitalization(.words)
            }
            Section {
                TextField("Ano inicial", text: $anoInicial, prompt: Text.dica("De (ex.: 1950)"))
                    .keyboardType(.numberPad)
                TextField("Ano final", text: $anoFinal, prompt: Text.dica("Até (ex.: 1980)"))
                    .keyboardType(.numberPad)
            } header: {
                Text("Ano de publicação")
            } footer: {
                if busca.faixaDeAnosInvertida {
                    VStack(alignment: .leading, spacing: Espaco.minimo) {
                        Text("O ano inicial é depois do final.")
                            .foregroundColor(Cor.perigo)
                        Text("Corrija os anos ou limpe os filtros para voltar.")
                    }
                } else {
                    Text("Só \"De\": desse ano em diante. Só \"Até\": até esse ano. Os dois anos entram no intervalo.")
                }
            }
            Section("Tipo do livro") {
                Picker("Tipo do livro", selection: $busca.filtro.tipo) {
                    Text("Todos").tag(TipoDeLivro?.none)
                    ForEach(TipoDeLivro.allCases, id: \.self) { tipo in
                        Text(tipo.nomeNaTela).tag(TipoDeLivro?.some(tipo))
                    }
                }
                .pickerStyle(.segmented)
            }
            Section {
                Button("Limpar estes filtros", role: .destructive) {
                    busca.limparFiltrosDaTela()
                    anoInicial = ""
                    anoFinal = ""
                }
            }
        }
        .navigationTitle("Filtros")
        .navigationBarTitleDisplayMode(.inline)
        // Faixa invertida não acha nenhum livro: não dá para voltar com ela (pedido do Ricardo; a saída é corrigir ou
        // limpar). Sem o botão, o iOS 16 também desliga o gesto de voltar pela borda.
        .navigationBarBackButtonHidden(busca.faixaDeAnosInvertida)
        // `onChange` de um parâmetro: deprecated no iOS 17, mas é a forma que o Xcode 14.2 aceita.
        .onChange(of: anoInicial) { busca.filtro.anoMinimo = BuscaViewModel.ano(deTexto: $0) }
        .onChange(of: anoFinal) { busca.filtro.anoMaximo = BuscaViewModel.ano(deTexto: $0) }
    }

    /// Campo vazio = sem filtro (`nil`); o `FiltroBusca` também ignora texto só com espaços.
    private func texto(_ campo: WritableKeyPath<FiltroBusca, String?>) -> Binding<String> {
        Binding(
            get: { busca.filtro[keyPath: campo] ?? "" },
            set: { busca.filtro[keyPath: campo] = $0.isEmpty ? nil : $0 }
        )
    }
}
