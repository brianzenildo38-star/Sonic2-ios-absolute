# Sonic 2 Absolute — port comunitário para iOS

Projeto de engenharia para adaptar o motor RSDKv4 e o Sonic 2 Absolute ao iPhone.

## Estado atual

- **IPA sem assinatura mais recente compilado com sucesso** no GitHub Actions.
- O build inclui o motor RSDKv4, SDL2, Ogg, Theora, Vorbis e o carregador de mods do Team Forever.
- A compilação foi feita para iPhone ARM64, com destino mínimo iOS 13.
- O IPA não inclui o arquivo `Data.rsdk` nem os assets do jogo.
- O app ainda não foi instalado nem testado em um iPhone físico. Portanto, inicialização do jogo, controles, áudio, saves e mods ainda não estão validados no aparelho.

## Baixar o IPA mais recente

Abra a execução concluída do GitHub Actions e baixe o artefato **Sonic2Absolute-iOS-unsigned**:

[Baixar artefato IPA no GitHub Actions](https://github.com/brianzenildo38-star/Sonic2-ios-absolute/actions/runs/49179861758/artifacts/16702899016)

O download do Actions é um ZIP que contém `Sonic2Absolute-unsigned.ipa`. O IPA é sem assinatura e precisa ser assinado pelo SideStore antes da instalação. O build mais recente não contém os arquivos originais do jogo e não é jogável. O artefato mais recente foi compilado em 13 de dezembro de 2026 e expira em 27 de dezembro de 2026.

## Dados e mods

Os arquivos de jogo não são mantidos no código-fonte público. O workflow agora aceita um diretório privado `user-assets/` no clone usado para compilar, com:

- `user-assets/Data.rsdk`;
- `user-assets/mods/modconfig.ini`;
- `user-assets/mods/Sonic 2 Absolute/mod.ini` e as pastas de dados/scripts;
- alternativamente, o ZIP original ModOnly dentro de `user-assets/`.

Quando esses arquivos estão presentes, o build os incorpora ao IPA em `GameData/`. Na primeira abertura, o app copia os dados para Documents sem sobrescrever arquivos que já existam. Sem esses arquivos, o workflow gera apenas o motor e avisa que o app não está pronto para jogar.

A compatibilidade do `Data.rsdk` do usuário e o funcionamento do pacote de mods ainda precisam ser confirmados no iPhone.

## Compilação

O workflow **Build Sonic 2 Absolute for iOS** pode ser executado na aba Actions do repositório. Usa um runner macOS, XcodeGen e dependências compiladas para iOS ARM64.

## Documentação técnica

Consulte [IOS_PORTING_STATUS.md](IOS_PORTING_STATUS.md) para a auditoria, correções, resultado da compilação e testes pendentes.

## Privacidade e distribuição

Este repositório deve permanecer privado enquanto contiver arquivos de trabalho do usuário. Não enviar `Data.rsdk`, APKs originais ou outros assets protegidos do jogo para um repositório público.


## Créditos exibidos na abertura

A tela inicial do app apresenta os créditos essenciais: Sonic 2 Absolute por Team Forever; jogo original por SEGA/Sonic Team; autor original do RSDK, Christian "Taxman" Whitehead; decompilação RSDKv4 por RubberDuckyCooly e stxticOVFL; e agradecimento à comunidade de modding Retro Engine. O aviso informa que se trata de um projeto de fãs sem fins lucrativos, não afiliado à SEGA.

A lista oficial detalhada da equipe e colaboradores está disponível na [página de créditos do Team Forever](https://teamforeveronline.wixsite.com/home/team-and-thanks). A tela implementada é a splash de abertura do iOS; ela aparece antes do menu do jogo e não altera os dados/scripts originais do Sonic 2 Absolute.
