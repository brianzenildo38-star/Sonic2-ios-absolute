# Auditoria técnica do port iOS

Atualizado em 2026-12-13. Este documento separa o que foi compilado do que ainda precisa ser testado no aparelho.

## Resultado confirmado

<badge>Build concluído</badge>

- GitHub Actions: execução [49147724580](https://github.com/brianzenildo38-star/Sonic2-ios-absolute/actions/runs/49147724580).
- Resultado: `success`.
- Artefato: `Sonic2Absolute-iOS-unsigned`.
- O ZIP do artefato contém `Sonic2Absolute-unsigned.ipa`.
- Tamanho do artefato compactado: 922.160 bytes.
- SHA-256 do ZIP do artefato: `6a61d1054207635d0182c61358a3c4c8ec944d012a37016bdb79f88245402cef`.
- Expiração do artefato: 27 de dezembro de 2026.
- Plataforma de compilação: iOS ARM64, destino mínimo iOS 13.

**O IPA foi compilado e empacotado; ele ainda não foi instalado nem testado em um iPhone físico.** O build bem-sucedido comprova a compilação e o empacotamento, não a execução completa do jogo.

## O que entrou no build

- Engine RSDKv4 com `ModAPI.cpp` e `NativeObjects/All.cpp`.
- SDL2 Framework-iOS.
- Ogg, Vorbis e Theora decoder, compilados como bibliotecas estáticas para iOS ARM64.
- Ponto de entrada UIKit/SDL.
- `Info.plist` com suporte a Documents acessível pelo app Arquivos.
- Caminho de saves no Documents do sandbox por meio de `getDocumentsPath()`.
- Workflow reproduzível no GitHub Actions.

## Baixar o artefato

[Baixar Sonic2Absolute-iOS-unsigned no GitHub Actions](https://github.com/brianzenildo38-star/Sonic2-ios-absolute/actions/runs/49147724580/artifacts/16689984129)

O artefato está dentro de um ZIP. Extraia o arquivo `Sonic2Absolute-unsigned.ipa` e assine-o com o SideStore antes de instalar.

## Empacotamento automático de dados

O script agora aceita um diretório privado `user-assets/` durante a compilação. Ele valida o cabeçalho RSDKvB, prepara a pasta `mods`, copia o conjunto para `Sonic2Absolute.app/GameData` e cria um bootstrap no iOS que importa os arquivos para Documents na primeira abertura, sem sobrescrever dados existentes.

A pasta esperada durante o build é:

```text
user-assets/
  Data.rsdk
  mods/
    modconfig.ini
    Sonic 2 Absolute/
      mod.ini
      Data/
      Scripts/
```

Também é aceito o ZIP ModOnly dentro de `user-assets/` em vez da pasta `mods`. O build atualmente disponível foi feito sem esses arquivos e, portanto, continua sendo somente o motor compilado.

## Dados e mods

O IPA sem dados pode receber os arquivos manualmente. A estrutura esperada dentro de Documents é:

```text
Documents/
  Data.rsdk
  mods/
    modconfig.ini
    Sonic 2 Absolute/
      mod.ini
      Data/
      Scripts/
```

O engine possui carregador de mods e menu de ativação/desativação. A leitura real desse pacote, o carregamento das fases e a ativação de mods ainda precisam ser testados no iPhone.

## Arquivos do usuário analisados

- `Sonic2Absolute_1.2.2_Setup.apk` é um instalador Android baseado em HTML/WebView, não um projeto iOS.
- O APK interno contém bibliotecas Android `libRetroEngine.so` e `libSDL2.so`, incompatíveis com iOS.
- `Sonic2Absolute_1.2.2_ModOnly.zip` contém 954 entradas, incluindo `Mods/Sonic 2 Absolute/Data`, scripts, músicas, configurações e `mod.ini`.
- O `Data.rsdk` enviado tem assinatura `RSDKvB`, MD5 `0ddb91fff9bcb7828e06b8b9924a4b42` e CRC32 `4b801b09`.

## Compatibilidade do Data.rsdk

O README do port comunitário Vita documenta como referência um arquivo Android com MD5 `6f1244f8d6e3822778f69bce2d1e8558` e CRC32 `ac8a2fc1`. O arquivo enviado tem hashes diferentes. Isso não prova que esteja inválido: pode ser de outra versão ou plataforma. A compatibilidade será determinada ao executar o jogo no iPhone.

## Problemas encontrados e corrigidos durante o build

1. O runner macOS inicialmente escolhido foi retirado; o workflow foi atualizado para `macos-15`.
2. As dependências do motor estavam referenciadas como submódulos e não vieram no snapshot; o workflow agora busca commits fixos de cada dependência.
3. O CMake 4 rejeitou a compatibilidade antiga do libogg; a configuração passou a declarar a política mínima compatível.
4. O configurador antigo da libTheora não reconheceu `aarch64-apple-darwin`; o alvo foi ajustado para `arm-apple-darwin`.
5. O CMake do Vorbis não localizou Ogg automaticamente; os caminhos da biblioteca e dos headers passaram a ser explícitos.
6. A compilação do SDL exigia o esquema `Framework-iOS` e um destino genérico de iPhone; o script foi corrigido.
7. A detecção antiga de iOS usava `__IPHONEOS__`; o build passou a usar `TargetConditionals.h` e a definir a compatibilidade esperada pelo SDL.
8. O motor exigia `getDocumentsPath()` para saves iOS; a função agora é implementada no ponto de entrada Objective-C++ e declarada durante o build.

## Próximos testes necessários no iPhone

1. Assinar e instalar o IPA pelo SideStore.
2. Colocar o `Data.rsdk` próprio e a pasta `mods` em Documents.
3. Confirmar que o jogo inicia e carrega as fases.
4. Verificar controles de toque e controles físicos.
5. Verificar áudio, salvamento e retomada.
6. Abrir o menu de mods, ativar/desativar Sonic 2 Absolute e confirmar que os recursos e scripts são carregados corretamente.

## Regras para distribuição

- Não incluir nem publicar o `Data.rsdk` do usuário no repositório.
- Não publicar o APK Android nem binários Android dentro do IPA.
- Preservar os avisos e a licença do código decompilado; não redistribuir assets de jogo protegidos.
- Não anunciar o jogo como testado ou funcional no aparelho até completar os testes acima.
