# Sonic 2 Absolute — port comunitário para iOS

Projeto de engenharia para adaptar o motor RSDKv4 e o Sonic 2 Absolute ao iPhone. **Ainda não há IPA compilado e validado.**

O objetivo é uma versão completa com controles de toque, suporte a controle físico, salvamentos, importação de mods e menu para ativar/desativar mods.

## Estado atual

- Foram adicionados um ponto de entrada UIKit/SDL para iOS, um Info.plist, uma definição de projeto XcodeGen e um script de compilação.
- O workflow usa um runner macOS compatível e tenta compilar SDL2, Ogg, Theora e Vorbis para iOS ARM64.
- O projeto inclui explicitamente as fontes do motor, ModAPI.cpp e NativeObjects/All.cpp, que agrega os objetos nativos e o menu de mods.
- Os recursos originais do jogo não são empacotados no IPA. A intenção é importar o Data.rsdk e a pasta mods próprios pelo app Arquivos.
- O primeiro disparo do Actions foi cancelado antes da primeira etapa. A configuração de runner foi corrigida, mas a compilação ainda precisa ser executada e avaliada.

## Compilar

Abra a aba Actions do repositório e execute Build Sonic 2 Absolute for iOS. Quando uma execução terminar com sucesso, baixe o artefato Sonic2Absolute-iOS-unsigned.

O artefato é um IPA sem assinatura. Ele precisará ser assinado pelo SideStore antes da instalação. A geração do arquivo, por si só, não comprova que o jogo funciona: ainda é necessário abrir o app e verificar dados, controles, áudio, salvamento e mods em um iPhone.

## Dados e mods

O Data.rsdk e os assets do jogo não são incluídos no repositório nem no IPA. Depois de existir um build funcional, os dados próprios do usuário deverão ser colocados na pasta Documents do aplicativo, junto com a pasta mods.

## Documentação técnica

Consulte IOS_PORTING_STATUS.md para a auditoria, as dependências e os problemas ainda pendentes.

## Privacidade e distribuição

Este repositório deve permanecer privado enquanto contiver arquivos de trabalho do usuário. Não enviar Data.rsdk, APKs originais ou outros assets protegidos do jogo para um repositório público.