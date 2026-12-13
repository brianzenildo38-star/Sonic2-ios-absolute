# Auditoria técnica do port iOS

Atualizado em 2026-12-13. Este documento separa o que foi verificado do que ainda precisa ser implementado.

## Objetivo do produto

Um aplicativo iOS instalável por IPA para iPhone, com:

- Sonic 2 Absolute completo, usando os recursos de jogo fornecidos legalmente pelo usuário;
- controles de toque e controles físicos compatíveis com iOS;
- salvamento e configurações no sandbox gravável do aplicativo;
- carregador de mods do Team Forever, incluindo ativar/desativar mods;
- importação de pacotes de mods pelo app Arquivos;
- catálogo de mods somente depois de existir uma fonte de distribuição confiável e permissões adequadas.

## O que foi verificado

### Arquivos do usuário

- O arquivo `Sonic2Absolute_1.2.2_Setup.apk` é um instalador Android baseado em HTML/WebView. O manifesto de instalação informa que ele prepara o jogo; não é um projeto iOS.
- O APK interno `Sonic2Absolute.apk` incluído no pacote ModOnly contém bibliotecas Android `libRetroEngine.so` e `libSDL2.so`. Essas bibliotecas ELF/Android não podem ser usadas como binários iOS.
- `Sonic2Absolute_1.2.2_ModOnly.zip` contém 954 entradas, incluindo `Mods/Sonic 2 Absolute/Data`, scripts, músicas, configurações e `mod.ini`. O mod declara `TxtScripts=true` e está ativo no `modconfig.ini`.
- O `Data.rsdk` enviado começa com a assinatura `RSDKvB`. Seu MD5 é `0ddb91fff9bcb7828e06b8b9924a4b42` e CRC32 `4b801b09`.

### Código-fonte

O fork comunitário `MDashK/TeamForever-v4-1.3-vita` contém o código RSDKv4 com `ModAPI.cpp`, `InitMods()`, leitura de `mod.ini` e `modconfig.ini`, e uma estrutura de mods para Sonic 2 Absolute. É uma referência útil para a implementação do carregador de mods.

O mesmo repositório contém um projeto Xcode iOS legado, mas ele não está pronto para compilar a versão atual:

- O projeto Xcode legado referencia `RetroGameLoop.cpp` e `PauseMenu.cpp` em RSDKv4/, mas os arquivos atuais ficam em RSDKv4/NativeObjects/. RSDKv4/NativeObjects/All.cpp já os inclui; o problema é o caminho incorreto no projeto antigo, não a ausência dos arquivos.
- O projeto referencia `dependencies/ios/Info.plist`, mas esse arquivo não está presente na pasta iOS do fork.
- A pasta iOS do fork contém recursos de interface, mas não contém `SDL2.framework`, `Ogg.framework`, `Vorbis.framework`, `libSDLMain.a` nem `Data.rsdk`.
- A lista de fontes do projeto Xcode não inclui o `ModAPI.cpp` atual. Portanto, mesmo que as bibliotecas fossem adicionadas, esse projeto antigo não entregaria o carregador de mods atual.

### Compatibilidade do Data.rsdk

O README do port comunitário Vita documenta como referência um arquivo Android com MD5 `6f1244f8d6e3822778f69bce2d1e8558` e CRC32 `ac8a2fc1`. O arquivo fornecido pelo usuário tem hashes diferentes. Isso **não prova que o arquivo do usuário seja inválido**: ele pode vir de outra versão/plataforma. Mas a compatibilidade com o motor precisa ser testada antes de empacotar o jogo.

## Próximo trabalho de engenharia

1. Criar um projeto Xcode atualizado a partir das fontes atuais do RSDKv4, em vez de tentar compilar o projeto Xcode legado sem correções.
2. Compilar SDL2, Ogg e Vorbis para iOS/arm64 e ligar as bibliotecas corretamente.
3. Implementar caminhos graváveis no sandbox iOS para `Data.rsdk`, `mods/`, `settings.ini`, `SData.bin` e `UData.bin`.
4. Integrar `ModAPI.cpp`, `NativeObjects/All.cpp`, TinyXML2 e TheoraPlay, conforme a configuração de fontes do motor atual.
5. Preparar importação de mods por Arquivos e preservar o formato de pastas esperado pelo motor.
6. Gerar IPA sem assinatura, instalar no iPhone e validar início, controles, áudio, fases, saves e ativação/desativação de mods.

## Regras para distribuição

- Não incluir nem publicar `Data.rsdk` do usuário no repositório.
- Não publicar o APK Android nem binários Android dentro do IPA.
- Preservar os avisos e a licença do código decompilado; ela exige atribuição, proíbe uso comercial e proíbe redistribuir assets de jogo não fornecidos pelo próprio repositório.
- Não anunciar um IPA como completo até que o jogo e o carregador de mods sejam testados no aparelho.

## Estado

O repositório contém documentação e uma pasta reservada a dependências. Ainda não contém um aplicativo iOS compilado. A próxima entrega técnica é o projeto Xcode atualizado e a primeira compilação reproduzível; depois disso vêm testes e ajustes de compatibilidade.

## Implementação iOS adicionada em 2026-12-13

- ios/Info.plist: configura o aplicativo, orientação horizontal e compartilhamento dos documentos com o app Arquivos.
- ios/ios_main.mm: prepara a pasta Documents do sandbox e inicia SDL através de UIKit.
- ios/project.yml: define o alvo iOS no XcodeGen e lista explicitamente as fontes do motor, incluindo ModAPI.cpp e NativeObjects/All.cpp.
- scripts/build-ios.sh: prepara SDL2, Ogg, Theora e Vorbis para ARM64 iOS, gera o projeto Xcode e tenta criar um IPA sem assinatura.
- .github/workflows/ios-build.yml: executa a tentativa de compilação em runner macOS hospedado pelo GitHub.
- .github/workflows/extract-assets.yml: substitui o workflow antigo que estava na raiz do repositório e usava a tag incorreta v0; a release do repositório tem a tag V0.

## Correções técnicas encontradas durante a revisão

- A seleção de plataforma do motor não habilitava SDL2 para RETRO_iOS. O script de build agora altera essa condição na cópia de trabalho antes de compilar.
- O código de vídeo usa TheoraPlay e inclui theora/theoradec.h. O workflow inicial não preparava a dependência libtheora; o script agora compila e vincula o decodificador Theora para iOS.
- O projeto Xcode legado contém referências a bibliotecas iOS que não estão presentes no repositório. A nova configuração gera as dependências em vez de esperar que esses frameworks prontos existam.
- A lista de fontes agora é explícita para evitar compilar os arquivos individuais dentro de NativeObjects além de All.cpp, o que poderia duplicar definições.

## Estado da validação

O primeiro job de Actions foi cancelado antes de iniciar qualquer etapa, sem logs de compilador. O workflow usava macos-14; essa imagem foi retirada pelo GitHub em 2 de novembro de 2026. O arquivo foi atualizado para macos-15, que consta entre os runners hospedados disponíveis. O próximo run é necessário para descobrir erros reais de configuração ou compilação.

**Não há ainda confirmação de que o projeto compila, não existe IPA validado e o funcionamento precisa ser testado em um iPhone.** O IPA planejado será unsigned e não incluirá Data.rsdk nem assets do jogo.