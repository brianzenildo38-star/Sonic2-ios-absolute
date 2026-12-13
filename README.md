# Sonic 2 Absolute — port comunitário para iOS

Projeto de engenharia para adaptar o motor RSDKv4 e o Sonic 2 Absolute ao iPhone.

## Estado atual

- **Primeiro IPA sem assinatura compilado com sucesso** no GitHub Actions.
- O build inclui o motor RSDKv4, SDL2, Ogg, Theora, Vorbis e o carregador de mods do Team Forever.
- A compilação foi feita para iPhone ARM64, com destino mínimo iOS 13.
- O IPA não inclui o arquivo `Data.rsdk` nem os assets do jogo.
- O app ainda não foi instalado nem testado em um iPhone físico. Portanto, inicialização do jogo, controles, áudio, saves e mods ainda não estão validados no aparelho.

## Baixar o primeiro IPA

Abra a execução concluída do GitHub Actions e baixe o artefato **Sonic2Absolute-iOS-unsigned**:

[Baixar artefato IPA no GitHub Actions](https://github.com/brianzenildo38-star/Sonic2-ios-absolute/actions/runs/49147724580/artifacts/16689984129)

O download do Actions é um ZIP que contém `Sonic2Absolute-unsigned.ipa`. O IPA é sem assinatura e precisa ser assinado pelo SideStore antes da instalação. O artefato expira em 27 de dezembro de 2026.

## Dados e mods

O `Data.rsdk` e os assets originais do jogo não são incluídos no repositório nem no IPA. Depois de instalar e abrir o aplicativo, coloque na pasta Documents do app, pelo app Arquivos:

- `Data.rsdk` da cópia legítima do usuário;
- a pasta `mods` com `modconfig.ini` e a pasta `Sonic 2 Absolute`.

A compatibilidade do `Data.rsdk` enviado ainda precisa ser confirmada no iPhone. O pacote de mods também precisa ser validado após a primeira inicialização.

## Compilação

O workflow **Build Sonic 2 Absolute for iOS** pode ser executado na aba Actions do repositório. Usa um runner macOS, XcodeGen e dependências compiladas para iOS ARM64.

## Documentação técnica

Consulte [IOS_PORTING_STATUS.md](IOS_PORTING_STATUS.md) para a auditoria, correções, resultado da compilação e testes pendentes.

## Privacidade e distribuição

Este repositório deve permanecer privado enquanto contiver arquivos de trabalho do usuário. Não enviar `Data.rsdk`, APKs originais ou outros assets protegidos do jogo para um repositório público.
