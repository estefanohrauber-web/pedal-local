# Perfis: quem vai pedalar (08/12/2026)

## Pedido
No tablet da casa pedalam o Estéfano e a Duda. Ele pediu um jeito de escolher quem vai
pedalar e um botão, dentro do app, para voltar ao painel da casa (Home Assistant no Fully
Kiosk). O desenho abaixo foi mostrado e aprovado ("agora faz os perfis meu e da Duda").

## Como fica
- **Ao abrir o app** num aparelho com 2 ou mais pessoas, a tela **"Quem vai pedalar?"** mostra
  um cartão por pessoa: a bolinha com a inicial, o nome, os pedais e o último pedal.
- **Cada pessoa tem o seu:** nome, peso, meta, pedais, recordes, fantasma, FTP, plano de treino
  e treinos montados.
- **Fica em comum:** as rotas, a bike conectada e a calibração da bike (potência, botão de peso
  e o controle de carga). Isso é da bike, não da pessoa.
- **Para trocar:** toque na bolinha com a inicial, no topo. A tela de escolha volta.
- **Para adicionar alguém:** Ajustes, Você, "Quem pedala neste aparelho", "Adicionar pessoa".
- **Com uma pessoa só,** como nos celulares, a tela de escolha e a bolinha não aparecem e nada
  muda.
- **Envio para a casa:** cada pessoa tem os próprios endereços do Home Assistant nos Ajustes dela.
  O estado do envio fica num arquivo por pessoa.
- **Botão "Painel":** no topo, só se o aparelho tem o Fully Kiosk (`de.ozerov.fully`). Ele abre o
  Fully e fecha o Pedalaqui, então a próxima abertura pergunta de novo quem vai pedalar. Nos
  celulares não aparece.

## Por dentro
- **O banco de sempre (`pedal_local.db`) é o da pessoa principal.**
  - As outras pessoas ficam em `pedal_local_p<número>.db`, na mesma pasta.
  - A lista de pessoas é a lista desses arquivos, sem nenhum arquivo de controle que possa se
    perder. Com isso, o banco principal não muda de versão.
- **Onde fica cada coisa:**
  - Pedais, ajustes e treinos montados vão para o banco da pessoa ativa.
  - As rotas ficam sempre no principal.
  - Os ajustes da bike são lidos e gravados no principal (`PerfilSettingsStore`).
- **Nunca apagar uma pessoa pelo app nesta versão:** isso apagaria os pedais dela.
