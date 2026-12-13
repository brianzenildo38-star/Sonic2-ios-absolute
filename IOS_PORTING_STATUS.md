# Auditoria técnica do port iOS

Atualizado em 2026-12-13. Este documento separa o que foi compilado do que ainda precisa ser testado no aparelho.

## Resultado confirmado

<badge>Build concluído</badge>

- GitHub Actions: execução [49179861758](https://github.com/brianzenildo38-star/Sonic2-ios-absolute/actions/runs/49179861758).
- Resultado: `success`.
- Commit de código: `99c81b41e6958138b30560c7ba6186b90b462dd8`.
- Artefato: `Sonic2Absolute-iOS-unsigned`, ID `16702899016`.
- O ZIP do artefato contém `Sonic2Absolute-unsigned.ipa`.
- Tamanho do ZIP do artefato: 924.759 bytes.
- SHA-256 do ZIP do artefato: `935a05ae12d9fd71bf6b663be90e0957536720656e3e43c1da784fd70d03f70b`.
- Expiração do artefato: 27 de dezembro de 2026 às 23:39 UTC.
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

[Baixar o artefato Sonic2Absolute-iOS-unsigned no GitHub Actions](https://github.com/brianzenildo38-star/Sonic2-ios-absolute/actions/runs/49179861758/artifacts/16702899016)

O artefato está dentro de um ZIP. Extraia o arquivo `Sonic2Absolute-unsigned.ipa` e assine-o com o SideStore antes de instalar.

## Correções aplicadas e compiladas em 13/12/2026

O build `49179861758` inclui estas correções aplicadas ao código do engine durante o workflow:

1. `ModAPI.cpp / resolvePath()`: caminhos relativos como `mods` agora são resolvidos a partir do diretório atual do app. A função não tenta mais criar um `directory_iterator` com caminho pai vazio e usa `std::error_code` para lidar com diretórios indisponíveis.
2. `RetroEngine.cpp`: a leitura de toques é limitada aos oito espaços existentes nos arrays de entrada, evitando escrita fora dos limites se o SDL reportar mais pontos de toque.
3. `Drawing.cpp`: no iOS, se o renderer acelerado do SDL não puder ser criado, o engine tenta o renderer por software antes de abortar a inicialização.
4. `Userdata.cpp / InitUserdata()`: `gamePath` e `modsPath` passam a apontar explicitamente para o diretório Documents do app. Isso mantém os saves redirecionados por mods dentro do sandbox iOS.
5. `Drawing.cpp`: a leitura do modo de exibição verifica o retorno de `SDL_GetDesktopDisplayMode()`, tenta `SDL_GetDisplayBounds()` como alternativa e usa uma largura padrão segura se ambas falharem.
6. `Drawing.cpp`: iOS passa a usar `SetScreenDimensions(SCREEN_XSIZE, SCREEN_YSIZE)`, como Android, em vez de substituir a largura móvel calculada pela configuração fixa de desktop. Isso mantém a área renderizada e as coordenadas de toque alinhadas.
7. `ios/ios_main.mm`: a importação de `GameData` mescla diretórios existentes e copia somente arquivos ausentes. Isso permite completar uma pasta `mods` preexistente sem sobrescrever saves, configurações ou arquivos personalizados.
8. `.gitignore`: os diretórios locais de build e `user-assets/` ficam fora do controle de versão para evitar adicionar dados protegidos do jogo por acidente.

## Inspeção do artefato mais recente

- O IPA interno tem 932.021 bytes e contém o executável `Sonic2Absolute` e o `SDL2.framework`.
- O ZIP/IPA foi inspecionado e não contém `GameData`, `Data.rsdk` ou a pasta `mods`, porque `user-assets/` não estava disponível durante esse build.
- O workflow concluiu com sucesso, mas isso confirma apenas compilação e empacotamento. O app ainda não foi instalado nem testado em um iPhone físico e não é uma versão jogável.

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

Também é aceito o ZIP ModOnly dentro de `user-assets/` em vez da pasta `mods`. O build mais recente foi feito sem esses arquivos e, portanto, continua sendo somente o motor compilado.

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


## Créditos na abertura do iOS

O build injeta uma tela inicial de atribuição no LaunchScreen do iOS, antes da inicialização do motor. Ela credita Team Forever, SEGA/Sonic Team, Christian "Taxman" Whitehead, RubberDuckyCooly, stxticOVFL e a comunidade Retro Engine. O texto também identifica o projeto como fan project não oficial e sem fins lucrativos. Essa tela é a abertura do aplicativo; não modifica o vídeo, a sequência ou os scripts internos do jogo.
