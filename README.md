# Sonic 2 Absolute — tentativa de port para iOS

Este repositório é um projeto de port não oficial para iPhone. **Ainda não existe um IPA funcional neste repositório.**

## O que os arquivos enviados contêm

- `Sonic2Absolute_1.2.2_Setup.exe`: instalador para Windows.
- `Sonic2Absolute_1.2.2_Setup.apk`: instalador Android do Team Forever. O APK contém um instalador Android/WebView; não é um projeto Xcode nem um aplicativo iOS.
- `Sonic2Absolute_1.2.2_ModOnly.zip`: arquivos de mod (scripts e recursos), não o código-fonte completo do motor iOS.
- `Data.rsdk`: arquivo de dados do Sonic 2 fornecido pelo proprietário. Ele não deve ser publicado nem incluído em repositório público.

## Base técnica encontrada

O repositório `ElspethThePict/TeamForever-v4-1.3`, branch `foreve`, contém um projeto Xcode legado chamado `RSDKv4 ios.xcodeproj`. Esse projeto é uma base do motor RSDKv4, **não um port pronto do Sonic 2 Absolute**.

O próprio projeto lista dependências iOS que não estão incluídas no repositório upstream:

- `dependencies/ios/Data.rsdk`
- `dependencies/ios/libSDLMain.a`
- `dependencies/ios/SDL2.framework`
- `dependencies/ios/Ogg.framework`
- `dependencies/ios/Vorbis.framework`

O arquivo `dependencies/ios/dependencies.txt` do upstream orienta compilar essas bibliotecas separadamente. Além disso, ainda será necessário integrar e validar os arquivos do mod Absolute no caminho de carregamento do motor iOS.

## Como o projeto está organizado

- `dependencies/ios/`: dependências locais e dados privados. Não enviar `Data.rsdk` para repositório público.
- `.github/workflows/ios-engine-check.yml`: tentativa de compilação do motor iOS legado. O resultado, se compilar, será somente o motor-base RSDKv4; não deve ser confundido com Sonic 2 Absolute pronto.

## Estado real

1. [x] Repositório privado criado.
2. [x] Pasta reservada para dependências iOS.
3. [x] Instalador Windows, APK e pacote ModOnly inspecionados.
4. [x] Projeto Xcode legado identificado.
5. [ ] Obter/preparar as bibliotecas iOS exigidas pelo projeto.
6. [ ] Adicionar o `Data.rsdk` ao ambiente privado de build.
7. [ ] Integrar o mod Sonic 2 Absolute ao motor iOS.
8. [ ] Compilar, instalar e testar no iPhone.

**Não chamar uma compilação do motor-base de “IPA do Sonic 2 Absolute”.** O objetivo final só estará concluído depois que o mod for integrado e o jogo iniciar corretamente no aparelho.
